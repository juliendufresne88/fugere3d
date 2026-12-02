// swift-tools-version:6.0
// CameraGags3DGilligan v3 — package autonome (rien n'est partagé avec v1, v2 ni macos/).
// Sources/CameraGags3DV2Ref = COPIE des sources v2 (module distinct) pour le test d'équivalence « sans profondeur = v2 ».
// Lancer via _tools/*.command (Terminal visible) : ils passent -F/-rpath vers Testing.framework
// (sans ça, `swift test` compile sans Testing, ne lance AUCUN test et sort quand même avec le code 0),
// et mettent le build, le cache SwiftPM et TMPDIR dans v3/_tmp/.
// Sources/CameraGags2DRef = COPIE en lecture des sources 2D (reprise du banc v1) + Ref2DShim.swift.
import PackageDescription

let package = Package(
    name: "CameraGags3DV3",
    platforms: [.macOS(.v14)],
    targets: [
        .target(
            name: "CameraGags3DGilligan",
            path: "Sources/CameraGags3DGilligan",
            linkerSettings: [.linkedFramework("Metal"), .linkedFramework("CoreGraphics"), .linkedFramework("ImageIO"), .linkedFramework("AVFoundation")]
        ),
        .target(
            name: "CameraGags3DV2Ref",
            path: "Sources/CameraGags3DV2Ref",
            linkerSettings: [.linkedFramework("Metal"), .linkedFramework("CoreGraphics"), .linkedFramework("ImageIO"), .linkedFramework("AVFoundation")]
        ),
        .target(
            name: "CameraGags2DRef",
            path: "Sources/CameraGags2DRef",
            linkerSettings: [.linkedFramework("AVFoundation"), .linkedFramework("CoreGraphics")]
        ),
        .target(
            name: "G3DHarnessUtil",
            dependencies: ["CameraGags3DGilligan"],
            path: "Sources/G3DHarnessUtil",
            linkerSettings: [.linkedFramework("CoreText")]
        ),
        .executableTarget(name: "g3d-bench", dependencies: ["CameraGags3DGilligan", "G3DHarnessUtil"], path: "Sources/g3d-bench"),
        .executableTarget(name: "g3d-tools", dependencies: ["CameraGags3DGilligan", "G3DHarnessUtil"], path: "Sources/g3d-tools"),
        .testTarget(
            name: "CameraGags3DTests",
            dependencies: ["CameraGags3DGilligan", "CameraGags3DV2Ref", "CameraGags2DRef", "G3DHarnessUtil"],
            path: "Tests/CameraGags3DTests"
        ),
    ]
)
