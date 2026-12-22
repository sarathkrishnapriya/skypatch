// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "SkyPatchSDK",
    platforms: [.iOS(.v15), .macOS(.v13)],
    products: [
        .library(name: "SkyPatchSDK", targets: ["SkyPatchSDK"])
    ],
    targets: [
        .target(name: "SkyPatchSDK", path: "Sources/SkyPatchSDK")
    ]
)

