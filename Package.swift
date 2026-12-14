// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "DroidMirror",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "DroidMirror", targets: ["DroidMirror"])
    ],
    targets: [
        .executableTarget(
            name: "DroidMirror",
            path: "Sources/DroidMirror"
        )
    ]
)
