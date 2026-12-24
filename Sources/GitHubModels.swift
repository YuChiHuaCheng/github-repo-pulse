import Foundation

enum AuthMode: String, Codable {
    case publicREST
    case tokenGraphQL

    var label: String {
        switch self {
        case .publicREST: return "公开模式"
        case .tokenGraphQL: return "GraphQL"
        }
    }

    var shortBadge: String {
        switch self {
        case .publicREST: return "公开"
        case .tokenGraphQL: return "Token"
        }
    }
}

enum RepoSortOrder: String, Codable, CaseIterable {
    case stars
    case updatedAt

    var title: String {
        switch self {
        case .stars: return "按收藏数"
        case .updatedAt: return "按最近更新"
        }
    }

    var shortTitle: String {
        switch self {
        case .stars: return "Star 优先"
        case .updatedAt: return "最近更新"
        }
    }

    var symbolName: String {
        switch self {
        case .stars: return "star.fill"
        case .updatedAt: return "clock.arrow.circlepath"
        }
    }
}

struct OpenIssueItem: Codable, Equatable, Identifiable {
    let id: String
    let number: Int
    let title: String
    let repoName: String
    let repoFullName: String
    let htmlURL: String
    let updatedAt: Date
    let author: String?
    let labels: [String]
}

struct RepoMetrics: Codable, Equatable, Identifiable {
    let id: String
    let name: String
    let fullName: String
    let htmlURL: String
    let description: String?
    let language: String?
    let isFork: Bool
    let isArchived: Bool
    let isPrivate: Bool
    let stars: Int
    let forks: Int
    let releaseDownloads: Int
    let releaseCount: Int
    let latestReleaseTag: String?
    let openIssues: Int
    let openPRs: Int?
    let updatedAt: Date
    let pushedAt: Date?

    var issuesURL: URL? {
        URL(string: "\(htmlURL)/issues")
    }

    var releasesURL: URL? {
        URL(string: "\(htmlURL)/releases")
    }

    var repoURL: URL? {
        URL(string: htmlURL)
    }

    var effectiveActivityDate: Date {
        if let pushedAt {
            return max(updatedAt, pushedAt)
        }
        return updatedAt
    }
}

struct GitHubRateLimit: Codable, Equatable {
    let limit: Int
    let remaining: Int
    let resetAt: Date?

    var isLow: Bool {
        limit > 0 && Double(remaining) / Double(limit) <= 0.15
    }
}

struct AccountSummary: Codable, Equatable {
    let username: String
    let displayName: String?
    let mode: AuthMode
    let repos: [RepoMetrics]
    let recentIssues: [OpenIssueItem]
    let rateLimit: GitHubRateLimit?
    let fetchedAt: Date
    let issuesIncludesPRs: Bool
    let partialDownloadsNote: String?

    var profileURL: URL? {
        guard !username.isEmpty else { return nil }
        return URL(string: "https://github.com/\(username)")
    }
}

struct RepoFilterConfig: Codable, Equatable {
    var hideForks: Bool
    var hideArchived: Bool
    var includePrivate: Bool
    var sortOrder: RepoSortOrder
    var pinnedRepoNames: [String]

    static let `default` = RepoFilterConfig(
        hideForks: true,
        hideArchived: false,
        includePrivate: true,
        sortOrder: .stars,
        pinnedRepoNames: []
    )

    func isPinned(_ repo: RepoMetrics) -> Bool {
        pinnedRepoNames.contains(repo.fullName) || pinnedRepoNames.contains(repo.name)
    }

    func pinRank(_ repo: RepoMetrics) -> Int? {
        if let idx = pinnedRepoNames.firstIndex(of: repo.fullName) {
            return idx
        }
        return pinnedRepoNames.firstIndex(of: repo.name)
    }

    mutating func togglePin(for repo: RepoMetrics) {
        if let idx = pinnedRepoNames.firstIndex(of: repo.fullName) {
            pinnedRepoNames.remove(at: idx)
        } else if let idx = pinnedRepoNames.firstIndex(of: repo.name) {
            pinnedRepoNames.remove(at: idx)
        } else {
            pinnedRepoNames.append(repo.fullName)
        }
    }
}

struct DashboardTotals: Equatable {
    let repoCount: Int
    let filteredOutForks: Int
    let totalStars: Int
    let totalDownloads: Int
    let totalOpenIssues: Int
    let totalOpenPRs: Int?
}

struct DailyBaseline: Codable, Equatable {
    let dayKey: String
    let username: String
    let totalStars: Int
    let totalDownloads: Int
    let totalOpenIssues: Int
    let recordedAt: Date
}

struct DashboardDelta: Equatable {
    let stars: Int
    let downloads: Int
    let openIssues: Int

    static let zero = DashboardDelta(stars: 0, downloads: 0, openIssues: 0)
}

enum RepoQueryEngine {
    static func visibleRepos(from repos: [RepoMetrics], config: RepoFilterConfig) -> [RepoMetrics] {
        let filtered = repos.filter { repo in
            if config.hideForks && repo.isFork { return false }
            if config.hideArchived && repo.isArchived { return false }
            if !config.includePrivate && repo.isPrivate { return false }
            return true
        }

        return filtered.sorted { lhs, rhs in
            let lPin = config.pinRank(lhs)
            let rPin = config.pinRank(rhs)
            switch (lPin, rPin) {
            case let (l?, r?):
                return l < r
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            case (nil, nil):
                break
            }

            switch config.sortOrder {
            case .stars:
                if lhs.stars != rhs.stars { return lhs.stars > rhs.stars }
                if lhs.releaseDownloads != rhs.releaseDownloads { return lhs.releaseDownloads > rhs.releaseDownloads }
                if lhs.effectiveActivityDate != rhs.effectiveActivityDate {
                    return lhs.effectiveActivityDate > rhs.effectiveActivityDate
                }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            case .updatedAt:
                if lhs.effectiveActivityDate != rhs.effectiveActivityDate {
                    return lhs.effectiveActivityDate > rhs.effectiveActivityDate
                }
                if lhs.stars != rhs.stars { return lhs.stars > rhs.stars }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
        }
    }

    static func computeTotals(allRepos: [RepoMetrics], config: RepoFilterConfig) -> DashboardTotals {
        let visible = visibleRepos(from: allRepos, config: config)
        let forkCount = allRepos.filter { $0.isFork }.count
        let stars = visible.reduce(0) { $0 + $1.stars }
        let downloads = visible.reduce(0) { $0 + $1.releaseDownloads }
        let issues = visible.reduce(0) { $0 + $1.openIssues }
        let hasPRCounts = visible.contains { $0.openPRs != nil }
        let prs = hasPRCounts ? visible.reduce(0) { $0 + ($1.openPRs ?? 0) } : nil
        return DashboardTotals(
            repoCount: visible.count,
            filteredOutForks: config.hideForks ? forkCount : 0,
            totalStars: stars,
            totalDownloads: downloads,
            totalOpenIssues: issues,
            totalOpenPRs: prs
        )
    }

    static func visibleIssues(from summary: AccountSummary, config: RepoFilterConfig) -> [OpenIssueItem] {
        let allowedNames = Set(visibleRepos(from: summary.repos, config: config).map { $0.fullName })
        return summary.recentIssues
            .filter { allowedNames.contains($0.repoFullName) }
            .sorted { lhs, rhs in
                let lPin = config.pinnedRepoNames.firstIndex(of: lhs.repoFullName)
                let rPin = config.pinnedRepoNames.firstIndex(of: rhs.repoFullName)
                switch (lPin, rPin) {
                case let (l?, r?) where l != r: return l < r
                case (_?, nil): return true
                case (nil, _?): return false
                default: return lhs.updatedAt > rhs.updatedAt
                }
            }
    }

    static func dayKey(for date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Asia/Shanghai")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    static func updateBaseline(
        existing: DailyBaseline?,
        username: String,
        totals: DashboardTotals,
        now: Date = Date()
    ) -> (baseline: DailyBaseline, delta: DashboardDelta) {
        let today = dayKey(for: now)
        if let existing,
           existing.dayKey == today,
           existing.username.caseInsensitiveCompare(username) == .orderedSame {
            let delta = DashboardDelta(
                stars: totals.totalStars - existing.totalStars,
                downloads: totals.totalDownloads - existing.totalDownloads,
                openIssues: totals.totalOpenIssues - existing.totalOpenIssues
            )
            return (existing, delta)
        }
        let fresh = DailyBaseline(
            dayKey: today,
            username: username,
            totalStars: totals.totalStars,
            totalDownloads: totals.totalDownloads,
            totalOpenIssues: totals.totalOpenIssues,
            recordedAt: now
        )
        return (fresh, .zero)
    }
}

enum MetricFormatter {
    static func compact(_ value: Int) -> String {
        let absVal = abs(value)
        let sign = value < 0 ? "-" : ""
        if absVal >= 1_000_000 {
            return String(format: "%@%.1fM", sign, Double(absVal) / 1_000_000.0)
        }
        if absVal >= 10_000 {
            return String(format: "%@%.1fk", sign, Double(absVal) / 1_000.0)
        }
        if absVal >= 1_000 {
            let k = Double(absVal) / 1_000.0
            return String(format: "%@%.1fk", sign, k)
        }
        return "\(value)"
    }

    static func grouped(_ value: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = Locale(identifier: "en_US")
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    static func signedDelta(_ value: Int) -> String? {
        guard value != 0 else { return nil }
        return value > 0 ? "+\(compact(value))" : "-\(compact(abs(value)))"
    }

    static func relativeTime(from date: Date, now: Date = Date()) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(date)))
        if seconds < 60 { return "刚刚" }
        let minutes = seconds / 60
        if minutes < 60 { return "\(minutes)分钟前" }
        let hours = minutes / 60
        if hours < 24 { return "\(hours)小时前" }
        let days = hours / 24
        if days < 30 { return "\(days)天前" }
        let months = days / 30
        if months < 12 { return "\(months)个月前" }
        return "\(months / 12)年前"
    }

    static func clockString(_ date: Date, full: Bool = false) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.timeZone = TimeZone(identifier: "Asia/Shanghai")
        f.dateFormat = full ? "MM-dd HH:mm" : "HH:mm"
        return f.string(from: date)
    }

    static func parseISO8601(_ raw: String?) -> Date? {
        guard let raw, !raw.isEmpty else { return nil }
        let f1 = ISO8601DateFormatter()
        f1.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f1.date(from: raw) { return d }
        let f2 = ISO8601DateFormatter()
        f2.formatOptions = [.withInternetDateTime]
        return f2.date(from: raw)
    }
}
