// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "flutter_flavor_config",
    platforms: [
        .iOS("13.0")
    ],
    products: [
        .library(name: "flutter-flavor-config", targets: ["flutter_flavor_config"])
    ],
    dependencies: [
        .package(name: "FlutterFramework", path: "../FlutterFramework")
    ],
    targets: [
        .target(
            name: "flutter_flavor_config",
            dependencies: [
                .product(name: "FlutterFramework", package: "FlutterFramework")
            ],
            cSettings: [
                .headerSearchPath("include/flutter_flavor_config")
            ]
        )
    ]
)
