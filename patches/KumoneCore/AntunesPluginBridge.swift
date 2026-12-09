import SwiftUI

// AntunesPluginBridge — 必须放进 KumoneCore 模块内部才能编过。
//
// 拷到 Antunes/Sources/Kumone/AntunesPluginBridge.swift。
// 拷进去之后，它与 PlayerService / AccountStore / SettingsManager /
// SettingsView / DownloadManager 在同一个模块里，可以直接用这些 internal 类型，
// 再以 public API 的形式暴露给插件 target（AntunesPlugin）。
//
// 只暴露插件真正需要的四个操作，不要把整个 PlayerService 公开化。
// 本文件引用的名字都已在 Antunes 3.1 里核对过：
//   PlayerService.shared.pause() / .checkpointPlayback()
//     （Sources/Kumone/Core/Player/PlayerServiceIOS.swift:440, 462, 2206）
//   SettingsView: internal struct（Features/Pages/SettingsView.swift:44）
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
        // 走 KumonePaths.imageCache / networkCache，仍以 Bundle.main.bundleIdentifier
        // 拼路径；要彻底重定向缓存，第二阶段再改那两处。
        _ = cacheDirectory
    }

    /// 插件设置页。SettingsView 是 internal，这里是唯一能包出它的地方。
    public static func makeSettingsView() -> AnyView {
        AnyView(SettingsView())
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

    // MARK: - Phase 2：宿主迷你播放器

    // 接 GnoixNowPlayingProviding 需要的两个值，先留接口不实现：
    //   public static var hasCurrentTrack: Bool {
    //       PlayerService.shared.currentTrack != nil
    //   }
    //   public static var currentTrackChangedPublisher: AnyPublisher<Bool, Never> {
    //       PlayerService.shared.$currentTrack.map { $0 != nil }.eraseToAnyPublisher()
    //   }
    // currentTrack / $currentTrack 在 3.1 里是 @Published private(set)，
    // 在 KumoneCore 内部可读；等 AntunesNowPlaying.swift 要接时再取消注释，
    // 并补 import Combine。
}

// MARK: - 补 Antunes 3.1 里缺的构造器
//
// AlbumDetailView / QQAlbumDetailView 只有合成的 memberwise init，
// 而它们的 private 存储属性让这个合成 init 也是 private 的，
// 于是 Navigation / Collections / QQDiscovery / Search 里的跨文件调用
// 编不过（第 6 次运行的 7 处 "initializer is inaccessible due to
// 'private' protection level"）。这里补两个 internal init，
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
