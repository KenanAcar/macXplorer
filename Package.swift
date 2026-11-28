// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "macXplorer",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "macXplorer", path: "Sources/macXplorer")
    ]
)
