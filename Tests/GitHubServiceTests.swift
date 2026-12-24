import Foundation

func expect(_ condition: Bool, _ message: String) {
    if !condition {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

@main
struct GitHubServiceTests {
    static func main() async {
        // 1. Parse GraphQL response (pure issues vs PRs, releases download sum, rateLimit)
        let gqlJSON = """
        {
          "data": {
            "account": {
              "login": "YuChiHuaCheng",
              "name": "Dylan",
              "repositories": {
                "nodes": [
                  {
                    "id": "R_1",
                    "name": "rate-float",
                    "nameWithOwner": "YuChiHuaCheng/rate-float",
                    "url": "https://github.com/YuChiHuaCheng/rate-float",
                    "description": "macOS FX HUD",
                    "isFork": false,
                    "isArchived": false,
                    "isPrivate": false,
                    "stargazerCount": 42,
                    "forkCount": 3,
                    "updatedAt": "2026-12-24T12:00:00Z",
                    "pushedAt": "2026-12-24T12:30:00Z",
                    "primaryLanguage": { "name": "Swift" },
                    "issues": {
                      "totalCount": 2,
                      "nodes": [
                        {
                          "id": "I_1",
                          "number": 5,
                          "title": "Add EUR support",
                          "url": "https://github.com/YuChiHuaCheng/rate-float/issues/5",
                          "updatedAt": "2026-12-24T11:00:00Z",
                          "author": { "login": "tester" },
                          "labels": { "nodes": [{ "name": "enhancement" }] }
                        }
                      ]
                    },
                    "pullRequests": { "totalCount": 1 },
                    "releases": {
                      "totalCount": 2,
                      "nodes": [
                        {
                          "tagName": "v1.5.1",
                          "releaseAssets": { "nodes": [{ "downloadCount": 120 }, { "downloadCount": 30 }] }
                        },
                        {
                          "tagName": "v1.4.0",
                          "releaseAssets": { "nodes": [{ "downloadCount": 80 }] }
                        }
                      ]
                    }
                  }
                ]
              }
            },
            "rateLimit": { "limit": 5000, "remaining": 4999, "resetAt": "2026-12-24T13:00:00Z" }
          }
        }
        """.data(using: .utf8)!

        do {
            let summary = try GitHubService.parseGraphQLResponse(gqlJSON, requestedUsername: "YuChiHuaCheng")
            expect(summary.username == "YuChiHuaCheng", "GraphQL login mismatch")
            expect(summary.mode == .tokenGraphQL, "Mode should be tokenGraphQL")
            expect(summary.issuesIncludesPRs == false, "GraphQL should report pure issues")
            expect(summary.repos.count == 1, "Repo count should be 1")
            let r = summary.repos[0]
            expect(r.stars == 42, "Stars should be 42")
            expect(r.releaseDownloads == 230, "Downloads should sum to 230 (120+30+80)")
            expect(r.latestReleaseTag == "v1.5.1", "Latest tag should be v1.5.1")
            expect(r.openIssues == 2 && r.openPRs == 1, "Pure issues=2, PRs=1")
            expect(summary.recentIssues.count == 1 && summary.recentIssues[0].number == 5, "Recent issue parsed")
            expect(summary.rateLimit?.remaining == 4999, "RateLimit remaining should be 4999")
        } catch {
            expect(false, "GraphQL parsing threw: \(error)")
        }

        // 2. Parse REST repos + releases + issues (filtering out PRs from issues list)
        let restReposJSON = """
        [
          {
            "id": 101,
            "name": "rate-float",
            "full_name": "YuChiHuaCheng/rate-float",
            "html_url": "https://github.com/YuChiHuaCheng/rate-float",
            "description": "FX",
            "language": "Swift",
            "fork": false,
            "archived": false,
            "private": false,
            "stargazers_count": 15,
            "forks_count": 1,
            "open_issues_count": 3,
            "updated_at": "2026-12-24T10:00:00Z",
            "pushed_at": "2026-12-24T10:05:00Z"
          }
        ]
        """.data(using: .utf8)!

        let restReleasesJSON = """
        [
          { "tag_name": "v1.5.1", "draft": false, "assets": [{ "download_count": 55 }, { "download_count": 10 }] },
          { "tag_name": "v1.6.0-draft", "draft": true, "assets": [{ "download_count": 999 }] }
        ]
        """.data(using: .utf8)!

        let restIssuesJSON = """
        [
          {
            "id": 901, "number": 7, "title": "Real Issue",
            "html_url": "https://github.com/YuChiHuaCheng/rate-float/issues/7",
            "updated_at": "2026-12-24T11:00:00Z",
            "user": { "login": "alice" },
            "labels": [{ "name": "bug" }]
          },
          {
            "id": 902, "number": 8, "title": "This is a PR",
            "html_url": "https://github.com/YuChiHuaCheng/rate-float/pull/8",
            "updated_at": "2026-12-24T11:30:00Z",
            "user": { "login": "bob" },
            "pull_request": {}
          }
        ]
        """.data(using: .utf8)!

        do {
            let repos = try GitHubService.parseRESTRepos(restReposJSON)
            expect(repos.count == 1 && repos[0].stars == 15, "REST repo parse failed")
            let rel = try GitHubService.parseRESTReleases(restReleasesJSON)
            expect(rel.downloads == 65 && rel.releaseCount == 1 && rel.latestTag == "v1.5.1", "REST releases should ignore draft and sum assets")
            let issues = try GitHubService.parseRESTIssues(restIssuesJSON, repo: repos[0])
            expect(issues.count == 1 && issues[0].number == 7, "REST issues must filter out PR entries")
        } catch {
            expect(false, "REST parsing threw: \(error)")
        }

        // 3. Username sanitizer
        expect(GitHubService.sanitizedUsername("  @https://github.com/YuChiHuaCheng/ ") == "YuChiHuaCheng", "Username sanitization failed")

        print("PASS: GitHubServiceTests (offline)")

        // 4. Optional --live verification against real GitHub Public API
        let args = CommandLine.arguments
        if let idx = args.firstIndex(of: "--live") {
            let liveUser = (idx + 1 < args.count) ? args[idx + 1] : "YuChiHuaCheng"
            do {
                let liveSummary = try await GitHubService.fetchSummary(
                    username: liveUser,
                    token: "",
                    config: .default
                )
                let totals = RepoQueryEngine.computeTotals(allRepos: liveSummary.repos, config: .default)
                print("PASS: Live GitHub Public REST (@\(liveSummary.username)) -> \(totals.repoCount) repos (filtered \(totals.filteredOutForks) forks), ★\(totals.totalStars), ↓\(totals.totalDownloads), issues=\(totals.totalOpenIssues), rateLimit=\(liveSummary.rateLimit?.remaining ?? -1)/\(liveSummary.rateLimit?.limit ?? -1)")
            } catch {
                fputs("FAIL: Live GitHub fetch failed: \(error.localizedDescription)\n", stderr)
                exit(1)
            }
        }
    }
}
