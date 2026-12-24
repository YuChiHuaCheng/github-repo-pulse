import Foundation

enum GitHubAPIError: LocalizedError, Equatable {
    case missingAccount
    case invalidUsername
    case invalidToken
    case userNotFound(String)
    case rateLimited(resetAt: Date?, isPublicMode: Bool)
    case httpError(statusCode: Int, message: String)
    case graphQLError(String)
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .missingAccount:
            return "请先设置 GitHub 用户名或 Token"
        case .invalidUsername:
            return "GitHub 用户名格式无效"
        case .invalidToken:
            return "GitHub Token 无效或已过期，请检查权限"
        case .userNotFound(let user):
            return "未找到 GitHub 用户「\(user)」"
        case .rateLimited(let resetAt, let isPublicMode):
            let resetText = resetAt.map { "（\(MetricFormatter.clockString($0)) 恢复）" } ?? ""
            if isPublicMode {
                return "公开接口触发限流\(resetText)，建议填入只读 Token 切至 GraphQL 模式"
            }
            return "GitHub API 额度暂用尽\(resetText)"
        case .httpError(let code, let message):
            return "GitHub 接口异常（HTTP \(code)）：\(message)"
        case .graphQLError(let message):
            return "GitHub GraphQL 返回错误：\(message)"
        case .invalidResponse:
            return "GitHub 接口返回数据格式异常"
        }
    }
}

enum GitHubService {
    private static let userAgent = "GitHubRepoPulse/1.0 (macOS)"

    private static var session: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 18
        cfg.timeoutIntervalForResource = 30
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: cfg)
    }()

    static func sanitizedUsername(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "https://github.com/", with: "")
            .replacingOccurrences(of: "http://github.com/", with: "")
            .trimmingCharacters(in: CharacterSet(charactersIn: "@/ "))
    }

    static func sanitizedToken(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func fetchSummary(
        username: String,
        token: String,
        config: RepoFilterConfig,
        previousSummary: AccountSummary? = nil
    ) async throws -> AccountSummary {
        let cleanUser = sanitizedUsername(username)
        let cleanToken = sanitizedToken(token)

        if !cleanToken.isEmpty {
            return try await fetchViaGraphQL(username: cleanUser, token: cleanToken)
        }
        guard !cleanUser.isEmpty else {
            throw GitHubAPIError.missingAccount
        }
        return try await fetchViaPublicREST(username: cleanUser, config: config, previousSummary: previousSummary)
    }

    // MARK: - Mode 1: Token GraphQL API (1 request for up to 100 repos)

    static let graphQLRepoFragment = """
    login
    name
    repositories(first: 100, ownerAffiliations: OWNER, orderBy: {field: UPDATED_AT, direction: DESC}) {
      nodes {
        id
        name
        nameWithOwner
        url
        description
        isFork
        isArchived
        isPrivate
        stargazerCount
        forkCount
        updatedAt
        pushedAt
        primaryLanguage { name }
        issues(states: OPEN, first: 5, orderBy: {field: UPDATED_AT, direction: DESC}) {
          totalCount
          nodes {
            id
            number
            title
            url
            updatedAt
            author { login }
            labels(first: 3) { nodes { name } }
          }
        }
        pullRequests(states: OPEN) { totalCount }
        releases(first: 30, orderBy: {field: CREATED_AT, direction: DESC}) {
          totalCount
          nodes {
            tagName
            releaseAssets(first: 30) {
              nodes { downloadCount }
            }
          }
        }
      }
    }
    """

    static func fetchViaGraphQL(username: String, token: String) async throws -> AccountSummary {
        let query: String
        var variables: [String: String] = [:]
        if username.isEmpty {
            query = """
            query {
              account: viewer {
                \(graphQLRepoFragment)
              }
              rateLimit { limit remaining resetAt }
            }
            """
        } else {
            query = """
            query($login: String!) {
              account: user(login: $login) {
                \(graphQLRepoFragment)
              }
              rateLimit { limit remaining resetAt }
            }
            """
            variables["login"] = username
        }

        var request = URLRequest(url: URL(string: "https://api.github.com/graphql")!)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")

        let body: [String: Any] = [
            "query": query,
            "variables": variables
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw GitHubAPIError.invalidResponse
        }
        if http.statusCode == 401 {
            throw GitHubAPIError.invalidToken
        }
        if http.statusCode == 403 || http.statusCode == 429 {
            let rl = parseRateLimitHeaders(http)
            throw GitHubAPIError.rateLimited(resetAt: rl?.resetAt, isPublicMode: false)
        }
        guard (200..<300).contains(http.statusCode) else {
            throw GitHubAPIError.httpError(statusCode: http.statusCode, message: extractErrorMessage(from: data))
        }

        return try parseGraphQLResponse(data, requestedUsername: username, fetchedAt: Date())
    }

    static func parseGraphQLResponse(_ data: Data, requestedUsername: String, fetchedAt: Date = Date()) throws -> AccountSummary {
        struct GQLRoot: Decodable {
            struct DataBox: Decodable {
                let account: GQLAccount?
                let rateLimit: GQLRateLimit?
            }
            struct GQLError: Decodable {
                let message: String
                let type: String?
            }
            let data: DataBox?
            let errors: [GQLError]?
        }
        struct GQLRateLimit: Decodable {
            let limit: Int
            let remaining: Int
            let resetAt: String?
        }
        struct GQLAccount: Decodable {
            let login: String
            let name: String?
            let repositories: GQLRepoConnection
        }
        struct GQLRepoConnection: Decodable {
            let nodes: [GQLRepo?]
        }
        struct GQLRepo: Decodable {
            struct Lang: Decodable { let name: String }
            struct IssueConn: Decodable {
                let totalCount: Int
                let nodes: [GQLIssue?]
            }
            struct GQLIssue: Decodable {
                struct Author: Decodable { let login: String }
                struct LabelConn: Decodable {
                    struct Label: Decodable { let name: String }
                    let nodes: [Label?]
                }
                let id: String
                let number: Int
                let title: String
                let url: String
                let updatedAt: String
                let author: Author?
                let labels: LabelConn?
            }
            struct CountBox: Decodable { let totalCount: Int }
            struct ReleaseConn: Decodable {
                struct ReleaseNode: Decodable {
                    struct AssetConn: Decodable {
                        struct AssetNode: Decodable { let downloadCount: Int }
                        let nodes: [AssetNode?]
                    }
                    let tagName: String?
                    let releaseAssets: AssetConn
                }
                let totalCount: Int
                let nodes: [ReleaseNode?]
            }

            let id: String
            let name: String
            let nameWithOwner: String
            let url: String
            let description: String?
            let isFork: Bool
            let isArchived: Bool
            let isPrivate: Bool
            let stargazerCount: Int
            let forkCount: Int
            let updatedAt: String
            let pushedAt: String?
            let primaryLanguage: Lang?
            let issues: IssueConn
            let pullRequests: CountBox
            let releases: ReleaseConn
        }

        let decoded: GQLRoot
        do {
            decoded = try JSONDecoder().decode(GQLRoot.self, from: data)
        } catch {
            throw GitHubAPIError.invalidResponse
        }

        if let errors = decoded.errors, !errors.isEmpty {
            if errors.contains(where: { $0.type == "NOT_FOUND" }) {
                throw GitHubAPIError.userNotFound(requestedUsername)
            }
            if decoded.data?.account == nil {
                throw GitHubAPIError.graphQLError(errors.map(\.message).joined(separator: "; "))
            }
        }

        guard let account = decoded.data?.account else {
            if !requestedUsername.isEmpty {
                throw GitHubAPIError.userNotFound(requestedUsername)
            }
            throw GitHubAPIError.invalidResponse
        }

        var repos: [RepoMetrics] = []
        var recentIssues: [OpenIssueItem] = []

        for node in account.repositories.nodes.compactMap({ $0 }) {
            let releaseNodes = node.releases.nodes.compactMap { $0 }
            let downloads = releaseNodes.reduce(0) { acc, rel in
                acc + rel.releaseAssets.nodes.compactMap { $0 }.reduce(0) { $0 + $1.downloadCount }
            }
            let latestTag = releaseNodes.first?.tagName

            let updatedDate = MetricFormatter.parseISO8601(node.updatedAt) ?? fetchedAt
            let pushedDate = MetricFormatter.parseISO8601(node.pushedAt)

            let repo = RepoMetrics(
                id: node.id,
                name: node.name,
                fullName: node.nameWithOwner,
                htmlURL: node.url,
                description: node.description,
                language: node.primaryLanguage?.name,
                isFork: node.isFork,
                isArchived: node.isArchived,
                isPrivate: node.isPrivate,
                stars: node.stargazerCount,
                forks: node.forkCount,
                releaseDownloads: downloads,
                releaseCount: node.releases.totalCount,
                latestReleaseTag: latestTag,
                openIssues: node.issues.totalCount,
                openPRs: node.pullRequests.totalCount,
                updatedAt: updatedDate,
                pushedAt: pushedDate
            )
            repos.append(repo)

            for issue in node.issues.nodes.compactMap({ $0 }) {
                let issueDate = MetricFormatter.parseISO8601(issue.updatedAt) ?? updatedDate
                let labels = issue.labels?.nodes.compactMap { $0?.name } ?? []
                recentIssues.append(
                    OpenIssueItem(
                        id: issue.id,
                        number: issue.number,
                        title: issue.title,
                        repoName: node.name,
                        repoFullName: node.nameWithOwner,
                        htmlURL: issue.url,
                        updatedAt: issueDate,
                        author: issue.author?.login,
                        labels: labels
                    )
                )
            }
        }

        recentIssues.sort { $0.updatedAt > $1.updatedAt }

        let rateLimit = decoded.data?.rateLimit.map {
            GitHubRateLimit(
                limit: $0.limit,
                remaining: $0.remaining,
                resetAt: MetricFormatter.parseISO8601($0.resetAt)
            )
        }

        return AccountSummary(
            username: account.login,
            displayName: account.name,
            mode: .tokenGraphQL,
            repos: repos,
            recentIssues: Array(recentIssues.prefix(30)),
            rateLimit: rateLimit,
            fetchedAt: fetchedAt,
            issuesIncludesPRs: false,
            partialDownloadsNote: nil
        )
    }

    // MARK: - Mode 2: Public REST API (Zero-token out-of-the-box)

    static func fetchViaPublicREST(
        username: String,
        config: RepoFilterConfig,
        previousSummary: AccountSummary?
    ) async throws -> AccountSummary {
        guard let encodedUser = username.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              !encodedUser.isEmpty,
              let url = URL(string: "https://api.github.com/users/\(encodedUser)/repos?per_page=100&type=owner&sort=updated") else {
            throw GitHubAPIError.invalidUsername
        }

        let (data, http) = try await restGET(url: url)
        var latestRateLimit = parseRateLimitHeaders(http)

        if http.statusCode == 404 {
            throw GitHubAPIError.userNotFound(username)
        }
        if http.statusCode == 403 || http.statusCode == 429 {
            throw GitHubAPIError.rateLimited(resetAt: latestRateLimit?.resetAt, isPublicMode: true)
        }
        guard (200..<300).contains(http.statusCode) else {
            throw GitHubAPIError.httpError(statusCode: http.statusCode, message: extractErrorMessage(from: data))
        }

        var baseRepos = try parseRESTRepos(data)
        let prevMap: [String: RepoMetrics] = Dictionary(
            uniqueKeysWithValues: (previousSummary?.repos ?? []).map { ($0.fullName, $0) }
        )

        // Prioritize non-fork repos for Release download aggregation so anonymous quota (60/hr) is spent wisely.
        let candidates = RepoQueryEngine.visibleRepos(from: baseRepos, config: config)
        let maxReleaseFetches = min(candidates.count, 12)
        var fetchedDownloads: [String: (downloads: Int, releaseCount: Int, latestTag: String?)] = [:]
        var skippedForQuota = 0

        for (index, repo) in candidates.enumerated() {
            if index >= maxReleaseFetches {
                skippedForQuota += 1
                continue
            }
            if let rl = latestRateLimit, rl.remaining <= 8 {
                skippedForQuota += 1
                continue
            }
            if let relURL = URL(string: "https://api.github.com/repos/\(repo.fullName)/releases?per_page=30") {
                if let (relData, relHTTP) = try? await restGET(url: relURL) {
                    if let rl = parseRateLimitHeaders(relHTTP) {
                        latestRateLimit = rl
                    }
                    if (200..<300).contains(relHTTP.statusCode),
                       let parsed = try? parseRESTReleases(relData) {
                        fetchedDownloads[repo.fullName] = parsed
                    }
                }
            }
        }

        // Fetch recent open issues for up to 3 top repos that have open issues if quota is comfortable.
        var recentIssues: [OpenIssueItem] = []
        let issueCandidates = candidates.filter { $0.openIssues > 0 }.prefix(3)
        for repo in issueCandidates {
            if let rl = latestRateLimit, rl.remaining <= 12 { break }
            if let issueURL = URL(string: "https://api.github.com/repos/\(repo.fullName)/issues?state=open&per_page=8") {
                if let (issueData, issueHTTP) = try? await restGET(url: issueURL) {
                    if let rl = parseRateLimitHeaders(issueHTTP) {
                        latestRateLimit = rl
                    }
                    if (200..<300).contains(issueHTTP.statusCode),
                       let items = try? parseRESTIssues(issueData, repo: repo) {
                        recentIssues.append(contentsOf: items)
                    }
                }
            }
        }
        recentIssues.sort { $0.updatedAt > $1.updatedAt }

        baseRepos = baseRepos.map { repo in
            if let fresh = fetchedDownloads[repo.fullName] {
                return RepoMetrics(
                    id: repo.id,
                    name: repo.name,
                    fullName: repo.fullName,
                    htmlURL: repo.htmlURL,
                    description: repo.description,
                    language: repo.language,
                    isFork: repo.isFork,
                    isArchived: repo.isArchived,
                    isPrivate: repo.isPrivate,
                    stars: repo.stars,
                    forks: repo.forks,
                    releaseDownloads: fresh.downloads,
                    releaseCount: fresh.releaseCount,
                    latestReleaseTag: fresh.latestTag,
                    openIssues: repo.openIssues,
                    openPRs: nil,
                    updatedAt: repo.updatedAt,
                    pushedAt: repo.pushedAt
                )
            } else if let prev = prevMap[repo.fullName] {
                return RepoMetrics(
                    id: repo.id,
                    name: repo.name,
                    fullName: repo.fullName,
                    htmlURL: repo.htmlURL,
                    description: repo.description,
                    language: repo.language,
                    isFork: repo.isFork,
                    isArchived: repo.isArchived,
                    isPrivate: repo.isPrivate,
                    stars: repo.stars,
                    forks: repo.forks,
                    releaseDownloads: prev.releaseDownloads,
                    releaseCount: prev.releaseCount,
                    latestReleaseTag: prev.latestReleaseTag,
                    openIssues: repo.openIssues,
                    openPRs: nil,
                    updatedAt: repo.updatedAt,
                    pushedAt: repo.pushedAt
                )
            }
            return repo
        }

        let canonicalUser = baseRepos.first?.fullName.split(separator: "/").first.map(String.init) ?? username
        let note: String? = skippedForQuota > 0
            ? "公开模式已统计前 \(fetchedDownloads.count) 个重点仓库下载量（填 Token 可一次查全）"
            : nil

        return AccountSummary(
            username: canonicalUser,
            displayName: nil,
            mode: .publicREST,
            repos: baseRepos,
            recentIssues: Array(recentIssues.prefix(20)),
            rateLimit: latestRateLimit,
            fetchedAt: Date(),
            issuesIncludesPRs: true,
            partialDownloadsNote: note
        )
    }

    private static func restGET(url: URL) async throws -> (Data, HTTPURLResponse) {
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse else {
            throw GitHubAPIError.invalidResponse
        }
        return (data, http)
    }

    static func parseRESTRepos(_ data: Data, fallbackDate: Date = Date()) throws -> [RepoMetrics] {
        struct RESTRepo: Decodable {
            let id: Int
            let name: String
            let full_name: String
            let html_url: String
            let description: String?
            let language: String?
            let fork: Bool
            let archived: Bool?
            let `private`: Bool?
            let stargazers_count: Int
            let forks_count: Int
            let open_issues_count: Int
            let updated_at: String
            let pushed_at: String?
        }

        let decoded: [RESTRepo]
        do {
            decoded = try JSONDecoder().decode([RESTRepo].self, from: data)
        } catch {
            throw GitHubAPIError.invalidResponse
        }

        return decoded.map { r in
            RepoMetrics(
                id: String(r.id),
                name: r.name,
                fullName: r.full_name,
                htmlURL: r.html_url,
                description: r.description,
                language: r.language,
                isFork: r.fork,
                isArchived: r.archived ?? false,
                isPrivate: r.private ?? false,
                stars: r.stargazers_count,
                forks: r.forks_count,
                releaseDownloads: 0,
                releaseCount: 0,
                latestReleaseTag: nil,
                openIssues: r.open_issues_count,
                openPRs: nil,
                updatedAt: MetricFormatter.parseISO8601(r.updated_at) ?? fallbackDate,
                pushedAt: MetricFormatter.parseISO8601(r.pushed_at)
            )
        }
    }

    static func parseRESTReleases(_ data: Data) throws -> (downloads: Int, releaseCount: Int, latestTag: String?) {
        struct RESTRelease: Decodable {
            struct Asset: Decodable { let download_count: Int }
            let tag_name: String?
            let draft: Bool?
            let assets: [Asset]
        }

        let decoded = try JSONDecoder().decode([RESTRelease].self, from: data)
        let published = decoded.filter { !($0.draft ?? false) }
        let downloads = published.reduce(0) { acc, rel in
            acc + rel.assets.reduce(0) { $0 + $1.download_count }
        }
        return (downloads, published.count, published.first?.tag_name)
    }

    static func parseRESTIssues(_ data: Data, repo: RepoMetrics, fallbackDate: Date = Date()) throws -> [OpenIssueItem] {
        struct RESTIssue: Decodable {
            struct User: Decodable { let login: String }
            struct Label: Decodable { let name: String }
            struct PRStub: Decodable {}
            let id: Int
            let number: Int
            let title: String
            let html_url: String
            let updated_at: String
            let user: User?
            let labels: [Label]?
            let pull_request: PRStub?
        }

        let decoded = try JSONDecoder().decode([RESTIssue].self, from: data)
        return decoded
            .filter { $0.pull_request == nil } // Exclude PRs from the issue list
            .map { item in
                OpenIssueItem(
                    id: String(item.id),
                    number: item.number,
                    title: item.title,
                    repoName: repo.name,
                    repoFullName: repo.fullName,
                    htmlURL: item.html_url,
                    updatedAt: MetricFormatter.parseISO8601(item.updated_at) ?? fallbackDate,
                    author: item.user?.login,
                    labels: (item.labels ?? []).prefix(3).map(\.name)
                )
            }
    }

    static func parseRateLimitHeaders(_ http: HTTPURLResponse) -> GitHubRateLimit? {
        func header(_ key: String) -> String? {
            for (k, v) in http.allHeaderFields {
                if let ks = k as? String, ks.caseInsensitiveCompare(key) == .orderedSame {
                    return "\(v)"
                }
            }
            return nil
        }
        guard let limitStr = header("X-RateLimit-Limit"),
              let remStr = header("X-RateLimit-Remaining"),
              let limit = Int(limitStr),
              let remaining = Int(remStr) else {
            return nil
        }
        let resetAt = header("X-RateLimit-Reset").flatMap(TimeInterval.init).map { Date(timeIntervalSince1970: $0) }
        return GitHubRateLimit(limit: limit, remaining: remaining, resetAt: resetAt)
    }

    private static func extractErrorMessage(from data: Data) -> String {
        struct ErrBody: Decodable { let message: String? }
        if let body = try? JSONDecoder().decode(ErrBody.self, from: data), let msg = body.message, !msg.isEmpty {
            return msg
        }
        return "请求失败"
    }
}
