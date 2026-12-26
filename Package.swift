// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "RamBar",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "RamBar",
            path: "Sources/RamBar"
        )
    ]
)
