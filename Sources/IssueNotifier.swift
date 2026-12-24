import Foundation
import UserNotifications

@MainActor
final class IssueNotifier: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    private static let enabledKey = "notifyNewIssues.v1"
    private static let lastKnownCountKey = "lastKnownOpenIssues.v1"

    @Published var enabled: Bool {
        didSet {
            UserDefaults.standard.set(enabled, forKey: Self.enabledKey)
            if enabled {
                requestAuthorization()
            }
        }
    }
    @Published private(set) var notificationsAllowed = false

    private var lastKnownIssues: Int?
    private var lastUsername: String?
    var onOpenApp: (() -> Void)?

    override init() {
        self.enabled = UserDefaults.standard.object(forKey: Self.enabledKey) as? Bool ?? false
        if UserDefaults.standard.object(forKey: Self.lastKnownCountKey) != nil {
            self.lastKnownIssues = UserDefaults.standard.integer(forKey: Self.lastKnownCountKey)
        }
        super.init()
        UNUserNotificationCenter.current().delegate = self
        Task { await refreshAuthorizationStatus() }
    }

    func refreshAuthorizationStatus() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        notificationsAllowed = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
    }

    func requestAuthorization() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { [weak self] granted, _ in
            Task { @MainActor in
                self?.notificationsAllowed = granted
            }
        }
    }

    func evaluate(username: String, totals: DashboardTotals, recentIssues: [OpenIssueItem]) {
        defer {
            lastUsername = username
            lastKnownIssues = totals.totalOpenIssues
            UserDefaults.standard.set(totals.totalOpenIssues, forKey: Self.lastKnownCountKey)
        }

        guard enabled else { return }
        guard let prevUser = lastUsername,
              prevUser.caseInsensitiveCompare(username) == .orderedSame,
              let prevCount = lastKnownIssues else {
            return
        }

        let added = totals.totalOpenIssues - prevCount
        guard added > 0 else { return }

        let content = UNMutableNotificationContent()
        content.title = "GitHub 有 \(added) 条新增待处理 Issue"
        if let latest = recentIssues.first {
            content.body = "\(latest.repoName) #\(latest.number)：\(latest.title)"
        } else {
            content.body = "@\(username) 当前共有 \(totals.totalOpenIssues) 条待处理 Issue"
        }
        content.sound = .default

        let req = UNNotificationRequest(
            identifier: "github-issue-\(username)-\(totals.totalOpenIssues)-\(Int(Date().timeIntervalSince1970))",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(req)
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        await MainActor.run {
            self.onOpenApp?()
        }
    }
}
