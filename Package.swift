// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Estuary",
    platforms: [.macOS(.v13), .iOS(.v17), .tvOS(.v17)],
    products: [.library(name:"EstuaryKit",targets:["EstuaryKit"])],
    targets: [
        .target(name:"EstuaryKit",path:"Native",exclude:["Mac","Tests"],
                sources:["EstuaryKit"],
                resources:[.copy("Assets")]),
        .testTarget(name:"EstuaryTests",dependencies:["EstuaryKit"],path:"Native/Tests")
    ]
)
