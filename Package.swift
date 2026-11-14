// swift-tools-version: 5.10
import PackageDescription

let package = Package(
  name: "MoMoNotch",
  platforms: [.macOS(.v14)],
  products: [.executable(name: "MoMoNotch", targets: ["MoMoNotch"])],
  dependencies: [.package(url: "https://github.com/migueldeicaza/SwiftTerm.git", exact: "1.99.3")],
  targets: [
    .target(name: "NotchCore"),
    .executableTarget(name: "MoMoNotch", dependencies: ["NotchCore", .product(name: "SwiftTerm", package: "SwiftTerm")]),
    .testTarget(name: "NotchCoreTests", dependencies: ["NotchCore"]),
  ],
  swiftLanguageVersions: [.v5]
)
