// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "aConnectPlus",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "aConnectPlus", targets: ["aConnectPlus"])
    ],
    targets: [
        .target(
            name: "CLibMTP",
            path: "Sources/CLibMTP",
            publicHeadersPath: "include",
            cSettings: [
                .unsafeFlags(["-I/opt/homebrew/opt/libmtp/include"])
            ],
            linkerSettings: [
                .unsafeFlags(["-L/opt/homebrew/opt/libmtp/lib", "-lmtp"])
            ]
        ),
        .executableTarget(
            name: "aConnectPlus",
            dependencies: ["CLibMTP"],
            path: "Sources/aConnectPlus",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("AppKit"),
                .linkedFramework("UniformTypeIdentifiers")
            ]
        )
    ]
)
