import SwiftUI
import GnoixPluginKit
import KumoneCore

// Antunes 根视图在宿主 tab 里的适配层。
//
// IOSMainWindow 是 KumoneCore 里公开的根视图（Features/IOSMainWindow.swift:5），
// 五个 tab、迷你播放条、歌词、横屏布局都在里面，外部只构造它就能用。
// 本层只做三件宿主相关的事，不改 Antunes 的界面逻辑：
//
// 1. 存储重定向：第一次出现时把宿主给的 dataDirectory 交给桥，
//    桥再写进 KumonePaths.overrideApplicationSupport（见 KumonePaths.patch）。
//    必须在 IOSMainWindow 触发 DownloadManager.start() / account.bootstrap()
//    之前做——所以放在 onAppear 里，且用一个静态位保证只做一次。
// 2. 主题：宿主的 accentColor 优先于 Antunes 自己的 Theme.accent。
//    IOSMainWindow 内部已经 .tint(Theme.accent)，这里只在宿主给了
//    非默认强调色时覆盖，避免两套主题打架。
// 3. 不接管 scenePhase：宿主切 tab 不会触发 .background，
//    IOSMainWindow 里的 PlaybackLifecycle 按前台语义跑即可，见 PORTING.md §4。
public struct AntunesRootView: View {

    private let context: GnoixModuleContext

    public init(context: GnoixModuleContext) {
        self.context = context
    }

    public var body: some View {
        IOSMainWindow()
            .onAppear {
                AntunesRootView.configureStorageOnce(context: context)
            }
            .tint(context.theme.accentColor)
    }

    // MARK: - Storage redirect (once per process)

    private static var storageConfigured = false

    private static func configureStorageOnce(context: GnoixModuleContext) {
        guard !storageConfigured else { return }
        storageConfigured = true
        AntunesPluginBridge.configureStorage(
            dataDirectory: context.storage.dataDirectory,
            cacheDirectory: context.storage.cacheDirectory
        )
    }
}
