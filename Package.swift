// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "BlocFugeur3D",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "BlocFugeur3D", targets: ["BlocFugeur3D"])
    ],
    targets: [
        .target(
            name: "CBlocFugeur",
            path: "core",
            exclude: ["tests", "Makefile"],
            sources: ["src"],
            publicHeadersPath: "include",
            cSettings: [
                .headerSearchPath("include")
            ]
        ),
        .executableTarget(
            name: "BlocFugeur3D",
            dependencies: ["CBlocFugeur"],
            path: "macos/Sources/BlocFugeur3D",
            linkerSettings: [
                .linkedFramework("Metal"),
                .linkedFramework("MetalKit"),
                .linkedFramework("Cocoa"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("QuartzCore"),
                .linkedFramework("GameController"),
                .linkedFramework("CoreHaptics"),
            ]
        ),
    ],
    cLanguageStandard: .c11
)
