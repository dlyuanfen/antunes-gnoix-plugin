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

// MARK: - 悬浮小房子导航（插件专属，v1.0.5）
//
// 用户要求（v1.0.5，效果图已确认）：
//   * 右上角的 3 图标顶部胶囊整个去掉（滚动收起也随之取消）；
//   * 底部右下角放一个独立的悬浮小房子胶囊，和播放条对齐、
//     但和播放条分开（两个胶囊，中间留空隙）；
//   * 点小房子向上弹出图标菜单，只有图标、没有文字：
//     我的 / 主页 / 搜索 / 账号切换 / 设置；
//   * 播放条里原来的「主页 / 我的」二合一按钮拿掉（它的活
//     由菜单里的「我的」「主页」接过去），上一首 / 播放 /
//     下一首 / 播放列表四个按钮一个不少；
//   * 小房子胶囊不跟播放条显隐：首次打开、没放歌时它也在，
//     否则第一次打开没法回主页。
//
// 实现：
//   * AntunesTopNavState —— 共享状态：当前 tab、菜单开关、
//     快速切换账号弹窗。IOSMainWindow 的 selectedTab 与它
//     双向同步（见 TopNav.patch），菜单里的「我的」「主页」
//     经 select(_:) 切 tab。
//   * AntunesFloatingHomeRoot —— 挂在 IOSMainWindow 底部
//     overlay 里的根视图：点空白处关菜单，菜单在小房子上方。
//   * AntunesFloatingHomeCapsule —— 只有小房子一个图标的
//     白色玻璃胶囊；账号切换弹窗挂在它身上。
//   * AntunesFloatingHomeMenu —— 5 个图标按钮，竖排，无文字。

@MainActor
final class AntunesTopNavState: ObservableObject {

    static let shared = AntunesTopNavState()

    /// 插件打开悬浮小房子导航。桥接文件只在插件构建里存在，
    /// 所以这里恒为 true；补丁里用它当开关，读起来比硬编码清楚。
    static let topNavEnabled = true

    @Published var selectedTab: IOSTab = .library

    @Published var showAccountSwitcher = false

    /// 小房子菜单是否弹开。
    @Published var showHomeMenu = false

    func select(_ tab: IOSTab) {
        if selectedTab != tab { selectedTab = tab }
    }
}

/// 悬浮小房子根视图：菜单弹开时点空白处关闭；菜单在胶囊上方。
struct AntunesFloatingHomeRoot: View {

    @ObservedObject private var topNav = AntunesTopNavState.shared

    init() {}

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            if topNav.showHomeMenu {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { topNav.showHomeMenu = false }
            }
            VStack(alignment: .trailing, spacing: 10) {
                if topNav.showHomeMenu {
                    AntunesFloatingHomeMenu()
                }
                AntunesFloatingHomeCapsule()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
    }
}

/// 只有小房子一个图标的悬浮胶囊：点一下弹出 / 收起图标菜单。
struct AntunesFloatingHomeCapsule: View {

    @ObservedObject private var topNav = AntunesTopNavState.shared

    init() {}

    var body: some View {
        Button(action: { topNav.showHomeMenu.toggle() }) {
            Image(systemName: "house.fill")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 68, height: 48)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("导航菜单")
        .floatingHomeGlassCapsule()
        .shadow(color: .black.opacity(0.08), radius: 8, x: 0, y: 2)
        // 插件（v1.0.6）：账号弹窗向上弹（arrowEdge: .bottom），
        // 挂在屏幕底部的胶囊上、向下开会冲出屏幕底边——用户的第 3 个
        // 账号就是这样被藏在屏幕外面的。向上弹后上面地方够大，全露出来。
        .popover(isPresented: $topNav.showAccountSwitcher, attachmentAnchor: .rect(.bounds), arrowEdge: .bottom) {
            AntunesQuickAccountPopover()
        }
    }
}

/// 向上弹出的图标菜单：5 个图标按钮，竖排，没有文字。
struct AntunesFloatingHomeMenu: View {

    @Environment(\.openSearch) private var openSearch

    @Environment(\.presentSettingsSheet) private var presentSettingsSheet

    @ObservedObject private var topNav = AntunesTopNavState.shared

    init() {}

    var body: some View {
        VStack(spacing: 4) {
            menuButton(icon: "person.fill", label: "我的") {
                topNav.showHomeMenu = false
                topNav.select(.library)
            }
            menuButton(icon: "house.fill", label: "主页") {
                topNav.showHomeMenu = false
                topNav.select(.home)
            }
            menuButton(icon: "magnifyingglass", label: "搜索") {
                topNav.showHomeMenu = false
                openSearch()
            }
            menuButton(icon: "person.2.fill", label: "账号切换") {
                topNav.showHomeMenu = false
                topNav.showAccountSwitcher = true
            }
            menuButton(icon: "gearshape", label: "设置") {
                topNav.showHomeMenu = false
                presentSettingsSheet()
            }
        }
        .padding(8)
        .floatingHomeGlassCard()
        .shadow(color: .black.opacity(0.10), radius: 10, x: 0, y: 4)
    }

    private func menuButton(icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

private extension View {
    @ViewBuilder
    func floatingHomeGlassCapsule() -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular, in: Capsule())
        } else {
            self
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().stroke(.white.opacity(0.18), lineWidth: 0.5))
        }
    }

    @ViewBuilder
    func floatingHomeGlassCard() -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        } else {
            self
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(.white.opacity(0.18), lineWidth: 0.5))
        }
    }
}

// MARK: - 主页顶部歌词胶囊（v1.0.6）
//
// 用户要求：主页大标题「推荐」去掉，空出来的顶栏放一个歌词胶囊，
// 显示当前唱的这句（黑字）和下一句（灰字），跟着歌走；
// 没放歌、或这首歌没有歌词时不显示；点一下进已有的完整播放页。
//
// 数据（上游现成的，不用新造）：
//   * PlayerService.lyrics（ParsedLyrics，整首歌词，@Published，
//     PlayerServiceIOS.swift:191，bridge 在 KumoneCore 模块内可读）；
//   * PlayerService.lyricsCursor.activeIndex（当前行下标，@Published，
//     LyricsCursor，播放进度计时器每帧更新，PlayerServiceIOS.swift:164）；
//   * ParsedLyrics.lines / LyricLine.text（LyricsParser.swift）。
// 完整播放页就是 player.showNowPlaying = true 打开的 NowPlayingView
//（本来就带歌词页，IOSMainWindow.swift:209 全屏 cover），不另造播放器。

struct AntunesHomeLyricsCapsule: View {

    @ObservedObject private var player = PlayerService.shared
    @ObservedObject private var cursor = PlayerService.shared.lyricsCursor

    init() {}

    var body: some View {
        if let pair = lyricPair {
            Button(action: { player.showNowPlaying = true }) {
                VStack(spacing: 6) {
                    Text(pair.current)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(pair.next)
                        .font(.system(size: 15))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
            }
            .buttonStyle(.plain)
            .floatingHomeGlassCapsule()
            .padding(.horizontal, 18)
            .padding(.top, 8)
            .accessibilityLabel("歌词，打开正在播放")
        }
    }

    /// 当前行 + 下一行（都跳过空行，纯音乐间奏不占一行）。
    /// 缺任一条件时返回 nil，胶囊不显示。
    private var lyricPair: (current: String, next: String)? {
        guard player.currentTrack != nil,
              let lyrics = player.lyrics,
              !lyrics.lines.isEmpty else { return nil }
        let lines = lyrics.lines
        let start = cursor.activeIndex ?? 0
        guard lines.indices.contains(start) else { return nil }
        // 还没唱到第一句时（activeIndex 为 nil），从第一句开始显示。
        guard let currentIdx = lines[start...].firstIndex(where: { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty }) else { return nil }
        // 最后一句没有下一句时，第二行留空，胶囊不突然消失。
        let nextIdx = lines[(currentIdx + 1)...].firstIndex(where: { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty })
        return (lines[currentIdx].text, nextIdx.map { lines[$0].text } ?? "")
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
                // 插件（v1.0.6）：账号多了能上下滑着看（上限 320pt，约 6 个账号），
                // 再多也不会被弹窗底边裁掉；三个来源的账号全列出来，不筛选、不截断。
                ScrollView {
                    VStack(spacing: 2) {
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
                .frame(maxHeight: 320)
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
