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
// 2. 主题：不覆盖。保留 Antunes 上游自己的配色（IOSMainWindow 内部
//    已 .tint(Theme.accent)），宿主强调色不介入。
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
        // 不套宿主 tint：1.2.0 按上游原样保留 Antunes 自己的配色
        //（IOSMainWindow 内部已 .tint(Theme.accent)）。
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
