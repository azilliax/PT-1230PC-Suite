// swift-tools-version:5.9
//
// Swift Package Manager manifest for PT-1230PC Suite.
//
// Two targets:
//   CPrinterUSB        C, a thin wrapper over IOKit's USB user-client API
//   PT1230PCSuite  Swift / SwiftUI, the app itself (executable)
//
// There are no third-party dependencies: everything used ships with macOS.
// `swift build` produces a bare executable; build-app.sh wraps it in a .app bundle.
//
import PackageDescription

let package = Package(
    name: "PT1230PCSuite",
    platforms: [.macOS(.v13)],
    targets: [
        // Tiny C layer over IOKit's USB user-client API (no libusb / Homebrew needed).
        .target(
            name: "CPrinterUSB",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("CoreFoundation"),
            ]
        ),
        // The SwiftUI app.
        .executableTarget(
            name: "PT1230PCSuite",
            dependencies: ["CPrinterUSB"]
        ),
    ]
)
