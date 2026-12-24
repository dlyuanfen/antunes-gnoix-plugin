import Foundation
import GnoixPluginKit

// 插件入口：宿主按 manifest.json 的 entryClass 用 ObjC 运行时找这个类。
//
// 形态是反推官方 MusicPlugin v1.3.35 二进制符号得到的（见 PORTING.md §4.1）：
//   - 类名必须是 @objc 可见名，且与 manifest / Info.plist 的 entryClass 一致；
//   - 有一个无参 static func register()；
//   - 真正的登记逻辑在 AntunesModuleRegistrar 里。
// GnoixPluginEntryPoint 在当前 PluginKit main 上是个空协议（标记作用），
// 所以这里只做 conform，不依赖它提供任何方法。
@objc(AntunesPluginEntry)
@MainActor
public final class AntunesPluginEntry: NSObject, GnoixPluginEntryPoint {

    /// 宿主加载 framework 后调用。只做登记，不建视图、不启动播放器、
    /// 不碰网络——重活都等宿主第一次要 tab 内容时再由 ModuleRegistry 懒加载。
    @objc public static func register() {
        AntunesModuleRegistrar.registerModule()
    }
}

// retrigger 2026-12-24
// retrigger plugin build 2026-12-24 17:42
// retrigger plugin build 2026-12-24 18:40
