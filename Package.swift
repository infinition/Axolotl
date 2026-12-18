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
            dependencies: ["AxolotlKit", "AxolotlCore"],
            resources: [
                .copy("Arcade/Games/Tarot/Resources"),
                .copy("Arcade/Games/Battleship/Fleet.png")
            ]
        ),
        .executableTarget(name: "AxolotlSignal"),
        .executableTarget(
            name: "AxolotlApp",
            dependencies: ["AxolotlKit", "AxolotlCore", "AxolotlModules"],
            resources: [.copy("Resources/AxolotlMenuBar.svg")]
        ),
        .testTarget(
            name: "AxolotlTests",
            dependencies: ["AxolotlKit", "AxolotlCore", "AxolotlModules"]
        )
    ]
)
