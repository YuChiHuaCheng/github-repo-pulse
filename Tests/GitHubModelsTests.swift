import Foundation

func expect(_ condition: Bool, _ message: String) {
    if !condition {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

@main
struct GitHubModelsTests {
    static func main() {
        let base = Date(timeIntervalSince1970: 1_760_000_000)
        let repos: [RepoMetrics] = [
            RepoMetrics(
                id: "1", name: "alpha", fullName: "u/alpha", htmlURL: "https://github.com/u/alpha",
                description: nil, language: "Swift", isFork: false, isArchived: false, isPrivate: false,
                stars: 50, forks: 2, releaseDownloads: 300, releaseCount: 2, latestReleaseTag: "v1.0",
                openIssues: 2, openPRs: 1, updatedAt: base.addingTimeInterval(-7200), pushedAt: base.addingTimeInterval(-7200)
            ),
            RepoMetrics(
                id: "2", name: "forked-lib", fullName: "u/forked-lib", htmlURL: "https://github.com/u/forked-lib",
                description: nil, language: "Python", isFork: true, isArchived: false, isPrivate: false,
                stars: 999, forks: 10, releaseDownloads: 5000, releaseCount: 1, latestReleaseTag: "v2.0",
                openIssues: 9, openPRs: 0, updatedAt: base, pushedAt: base
            ),
            RepoMetrics(
                id: "3", name: "beta", fullName: "u/beta", htmlURL: "https://github.com/u/beta",
                description: nil, language: "TypeScript", isFork: false, isArchived: false, isPrivate: false,
                stars: 120, forks: 8, releaseDownloads: 150, releaseCount: 1, latestReleaseTag: "v0.8",
                openIssues: 1, openPRs: 0, updatedAt: base.addingTimeInterval(-3600), pushedAt: base.addingTimeInterval(-3600)
            ),
            RepoMetrics(
                id: "4", name: "gamma-recent", fullName: "u/gamma-recent", htmlURL: "https://github.com/u/gamma-recent",
                description: nil, language: "Go", isFork: false, isArchived: false, isPrivate: true,
                stars: 12, forks: 0, releaseDownloads: 80, releaseCount: 1, latestReleaseTag: "v0.1",
                openIssues: 4, openPRs: 2, updatedAt: base.addingTimeInterval(-60), pushedAt: base.addingTimeInterval(-60)
            )
        ]

        // 1. Default config filters forks and sorts by stars descending
        var cfg = RepoFilterConfig.default
        let byStars = RepoQueryEngine.visibleRepos(from: repos, config: cfg)
        expect(byStars.map(\.name) == ["beta", "alpha", "gamma-recent"], "Default should hide forks and sort by stars")

        // 2. Sort by updatedAt descending
        cfg.sortOrder = .updatedAt
        let byUpdated = RepoQueryEngine.visibleRepos(from: repos, config: cfg)
        expect(byUpdated.map(\.name) == ["gamma-recent", "beta", "alpha"], "Sort by updatedAt failed")

        // 3. Manual pinning overrides sort order and respects pin sequence
        cfg.sortOrder = .stars
        cfg.togglePin(for: repos[3]) // gamma-recent (pin #0)
        cfg.togglePin(for: repos[0]) // alpha (pin #1)
        let pinnedFirst = RepoQueryEngine.visibleRepos(from: repos, config: cfg)
        expect(pinnedFirst.map(\.name) == ["gamma-recent", "alpha", "beta"], "Pinned repos must come first in pin order")

        // Unpin gamma-recent
        cfg.togglePin(for: repos[3])
        let afterUnpin = RepoQueryEngine.visibleRepos(from: repos, config: cfg)
        expect(afterUnpin.map(\.name) == ["alpha", "beta", "gamma-recent"], "Unpin failed")

        // 4. Totals exclude forks
        let totals = RepoQueryEngine.computeTotals(allRepos: repos, config: cfg)
        expect(totals.repoCount == 3, "Repo count should exclude fork")
        expect(totals.filteredOutForks == 1, "Filtered fork count should be 1")
        expect(totals.totalStars == 182, "Total stars should exclude fork (50+120+12)")
        expect(totals.totalDownloads == 530, "Total downloads should exclude fork (300+150+80)")
        expect(totals.totalOpenIssues == 7, "Total open issues should exclude fork (2+1+4)")
        expect(totals.totalOpenPRs == 3, "Total open PRs should be 3")

        // 5. Daily baseline and delta
        let (baseline1, delta1) = RepoQueryEngine.updateBaseline(existing: nil, username: "u", totals: totals, now: base)
        expect(delta1 == .zero, "First baseline of day should have zero delta")

        let laterTotals = DashboardTotals(repoCount: 3, filteredOutForks: 1, totalStars: 187, totalDownloads: 555, totalOpenIssues: 6, totalOpenPRs: 3)
        let (_, delta2) = RepoQueryEngine.updateBaseline(existing: baseline1, username: "u", totals: laterTotals, now: base.addingTimeInterval(600))
        expect(delta2 == DashboardDelta(stars: 5, downloads: 25, openIssues: -1), "Daily delta mismatch")

        // 6. Compact formatter
        expect(MetricFormatter.compact(950) == "950", "Compact < 1k")
        expect(MetricFormatter.compact(1420) == "1.4k", "Compact 1.4k")
        expect(MetricFormatter.signedDelta(5) == "+5", "Signed delta +5")
        expect(MetricFormatter.signedDelta(0) == nil, "Signed delta 0 should be nil")

        print("PASS: GitHubModelsTests")
    }
}
