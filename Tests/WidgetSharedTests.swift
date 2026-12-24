import Foundation

func expect(_ condition: Bool, _ message: String) {
    if !condition {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

@main
struct WidgetSharedTests {
    static func main() {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("github-repopulse-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmp) }

        var cfg = RepoFilterConfig.default
        cfg.sortOrder = .updatedAt
        cfg.pinnedRepoNames = ["octocat/hello-world"]

        let state = WidgetSharedState(
            username: "octocat",
            config: cfg,
            summary: nil,
            baseline: DailyBaseline(dayKey: "2026-12-24", username: "octocat", totalStars: 10, totalDownloads: 20, totalOpenIssues: 1, recordedAt: Date()),
            updatedAt: Date()
        )
        WidgetSharedStore.saveState(state, baseDirectory: tmp)
        let loaded = WidgetSharedStore.loadState(baseDirectory: tmp)
        expect(loaded.username == "octocat", "Shared username round-trip failed")
        expect(loaded.config == cfg, "Shared config round-trip failed")
        expect(loaded.baseline?.totalStars == 10, "Shared baseline round-trip failed")

        WidgetSharedStore.saveCredentials(WidgetCredentials(token: "ghp_test123"), baseDirectory: tmp)
        let loadedCreds = WidgetSharedStore.loadCredentials(baseDirectory: tmp)
        expect(loadedCreds.token == "ghp_test123", "Credentials round-trip failed")

        // Verify 0600 permissions
        let credsURL = WidgetSharedStore.credentialsFileURL(baseDirectory: tmp)
        let attrs = try? FileManager.default.attributesOfItem(atPath: credsURL.path)
        let perms = (attrs?[.posixPermissions] as? NSNumber)?.intValue
        expect(perms == 0o600, "Credentials file should have 0600 permissions, got \(String(describing: perms))")

        // Clearing token removes credentials file
        WidgetSharedStore.saveCredentials(.empty, baseDirectory: tmp)
        expect(!FileManager.default.fileExists(atPath: credsURL.path), "Empty credentials should remove file")

        print("PASS: WidgetSharedTests")
    }
}
