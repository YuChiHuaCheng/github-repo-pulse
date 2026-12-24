import Foundation
import Darwin

struct WidgetSharedState: Codable, Equatable {
    var username: String
    var config: RepoFilterConfig
    var summary: AccountSummary?
    var baseline: DailyBaseline?
    var updatedAt: Date

    static let empty = WidgetSharedState(
        username: "",
        config: .default,
        summary: nil,
        baseline: nil,
        updatedAt: .distantPast
    )
}

struct WidgetCredentials: Codable, Equatable {
    var token: String

    static let empty = WidgetCredentials(token: "")
}

enum WidgetSharedStore {
    static let directoryRelativePath = "Library/Application Support/GitHubRepoPulse"
    static let stateFileName = "widget-state.json"
    static let credentialsFileName = "credentials.json"

    /// Resolves the real user home directory even inside a sandboxed WidgetKit extension.
    static func realUserHomeDirectory() -> URL {
        if let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir {
            return URL(fileURLWithPath: String(cString: dir), isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
    }

    static func directoryURL(baseDirectory: URL? = nil) -> URL {
        baseDirectory ?? realUserHomeDirectory().appendingPathComponent(directoryRelativePath, isDirectory: true)
    }

    static func stateFileURL(baseDirectory: URL? = nil) -> URL {
        directoryURL(baseDirectory: baseDirectory).appendingPathComponent(stateFileName, isDirectory: false)
    }

    static func credentialsFileURL(baseDirectory: URL? = nil) -> URL {
        directoryURL(baseDirectory: baseDirectory).appendingPathComponent(credentialsFileName, isDirectory: false)
    }

    static func loadState(baseDirectory: URL? = nil) -> WidgetSharedState {
        let url = stateFileURL(baseDirectory: baseDirectory)
        guard let data = try? Data(contentsOf: url),
              let state = try? JSONDecoder().decode(WidgetSharedState.self, from: data) else {
            return .empty
        }
        return state
    }

    static func saveState(_ state: WidgetSharedState, baseDirectory: URL? = nil) {
        let url = stateFileURL(baseDirectory: baseDirectory)
        let dir = url.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(state)
            try data.write(to: url, options: .atomic)
        } catch {
            // Non-fatal
        }
    }

    static func loadCredentials(baseDirectory: URL? = nil) -> WidgetCredentials {
        let url = credentialsFileURL(baseDirectory: baseDirectory)
        guard let data = try? Data(contentsOf: url),
              let creds = try? JSONDecoder().decode(WidgetCredentials.self, from: data) else {
            return .empty
        }
        return creds
    }

    static func saveCredentials(_ credentials: WidgetCredentials, baseDirectory: URL? = nil) {
        let url = credentialsFileURL(baseDirectory: baseDirectory)
        let dir = url.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let clean = credentials.token.trimmingCharacters(in: .whitespacesAndNewlines)
            if clean.isEmpty {
                try? FileManager.default.removeItem(at: url)
                return
            }
            let data = try JSONEncoder().encode(WidgetCredentials(token: clean))
            try data.write(to: url, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        } catch {
            // Non-fatal
        }
    }
}
