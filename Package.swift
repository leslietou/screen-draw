// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ScreenDraw",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "ScreenDraw", targets: ["ScreenDraw"]),
    ],
    targets: [
        .target(
            name: "ScreenDrawKit",
            path: "Sources/ScreenDrawKit",
            linkerSettings: [
                .linkedFramework("Carbon"),
                .linkedFramework("ScreenCaptureKit"),
            ]
        ),
        .executableTarget(
            name: "ScreenDraw",
            dependencies: ["ScreenDrawKit"],
            path: "Sources/ScreenDraw"
        ),
        // Command Line Tools ship no usable test runner, so tests run as a plain program: swift run ScreenDrawSelfTest
        .executableTarget(
            name: "ScreenDrawSelfTest",
            dependencies: ["ScreenDrawKit"],
            path: "Tests/ScreenDrawSelfTest"
        ),
    ]
)
