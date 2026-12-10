// swift-tools-version: 5.9
// 参考用依赖描述，不是 Xcode 工程本身，也不是可编的 SwiftPM 产物。
//
// 原因：Gnoix 的 PluginKit 不是 SwiftPM 包（它是 Gnoix.xcodeproj 里的
// framework target，源码在 Gnoix/PluginKit/Contract + Plugin），
// 所以这里不能把它写成 .package 依赖。真正的工程定义在 project.yml，
// PluginKit 在那里是一个 framework target，源码直接引用 ../Gnoix/PluginKit。
// Antunes 那边是 SwiftPM 包，所以 KumoneCore 可以这样写。
// 注意：KumoneAudioDSP 只是 KumoneCore 内部依赖的 target，不是 Antunes 包
// 的 product（Antunes 3.1 的 products 只有 Kumone、KumoneCore、StemKit），
// 写 .product(name: "KumoneAudioDSP") 会报 Missing package product。
import PackageDescription

let package = Package(
    name: "AntunesPlugin",
    defaultLocalization: "zh-Hans",
    platforms: [.iOS(.v16)],
    products: [
        .library(name: "AntunesPlugin", type: .dynamic, targets: ["AntunesPlugin"]),
    ],
    dependencies: [
        // 本地 checkout，路径按 README 的平级布局：
        //   <workspace>/Antunes        (branch 3.4)
        //   <workspace>/Gnoix          (PluginKit 在 Gnoix/PluginKit)
        //   <workspace>/antunes-gnoix-plugin (本脚手架)
        .package(name: "kumone", path: "../Antunes"),
    ],
    targets: [
        .target(
            name: "AntunesPlugin",
            dependencies: [
                .product(name: "KumoneCore", package: "kumone"),
                // GnoixPluginKit：见上面注释，不走 SwiftPM，在 Xcode 工程里链接。
            ],
            path: "Sources/AntunesPlugin"
        ),
    ]
)
