import SwiftUI
import WidgetKit

struct GitHubWidgetEntry: TimelineEntry {
    let date: Date
    let username: String
    let mode: AuthMode
    let config: RepoFilterConfig
    let totals: DashboardTotals
    let delta: DashboardDelta
    let topRepos: [RepoMetrics]
    let topIssues: [OpenIssueItem]
    let fetchedAt: Date?
    let isCachedFallback: Bool
    let isConfigured: Bool
    let issuesIncludesPRs: Bool

    static var placeholder: GitHubWidgetEntry {
        let now = Date()
        let sampleRepos: [RepoMetrics] = [
            RepoMetrics(
                id: "1",
                name: "rate-float",
                fullName: "octocat/rate-float",
                htmlURL: "https://github.com/octocat/rate-float",
                description: "macOS native FX floating HUD",
                language: "Swift",
                isFork: false,
                isArchived: false,
                isPrivate: false,
                stars: 128,
                forks: 14,
                releaseDownloads: 1420,
                releaseCount: 6,
                latestReleaseTag: "v1.5.1",
                openIssues: 2,
                openPRs: 0,
                updatedAt: now.addingTimeInterval(-3600),
                pushedAt: now.addingTimeInterval(-3600)
            ),
            RepoMetrics(
                id: "2",
                name: "github-repo-pulse",
                fullName: "octocat/github-repo-pulse",
                htmlURL: "https://github.com/octocat/github-repo-pulse",
                description: "GitHub desktop widget",
                language: "Swift",
                isFork: false,
                isArchived: false,
                isPrivate: false,
                stars: 86,
                forks: 9,
                releaseDownloads: 640,
                releaseCount: 3,
                latestReleaseTag: "v1.0.0",
                openIssues: 1,
                openPRs: 1,
                updatedAt: now.addingTimeInterval(-7200),
                pushedAt: now.addingTimeInterval(-7200)
            ),
            RepoMetrics(
                id: "3",
                name: "kindle-reading-hud",
                fullName: "octocat/kindle-reading-hud",
                htmlURL: "https://github.com/octocat/kindle-reading-hud",
                description: "Reading progress tracker",
                language: "TypeScript",
                isFork: false,
                isArchived: false,
                isPrivate: false,
                stars: 42,
                forks: 5,
                releaseDownloads: 310,
                releaseCount: 2,
                latestReleaseTag: "v0.9.0",
                openIssues: 0,
                openPRs: 0,
                updatedAt: now.addingTimeInterval(-86400),
                pushedAt: now.addingTimeInterval(-86400)
            ),
            RepoMetrics(
                id: "4",
                name: "cli-toolkit",
                fullName: "octocat/cli-toolkit",
                htmlURL: "https://github.com/octocat/cli-toolkit",
                description: "Developer workflow CLI",
                language: "Go",
                isFork: false,
                isArchived: false,
                isPrivate: false,
                stars: 24,
                forks: 2,
                releaseDownloads: 185,
                releaseCount: 4,
                latestReleaseTag: "v1.2.0",
                openIssues: 0,
                openPRs: 0,
                updatedAt: now.addingTimeInterval(-172800),
                pushedAt: now.addingTimeInterval(-172800)
            )
        ]
        let sampleIssues: [OpenIssueItem] = [
            OpenIssueItem(
                id: "i1",
                number: 18,
                title: "支持按最近更新排序与手动置顶主力仓库",
                repoName: "rate-float",
                repoFullName: "octocat/rate-float",
                htmlURL: "https://github.com/octocat/rate-float/issues/18",
                updatedAt: now.addingTimeInterval(-1800),
                author: "dev-user",
                labels: ["enhancement"]
            ),
            OpenIssueItem(
                id: "i2",
                number: 17,
                title: "小组件在深色壁纸下的边框对比度优化",
                repoName: "github-repo-pulse",
                repoFullName: "octocat/github-repo-pulse",
                htmlURL: "https://github.com/octocat/github-repo-pulse/issues/17",
                updatedAt: now.addingTimeInterval(-9000),
                author: "designer",
                labels: ["ui"]
            )
        ]
        var cfg = RepoFilterConfig.default
        cfg.pinnedRepoNames = ["octocat/rate-float"]
        return GitHubWidgetEntry(
            date: now,
            username: "octocat",
            mode: .tokenGraphQL,
            config: cfg,
            totals: DashboardTotals(
                repoCount: 4,
                filteredOutForks: 2,
                totalStars: 280,
                totalDownloads: 2555,
                totalOpenIssues: 3,
                totalOpenPRs: 1
            ),
            delta: DashboardDelta(stars: 5, downloads: 24, openIssues: 1),
            topRepos: sampleRepos,
            topIssues: sampleIssues,
            fetchedAt: now,
            isCachedFallback: false,
            isConfigured: true,
            issuesIncludesPRs: false
        )
    }
}

struct GitHubTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> GitHubWidgetEntry {
        .placeholder
    }

    func getSnapshot(in context: Context, completion: @escaping (GitHubWidgetEntry) -> Void) {
        if context.isPreview {
            completion(.placeholder)
            return
        }
        Task {
            completion(await loadEntry(allowNetwork: false))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<GitHubWidgetEntry>) -> Void) {
        Task {
            let entry = await loadEntry(allowNetwork: true)
            let intervalMinutes: TimeInterval = (entry.mode == .tokenGraphQL) ? 15 : 30
            let nextRefresh = Date().addingTimeInterval(intervalMinutes * 60)
            completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
        }
    }

    private func loadEntry(allowNetwork: Bool) async -> GitHubWidgetEntry {
        let now = Date()
        let shared = WidgetSharedStore.loadState()
        let creds = WidgetSharedStore.loadCredentials()
        let cleanToken = GitHubService.sanitizedToken(creds.token)
        let cleanUser = GitHubService.sanitizedUsername(shared.username)
        let mode: AuthMode = cleanToken.isEmpty ? .publicREST : .tokenGraphQL

        guard !cleanUser.isEmpty || !cleanToken.isEmpty else {
            return GitHubWidgetEntry(
                date: now,
                username: "",
                mode: mode,
                config: shared.config,
                totals: DashboardTotals(repoCount: 0, filteredOutForks: 0, totalStars: 0, totalDownloads: 0, totalOpenIssues: 0, totalOpenPRs: nil),
                delta: .zero,
                topRepos: [],
                topIssues: [],
                fetchedAt: nil,
                isCachedFallback: false,
                isConfigured: false,
                issuesIncludesPRs: mode == .publicREST
            )
        }

        // Reuse host app's fresh snapshot if updated within 3 minutes to avoid redundant API hits.
        let hostFreshEnough = shared.summary.map { now.timeIntervalSince($0.fetchedAt) < 180 } ?? false
        var activeSummary = shared.summary
        var isCached = false

        if allowNetwork && !hostFreshEnough {
            if let live = try? await GitHubService.fetchSummary(
                username: cleanUser,
                token: cleanToken,
                config: shared.config,
                previousSummary: shared.summary
            ) {
                activeSummary = live
                isCached = false
            } else {
                isCached = true
            }
        } else if activeSummary != nil {
            isCached = false
        }

        guard let summary = activeSummary else {
            return GitHubWidgetEntry(
                date: now,
                username: cleanUser,
                mode: mode,
                config: shared.config,
                totals: DashboardTotals(repoCount: 0, filteredOutForks: 0, totalStars: 0, totalDownloads: 0, totalOpenIssues: 0, totalOpenPRs: nil),
                delta: .zero,
                topRepos: [],
                topIssues: [],
                fetchedAt: nil,
                isCachedFallback: true,
                isConfigured: true,
                issuesIncludesPRs: mode == .publicREST
            )
        }

        let visible = RepoQueryEngine.visibleRepos(from: summary.repos, config: shared.config)
        let totals = RepoQueryEngine.computeTotals(allRepos: summary.repos, config: shared.config)
        let issues = RepoQueryEngine.visibleIssues(from: summary, config: shared.config)
        let (_, delta) = RepoQueryEngine.updateBaseline(
            existing: shared.baseline,
            username: summary.username,
            totals: totals,
            now: now
        )

        return GitHubWidgetEntry(
            date: now,
            username: summary.username,
            mode: summary.mode,
            config: shared.config,
            totals: totals,
            delta: delta,
            topRepos: Array(visible.prefix(6)),
            topIssues: Array(issues.prefix(4)),
            fetchedAt: summary.fetchedAt,
            isCachedFallback: isCached,
            isConfigured: true,
            issuesIncludesPRs: summary.issuesIncludesPRs
        )
    }
}

// MARK: - Widget 1: Compact GitHub Overview (Small)

struct GitHubOverviewSmallView: View {
    let entry: GitHubWidgetEntry

    var body: some View {
        Group {
            if !entry.isConfigured {
                unconfiguredSmall
            } else {
                configuredSmall
            }
        }
        .foregroundStyle(GHTheme.fgDefault)
        .widgetURL(URL(string: "githubrepopulse://open"))
        .containerBackground(for: .widget) {
            GHTheme.canvasDefault
        }
    }

    private var unconfiguredSmall: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: "chevron.left.forwardslash.chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(GHTheme.accentBlue)
                Text("GitHub 仓库")
                    .font(.system(size: 12, weight: .semibold))
            }
            Spacer()
            Text("点击打开主浮窗\n配置用户名或 Token")
                .font(.system(size: 11))
                .foregroundStyle(GHTheme.fgMuted)
                .lineSpacing(3)
            Spacer()
        }
        .padding(2)
    }

    private var configuredSmall: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack(spacing: 4) {
                Image(systemName: "chevron.left.forwardslash.chevron.right")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(GHTheme.fgDefault)
                Text(entry.username)
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
                Spacer(minLength: 2)
                Circle()
                    .fill(entry.isCachedFallback ? GHTheme.warningAmber : GHTheme.issueGreen)
                    .frame(width: 5, height: 5)
            }

            Spacer(minLength: 6)

            // 3 compact GitHub metric rows
            VStack(spacing: 5) {
                smallMetricRow(
                    symbol: "star.fill",
                    tint: GHTheme.starGold,
                    label: "收藏",
                    value: MetricFormatter.compact(entry.totals.totalStars),
                    delta: MetricFormatter.signedDelta(entry.delta.stars),
                    deltaGoodPositive: true
                )
                smallMetricRow(
                    symbol: "arrow.down.circle.fill",
                    tint: GHTheme.releasePurple,
                    label: "下载",
                    value: MetricFormatter.compact(entry.totals.totalDownloads),
                    delta: MetricFormatter.signedDelta(entry.delta.downloads),
                    deltaGoodPositive: true
                )
                smallMetricRow(
                    symbol: "smallcircle.filled.circle",
                    tint: entry.totals.totalOpenIssues > 0 ? GHTheme.issueGreen : GHTheme.fgMuted,
                    label: "Issue",
                    value: MetricFormatter.compact(entry.totals.totalOpenIssues),
                    delta: MetricFormatter.signedDelta(entry.delta.openIssues),
                    deltaGoodPositive: false,
                    highlight: entry.totals.totalOpenIssues > 0
                )
            }

            Spacer(minLength: 6)

            HStack(spacing: 4) {
                Text("\(entry.totals.repoCount) 仓库")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(GHTheme.fgMuted)
                Spacer()
                Text(entry.fetchedAt.map { MetricFormatter.clockString($0) } ?? "—")
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(GHTheme.fgSubtle)
            }
        }
        .padding(2)
    }

    private func smallMetricRow(
        symbol: String,
        tint: Color,
        label: String,
        value: String,
        delta: String?,
        deltaGoodPositive: Bool,
        highlight: Bool = false
    ) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 10))
                .foregroundStyle(tint)
                .frame(width: 13)
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(GHTheme.fgMuted)
            Spacer(minLength: 2)
            if let delta {
                let isPlus = delta.hasPrefix("+")
                Text(delta)
                    .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(deltaGoodPositive ? (isPlus ? GHTheme.issueGreen : GHTheme.fgSubtle) : (isPlus ? GHTheme.warningAmber : GHTheme.issueGreen))
            }
            Text(value)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(GHTheme.fgDefault)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4.5)
        .background(GHTheme.canvasSubtle, in: RoundedRectangle(cornerRadius: 6))
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(highlight ? GHTheme.issueGreen.opacity(0.40) : GHTheme.borderMuted, lineWidth: 0.9)
        )
    }
}

struct GitHubOverviewWidget: Widget {
    let kind = "GitHubOverviewWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(
            kind: kind,
            provider: GitHubTimelineProvider()
        ) { entry in
            GitHubOverviewSmallView(entry: entry)
        }
        .configurationDisplayName("GitHub 数据总览")
        .description("紧凑展示当前 GitHub 账号的仓库总数、收藏数、Release 下载数与待处理 Issue 数量。")
        .supportedFamilies([.systemSmall])
    }
}

// MARK: - Widget 2: Repository Board & Issues (Medium + Large)

struct GitHubReposWidgetView: View {
    @Environment(\.widgetFamily) var family
    let entry: GitHubWidgetEntry

    var body: some View {
        Group {
            if !entry.isConfigured {
                unconfiguredBody
            } else if family == .systemMedium {
                mediumBody
            } else {
                largeBody
            }
        }
        .foregroundStyle(GHTheme.fgDefault)
        .widgetURL(URL(string: "githubrepopulse://open"))
        .containerBackground(for: .widget) {
            GHTheme.canvasDefault
        }
    }

    private var unconfiguredBody: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(GHTheme.canvasSubtle)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(GHTheme.borderDefault, lineWidth: 1))
                    .frame(width: 44, height: 44)
                Image(systemName: "chevron.left.forwardslash.chevron.right")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(GHTheme.accentBlue)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("GitHub 仓库浮窗")
                    .font(.system(size: 13, weight: .semibold))
                Text("点击打开主浮窗，输入 GitHub 用户名（免 Token 公开模式）或填入只读 Token 即可同步仓库数据。")
                    .font(.system(size: 10.5))
                    .foregroundStyle(GHTheme.fgMuted)
            }
            Spacer()
        }
        .padding(4)
    }

    // MARK: Medium Widget (Top Summary + 4 Repos)

    private var mediumBody: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Top bar
            HStack(spacing: 6) {
                Image(systemName: "chevron.left.forwardslash.chevron.right")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(GHTheme.fgDefault)
                Text(entry.username)
                    .font(.system(size: 11.5, weight: .semibold))
                    .lineLimit(1)
                Text("\(entry.totals.repoCount) 仓")
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .foregroundStyle(GHTheme.fgMuted)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(GHTheme.surfaceElevated, in: Capsule())

                Spacer(minLength: 4)

                compactSummaryPill("star.fill", GHTheme.starGold, entry.totals.totalStars)
                compactSummaryPill("arrow.down.circle.fill", GHTheme.releasePurple, entry.totals.totalDownloads)
                compactSummaryPill(
                    "smallcircle.filled.circle",
                    entry.totals.totalOpenIssues > 0 ? GHTheme.issueGreen : GHTheme.fgSubtle,
                    entry.totals.totalOpenIssues
                )
            }

            // Top 4 repositories
            VStack(spacing: 4) {
                let repos = Array(entry.topRepos.prefix(4))
                if repos.isEmpty {
                    Spacer()
                    Text("暂无符合条件的仓库")
                        .font(.system(size: 11))
                        .foregroundStyle(GHTheme.fgMuted)
                        .frame(maxWidth: .infinity)
                    Spacer()
                } else {
                    ForEach(repos) { repo in
                        widgetRepoRow(repo)
                    }
                    Spacer(minLength: 0)
                }
            }

            HStack(spacing: 6) {
                Text(entry.config.sortOrder.shortTitle)
                    .font(.system(size: 8.5, weight: .medium))
                    .foregroundStyle(GHTheme.fgSubtle)
                if entry.config.hideForks {
                    Text("· 已过滤 Fork")
                        .font(.system(size: 8.5))
                        .foregroundStyle(GHTheme.fgSubtle)
                }
                Spacer()
                Text(entry.fetchedAt.map { "\(entry.isCachedFallback ? "缓存 " : "")\(MetricFormatter.clockString($0))" } ?? "—")
                    .font(.system(size: 8.5, design: .monospaced))
                    .foregroundStyle(GHTheme.fgSubtle)
            }
        }
        .padding(2)
    }

    // MARK: Large Widget (KPI Cards + Top 5 Repos + Recent Open Issues)

    private var largeBody: some View {
        VStack(alignment: .leading, spacing: 9) {
            // Header
            HStack(spacing: 6) {
                Image(systemName: "chevron.left.forwardslash.chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(GHTheme.fgDefault)
                Text(entry.username)
                    .font(.system(size: 13, weight: .semibold))
                Text(entry.mode.shortBadge)
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(entry.mode == .tokenGraphQL ? GHTheme.issueGreen : GHTheme.accentBlue)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background((entry.mode == .tokenGraphQL ? GHTheme.issueGreen : GHTheme.accentBlue).opacity(0.14), in: Capsule())
                Spacer()
                Text(entry.fetchedAt.map { "\(entry.isCachedFallback ? "缓存 " : "")更新 \(MetricFormatter.clockString($0))" } ?? "—")
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(GHTheme.fgSubtle)
            }

            // 3 KPI Cards
            HStack(spacing: 6) {
                largeKPICard("总收藏", "star.fill", GHTheme.starGold, entry.totals.totalStars, entry.delta.stars, true)
                largeKPICard("文件下载", "arrow.down.circle.fill", GHTheme.releasePurple, entry.totals.totalDownloads, entry.delta.downloads, true)
                largeKPICard("待处理 Issue", "smallcircle.filled.circle", entry.totals.totalOpenIssues > 0 ? GHTheme.issueGreen : GHTheme.fgMuted, entry.totals.totalOpenIssues, entry.delta.openIssues, false)
            }

            // Top 5 Repositories
            VStack(alignment: .leading, spacing: 4.5) {
                HStack {
                    Text("仓库项目")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(GHTheme.fgMuted)
                    Text("\(entry.totals.repoCount)")
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundStyle(GHTheme.fgMuted)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 0.5)
                        .background(GHTheme.surfaceElevated, in: Capsule())
                    Spacer()
                    Text(entry.config.sortOrder.shortTitle)
                        .font(.system(size: 9))
                        .foregroundStyle(GHTheme.fgSubtle)
                }

                ForEach(Array(entry.topRepos.prefix(5))) { repo in
                    widgetRepoRow(repo)
                }
            }

            // Recent Open Issues section
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("待处理 Issue")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(GHTheme.fgMuted)
                    Spacer()
                    if entry.issuesIncludesPRs {
                        Text("公开模式 · 列表已滤 PR")
                            .font(.system(size: 8.5))
                            .foregroundStyle(GHTheme.fgSubtle)
                    }
                }

                if entry.topIssues.isEmpty {
                    HStack(spacing: 5) {
                        Image(systemName: entry.totals.totalOpenIssues == 0 ? "checkmark.circle.fill" : "smallcircle.filled.circle")
                            .font(.system(size: 10))
                            .foregroundStyle(GHTheme.issueGreen)
                        Text(entry.totals.totalOpenIssues == 0 ? "所有仓库目前均无待处理 Issue" : "共有 \(entry.totals.totalOpenIssues) 条待处理，点击打开浮窗查看")
                            .font(.system(size: 10))
                            .foregroundStyle(GHTheme.fgMuted)
                        Spacer()
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 7)
                    .background(GHTheme.canvasSubtle, in: RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(GHTheme.borderMuted, lineWidth: 0.8))
                } else {
                    ForEach(Array(entry.topIssues.prefix(2))) { issue in
                        HStack(spacing: 6) {
                            Image(systemName: "smallcircle.filled.circle")
                                .font(.system(size: 9))
                                .foregroundStyle(GHTheme.issueGreen)
                            Text(issue.title)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(GHTheme.fgDefault)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            Text("\(issue.repoName)#\(issue.number)")
                                .font(.system(size: 8.5, design: .monospaced))
                                .foregroundStyle(GHTheme.accentBlue)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 5)
                        .background(GHTheme.canvasSubtle, in: RoundedRectangle(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(GHTheme.borderMuted, lineWidth: 0.8))
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .padding(2)
    }

    private func compactSummaryPill(_ symbol: String, _ tint: Color, _ value: Int) -> some View {
        HStack(spacing: 2.5) {
            Image(systemName: symbol)
                .font(.system(size: 8.5))
                .foregroundStyle(tint)
            Text(MetricFormatter.compact(value))
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(GHTheme.fgDefault)
        }
        .padding(.horizontal, 5.5)
        .padding(.vertical, 2)
        .background(GHTheme.canvasSubtle, in: RoundedRectangle(cornerRadius: 5))
        .overlay(RoundedRectangle(cornerRadius: 5).stroke(GHTheme.borderDefault, lineWidth: 0.8))
    }

    private func largeKPICard(
        _ title: String,
        _ symbol: String,
        _ tint: Color,
        _ value: Int,
        _ delta: Int,
        _ positiveGood: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 3.5) {
                Image(systemName: symbol)
                    .font(.system(size: 9))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(GHTheme.fgMuted)
                    .lineLimit(1)
            }
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(MetricFormatter.compact(value))
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(GHTheme.fgDefault)
                if let d = MetricFormatter.signedDelta(delta) {
                    let isPlus = d.hasPrefix("+")
                    Text(d)
                        .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(positiveGood ? (isPlus ? GHTheme.issueGreen : GHTheme.fgSubtle) : (isPlus ? GHTheme.warningAmber : GHTheme.issueGreen))
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GHTheme.canvasSubtle, in: RoundedRectangle(cornerRadius: 7))
        .overlay(RoundedRectangle(cornerRadius: 7).stroke(GHTheme.borderDefault, lineWidth: 0.9))
    }

    private func widgetRepoRow(_ repo: RepoMetrics) -> some View {
        let isPinned = entry.config.isPinned(repo)
        return HStack(spacing: 5) {
            if isPinned {
                Image(systemName: "pin.fill")
                    .font(.system(size: 7.5))
                    .foregroundStyle(GHTheme.accentBlue)
                    .frame(width: 10)
            } else {
                Circle()
                    .fill(GHTheme.languageColor(repo.language))
                    .frame(width: 6, height: 6)
                    .frame(width: 10)
            }

            Text(repo.name)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(GHTheme.accentBlue)
                .lineLimit(1)

            if let tag = repo.latestReleaseTag {
                Text(tag)
                    .font(.system(size: 8, design: .monospaced))
                    .foregroundStyle(GHTheme.fgSubtle)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            HStack(spacing: 6) {
                repoStatCell("star.fill", repo.stars > 0 ? GHTheme.starGold : GHTheme.fgSubtle, repo.stars)
                repoStatCell("arrow.down.circle", repo.releaseDownloads > 0 ? GHTheme.releasePurple : GHTheme.fgSubtle, repo.releaseDownloads)
                repoStatCell("smallcircle.filled.circle", repo.openIssues > 0 ? GHTheme.issueGreen : GHTheme.fgSubtle, repo.openIssues)
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4.5)
        .background(GHTheme.canvasSubtle, in: RoundedRectangle(cornerRadius: 6))
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(isPinned ? GHTheme.accentBlue.opacity(0.38) : GHTheme.borderMuted, lineWidth: 0.8)
        )
    }

    private func repoStatCell(_ symbol: String, _ tint: Color, _ value: Int) -> some View {
        HStack(spacing: 2) {
            Image(systemName: symbol)
                .font(.system(size: 8))
                .foregroundStyle(tint)
            Text(MetricFormatter.compact(value))
                .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                .foregroundStyle(value > 0 ? GHTheme.fgDefault : GHTheme.fgSubtle)
        }
        .frame(minWidth: 30, alignment: .trailing)
    }
}

struct GitHubReposWidget: Widget {
    let kind = "GitHubReposWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(
            kind: kind,
            provider: GitHubTimelineProvider()
        ) { entry in
            GitHubReposWidgetView(entry: entry)
        }
        .configurationDisplayName("GitHub 仓库看板")
        .description("展示置顶与主力仓库的收藏数、Release 下载数与待处理 Issue（大号同步展示最新待处理 Issue 列表）。")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

@main
struct GitHubWidgetBundle: WidgetBundle {
    var body: some Widget {
        GitHubOverviewWidget()
        GitHubReposWidget()
    }
}
