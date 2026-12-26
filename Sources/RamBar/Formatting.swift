import Foundation

private let byteFormatter: ByteCountFormatter = {
    let formatter = ByteCountFormatter()
    formatter.countStyle = .memory
    formatter.allowsNonnumericFormatting = false
    return formatter
}()

/// Formats a byte count the way Finder does: "12.3 GB", "512 MB", …
func formatBytes(_ bytes: UInt64) -> String {
    byteFormatter.string(fromByteCount: Int64(clamping: bytes))
}
