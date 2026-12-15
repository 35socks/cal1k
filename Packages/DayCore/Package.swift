// swift-tools-version:5.9
import PackageDescription

// DayCore holds everything the app and the widget extension share:
// plain value types, the scheduling engine (recurrence, exceptions,
// college-day rules, visibility), formatting helpers, deep links and the
// App Group snapshot store. It has no SwiftData dependency so it can be
// unit-tested with `swift test` on any Mac.
let package = Package(
    name: "DayCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "DayCore", targets: ["DayCore"]),
    ],
    targets: [
        .target(name: "DayCore"),
        .testTarget(name: "DayCoreTests", dependencies: ["DayCore"]),
    ]
)
