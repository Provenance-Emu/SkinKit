// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "WidgetPlayground",
    platforms: [.macOS(.v14)],
    dependencies: [.package(name: "SkinKit", path: "../..")],
    targets: [
        .executableTarget(name: "WidgetPlayground", dependencies: [
            .product(name: "SkinKitWidgets", package: "SkinKit"),
            .product(name: "SkinKitBezels", package: "SkinKit")
        ])
    ]
)
