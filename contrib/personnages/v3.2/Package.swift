// swift-tools-version:6.0
// Paquet AUTONOME v3 de contrib/personnages/v3 (indépendant du Package.swift de ~/TetrisGilligan).
// Compiler et tester le module seul :  swift run -c release selftest-v3
import PackageDescription

let package = Package(
    name: "PersonnagesV3",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "PersonnagesV3", targets: ["PersonnagesV3"]),
        .library(name: "PersonnagesV3Metal", targets: ["PersonnagesV3Metal"]),
    ],
    targets: [
        .target(name: "PersonnagesV3", path: "Sources/PersonnagesV3"),
        .target(name: "PersonnagesV3Metal", dependencies: ["PersonnagesV3"], path: "Sources/PersonnagesV3Metal"),
        .executableTarget(name: "selftest-v3", dependencies: ["PersonnagesV3"], path: "Tests/selftest"),
    ]
)
