import AppKit
import SwiftUI

@MainActor
final class SettingsFormModel: ObservableObject {
    @Published var username: String
    @Published var token: String
    @Published var hideForks: Bool
    @Published var hideArchived: Bool
    @Published var includePrivate: Bool
    @Published var sortOrder: RepoSortOrder
    @Published var refreshInterval: Int
    @Published var notifyNewIssues: Bool
    @Published var showToken = false
    @Published var pasteFeedback = false

    init(
        username: String,
        token: String,
        hideForks: Bool,
        hideArchived: Bool,
        includePrivate: Bool,
        sortOrder: RepoSortOrder,
        refreshInterval: Int,
        notifyNewIssues: Bool
    ) {
        self.username = username
        self.token = token
        self.hideForks = hideForks
        self.hideArchived = hideArchived
        self.includePrivate = includePrivate
        self.sortOrder = sortOrder
        self.refreshInterval = refreshInterval
        self.notifyNewIssues = notifyNewIssues
    }

    var willUseGraphQL: Bool {
        !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var canSave: Bool {
        !username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || willUseGraphQL
    }

    func pasteTokenFromClipboard() {
        guard let str = NSPasteboard.general.string(forType: .string) else { return }
        let cleaned = GitHubService.sanitizedToken(str)
        guard !cleaned.isEmpty else { return }
        token = cleaned
        pasteFeedback = true
        Task {
            try? await Task.sleep(nanoseconds: 1_400_000_000)
            pasteFeedback = false
        }
    }
}

struct SettingsView: View {
    @ObservedObject var form: SettingsFormModel
    let onSave: (String, String, RepoFilterConfig, Int, Bool) -> Void
    let onCancel: () -> Void
    let existingPinned: [String]

    var body: some View {
        VStack(spacing: 0) {
            // Top GitHub-style header bar (leaves room for macOS window close button at top-left)
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(GHTheme.canvasDefault)
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(GHTheme.borderDefault, lineWidth: 1))
                        .frame(width: 32, height: 32)
                    Image(systemName: "chevron.left.forwardslash.chevron.right")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(GHTheme.fgDefault)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("仓库看板设置")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(GHTheme.fgDefault)
                    Text("点击窗口外自动隐藏并保留草稿")
                        .font(.system(size: 10.5))
                        .foregroundStyle(GHTheme.fgMuted)
                }

                Spacer()

                modeBadge
            }
            .padding(.horizontal, 20)
            .padding(.top, 26)
            .padding(.bottom, 10)
            .background(GHTheme.canvasSubtle)

            Rectangle().fill(GHTheme.borderDefault).frame(height: 1)

            // Scrollable GitHub Primer settings sections
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    accountSection
                    displaySection
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Rectangle().fill(GHTheme.borderDefault).frame(height: 1)

            // Sticky GitHub-style footer bar
            HStack(spacing: 10) {
                HStack(spacing: 5) {
                    Image(systemName: "lock.shield")
                        .font(.system(size: 10))
                        .foregroundStyle(GHTheme.fgSubtle)
                    Text(existingPinned.isEmpty
                         ? "Token 仅存本机（0600）"
                         : "已置顶 \(existingPinned.count) 个仓库 · 凭据仅存本机")
                        .font(.system(size: 10.5))
                        .foregroundStyle(GHTheme.fgMuted)
                }

                Spacer()

                Button(action: onCancel) {
                    Text("取消")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(GHTheme.fgDefault)
                        .padding(.horizontal, 16)
                        .frame(height: 30)
                        .background(GHTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(GHTheme.borderDefault, lineWidth: 1))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
                .accessibilityLabel("取消")

                Button {
                    let safeInterval = (!form.willUseGraphQL && form.refreshInterval < 300) ? 900 : form.refreshInterval
                    let cfg = RepoFilterConfig(
                        hideForks: form.hideForks,
                        hideArchived: form.hideArchived,
                        includePrivate: form.includePrivate,
                        sortOrder: form.sortOrder,
                        pinnedRepoNames: existingPinned
                    )
                    onSave(
                        GitHubService.sanitizedUsername(form.username),
                        GitHubService.sanitizedToken(form.token),
                        cfg,
                        safeInterval,
                        form.notifyNewIssues
                    )
                } label: {
                    Text("保存并同步")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(form.canSave ? Color.white : GHTheme.fgSubtle)
                        .padding(.horizontal, 16)
                        .frame(height: 30)
                        .background(form.canSave ? GHTheme.btnPrimaryBg : GHTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 6))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(form.canSave ? Color.white.opacity(0.14) : GHTheme.borderDefault, lineWidth: 1)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!form.canSave)
                .accessibilityLabel("保存并同步")
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(GHTheme.canvasSubtle)
        }
        .frame(width: 520)
        .frame(minHeight: 540, idealHeight: 716, maxHeight: 780)
        .background(GHTheme.canvasDefault)
        .preferredColorScheme(.dark)
    }

    // MARK: - Section 1: Account & Token (GitHub Box)

    private var accountSection: some View {
        VStack(spacing: 0) {
            HStack {
                Text("账号与认证")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(GHTheme.fgDefault)
                Spacer()
                Button {
                    if let url = URL(string: "https://github.com/settings/personal-access-tokens/new") {
                        NSWorkspace.shared.open(url)
                    }
                } label: {
                    HStack(spacing: 3) {
                        Text("生成只读 Token")
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 9, weight: .semibold))
                    }
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(GHTheme.accentBlue)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(GHTheme.canvasSubtle)

            Rectangle().fill(GHTheme.borderDefault).frame(height: 1)

            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text("GitHub 用户名")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(GHTheme.fgDefault)
                        Spacer()
                        Text(form.willUseGraphQL ? "可选（留空自动识别 Token 所属账号）" : "必填")
                            .font(.system(size: 10))
                            .foregroundStyle(GHTheme.fgMuted)
                    }

                    HStack(spacing: 6) {
                        Text("@")
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundStyle(GHTheme.fgSubtle)
                        TextField("例如：YuChiHuaCheng", text: $form.username)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12.5, design: .monospaced))
                            .foregroundStyle(GHTheme.fgDefault)
                            .accessibilityLabel("GitHub 用户名")
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 32)
                    .background(GHTheme.canvasInset, in: RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(GHTheme.borderDefault, lineWidth: 1))
                }

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Text("只读 Personal Access Token")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(GHTheme.fgDefault)
                        Text("可选")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(GHTheme.fgMuted)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(GHTheme.surfaceElevated, in: Capsule())
                        Spacer()
                    }

                    HStack(spacing: 5) {
                        Group {
                            if form.showToken {
                                TextField("粘贴 ghp_... 或 github_pat_...", text: $form.token)
                            } else {
                                SecureField("粘贴 ghp_... 或 github_pat_...", text: $form.token)
                            }
                        }
                        .textFieldStyle(.plain)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(GHTheme.fgDefault)
                        .accessibilityLabel("只读 Token")

                        if !form.token.isEmpty {
                            Button {
                                form.showToken.toggle()
                            } label: {
                                Image(systemName: form.showToken ? "eye.slash" : "eye")
                                    .font(.system(size: 11))
                                    .foregroundStyle(GHTheme.fgMuted)
                                    .frame(width: 24, height: 24)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help(form.showToken ? "隐藏 Token" : "显示 Token")

                            Button {
                                form.token = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 11))
                                    .foregroundStyle(GHTheme.fgMuted)
                                    .frame(width: 24, height: 24)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help("清空 Token")
                        }

                        Button {
                            form.pasteTokenFromClipboard()
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: form.pasteFeedback ? "checkmark" : "doc.on.clipboard")
                                    .font(.system(size: 10))
                                Text(form.pasteFeedback ? "已粘贴" : "粘贴")
                                    .font(.system(size: 10.5, weight: .medium))
                            }
                            .foregroundStyle(form.pasteFeedback ? GHTheme.issueGreen : GHTheme.fgDefault)
                            .padding(.horizontal, 8)
                            .frame(height: 24)
                            .background(GHTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 5))
                            .overlay(RoundedRectangle(cornerRadius: 5).stroke(GHTheme.borderDefault, lineWidth: 1))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("从剪贴板一键粘贴 Token（也支持 ⌘V）")
                    }
                    .padding(.leading, 10)
                    .padding(.trailing, 4)
                    .frame(height: 32)
                    .background(GHTheme.canvasInset, in: RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(GHTheme.borderDefault, lineWidth: 1))

                    HStack(alignment: .top, spacing: 7) {
                        Image(systemName: form.willUseGraphQL ? "checkmark.seal.fill" : "info.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(form.willUseGraphQL ? GHTheme.issueGreen : GHTheme.accentBlue)
                            .padding(.top, 1)
                        Text(form.willUseGraphQL
                             ? "GraphQL 增强模式：1 次请求拉取最多 100 个仓库，5,000 点/小时额度，精准区分纯 Issue 与 PR，支持私有仓库。"
                             : "免 Token 公开模式：零配置查询公开仓库（60 次/小时，Issue 计数含 PR）。粘贴只读 Token 自动升级为 GraphQL。")
                            .font(.system(size: 10.5))
                            .foregroundStyle(GHTheme.fgMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        (form.willUseGraphQL ? GHTheme.issueGreen : GHTheme.accentBlue).opacity(0.08),
                        in: RoundedRectangle(cornerRadius: 6)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke((form.willUseGraphQL ? GHTheme.issueGreen : GHTheme.accentBlue).opacity(0.24), lineWidth: 1)
                    )
                }
            }
            .padding(12)
            .background(GHTheme.canvasDefault)
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(GHTheme.borderDefault, lineWidth: 1))
    }

    // MARK: - Section 2: Display & Sorting (GitHub Box Rows)

    private var displaySection: some View {
        VStack(spacing: 0) {
            HStack {
                Text("展示、排序与同步")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(GHTheme.fgDefault)
                Spacer()
                Text("置顶仓库始终排在最前")
                    .font(.system(size: 10))
                    .foregroundStyle(GHTheme.fgMuted)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(GHTheme.canvasSubtle)

            Rectangle().fill(GHTheme.borderDefault).frame(height: 1)

            VStack(spacing: 0) {
                settingRow(title: "默认排序方式", subtitle: "浮窗与桌面小组件同步生效") {
                    HStack(spacing: 2) {
                        ForEach(RepoSortOrder.allCases, id: \.self) { order in
                            pillOption(
                                title: order.title,
                                symbol: order.symbolName,
                                selected: form.sortOrder == order
                            ) {
                                form.sortOrder = order
                            }
                        }
                    }
                    .padding(2)
                    .background(GHTheme.canvasInset, in: RoundedRectangle(cornerRadius: 7))
                    .overlay(RoundedRectangle(cornerRadius: 7).stroke(GHTheme.borderDefault, lineWidth: 1))
                }

                rowDivider

                settingRow(title: "自动刷新频率", subtitle: form.willUseGraphQL ? "GraphQL 模式支持最低 1 分钟" : "公开模式建议 15~30 分钟以防限流") {
                    let options: [(Int, String)] = form.willUseGraphQL
                        ? [(60, "1m"), (300, "5m"), (900, "15m"), (1800, "30m")]
                        : [(300, "5m"), (900, "15m"), (1800, "30m")]
                    HStack(spacing: 2) {
                        ForEach(options, id: \.0) { sec, label in
                            pillOption(
                                title: label,
                                symbol: nil,
                                selected: form.refreshInterval == sec
                            ) {
                                form.refreshInterval = sec
                            }
                        }
                    }
                    .padding(2)
                    .background(GHTheme.canvasInset, in: RoundedRectangle(cornerRadius: 7))
                    .overlay(RoundedRectangle(cornerRadius: 7).stroke(GHTheme.borderDefault, lineWidth: 1))
                }

                rowDivider

                toggleRow(
                    title: "自动过滤 Fork 仓库",
                    subtitle: "只统计和展示你原创的仓库项目",
                    isOn: $form.hideForks
                )

                rowDivider

                toggleRow(
                    title: "隐藏已归档（Archived）仓库",
                    subtitle: "聚焦仍在维护中的活跃仓库",
                    isOn: $form.hideArchived
                )

                rowDivider

                toggleRow(
                    title: "包含私有（Private）仓库",
                    subtitle: form.willUseGraphQL ? "统计并展示你的私有仓库数据" : "填入只读 Token 后自动生效",
                    isOn: $form.includePrivate,
                    disabled: !form.willUseGraphQL
                )

                rowDivider

                toggleRow(
                    title: "新增待处理 Issue 通知",
                    subtitle: "发现新 Issue 时发送 macOS 系统横幅提醒",
                    isOn: $form.notifyNewIssues
                )
            }
            .background(GHTheme.canvasDefault)
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(GHTheme.borderDefault, lineWidth: 1))
    }

    private var rowDivider: some View {
        Rectangle()
            .fill(GHTheme.borderMuted)
            .frame(height: 1)
            .padding(.horizontal, 14)
    }

    private func settingRow<Control: View>(
        title: String,
        subtitle: String,
        @ViewBuilder control: () -> Control
    ) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(GHTheme.fgDefault)
                Text(subtitle)
                    .font(.system(size: 10))
                    .foregroundStyle(GHTheme.fgMuted)
            }
            Spacer(minLength: 8)
            control()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    private func toggleRow(
        title: String,
        subtitle: String,
        isOn: Binding<Bool>,
        disabled: Bool = false
    ) -> some View {
        settingRow(title: title, subtitle: subtitle) {
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .disabled(disabled)
        }
        .opacity(disabled ? 0.55 : 1.0)
    }

    private func pillOption(title: String, symbol: String?, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 9))
                }
                Text(title)
                    .font(.system(size: 11, weight: selected ? .semibold : .medium))
            }
            .foregroundStyle(selected ? GHTheme.fgDefault : GHTheme.fgMuted)
            .padding(.horizontal, 10)
            .frame(height: 24)
            .background(selected ? GHTheme.surfaceElevated : Color.clear, in: RoundedRectangle(cornerRadius: 5))
            .overlay(
                RoundedRectangle(cornerRadius: 5)
                    .stroke(selected ? GHTheme.borderDefault : Color.clear, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var modeBadge: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(form.willUseGraphQL ? GHTheme.issueGreen : GHTheme.accentBlue)
                .frame(width: 6, height: 6)
            Text(form.willUseGraphQL ? "GraphQL 模式" : "公开 REST 模式")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(form.willUseGraphQL ? GHTheme.issueGreen : GHTheme.accentBlue)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background((form.willUseGraphQL ? GHTheme.issueGreen : GHTheme.accentBlue).opacity(0.12), in: Capsule())
        .overlay(
            Capsule()
                .stroke((form.willUseGraphQL ? GHTheme.issueGreen : GHTheme.accentBlue).opacity(0.32), lineWidth: 1)
        )
    }
}
