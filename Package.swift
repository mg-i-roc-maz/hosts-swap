// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "HostsSwap",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "HostsCore"),
        .executableTarget(name: "HostsSwap", dependencies: ["HostsCore"]),
    ]
)
