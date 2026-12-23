// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Porosha",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "Porosha", path: "Sources/Snowhush")
    ]
)
