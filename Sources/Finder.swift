import Foundation

/// Finder's own answer to "can this disk be ejected?", from its scripting interface.
enum Finder {
    enum Failure: Error { case notAllowed, other }

    private static let script = #"tell application "Finder" to get {URL, ejectable} of every disk"#

    /// Mount path -> ejectable, for every disk Finder knows. Calls back on the main queue.
    static func ejectableDisks(_ done: @escaping (Result<[String: Bool], Failure>) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let result = ask()
            DispatchQueue.main.async { done(result) }
        }
    }

    private static func ask() -> Result<[String: Bool], Failure> {
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", script]
        process.standardOutput = output
        process.standardError = output
        guard (try? process.run()) != nil else { return .failure(.other) }
        let text = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            return .failure(text.contains("(-1743)") ? .notAllowed : .other)
        }
        // All URLs, then all flags. URLs are percent-encoded, so ", " only separates.
        let items = text.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: ", ")
        guard items.count.isMultiple(of: 2) else { return .failure(.other) }
        let half = items.count / 2
        var disks: [String: Bool] = [:]
        for (url, flag) in zip(items[..<half], items[half...]) {
            if let path = URL(string: url)?.path { disks[path] = flag == "true" }
        }
        return .success(disks)
    }
}
