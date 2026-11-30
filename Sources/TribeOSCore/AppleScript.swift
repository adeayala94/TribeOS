import Foundation

/// Runs AppleScript through the system `osascript` tool. macOS only.
/// Text goes in and out as UTF-8: nothing is guessed as Mac OS Roman, nothing is replaced.
public enum AppleScript {
    public enum Failure: Error, CustomStringConvertible {
        case unsupportedPlatform
        case notUTF8
        case scriptFailed(status: Int32, message: String)

        public var description: String {
            switch self {
            case .unsupportedPlatform:
                return "AppleScript only runs on macOS."
            case .notUTF8:
                return "The text is not valid UTF-8. Nothing was guessed or replaced."
            case .scriptFailed(let status, let message):
                return "osascript exited with status \(status): \(message)"
            }
        }
    }

    /// Runs AppleScript source text and returns what it printed.
    public static func run(source: String) throws -> String {
        try osascript(["-e", source])
    }

    /// Runs an `.applescript` text file (read as UTF-8) or a compiled `.scpt` file,
    /// and returns what it printed.
    public static func run(file: URL) throws -> String {
        guard file.pathExtension == "applescript" else { return try osascript([file.path]) }
        return try run(source: text(try Data(contentsOf: file)))
    }

    /// Strict UTF-8, trimmed. Invalid bytes throw instead of turning into U+FFFD.
    static func text(_ data: Data) throws -> String {
        guard let string = String(validating: data, as: UTF8.self) else { throw Failure.notUTF8 }
        return string.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func osascript(_ arguments: [String]) throws -> String {
        #if os(macOS)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = arguments
        process.environment = ProcessInfo.processInfo.environment.merging(
            ["LANG": "en_US.UTF-8", "LC_ALL": "en_US.UTF-8"]
        ) { _, utf8 in utf8 }
        let output = Pipe()
        let errors = Pipe()
        process.standardOutput = output
        process.standardError = errors
        try process.run()
        let outData = output.fileHandleForReading.readDataToEndOfFile()
        let errData = errors.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw Failure.scriptFailed(status: process.terminationStatus, message: try text(errData))
        }
        return try text(outData)
        #else
        throw Failure.unsupportedPlatform
        #endif
    }
}
