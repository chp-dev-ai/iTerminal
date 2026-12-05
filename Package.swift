// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "iTerminal",
    defaultLocalization: "en",
    platforms: [.macOS(.v13)],
    dependencies: [
        .package(url: "https://github.com/migueldeicaza/SwiftTerm.git", exact: "1.21.0")
    ],
    targets: [
        .executableTarget(name: "iTerminal", dependencies: ["SwiftTerm"])
    ]
)
