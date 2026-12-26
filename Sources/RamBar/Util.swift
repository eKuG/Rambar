import Foundation

/// Runs a binary and captures its standard output as a UTF-8 string.
/// Returns nil if the process could not be launched.
func runCapturingOutput(_ launchPath: String, _ arguments: [String] = []) -> String? {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: launchPath)
    process.arguments = arguments // never nil — the setter throws on nil

    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = FileHandle.nullDevice

    do {
        try process.run()
    } catch {
        return nil
    }
    // Read before waiting to avoid deadlocks on a full pipe buffer.
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return String(data: data, encoding: .utf8)
}
