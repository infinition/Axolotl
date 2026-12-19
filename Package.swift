// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Axolotl",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "AxolotlSignal", targets: ["AxolotlSignal"]),
        .executable(name: "Axolotl", targets: ["AxolotlApp"]),
        .library(name: "AxolotlKit", targets: ["AxolotlKit"]),
        .library(name: "AxolotlCore", targets: ["AxolotlCore"]),
        .library(name: "AxolotlModules", targets: ["AxolotlModules"])
    ],
    dependencies: [
        .package(url: "https://github.com/migueldeicaza/SwiftTerm.git", exact: "1.99.6"),
        .package(url: "https://github.com/weichsel/ZIPFoundation.git", exact: "0.9.21")
    ],
    targets: [
        .target(
            name: "AxolotlKit",
            resources: [.copy("Resources")]
        ),
        .target(
            name: "AxolotlCore",
            dependencies: ["AxolotlKit"]
        ),
        .target(
            name: "AxolotlModules",
            dependencies: ["AxolotlKit", "AxolotlCore", "ZIPFoundation"],
            resources: [
                .copy("Arcade/Games/Tarot/Resources"),
                .copy("Arcade/Games/Battleship/Fleet.png")
            ]
        ),
        .executableTarget(name: "AxolotlSignal"),
        .executableTarget(
            name: "AxolotlApp",
            dependencies: ["AxolotlKit", "AxolotlCore", "AxolotlModules", "SwiftTerm"],
            resources: [.copy("Resources/AxolotlMenuBar.svg")]
        ),
        .testTarget(
            name: "AxolotlTests",
            dependencies: ["AxolotlKit", "AxolotlCore", "AxolotlModules", "ZIPFoundation"]
        )
    ]
)
