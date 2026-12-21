import SwiftUI

// AntunesPluginBridge — 必须放进 KumoneCore 模块内部才能编过。
//
// 拷到 Antunes/Sources/Kumone/AntunesPluginBridge.swift。
// 拷进去之后，它与 PlayerService / SettingsView / KumonePaths
// 在同一个模块里，可以直接用这些 internal 类型，
// 再以 public API 的形式暴露给插件 target（AntunesPlugin）。
//
// 只暴露插件真正需要的四个操作，不要把整个 PlayerService 公开化。
// 本文件引用的名字都已在 Antunes 3.6 里核对过：
//   PlayerService.shared.pause() / .checkpointPlayback()
//     （Sources/Kumone/Core/Player/PlayerServiceIOS.swift:551, 2913）
//   SettingsSheet: internal struct（Features/Pages/SettingsView.swift，
//     Antunes 4.6 起设置入口；SettingsView 已改为带 category/searchTarget
//     参数的 fileprivate 分类页，不能再直接构造）
//   KumonePaths.overrideApplicationSupport —— 见 KumonePaths.patch，
//     没打那个补丁时下面 configureStorage() 里的赋值编不过。

@MainActor
public enum AntunesPluginBridge {

    /// 宿主给的插件专属目录。由 AntunesRootView 在首帧前调一次。
    /// 注意时序：KumonePaths 是在各 store 的 static let 初始化时读的，
    /// 所以必须在 IOSMainWindow 触发 DownloadManager.start() /
    /// account.bootstrap() 之前设好；设晚了，本次启动的 store 还是旧目录。
    public static func configureStorage(dataDirectory: URL, cacheDirectory: URL) {
        KumonePaths.overrideApplicationSupport = dataDirectory
        // cacheDirectory 目前只记下来备查：Kumone 的图片/网络缓存
        // 走 KumonePaths.imageCache / networkCache，仍以专属子目录拼路径，
        // 不与宿主冲突，不重定向。
        _ = cacheDirectory
    }

    /// 插件设置页。SettingsSheet 是 internal，这里是唯一能包出它的地方。
    /// 与上游 IOSMainWindow 弹设置抽屉用的是同一个入口
    /// （分类首页 + 搜索跳转，内部 NavigationStack 自带）。
    public static func makeSettingsView() -> AnyView {
        AnyView(SettingsSheet())
    }

    /// 记一次播放进度检查点（切走 tab / 卸载时调）。不断播。
    public static func checkpointPlayback() {
        PlayerService.shared.checkpointPlayback()
    }

    /// 暂停播放。只留给用户操作 / 系统音频打断，不要在
    /// moduleDidDeactivate() 里调——切走 tab 不是停播的理由。
    public static func pausePlayback() {
        PlayerService.shared.pause()
    }
}

// MARK: - 补 Antunes 里缺的构造器
//
// AlbumDetailView / QQAlbumDetailView 只有合成的 memberwise init，
// 而它们的 private 存储属性让这个合成 init 也是 private 的，
// 于是 Navigation / Collections / QQDiscovery / Search 里的跨文件调用
// 在插件构建里编不过。这里补两个 internal init，
// 其余属性都有默认值或 wrapper 默认值，不用逐个赋值。
// 注意：init 写在 extension 里，不改上游文件，CI 拷桥接文件时自动带上。

extension AlbumDetailView {
    init(albumID: Int) {
        self.albumID = albumID
    }
}

extension QQAlbumDetailView {
    init(album: QQMusicAuth.AlbumSummary) {
        self.album = album
    }
}
