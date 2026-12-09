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

// MARK: - 顶部导航（插件专属，v1.0.2）
//
// 用户要求（v1.0.2）：
//   * 顶部胶囊不再 5 秒自动收起（小球取消），一直展开；
//   * 主页 / 我的 从顶部胶囊拿掉，恢复成账号、搜索、设置 3 个图标
//     （私信按用户之前的要求仍不放回来）；
//   * 主页 / 我的 二合一成一个按钮，放到播放条最右端（原来播放列表的
//     位置往后一位，4 个播放按钮整体前移，播放列表按钮保留）；
//     按一下去主页，再按一下回我的，图标按目标自动切换；
//   * 图标再大一点：顶部 22pt，播放条里的二合一按钮 22pt。
//
//   * 滚动收起（v1.0.3）：向上滑时顶部胶囊自动收起，只留一个搜索
//     入口（小圆玻璃钮，更淡）；滑回顶部恢复 3 个图标。收起态点搜索
//     和原来一样进搜索（同一个 openSearch 入口）。
//
// 实现：
//   * AntunesTopNavState —— 共享状态：当前 tab、快速切换账号弹窗。
//     IOSMainWindow 的 selectedTab 与它双向同步（见 TopNav.patch）。
//     toggleHomeLibrary() 在主页/我的之间切换。
//   * AntunesTopNavPill —— 顶部导航本身：3 个图标的玻璃胶囊。
//     挂在 IOSMainWindow.customTabContent 的顶部 overlay 里，
//     只在 home/library 显示。向上滑收起时只留搜索（小圆钮），
//     收起/展开由 AntunesTopNavState.isScrolledUp 驱动，
//     偏移由 AntunesScrollOffsetReporter 上报。
//   * 播放条里的二合一按钮由 MiniPlayer.patch 加在 IOSMiniPlayerBar
//     里，读同一个 AntunesTopNavState。

@MainActor
final class AntunesTopNavState: ObservableObject {

    static let shared = AntunesTopNavState()

    /// 插件打开顶部导航。桥接文件只在插件构建里存在，
    /// 所以这里恒为 true；补丁里用它当开关，读起来比硬编码清楚。
    static let topNavEnabled = true

    @Published var selectedTab: IOSTab = .library

    @Published var showAccountSwitcher = false

    /// 列表向上滚动时顶部导航收起：只留搜索入口（v1.0.3）。
    @Published var isScrolledUp = false

    /// 滚动偏移的静止基线：第一次上报时记下，之后只看相对位移。
    /// 不随 tab 切换重置——切走再回来时列表位置还在，基线不变才准。
    private var scrollRestOffset: CGFloat?

    func select(_ tab: IOSTab) {
        if selectedTab != tab { selectedTab = tab }
    }

    /// 主页 / 我的 二合一切换：按一下换过去，再按一下换回来。
    func toggleHomeLibrary() {
        select(selectedTab == .home ? .library : .home)
    }

    /// 内容相对基线上移超过 32pt 收起，回到 8pt 以内再展开。
    /// 忽略无上报者时的默认值（.greatestFiniteMagnitude）。
    func updateScrollOffset(_ minY: CGFloat) {
        guard minY.isFinite, abs(minY) < 10000 else { return }
        if scrollRestOffset == nil { scrollRestOffset = minY }
        let rest = scrollRestOffset ?? minY
        let scrolled = rest - minY
        if scrolled > 32 {
            if !isScrolledUp { isScrolledUp = true }
        } else if scrolled < 8 {
            if isScrolledUp { isScrolledUp = false }
        }
    }
}

struct AntunesTopNavPill: View {

    @Environment(\.openSearch) private var openSearch

    @Environment(\.presentSettingsSheet) private var presentSettingsSheet

    @ObservedObject private var topNav = AntunesTopNavState.shared

    init() {}

    var body: some View {
        Group {
            if topNav.isScrolledUp {
                // 收起态：只留搜索入口，小圆玻璃钮，比整条胶囊更淡。
                // 点它和整条胶囊里的搜索按钮走同一个 openSearch()。
                Button(action: { openSearch() }) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("搜索音乐")
                .topNavGlassCircle()
                .shadow(color: .black.opacity(0.06), radius: 6, x: 0, y: 2)
                .opacity(0.5)
            } else {
                HStack(spacing: 8) {
                    navButton(icon: "person.2", label: "快速切换账号") {
                        topNav.showAccountSwitcher = true
                    }
                    .popover(isPresented: $topNav.showAccountSwitcher, attachmentAnchor: .rect(.bounds), arrowEdge: .top) {
                        AntunesQuickAccountPopover()
                    }

                    navButton(icon: "magnifyingglass", label: "搜索音乐") {
                        openSearch()
                    }

                    navButton(icon: "gearshape", label: "设置") {
                        presentSettingsSheet()
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .topNavGlassCapsule()
                .shadow(color: .black.opacity(0.08), radius: 8, x: 0, y: 2)
                .opacity(0.85)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: topNav.isScrolledUp)
    }

    private func navButton(icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 40, height: 40)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// 滚动偏移上报：列表顶部在 "AntunesScrollSpace" 里的 minY。
/// 多个上报者同时存在时取最小值（滚得最远的那一栏说了算）；
/// 没有上报者时是默认值 .greatestFiniteMagnitude，由
/// updateScrollOffset(_:) 忽略掉。
struct AntunesScrollOffsetKey: PreferenceKey {
    static var defaultValue: CGFloat = .greatestFiniteMagnitude
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = min(value, nextValue())
    }
}

/// 放在纵向 ScrollView / List 内容的最顶部（0 高），上报内容顶部
/// 在 "AntunesScrollSpace" 坐标系里的 minY；内容上滑时变小。
/// 只在自己所属的 tab 选中时挂载，避免藏起来的页面（切走后不卸载，
/// 只是 opacity 0）用旧偏移干扰当前页。
struct AntunesScrollOffsetReporter: View {
    let tab: IOSTab

    @ObservedObject private var topNav = AntunesTopNavState.shared

    var body: some View {
        if topNav.selectedTab == tab {
            GeometryReader { proxy in
                Color.clear.preference(
                    key: AntunesScrollOffsetKey.self,
                    value: proxy.frame(in: .named("AntunesScrollSpace")).minY
                )
            }
            .frame(height: 0)
        }
    }
}

private extension View {
    @ViewBuilder
    func topNavGlassCapsule() -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular, in: Capsule())
        } else {
            self
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().stroke(.white.opacity(0.18), lineWidth: 0.5))
        }
    }

    @ViewBuilder
    func topNavGlassCircle() -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular, in: Circle())
        } else {
            self
                .background(.ultraThinMaterial, in: Circle())
                .overlay(Circle().stroke(.white.opacity(0.15), lineWidth: 0.5))
        }
    }
}

// MARK: - 快速切换账号弹窗（从 IOSLibraryView 原样搬过来）

private struct AntunesQuickAccountItem: Identifiable {
    let id: String
    let nickname: String
    let platformLabel: String
    let avatarURL: URL?
    let isActive: Bool
    let onSelect: () -> Void
}

struct AntunesQuickAccountPopover: View {

    init() {}

    var body: some View {
        let content = VStack(spacing: 2) {
            if quickAccountItems.isEmpty {
                Text("暂无已登录账号")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            } else {
                ForEach(quickAccountItems) { item in
                    Button(action: item.onSelect) {
                        HStack(spacing: 10) {
                            if let avatarURL = item.avatarURL {
                                CachedAsyncImage(url: avatarURL, animated: false)
                                    .frame(width: 30, height: 30)
                                    .clipShape(Circle())
                            } else {
                                Image(systemName: "person.crop.circle.fill")
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 30, height: 30)
                                    .foregroundStyle(.secondary)
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.nickname)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Text(item.platformLabel)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }

                            Spacer(minLength: 4)

                            if item.isActive {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(Theme.accent)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 9)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(6)
        .frame(width: 244)

        if #available(iOS 16.4, *) {
            content.presentationCompactAdaptation(.popover)
        } else {
            content
        }
    }

    private var quickAccountItems: [AntunesQuickAccountItem] {
        let account = AccountStore.shared
        let qqAuth = QQMusicAuth.shared
        let extraAuth = ExtraPlatformAuthStore.shared

        var items: [AntunesQuickAccountItem] = []

        for saved in account.savedAccounts {
            let isActive = account.hasAuthCookie && account.authenticatedAccountID == saved.id
            items.append(AntunesQuickAccountItem(
                id: "ne:\(saved.id)",
                nickname: saved.nickname.isEmpty ? "网易云账号" : saved.nickname,
                platformLabel: "网易云",
                avatarURL: saved.avatarUrl?.resizedImageURL(80),
                isActive: isActive,
                onSelect: {
                    AntunesTopNavState.shared.showAccountSwitcher = false
                    guard !isActive else { return }
                    Task {
                        do {
                            try await account.switchSavedAccount(saved.id)
                        } catch {
                            ToastCenter.shared.show("切换失败：\(error.localizedDescription)")
                        }
                    }
                }
            ))
        }

        for saved in qqAuth.savedAccounts {
            let isActive = !account.hasAuthCookie && qqAuth.isLoggedIn && qqAuth.uin == saved.id
            items.append(AntunesQuickAccountItem(
                id: "qq:\(saved.id)",
                nickname: saved.nickname.isEmpty ? "QQ音乐用户" : saved.nickname,
                platformLabel: "QQ 音乐",
                avatarURL: URL(string: saved.avatarURL),
                isActive: isActive,
                onSelect: {
                    AntunesTopNavState.shared.showAccountSwitcher = false
                    guard !isActive else { return }
                    Task {
                        do {
                            try await qqAuth.switchAccount(saved.id)
                            await qqAuth.refreshLibrary()
                            ToastCenter.shared.show("已切换至 QQ 音乐")
                        } catch {
                            ToastCenter.shared.show("切换失败：\(error.localizedDescription)")
                        }
                    }
                }
            ))
        }

        for saved in extraAuth.savedAccounts {
            let isActive = !account.hasAuthCookie && !qqAuth.isLoggedIn && extraAuth.isLoggedIn && extraAuth.activeAccountID == saved.id
            items.append(AntunesQuickAccountItem(
                id: "ex:\(saved.id)",
                nickname: saved.nickname.isEmpty ? "\(saved.platform.displayName)用户" : saved.nickname,
                platformLabel: saved.platform.displayName,
                avatarURL: URL(string: saved.avatarURL),
                isActive: isActive,
                onSelect: {
                    AntunesTopNavState.shared.showAccountSwitcher = false
                    guard !isActive else { return }
                    Task {
                        do {
                            try await extraAuth.switchAccount(saved.id)
                            ToastCenter.shared.show("已切换至 \(saved.platform.displayName)")
                        } catch {
                            ToastCenter.shared.show("切换失败：\(error.localizedDescription)")
                        }
                    }
                }
            ))
        }

        return items.sorted { lhs, rhs in
            if lhs.isActive != rhs.isActive { return lhs.isActive }
            return false
        }
    }
}
