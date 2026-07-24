// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "漫画阅读器",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "漫画阅读器", targets: ["漫画阅读器"])
    ],
    targets: [
        .executableTarget(
            name: "漫画阅读器",
            path: "漫画阅读器"
        )
    ]
)
