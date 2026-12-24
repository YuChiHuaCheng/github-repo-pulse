import AppKit
import Combine
import SwiftUI
import WidgetKit

@MainActor
final class DashboardModel: ObservableObject {
    private static let intervalKey = "refreshInterval.v1"

    @Published var username: String
    @Published var token: String
    @Published var config: RepoFilterConfig
    @Published var summary: AccountSummary?
    @Published var baseline: DailyBaseline?
    @Published var delta: DashboardDelta = .zero
    @Published var isLoading = false
    @Published var failure: String?
    @Published var expanded = false
    @Published var selectedDrawerTab: DrawerTab = .repos
    @Published var interval: Int
    @Published var now = Date()
    @Published var quickUsername = ""
    @Published var quickToken = ""

    enum DrawerTab: String, CaseIterable {
        case repos = "全部仓库"
        case issues = "待处理 Issue"
    }

    private var refreshTimer: Timer?
    private var clockTimer: Timer?
    private var fetchTask: Task<Void, Never>?
    private var generation = UUID()

    var onChange: (() -> Void)?
    var onResize: (() -> Void)?
    var onFreshSummary: ((AccountSummary, DashboardTotals) -> Void)?

    init() {
        let shared = WidgetSharedStore.loadState()
        let creds = WidgetSharedStore.loadCredentials()
        self.username = shared.username
        self.token = creds.token
        self.config = shared.config
        self.summary = shared.summary
        self.baseline = shared.baseline
        let savedInterval = UserDefaults.standard.integer(forKey: Self.intervalKey)
        let validIntervals = [60, 300, 900, 1800]
        if validIntervals.contains(savedInterval) {
            self.interval = savedInterval
        } else {
            self.interval = creds.token.isEmpty ? 900 : 300
        }
        recomputeDerivedDelta()
    }

    var effectiveMode: AuthMode {
        token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? .publicREST : .tokenGraphQL
    }

    var hasAccount: Bool {
        !username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || effectiveMode == .tokenGraphQL
    }

    var displayUsername: String {
        if let s = summary, !s.username.isEmpty { return s.username }
        return username.isEmpty ? "未配置账号" : username
    }

    var visibleRepos: [RepoMetrics] {
        guard let summary else { return [] }
        return RepoQueryEngine.visibleRepos(from: summary.repos, config: config)
    }

    var totals: DashboardTotals {
        guard let summary else {
            return DashboardTotals(repoCount: 0, filteredOutForks: 0, totalStars: 0, totalDownloads: 0, totalOpenIssues: 0, totalOpenPRs: nil)
        }
        return RepoQueryEngine.computeTotals(allRepos: summary.repos, config: config)
    }

    var visibleIssues: [OpenIssueItem] {
        guard let summary else { return [] }
        return RepoQueryEngine.visibleIssues(from: summary, config: config)
    }

    func start() {
        scheduleRefresh()
        clockTimer = Timer(timeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.now = Date()
            }
        }
        RunLoop.main.add(clockTimer!, forMode: .common)
        if hasAccount {
            refresh()
        }
    }

    private func scheduleRefresh() {
        refreshTimer?.invalidate()
        refreshTimer = Timer(timeInterval: Double(interval), repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.hasAccount else { return }
                self.refresh()
            }
        }
        RunLoop.main.add(refreshTimer!, forMode: .common)
    }

    func setInterval(_ seconds: Int) {
        let allowed = effectiveMode == .tokenGraphQL ? [60, 300, 900, 1800] : [300, 900, 1800]
        guard allowed.contains(seconds) else { return }
        interval = seconds
        UserDefaults.standard.set(seconds, forKey: Self.intervalKey)
        scheduleRefresh()
        onChange?()
    }

    func toggleExpanded() {
        expanded.toggle()
        onResize?()
    }

    func toggleSortOrder() {
        config.sortOrder = (config.sortOrder == .stars) ? .updatedAt : .stars
        persistSharedState(reloadWidget: true)
        onChange?()
    }

    func setSortOrder(_ order: RepoSortOrder) {
        guard config.sortOrder != order else { return }
        config.sortOrder = order
        persistSharedState(reloadWidget: true)
        onChange?()
    }

    func toggleHideForks() {
        config.hideForks.toggle()
        recomputeDerivedDelta()
        persistSharedState(reloadWidget: true)
        onChange?()
    }

    func togglePin(_ repo: RepoMetrics) {
        config.togglePin(for: repo)
        persistSharedState(reloadWidget: true)
        onChange?()
    }

    func applySettings(username: String, token: String, config: RepoFilterConfig, interval: Int) {
        let userChanged = self.username.caseInsensitiveCompare(username) != .orderedSame
        let tokenChanged = self.token != token
        self.username = username
        self.token = token
        self.config = config
        self.interval = interval
        UserDefaults.standard.set(interval, forKey: Self.intervalKey)
        WidgetSharedStore.saveCredentials(WidgetCredentials(token: token))
        if userChanged {
            self.summary = nil
            self.baseline = nil
            self.delta = .zero
        }
        scheduleRefresh()
        recomputeDerivedDelta()
        persistSharedState(reloadWidget: true)
        onChange?()
        if hasAccount && (userChanged || tokenChanged || summary == nil) {
            refresh(force: true)
        } else if hasAccount {
            refresh(force: true)
        }
    }

    func refresh(force: Bool = false) {
        guard hasAccount else {
            failure = GitHubAPIError.missingAccount.localizedDescription
            return
        }
        if isLoading && !force { return }
        fetchTask?.cancel()
        let requestID = UUID()
        generation = requestID
        isLoading = true
        failure = nil
        onChange?()

        let currentUser = username
        let currentToken = token
        let currentConfig = config
        let prevSummary = summary

        fetchTask = Task {
            do {
                let fresh = try await GitHubService.fetchSummary(
                    username: currentUser,
                    token: currentToken,
                    config: currentConfig,
                    previousSummary: prevSummary
                )
                guard !Task.isCancelled, generation == requestID else { return }
                self.summary = fresh
                if self.username.isEmpty && !fresh.username.isEmpty {
                    self.username = fresh.username
                }
                self.failure = nil
                self.now = Date()
                let t = RepoQueryEngine.computeTotals(allRepos: fresh.repos, config: self.config)
                let res = RepoQueryEngine.updateBaseline(
                    existing: self.baseline,
                    username: fresh.username,
                    totals: t,
                    now: self.now
                )
                self.baseline = res.baseline
                self.delta = res.delta
                self.persistSharedState(reloadWidget: true)
                self.onFreshSummary?(fresh, t)
            } catch {
                guard !Task.isCancelled, generation == requestID else { return }
                self.failure = error.localizedDescription
            }
            guard !Task.isCancelled, generation == requestID else { return }
            self.isLoading = false
            self.now = Date()
            self.onChange?()
        }
    }

    private func recomputeDerivedDelta() {
        guard let summary else {
            delta = .zero
            return
        }
        let t = RepoQueryEngine.computeTotals(allRepos: summary.repos, config: config)
        if let baseline,
           baseline.dayKey == RepoQueryEngine.dayKey(for: Date()),
           baseline.username.caseInsensitiveCompare(summary.username) == .orderedSame {
            delta = DashboardDelta(
                stars: t.totalStars - baseline.totalStars,
                downloads: t.totalDownloads - baseline.totalDownloads,
                openIssues: t.totalOpenIssues - baseline.totalOpenIssues
            )
        } else {
            delta = .zero
        }
    }

    func persistSharedState(reloadWidget: Bool) {
        let state = WidgetSharedState(
            username: username.isEmpty ? (summary?.username ?? "") : username,
            config: config,
            summary: summary,
            baseline: baseline,
            updatedAt: Date()
        )
        WidgetSharedStore.saveState(state)
        if reloadWidget {
            WidgetCenter.shared.reloadAllTimelines()
        }
    }
}

// MARK: - GitHub Primer Dark Floating HUD View

struct DashboardHUDView: View {
    @ObservedObject var model: DashboardModel
    let openSettings: () -> Void
    let openMenu: () -> Void
    let hideWindow: () -> Void

    private var cardWidth: CGFloat { model.expanded ? 428 : 356 }
    private var cardHeight: CGFloat { model.expanded ? 620 : 446 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerBar
                .padding(.bottom, 12)

            if !model.hasAccount && model.summary == nil {
                onboardingCard
            } else {
                kpiGrid
                    .padding(.bottom, 12)

                if let failure = model.failure {
                    errorBanner(failure)
                        .padding(.bottom, 10)
                }

                repoSectionHeader
                    .padding(.bottom, 8)

                if model.expanded {
                    expandedDrawerContent
                } else {
                    compactRepoList
                }

                Spacer(minLength: 8)

                expandToggleBar
                footerStatusBar
            }
        }
        .foregroundStyle(GHTheme.fgDefault)
        .padding(16)
        .frame(width: cardWidth, height: cardHeight)
        .background(GHTheme.canvasDefault)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(GHTheme.borderDefault, lineWidth: 1)
        )
        .padding(1)
        .preferredColorScheme(.dark)
    }

    // MARK: - Header Bar

    private var headerBar: some View {
        HStack(spacing: 6) {
            Button(action: openSettings) {
                HStack(spacing: 5) {
                    Image(systemName: "chevron.left.forwardslash.chevron.right")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(GHTheme.fgDefault)
                    Text(model.hasAccount ? model.displayUsername : "配置 GitHub")
                        .font(.system(size: 11.5, weight: .semibold))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Text(model.effectiveMode.shortBadge)
                        .font(.system(size: 9, weight: .semibold))
                        .fixedSize()
                        .foregroundStyle(model.effectiveMode == .tokenGraphQL ? GHTheme.issueGreen : GHTheme.accentBlue)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(
                            (model.effectiveMode == .tokenGraphQL ? GHTheme.issueGreen : GHTheme.accentBlue).opacity(0.14),
                            in: Capsule()
                        )
                }
                .padding(.horizontal, 8)
                .frame(height: 26)
                .background(GHTheme.canvasSubtle, in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(GHTheme.borderDefault, lineWidth: 1))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .layoutPriority(1)
            .help("点击配置 GitHub 用户名或 Token")

            // Center drag visual affordance (covered by native AppKit drag handle)
            HStack {
                Spacer(minLength: 2)
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(GHTheme.fgSubtle)
                Spacer(minLength: 2)
            }
            .frame(minWidth: 20, maxWidth: .infinity)
            .frame(height: 26)
            .help("按住此处拖动浮窗")

            headerButton(
                model.config.sortOrder.symbolName,
                tint: model.config.sortOrder == .stars ? GHTheme.starGold : GHTheme.accentBlue,
                help: "当前：\(model.config.sortOrder.title)，点击切换排序"
            ) {
                model.toggleSortOrder()
            }

            headerButton(
                "arrow.clockwise",
                tint: GHTheme.fgMuted,
                disabled: model.isLoading || !model.hasAccount,
                help: "立即刷新仓库数据"
            ) {
                model.refresh(force: true)
            }

            headerButton("ellipsis", tint: GHTheme.fgMuted, help: "菜单与设置", action: openMenu)
            headerButton("minus", tint: GHTheme.fgMuted, help: "隐藏浮窗（可从菜单栏重新打开）", action: hideWindow)
        }
    }

    private func headerButton(
        _ symbol: String,
        tint: Color,
        disabled: Bool = false,
        help: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(disabled ? GHTheme.fgSubtle : tint)
                .frame(width: 24, height: 24)
                .background(GHTheme.canvasSubtle.opacity(0.65), in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(GHTheme.borderMuted, lineWidth: 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .help(help)
    }

    // MARK: - Onboarding Card (No Account Configured)

    private var onboardingCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("连接你的 GitHub 仓库看板")
                    .font(.system(size: 14, weight: .semibold))
                Text("支持只填用户名（公开模式）或填入只读 Token（GraphQL 一次查全 + 精准纯 Issue + 私有仓库）。")
                    .font(.system(size: 11))
                    .foregroundStyle(GHTheme.fgMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("GitHub 用户名")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(GHTheme.fgMuted)
                TextField("例如：YuChiHuaCheng", text: $model.quickUsername)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12, design: .monospaced))
                    .padding(.horizontal, 10)
                    .frame(height: 30)
                    .background(GHTheme.canvasDefault, in: RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(GHTheme.borderDefault, lineWidth: 1))
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("只读 Token（可选）")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(GHTheme.fgMuted)
                    Spacer()
                    Button("生成 Token ↗") {
                        if let url = URL(string: "https://github.com/settings/personal-access-tokens/new") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(GHTheme.accentBlue)
                }
                HStack(spacing: 6) {
                    SecureField("留空则使用免 Token 公开模式", text: $model.quickToken)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12, design: .monospaced))
                    Button {
                        if let str = NSPasteboard.general.string(forType: .string) {
                            let cleaned = GitHubService.sanitizedToken(str)
                            if !cleaned.isEmpty { model.quickToken = cleaned }
                        }
                    } label: {
                        Text("粘贴")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(GHTheme.fgDefault)
                            .padding(.horizontal, 7)
                            .frame(height: 22)
                            .background(GHTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 4))
                            .overlay(RoundedRectangle(cornerRadius: 4).stroke(GHTheme.borderDefault, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .help("从剪贴板粘贴 Token（也支持 ⌘V）")
                }
                .padding(.leading, 10)
                .padding(.trailing, 4)
                .frame(height: 30)
                .background(GHTheme.canvasDefault, in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(GHTheme.borderDefault, lineWidth: 1))
            }

            let ready = !model.quickUsername.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !model.quickToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

            Button {
                let u = GitHubService.sanitizedUsername(model.quickUsername)
                let t = GitHubService.sanitizedToken(model.quickToken)
                model.applySettings(
                    username: u,
                    token: t,
                    config: model.config,
                    interval: t.isEmpty ? 900 : 300
                )
            } label: {
                Text("开始加载仓库数据")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 32)
                    .background(ready ? GHTheme.btnPrimaryBg : GHTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.white.opacity(0.12), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .disabled(!ready)

            Spacer(minLength: 0)
        }
        .padding(14)
        .background(GHTheme.canvasSubtle, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(GHTheme.borderDefault, lineWidth: 1))
    }

    // MARK: - Summary KPI Grid (Stars / Downloads / Issues)

    private var kpiGrid: some View {
        let totals = model.totals
        return HStack(spacing: 8) {
            kpiCard(
                title: "总收藏",
                symbol: "star.fill",
                tint: GHTheme.starGold,
                value: model.summary == nil ? "—" : MetricFormatter.compact(totals.totalStars),
                delta: MetricFormatter.signedDelta(model.delta.stars),
                deltaPositiveGood: true,
                sublabel: "\(totals.repoCount) 个仓库"
            )
            kpiCard(
                title: "文件下载",
                symbol: "arrow.down.circle.fill",
                tint: GHTheme.releasePurple,
                value: model.summary == nil ? "—" : MetricFormatter.compact(totals.totalDownloads),
                delta: MetricFormatter.signedDelta(model.delta.downloads),
                deltaPositiveGood: true,
                sublabel: "Release 附件"
            )
            kpiCard(
                title: "待处理 Issue",
                symbol: "smallcircle.filled.circle",
                tint: totals.totalOpenIssues > 0 ? GHTheme.issueGreen : GHTheme.fgMuted,
                value: model.summary == nil ? "—" : MetricFormatter.compact(totals.totalOpenIssues),
                delta: MetricFormatter.signedDelta(model.delta.openIssues),
                deltaPositiveGood: false,
                sublabel: model.summary?.issuesIncludesPRs == true ? "公开含 PR" : "纯 Open",
                highlighted: totals.totalOpenIssues > 0
            )
        }
    }

    private func kpiCard(
        title: String,
        symbol: String,
        tint: Color,
        value: String,
        delta: String?,
        deltaPositiveGood: Bool,
        sublabel: String,
        highlighted: Bool = false
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 10))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(GHTheme.fgMuted)
                    .lineLimit(1)
            }

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .foregroundStyle(GHTheme.fgDefault)
                if let delta {
                    let isPlus = delta.hasPrefix("+")
                    let deltaTint: Color = deltaPositiveGood
                        ? (isPlus ? GHTheme.issueGreen : GHTheme.fgMuted)
                        : (isPlus ? GHTheme.warningAmber : GHTheme.issueGreen)
                    Text(delta)
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundStyle(deltaTint)
                        .lineLimit(1)
                }
            }

            Text(sublabel)
                .font(.system(size: 9))
                .foregroundStyle(GHTheme.fgSubtle)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GHTheme.canvasSubtle, in: RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(highlighted ? GHTheme.issueGreen.opacity(0.45) : GHTheme.borderDefault, lineWidth: 1)
        )
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 10))
                .foregroundStyle(GHTheme.warningAmber)
            Text(message)
                .font(.system(size: 10))
                .foregroundStyle(GHTheme.fgDefault)
                .lineLimit(2)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(GHTheme.warningAmber.opacity(0.12), in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(GHTheme.warningAmber.opacity(0.35), lineWidth: 1))
    }

    // MARK: - Section Header

    private var repoSectionHeader: some View {
        let totals = model.totals
        return HStack(spacing: 6) {
            Text("仓库项目")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(GHTheme.fgDefault)

            Text("\(totals.repoCount)")
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(GHTheme.fgMuted)
                .padding(.horizontal, 6)
                .padding(.vertical, 1)
                .background(GHTheme.surfaceElevated, in: Capsule())

            if model.config.hideForks && totals.filteredOutForks > 0 {
                Text("已过滤 \(totals.filteredOutForks) Fork")
                    .font(.system(size: 9))
                    .foregroundStyle(GHTheme.fgSubtle)
            }

            Spacer()

            Button {
                model.toggleSortOrder()
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.system(size: 8))
                    Text(model.config.sortOrder.shortTitle)
                        .font(.system(size: 10, weight: .medium))
                }
                .foregroundStyle(GHTheme.fgMuted)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(GHTheme.canvasSubtle, in: RoundedRectangle(cornerRadius: 5))
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(GHTheme.borderDefault, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .help("切换「按收藏数」或「按最近更新」排序（置顶仓库始终居首）")
        }
    }

    // MARK: - Compact Repo List (Top 5)

    private var compactRepoList: some View {
        let repos = Array(model.visibleRepos.prefix(5))
        return VStack(spacing: 5) {
            if repos.isEmpty {
                emptyStateRow(text: model.isLoading ? "正在从 GitHub 获取仓库数据…" : "暂无符合条件的仓库")
            } else {
                ForEach(repos) { repo in
                    repoRow(repo)
                }
            }
        }
    }

    // MARK: - Expanded Drawer (Full Scrollable Repos + Open Issues Tabs)

    private var expandedDrawerContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                drawerTabButton(.repos, count: model.visibleRepos.count)
                drawerTabButton(.issues, count: model.visibleIssues.count)
                Spacer()
                if let note = model.summary?.partialDownloadsNote {
                    Text(note)
                        .font(.system(size: 9))
                        .foregroundStyle(GHTheme.fgSubtle)
                        .lineLimit(1)
                }
            }

            ScrollView {
                LazyVStack(spacing: 5) {
                    if model.selectedDrawerTab == .repos {
                        if model.visibleRepos.isEmpty {
                            emptyStateRow(text: model.isLoading ? "正在加载…" : "暂无仓库")
                        } else {
                            ForEach(model.visibleRepos) { repo in
                                repoRow(repo)
                            }
                        }
                    } else {
                        if model.visibleIssues.isEmpty {
                            emptyStateRow(text: model.totals.totalOpenIssues == 0 ? "所有仓库目前均无待处理 Issue 🎉" : "点击仓库 Issue 徽章查看详情（填 Token 可直接拉取列表）")
                        } else {
                            ForEach(model.visibleIssues) { issue in
                                issueRow(issue)
                            }
                        }
                    }
                }
                .padding(.trailing, 2)
            }
            .frame(maxHeight: .infinity)
        }
    }

    private func drawerTabButton(_ tab: DashboardModel.DrawerTab, count: Int) -> some View {
        let active = model.selectedDrawerTab == tab
        return Button {
            model.selectedDrawerTab = tab
        } label: {
            HStack(spacing: 5) {
                Text(tab.rawValue)
                    .font(.system(size: 11, weight: active ? .semibold : .medium))
                Text("\(count)")
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(GHTheme.surfaceElevated, in: Capsule())
            }
            .foregroundStyle(active ? GHTheme.fgDefault : GHTheme.fgMuted)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(active ? GHTheme.canvasSubtle : Color.clear, in: RoundedRectangle(cornerRadius: 6))
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(active ? GHTheme.borderDefault : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private func emptyStateRow(text: String) -> some View {
        HStack {
            Spacer()
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(GHTheme.fgMuted)
                .multilineTextAlignment(.center)
            Spacer()
        }
        .padding(.vertical, 24)
        .background(GHTheme.canvasSubtle, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(GHTheme.borderMuted, lineWidth: 1))
    }

    // MARK: - Single Repo Row (GitHub Repo Card Style)

    private func repoRow(_ repo: RepoMetrics) -> some View {
        let isPinned = model.config.isPinned(repo)
        return HStack(spacing: 7) {
            Button {
                model.togglePin(repo)
            } label: {
                Image(systemName: isPinned ? "pin.fill" : "pin")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(isPinned ? GHTheme.accentBlue : GHTheme.fgSubtle)
                    .frame(width: 18, height: 18)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(isPinned ? "取消置顶" : "手动置顶到最前")

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Button {
                        if let url = repo.repoURL { NSWorkspace.shared.open(url) }
                    } label: {
                        Text(repo.name)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(GHTheme.accentBlue)
                            .lineLimit(1)
                    }
                    .buttonStyle(.plain)

                    if repo.isPrivate {
                        Text("Private")
                            .font(.system(size: 8, weight: .medium))
                            .foregroundStyle(GHTheme.fgMuted)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .overlay(Capsule().stroke(GHTheme.borderDefault, lineWidth: 0.8))
                    }
                    if let tag = repo.latestReleaseTag {
                        Text(tag)
                            .font(.system(size: 8, design: .monospaced))
                            .foregroundStyle(GHTheme.fgMuted)
                            .lineLimit(1)
                    }
                }

                HStack(spacing: 6) {
                    if let lang = repo.language {
                        HStack(spacing: 3) {
                            Circle()
                                .fill(GHTheme.languageColor(lang))
                                .frame(width: 6, height: 6)
                            Text(lang)
                                .font(.system(size: 9))
                                .foregroundStyle(GHTheme.fgMuted)
                                .lineLimit(1)
                        }
                    }
                    Text(MetricFormatter.relativeTime(from: repo.effectiveActivityDate, now: model.now))
                        .font(.system(size: 9))
                        .foregroundStyle(GHTheme.fgSubtle)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 4)

            // Metric pills: Stars / Downloads / Open Issues
            HStack(spacing: 6) {
                metricBadge(
                    symbol: "star.fill",
                    count: repo.stars,
                    tint: repo.stars > 0 ? GHTheme.starGold : GHTheme.fgSubtle,
                    url: repo.repoURL,
                    help: "收藏数：\(MetricFormatter.grouped(repo.stars))"
                )
                metricBadge(
                    symbol: "arrow.down.circle",
                    count: repo.releaseDownloads,
                    tint: repo.releaseDownloads > 0 ? GHTheme.releasePurple : GHTheme.fgSubtle,
                    url: repo.releasesURL,
                    help: "Release 附件下载总数：\(MetricFormatter.grouped(repo.releaseDownloads))"
                )
                metricBadge(
                    symbol: "smallcircle.filled.circle",
                    count: repo.openIssues,
                    tint: repo.openIssues > 0 ? GHTheme.issueGreen : GHTheme.fgSubtle,
                    url: repo.issuesURL,
                    help: "点击查看 \(repo.name) 的待处理 Issue（\(repo.openIssues)）",
                    pillHighlight: repo.openIssues > 0
                )
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(GHTheme.canvasSubtle, in: RoundedRectangle(cornerRadius: 7))
        .overlay(
            RoundedRectangle(cornerRadius: 7)
                .stroke(isPinned ? GHTheme.accentBlue.opacity(0.42) : GHTheme.borderMuted, lineWidth: 1)
        )
    }

    private func metricBadge(
        symbol: String,
        count: Int,
        tint: Color,
        url: URL?,
        help: String,
        pillHighlight: Bool = false
    ) -> some View {
        Button {
            if let url { NSWorkspace.shared.open(url) }
        } label: {
            HStack(spacing: 2.5) {
                Image(systemName: symbol)
                    .font(.system(size: 8.5))
                    .foregroundStyle(tint)
                Text(MetricFormatter.compact(count))
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(count > 0 ? GHTheme.fgDefault : GHTheme.fgSubtle)
            }
            .padding(.horizontal, 5)
            .padding(.vertical, 2.5)
            .background(
                pillHighlight ? GHTheme.issueGreen.opacity(0.14) : GHTheme.canvasDefault.opacity(0.75),
                in: RoundedRectangle(cornerRadius: 5)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 5)
                    .stroke(pillHighlight ? GHTheme.issueGreen.opacity(0.35) : GHTheme.borderMuted, lineWidth: 0.8)
            )
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private func issueRow(_ issue: OpenIssueItem) -> some View {
        Button {
            if let url = URL(string: issue.htmlURL) {
                NSWorkspace.shared.open(url)
            }
        } label: {
            HStack(alignment: .top, spacing: 7) {
                Image(systemName: "smallcircle.filled.circle")
                    .font(.system(size: 11))
                    .foregroundStyle(GHTheme.issueGreen)
                    .padding(.top, 2)
                VStack(alignment: .leading, spacing: 3) {
                    Text(issue.title)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(GHTheme.fgDefault)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    HStack(spacing: 5) {
                        Text("\(issue.repoName) #\(issue.number)")
                            .font(.system(size: 9, weight: .semibold, design: .monospaced))
                            .foregroundStyle(GHTheme.accentBlue)
                        Text("· \(MetricFormatter.relativeTime(from: issue.updatedAt, now: model.now))")
                            .font(.system(size: 9))
                            .foregroundStyle(GHTheme.fgSubtle)
                        ForEach(issue.labels.prefix(2), id: \.self) { label in
                            Text(label)
                                .font(.system(size: 8, weight: .medium))
                                .foregroundStyle(GHTheme.fgMuted)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .background(GHTheme.surfaceElevated, in: Capsule())
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .background(GHTheme.canvasSubtle, in: RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(GHTheme.borderMuted, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Bottom Bar

    private var expandToggleBar: some View {
        Button {
            model.toggleExpanded()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: model.expanded ? "chevron.up" : "list.bullet.rectangle")
                    .font(.system(size: 10))
                Text(model.expanded ? "收起详情面板" : "展开全部仓库与待处理 Issue")
                    .font(.system(size: 11, weight: .medium))
                Spacer()
                if !model.expanded && model.totals.totalOpenIssues > 0 {
                    Text("\(model.totals.totalOpenIssues) 待处理")
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundStyle(GHTheme.issueGreen)
                }
                Image(systemName: model.expanded ? "chevron.up" : "chevron.down")
                    .font(.system(size: 9))
            }
            .foregroundStyle(GHTheme.accentBlue)
            .frame(height: 26)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var footerStatusBar: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(model.failure != nil ? GHTheme.warningAmber : (model.isLoading ? GHTheme.accentBlue : GHTheme.issueGreen))
                .frame(width: 5, height: 5)

            if let rl = model.summary?.rateLimit {
                Text("额度 \(rl.remaining)/\(rl.limit)")
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(rl.isLow ? GHTheme.warningAmber : GHTheme.fgSubtle)
            } else {
                Text(model.effectiveMode.label)
                    .font(.system(size: 9))
                    .foregroundStyle(GHTheme.fgSubtle)
            }

            Spacer()

            if model.isLoading {
                Text("同步中…")
                    .font(.system(size: 9))
                    .foregroundStyle(GHTheme.fgMuted)
            } else if let fetched = model.summary?.fetchedAt {
                Text("更新 \(MetricFormatter.clockString(fetched)) · \(intervalLabel(model.interval))")
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(GHTheme.fgSubtle)
            } else {
                Text("等待同步")
                    .font(.system(size: 9))
                    .foregroundStyle(GHTheme.fgSubtle)
            }
        }
        .padding(.top, 4)
    }

    private func intervalLabel(_ seconds: Int) -> String {
        seconds < 60 ? "\(seconds)s" : "\(seconds / 60)m"
    }
}

// MARK: - AppDelegate (Floating HUD + Menu Bar + Single Instance + URL Scheme)

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    let model = DashboardModel()
    let notifier = IssueNotifier()

    var panel: FloatingPanel!
    var settingsWindow: NSWindow?
    var settingsForm: SettingsFormModel?
    var settingsOpenedAt: Date = .distantPast
    var globalClickMonitor: Any?
    var localClickMonitor: Any?
    var statusItem: NSStatusItem!
    var summaryMenuItem: NSMenuItem!
    var pinnedOnTop = UserDefaults.standard.object(forKey: "windowPinnedOnTop") as? Bool ?? true
    var subscriptions = Set<AnyCancellable>()

    func installMainMenu() {
        // Accessory/LSUIElement apps need an explicit Edit menu so Cmd+C/V/X/A/Z work in TextField & SecureField.
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu(title: "GitHub 仓库浮窗")
        appMenu.addItem(withTitle: "退出 GitHub 仓库浮窗", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "编辑")
        editMenu.addItem(withTitle: "撤销", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "重做", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "拷贝", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        NSApp.mainMenu = mainMenu
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        installMainMenu()
        let bundleID = Bundle.main.bundleIdentifier ?? "com.yuchihuacheng.githubrepopulse"
        let showNotification = Notification.Name("\(bundleID).show")
        let peers = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .filter { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
        if peers.first != nil {
            DistributedNotificationCenter.default().postNotificationName(showNotification, object: nil)
            NSApp.terminate(nil)
            return
        }

        panel = FloatingPanel(
            contentRect: NSRect(x: 0, y: 0, width: 358, height: 448),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.title = "GitHub 仓库浮窗"
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.level = pinnedOnTop ? .floating : .normal
        panel.delegate = self
        panel.contentView = WidgetHostingView(
            rootView: DashboardHUDView(
                model: model,
                openSettings: { [weak self] in self?.showSettingsWindow() },
                openMenu: { [weak self] in self?.popupMenu() },
                hideWindow: { [weak self] in self?.hideWindow() }
            )
        )

        if let saved = UserDefaults.standard.string(forKey: "windowFrame") {
            let old = NSRectFromString(saved)
            panel.setFrameOrigin(NSPoint(x: old.minX, y: old.maxY - panel.frame.height))
        } else if let screen = NSScreen.main {
            panel.setFrameOrigin(NSPoint(
                x: screen.visibleFrame.maxX - panel.frame.width - 24,
                y: screen.visibleFrame.maxY - panel.frame.height - 24
            ))
        }
        clampToScreen()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        statusItem.menu = makeMenu()
        statusItem.menu?.delegate = self

        model.onChange = { [weak self] in
            self?.updateStatusItem()
        }
        model.onResize = { [weak self] in
            self?.resizeWindow()
        }
        model.onFreshSummary = { [weak self] fresh, totals in
            guard let self else { return }
            self.notifier.evaluate(username: fresh.username, totals: totals, recentIssues: self.model.visibleIssues)
            self.updateStatusItem()
        }
        notifier.onOpenApp = { [weak self] in
            self?.showWindow()
        }

        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(handleShowNotification(_:)),
            name: showNotification,
            object: nil
        )
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                if self?.model.hasAccount == true { self?.model.refresh() }
            }
            .store(in: &subscriptions)
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.clampToScreen() }
            .store(in: &subscriptions)

        updateStatusItem()
        panel.orderFrontRegardless()
        model.start()
    }

    func makeMenu() -> NSMenu {
        let menu = NSMenu()
        summaryMenuItem = menu.addItem(withTitle: "GitHub 仓库浮窗", action: nil, keyEquivalent: "")
        menu.addItem(.separator())

        add(menu, "显示浮窗", #selector(showWindow), key: "w")
        add(menu, "隐藏浮窗", #selector(hideWindow))
        add(menu, "立即刷新", #selector(refreshNow), key: "r")
        add(menu, "账号与偏好设置…", #selector(showSettingsWindow), key: ",")
        menu.addItem(.separator())

        let sortItem = NSMenuItem(title: "排序方式", action: nil, keyEquivalent: "")
        let sortSub = NSMenu()
        let byStars = add(sortSub, "按收藏数（Star 优先）", #selector(selectSortOrder))
        byStars.representedObject = RepoSortOrder.stars.rawValue
        byStars.tag = 201
        let byUpdated = add(sortSub, "按最近更新", #selector(selectSortOrder))
        byUpdated.representedObject = RepoSortOrder.updatedAt.rawValue
        byUpdated.tag = 202
        sortItem.submenu = sortSub
        menu.addItem(sortItem)

        let forkItem = add(menu, "自动过滤 Fork 仓库", #selector(toggleForkFilter))
        forkItem.tag = 101

        let pinTop = add(menu, "浮窗始终置顶", #selector(toggleWindowPin))
        pinTop.tag = 100

        let intervalItem = NSMenuItem(title: "刷新频率", action: nil, keyEquivalent: "")
        let intervalSub = NSMenu()
        for (sec, title) in [(60, "每 1 分钟（仅 Token 模式）"), (300, "每 5 分钟"), (900, "每 15 分钟"), (1800, "每 30 分钟")] {
            let item = add(intervalSub, title, #selector(changeInterval))
            item.tag = sec
        }
        intervalItem.submenu = intervalSub
        menu.addItem(intervalItem)

        menu.addItem(.separator())
        add(menu, "打开 GitHub 主页", #selector(openGitHubProfile))
        menu.addItem(.separator())
        add(menu, "退出 GitHub 仓库浮窗", #selector(quitApp), key: "q")
        return menu
    }

    @discardableResult
    private func add(_ menu: NSMenu, _ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let item = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    func updateStatusItem() {
        if model.summary != nil {
            let t = model.totals
            let starStr = MetricFormatter.compact(t.totalStars)
            let dlStr = MetricFormatter.compact(t.totalDownloads)
            let issueStr = MetricFormatter.compact(t.totalOpenIssues)
            statusItem.button?.title = "★ \(starStr) · ↓ \(dlStr) · ! \(issueStr)"
            statusItem.button?.toolTip = "@\(model.displayUsername) · \(t.repoCount) 仓库 · \(model.effectiveMode.label)"
            summaryMenuItem.title = "@\(model.displayUsername) · \(t.repoCount) 仓库 · ★\(starStr) ↓\(dlStr) Issue \(issueStr)"
        } else {
            statusItem.button?.title = model.hasAccount ? "GH 同步中…" : "GH 未配置"
            statusItem.button?.toolTip = "GitHub 仓库浮窗"
            summaryMenuItem.title = model.hasAccount ? "正在拉取 @\(model.displayUsername)…" : "请先配置 GitHub 用户名或 Token"
        }
    }

    func menuWillOpen(_ menu: NSMenu) {
        menu.item(withTag: 100)?.state = pinnedOnTop ? .on : .off
        menu.item(withTag: 101)?.state = model.config.hideForks ? .on : .off
        for item in menu.items {
            if let sub = item.submenu {
                for child in sub.items {
                    if let raw = child.representedObject as? String {
                        child.state = (raw == model.config.sortOrder.rawValue) ? .on : .off
                    } else if [60, 300, 900, 1800].contains(child.tag) {
                        child.state = (child.tag == model.interval) ? .on : .off
                        child.isEnabled = (child.tag != 60) || (model.effectiveMode == .tokenGraphQL)
                    }
                }
            }
        }
    }

    func clampToScreen() {
        guard let panel else { return }
        let screen = NSScreen.screens.first { $0.visibleFrame.intersects(panel.frame) } ?? NSScreen.main
        guard let area = screen?.visibleFrame else { return }
        let x = max(area.minX, min(panel.frame.minX, area.maxX - panel.frame.width))
        let y = max(area.minY, min(panel.frame.minY, area.maxY - panel.frame.height))
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }

    func resizeWindow() {
        guard let panel else { return }
        let size = NSSize(width: model.expanded ? 430 : 358, height: model.expanded ? 622 : 448)
        let top = panel.frame.maxY
        let rect = NSRect(x: panel.frame.minX, y: top - size.height, width: size.width, height: size.height)
        panel.setFrame(rect, display: true)
        clampToScreen()
        UserDefaults.standard.set(NSStringFromRect(panel.frame), forKey: "windowFrame")
    }

    func windowDidMove(_ notification: Notification) {
        if (notification.object as? NSWindow) === panel {
            UserDefaults.standard.set(NSStringFromRect(panel.frame), forKey: "windowFrame")
        }
    }

    func windowDidResignKey(_ notification: Notification) {
        // Auto-hide the settings window when the user clicks elsewhere, while keeping settingsForm draft intact.
        guard let win = notification.object as? NSWindow, win === settingsWindow, win.isVisible else { return }
        guard Date().timeIntervalSince(settingsOpenedAt) > 0.35 else { return }
        hideSettingsWindow(discardDraft: false)
    }

    func applicationDidResignActive(_ notification: Notification) {
        guard let win = settingsWindow, win.isVisible else { return }
        guard Date().timeIntervalSince(settingsOpenedAt) > 0.35 else { return }
        hideSettingsWindow(discardDraft: false)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if sender === settingsWindow {
            hideSettingsWindow(discardDraft: false)
            return false
        }
        hideWindow()
        return false
    }

    private func installSettingsDismissMonitors() {
        removeSettingsDismissMonitors()
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in
                guard let self, let win = self.settingsWindow, win.isVisible else { return }
                guard Date().timeIntervalSince(self.settingsOpenedAt) > 0.25 else { return }
                self.hideSettingsWindow(discardDraft: false)
            }
        }
        localClickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self, let win = self.settingsWindow, win.isVisible else { return event }
            guard Date().timeIntervalSince(self.settingsOpenedAt) > 0.25 else { return event }
            if event.window !== win {
                self.hideSettingsWindow(discardDraft: false)
            }
            return event
        }
    }

    private func removeSettingsDismissMonitors() {
        if let globalClickMonitor {
            NSEvent.removeMonitor(globalClickMonitor)
            self.globalClickMonitor = nil
        }
        if let localClickMonitor {
            NSEvent.removeMonitor(localClickMonitor)
            self.localClickMonitor = nil
        }
    }

    func hideSettingsWindow(discardDraft: Bool) {
        removeSettingsDismissMonitors()
        if discardDraft {
            settingsForm = nil
        }
        settingsWindow?.orderOut(nil)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showWindow()
        return true
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls where url.scheme?.lowercased() == "githubrepopulse" {
            if url.host == "issues" {
                model.selectedDrawerTab = .issues
                if !model.expanded { model.toggleExpanded() }
            }
            showWindow()
        }
    }

    @objc func handleShowNotification(_ notification: Notification) {
        showWindow()
    }

    func popupMenu() {
        let menu = statusItem.menu!
        menuWillOpen(menu)
        let y: CGFloat = panel.contentView?.isFlipped == true ? 44 : panel.frame.height - 44
        menu.popUp(positioning: nil, at: NSPoint(x: panel.frame.width - 70, y: y), in: panel.contentView)
    }

    @objc func showWindow() {
        clampToScreen()
        panel.orderFrontRegardless()
    }

    @objc func hideWindow() {
        panel.orderOut(nil)
    }

    @objc func refreshNow() {
        model.refresh(force: true)
    }

    @objc func selectSortOrder(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let order = RepoSortOrder(rawValue: raw) else { return }
        model.setSortOrder(order)
    }

    @objc func toggleForkFilter() {
        model.toggleHideForks()
    }

    @objc func toggleWindowPin() {
        pinnedOnTop.toggle()
        UserDefaults.standard.set(pinnedOnTop, forKey: "windowPinnedOnTop")
        panel.level = pinnedOnTop ? .floating : .normal
    }

    @objc func changeInterval(_ sender: NSMenuItem) {
        model.setInterval(sender.tag)
    }

    @objc func openGitHubProfile() {
        if let url = model.summary?.profileURL ?? URL(string: "https://github.com/\(model.username)") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc func showSettingsWindow() {
        let form: SettingsFormModel
        if let existingDraft = settingsForm {
            form = existingDraft
        } else {
            let fresh = SettingsFormModel(
                username: model.username,
                token: model.token,
                hideForks: model.config.hideForks,
                hideArchived: model.config.hideArchived,
                includePrivate: model.config.includePrivate,
                sortOrder: model.config.sortOrder,
                refreshInterval: model.interval,
                notifyNewIssues: notifier.enabled
            )
            settingsForm = fresh
            form = fresh
        }

        if let existingWin = settingsWindow {
            settingsOpenedAt = Date()
            existingWin.contentView = NSHostingView(
                rootView: makeSettingsRootView(form: form)
            )
            NSApp.activate()
            existingWin.orderFrontRegardless()
            existingWin.makeKey()
            installSettingsDismissMonitors()
            return
        }

        let maxH = (NSScreen.main?.visibleFrame.height ?? 820) - 60
        let winHeight = min(716, max(540, maxH))
        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: winHeight),
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        win.minSize = NSSize(width: 480, height: 540)
        win.maxSize = NSSize(width: 600, height: 820)
        win.standardWindowButton(.miniaturizeButton)?.isHidden = true
        win.standardWindowButton(.zoomButton)?.isHidden = true
        win.title = "GitHub 仓库浮窗设置"
        win.titleVisibility = .hidden
        win.titlebarAppearsTransparent = true
        win.appearance = NSAppearance(named: .darkAqua)
        win.backgroundColor = NSColor(red: 0.051, green: 0.067, blue: 0.090, alpha: 1.0)
        win.isMovableByWindowBackground = false
        win.isReleasedWhenClosed = false
        win.level = .normal
        win.delegate = self
        win.contentView = NSHostingView(rootView: makeSettingsRootView(form: form))
        win.center()
        settingsWindow = win
        settingsOpenedAt = Date()
        NSApp.activate()
        win.orderFrontRegardless()
        win.makeKey()
        installSettingsDismissMonitors()
    }

    private func makeSettingsRootView(form: SettingsFormModel) -> SettingsView {
        SettingsView(
            form: form,
            onSave: { [weak self] user, tok, cfg, interval, notify in
                self?.notifier.enabled = notify
                self?.model.applySettings(username: user, token: tok, config: cfg, interval: interval)
                self?.hideSettingsWindow(discardDraft: true)
            },
            onCancel: { [weak self] in
                self?.hideSettingsWindow(discardDraft: true)
            },
            existingPinned: model.config.pinnedRepoNames
        )
    }

    @objc func quitApp() {
        NSApp.terminate(nil)
    }
}

@main
struct GitHubRepoPulseApp {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
