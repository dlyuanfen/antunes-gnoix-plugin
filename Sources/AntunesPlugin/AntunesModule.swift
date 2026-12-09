import SwiftUI
import GnoixPluginKit
import KumoneCore

// Antunes 在 Gnoix 里的模块本体。
//
// 只依赖 GnoixModuleContext 注入的服务，不直接摸全局单例——这是 GnoixModule
// 协议的要求，也是本模块唯一被允许的宿主交互面：
//   context.storage.dataDirectory / cacheDirectory  -> 见 AntunesRootView
//   context.logger                                  -> 记启动/卸载
//   context.preferences / theme / network           -> 第一版先透传给根视图，
//                                                      细粒度接入见 PORTING.md
//
// 注意：本文件直接调 AntunesPluginBridge，那是 patches/KumoneCore/
// AntunesPluginBridge.swift 拷进 Antunes Sources/Kumone/ 之后才存在的
// KumoneCore 公开 API。没按 README 第 2 步打补丁，编这里就会报错——
// 这是故意的：桥没接上就编过，只会得到一个设置页和生命周期都是空壳的插件。
@MainActor
public final class AntunesModule: GnoixModule {

    public static var descriptor: GnoixModuleDescriptor {
        GnoixModuleDescriptor(
            id: "antunes",
            title: "Antunes",
            iconSystemName: "music.note",
            order: 30,
            version: "1.0.1"
        )
    }

    // 后台音频是音乐模块的核心能力；largeCache 对应下载与 FLAC 缓存。
    // 注意：不要声明 localNetwork——Antunes 的音源走普通 HTTPS，
    // 不需要局域网投屏那类能力。
    public static var capabilities: Set<GnoixCapability> {
        [.backgroundAudio, .largeCache]
    }

    private var context: GnoixModuleContext?
    private var activated = false

    public init() {}

    public func makeRootView(context: GnoixModuleContext) -> AnyView {
        self.context = context
        context.logger.log("Antunes module root view created", level: .info, tag: "antunes")
        return AnyView(AntunesRootView(context: context))
    }

    public func makeSettingsView(context: GnoixModuleContext) -> AnyView? {
        // SettingsView 在 KumoneCore 里是 internal，只能经 AntunesPluginBridge
        //（patches/KumoneCore/AntunesPluginBridge.swift，拷进 Antunes 后）
        // 包出来。
        AnyView(AntunesPluginBridge.makeSettingsView())
    }

    public func moduleDidActivate() {
        activated = true
        // 只恢复前台轮询（歌词、下载进度在 IOSMainWindow 内部处理）。
        // 不要在这里重建播放器，也不要自动开始播放。
        context?.logger.log("Antunes module activated", level: .info, tag: "antunes")
    }

    public func moduleDidDeactivate() {
        activated = false
        // 切走 tab 不等于停音乐：不断播，只记一次播放进度检查点，
        // 让前台轮询停下来。暂停只留给用户/系统打断。
        AntunesPluginBridge.checkpointPlayback()
        context?.logger.log("Antunes module deactivated", level: .info, tag: "antunes")
    }

    public func moduleWillUnload() {
        AntunesPluginBridge.checkpointPlayback()
        context?.logger.log("Antunes module unloading", level: .info, tag: "antunes")
        context = nil
    }
}
