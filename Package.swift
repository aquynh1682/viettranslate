// swift-tools-version: 6.0
import Foundation
import PackageDescription

// Command Line Tools đôi khi không tự resolve plugin TestingMacros (lỗi "plugin for module 'TestingMacros' not found"),
// nên chỉ đường dẫn plugin tường minh khi thư mục này tồn tại.
let testingPluginPath = "/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing"
let testSettings: [SwiftSetting] = FileManager.default.fileExists(atPath: testingPluginPath)
    ? [.unsafeFlags(["-plugin-path", testingPluginPath])]
    : []

let package = Package(
    name: "VietTranslate",
    defaultLocalization: "vi",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "VietTranslate", targets: ["VietTranslate"]),
    ],
    targets: [
        .target(name: "VTCore"),
        .target(name: "VTProviders", dependencies: ["VTCore"]),
        .target(name: "VTPersistence", dependencies: ["VTCore"]),
        .target(name: "VTCapture", dependencies: ["VTCore"]),
        .executableTarget(
            name: "VietTranslate",
            dependencies: ["VTCore", "VTProviders", "VTPersistence", "VTCapture"]
        ),
        .testTarget(name: "VTCoreTests", dependencies: ["VTCore"], swiftSettings: testSettings),
        .testTarget(name: "VTPersistenceTests", dependencies: ["VTPersistence"], swiftSettings: testSettings),
        .testTarget(name: "VTProvidersTests", dependencies: ["VTProviders"], swiftSettings: testSettings),
        .testTarget(name: "VTCaptureTests", dependencies: ["VTCapture"], swiftSettings: testSettings),
    ]
)
