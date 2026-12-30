// swift-tools-version: 6.0
import PackageDescription
let package = Package(
    name: "FormKit",
    defaultLocalization: "da",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [.library(name: "FormKit", targets: ["FormKit"])],
    targets: [
        .target(name: "FormKit", resources: [.process("Resources")]),
        .testTarget(name: "FormKitTests", dependencies: ["FormKit"]),
    ]
)
