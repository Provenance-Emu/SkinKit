// swift-tools-version: 6.0
//
// SkinKit: controller-skin code shared by Provenance, iFly and iCube.
//
// Modules, in dependency order:
//   SkinKitCore     info.json model, decoding, layout/trait resolution (no UI)
//   SkinCatalogKit  catalog models, catalog service, store sections/policy (no UI)
//   SkinKitManager  import, install, storage, per-game/per-system selection (no UI)
//   SkinKitRetroArch  Delta skin to RetroArch overlay preset (.cfg) conversion, and the logic behind "Send to RetroArch"; depends on SkinKitCore only (no UI)
//   SkinKitUI       SwiftUI skin rendering and store/picker views (iOS/tvOS); uses SkinKitRetroArch for Send to RetroArch (iOS only)
//   SkinKit2Core    skin format 2.0: model, preprocessor, validator, layout resolver, JSON Schema (no UI, no deps)
//   SkinKitWidgetCore  typed interface style documents and resolution (Foundation only)
//   SkinKitWidgets  native SwiftUI styles for widget documents (source in both configurations)
//   SkinKit2Render  skin format 2.0: Core Graphics drawer and hit testing for resolved layouts (no UIKit/SwiftUI)
//   SkinKitBezels   the TV drawn around the game picture: selection rules, bundled TVs (format 2 documents),
//                   image bezels, The Bezel Project, settings behind a protocol (no UI, runs no shader)
//   SkinKitBezelsUI the pause-menu TV switcher, the TV picker and the plain (shader-free) TV view (iOS/tvOS)
//
// macOS is listed only so the non-UI modules can run `swift test` on the host
// without a simulator. The apps ship on iOS and tvOS.

import Foundation
import PackageDescription

// A version tag resolves to the prebuilt XCFrameworks from that tag's GitHub release;
// `main` always builds from source. The release workflow fills this in on the tagged
// commit only, so it stays `nil` on every branch.
// Set PV_BUILD_FROM_SOURCE=1 to build a tagged version from source instead.
let binaryRelease: (version: String, checksums: [String: String])? = ("0.17.6", ["SkinCatalogKit": "acfc65d8bb5df79ca1173a7659c6ddd12efdae12f244303158e84a7d2a22838d", "SkinKit2Bake": "9d14bd3b76f6a628474633ca5d885366a4e2b3feceb415eb4804fe562a38409c", "SkinKit2Core": "5d2e8864bfbb042f18e4a0c208f76827398befad2d4680fb3e462f73a9d00ab4", "SkinKit2Render": "f39e6ae0a28a7d56f17bcaafe45de3cc7bc3ae2424721829685b4512e63401c6", "SkinKitBezels": "1320ca1799110ff1287c90ef8a921dac8bba7e333095c77c971359d253fee50c", "SkinKitBezelsUI": "c234fd6e91fbcac308d20b1ffbf3a3d08a5f936dcc5f9bcdfef8c375cfe7bbd4", "SkinKitCore": "215058f44f60480a7c76865950337122089f61caf01ed2eb6fd9090529d6c1cb", "SkinKitManager": "7eac5c4f079105b1834c4aac7d0ea8b17fdd6ce8827645953b61c8c14cf3997c", "SkinKitRetroArch": "e3114465fd3c7114ab15b2928295e3c5b2495ced9e02b77819a943b098752255", "SkinKitUI": "c62ee5db7b2bfa0b447939557f71e0513a3cce69205a2810fee8092956fd1752"])

let environment = ProcessInfo.processInfo.environment
let buildFromSource = binaryRelease == nil || environment["PV_BUILD_FROM_SOURCE"] != nil
// The release workflow builds the frameworks it publishes from dynamic products, one
// module at a time, and names the ones already built so later modules link them
// instead of compiling them in again.
let buildingRelease = environment["PV_XCFRAMEWORK_BUILD"] != nil
let libraryType: Product.Library.LibraryType? = buildingRelease ? .dynamic : nil
let prebuilt = Set((environment["PV_XCFRAMEWORK_PREBUILT"] ?? "").split(separator: " ").map(String.init))

let module: (Target) -> Target = { source in
    prebuilt.contains(source.name)
        ? .binaryTarget(name: source.name, path: ".xcframework-build/\(source.name).xcframework")
        : source
}
// A product made only of a prebuilt framework cannot ask for a linkage type.
let libraryTypeFor: (String) -> Product.Library.LibraryType? = { module in
    prebuilt.contains(module) ? nil : libraryType
}

// The released modules, in the order the release workflow builds them: each after the
// modules it imports.
let releasedModules = [
    "SkinKitCore", "SkinCatalogKit", "SkinKit2Core", "SkinKitRetroArch", "SkinKitManager", "SkinKit2Render",
    "SkinKit2Bake", "SkinKitBezels", "SkinKitUI", "SkinKitBezelsUI",
]

let zip: Target.Dependency = .product(name: "ZIPFoundation", package: "PVDependencies")

// Ship this small adapter as source in both configurations. Tagged clients use the
// existing SkinKit2Core binary without adding a framework to every app product.
let widgetTarget = Target.target(name: "SkinKitWidgetCore", dependencies: ["SkinKit2Core"])
let widgetProduct = Product.library(name: "SkinKitWidgetCore", targets: ["SkinKitWidgetCore"])

let widgetsTarget = Target.target(name: "SkinKitWidgets", dependencies: ["SkinKitWidgetCore", "SkinKit2Core"])
let widgetsProduct = Product.library(name: "SkinKitWidgets", targets: ["SkinKitWidgets"])

let sourceProducts: [Product] = [
    widgetsProduct,
    widgetProduct,
    .library(name: "SkinKitCore", type: libraryTypeFor("SkinKitCore"), targets: ["SkinKitCore"]),
    .library(name: "SkinCatalogKit", type: libraryTypeFor("SkinCatalogKit"), targets: ["SkinCatalogKit"]),
    .library(name: "SkinKitManager", type: libraryTypeFor("SkinKitManager"), targets: ["SkinKitManager"]),
    .library(name: "SkinKitUI", type: libraryTypeFor("SkinKitUI"), targets: ["SkinKitUI"]),
    .library(name: "SkinKitRetroArch", type: libraryTypeFor("SkinKitRetroArch"), targets: ["SkinKitRetroArch"]),
    .library(name: "SkinKit2Core", type: libraryTypeFor("SkinKit2Core"), targets: ["SkinKit2Core"]),
    .library(name: "SkinKit2Render", type: libraryTypeFor("SkinKit2Render"), targets: ["SkinKit2Render"]),
    .library(name: "SkinKit2Bake", type: libraryTypeFor("SkinKit2Bake"), targets: ["SkinKit2Bake"]),
    .library(name: "SkinKitBezels", type: libraryTypeFor("SkinKitBezels"), targets: ["SkinKitBezels"]),
    .library(name: "SkinKitBezelsUI", type: libraryTypeFor("SkinKitBezelsUI"), targets: ["SkinKitBezelsUI"]),
    .executable(name: "skinkit-bake", targets: ["skinkit-bake"]),
]

let sourceTargets: [Target] = [
    widgetsTarget,
    .testTarget(name: "SkinKitWidgetsTests", dependencies: ["SkinKitWidgets", "SkinKitWidgetCore", "SkinKitBezels"]),
    widgetTarget,
    .testTarget(name: "SkinKitWidgetCoreTests", dependencies: ["SkinKitWidgetCore"], resources: [.copy("Fixtures")]),
    module(.target(
        name: "SkinKitCore",
        dependencies: [zip],
        resources: [.copy("Resources/system-native-resolutions.json")]
    )),
    module(.target(name: "SkinCatalogKit", resources: [.copy("Resources/badges.json")])),
    module(.target(
        name: "SkinKitManager",
        dependencies: ["SkinKitCore", "SkinCatalogKit", zip]
    )),
    // ZIPFoundation is named here too: SkinKitCore's interface imports it, and a prebuilt
    // framework does not pass its own dependencies on.
    module(.target(name: "SkinKitUI", dependencies: ["SkinKitCore", "SkinCatalogKit", "SkinKitManager", "SkinKitRetroArch", "SkinKit2Core", "SkinKit2Render", "SkinKit2Bake", zip])),
    module(.target(
        name: "SkinKitRetroArch",
        dependencies: ["SkinKitCore", zip],
        resources: [.copy("Resources/retroarch-input-map.json")]
    )),
    // The standard parts library (parts.std@2.0) is JSON; the TypeScript port vendors the same files.
    module(.target(name: "SkinKit2Core", resources: [.copy("Resources/parts")])),
    // The bundled default font (Outfit, OFL) is a resource; the TypeScript renderer ships the same files.
    module(.target(name: "SkinKit2Render", dependencies: ["SkinKit2Core"], resources: [.copy("Resources/Fonts")])),

    .testTarget(
        name: "SkinKitCoreTests",
        dependencies: ["SkinKitCore", zip],
        resources: [.copy("Fixtures")]
    ),
    .testTarget(name: "SkinCatalogKitTests", dependencies: ["SkinCatalogKit"], resources: [.copy("Fixtures")]),
    .testTarget(
        name: "SkinKitManagerTests",
        dependencies: [
            "SkinKitManager", "SkinKitCore", "SkinCatalogKit",
            zip,
        ],
        resources: [.copy("Fixtures")]
    ),
    .testTarget(
        name: "SkinKitRetroArchTests",
        dependencies: ["SkinKitRetroArch", "SkinKitCore", zip],
        resources: [.copy("Fixtures")]
    ),
    .testTarget(
        name: "SkinKitUITests",
        dependencies: [
            "SkinKitUI", "SkinKitCore", "SkinKitManager", "SkinCatalogKit",
            zip,
        ],
        resources: [.copy("Fixtures")]
    ),
    // Reads Tests/Format2Fixtures and docs/schema through #filePath (shared with the TypeScript port).
    .testTarget(name: "SkinKit2CoreTests", dependencies: ["SkinKit2Core"]),
    // Renders Tests/Format2Fixtures and compares with the committed expected/*@2x.png references.
    .testTarget(name: "SkinKit2RenderTests", dependencies: ["SkinKit2Render", "SkinKit2Core"]),
    module(.target(name: "SkinKit2Bake", dependencies: ["SkinKit2Core", "SkinKitCore", "SkinKit2Render", zip])),
    .executableTarget(name: "skinkit-bake", dependencies: ["SkinKit2Bake", "SkinKit2Core"]),
    .testTarget(name: "SkinKit2BakeTests", dependencies: ["SkinKit2Bake", "SkinKit2Core", "SkinKitCore"]),

    // The bundled TVs are format 2 skin documents drawn by SkinKit2Render. Nothing from The Bezel Project
    // is bundled or used as a fixture.
    module(.target(
        name: "SkinKitBezels",
        dependencies: ["SkinKit2Core", "SkinKit2Render"],
        resources: [.copy("Resources/TVBezels")]
    )),
    // Archiving against the prebuilt SkinKitUI requires its Swift interface imports here.
    module(.target(
        name: "SkinKitBezelsUI",
        dependencies: [
            "SkinKitBezels", "SkinKit2Core", "SkinKit2Render", "SkinKitUI",
            "SkinKitCore", "SkinCatalogKit", "SkinKitManager", "SkinKitRetroArch", "SkinKit2Bake", zip,
        ]
    )),
    .testTarget(name: "SkinKitBezelsTests", dependencies: ["SkinKitBezels", "SkinKit2Core"]),
    .testTarget(name: "SkinKitBezelsUITests", dependencies: ["SkinKitBezelsUI", "SkinKitBezels"]),
]

let binaryTargets: [Target] = binaryRelease.map { release in
    release.checksums.sorted { $0.key < $1.key }.map { module, checksum in
        .binaryTarget(
            name: module,
            url: "https://github.com/Provenance-Emu/SkinKit/releases/download/\(release.version)/\(module).xcframework.zip",
            checksum: checksum
        )
    } + [
        widgetTarget,
        widgetsTarget,
        // What the prebuilt frameworks link against.
        .target(name: "SkinKitDependencies", dependencies: [zip], path: "Sources/BinaryDependencies"),
    ]
} ?? []

// Each binary product carries all ten frameworks: they link each other. The `skinkit-bake`
// tool is built from source only.
let binaryProducts: [Product] = [widgetProduct, widgetsProduct] + releasedModules.map {
    .library(name: $0, targets: releasedModules + ["SkinKitDependencies"])
}

let package = Package(
    name: "SkinKit",
    platforms: [
        .iOS(.v17),
        .tvOS(.v17),
        .macOS(.v14),
        // Its own slice in the released XCFrameworks: a Catalyst app cannot link the macOS one.
        .macCatalyst(.v17),
        .visionOS(.v1)
    ],
    products: buildFromSource ? sourceProducts : binaryProducts,
    dependencies: [
        // Prebuilt ZIPFoundation, shared with the apps and the other shared packages. A graph
        // cannot hold this and the upstream ZIPFoundation package at once.
        .package(url: "https://github.com/Provenance-Emu/PVDependencies.git", .upToNextMajor(from: "1.0.1")),
    ],
    targets: buildFromSource ? sourceTargets : binaryTargets,
    swiftLanguageModes: [.v5]
)
