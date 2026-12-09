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

// MARK: - 顶部导航（插件专属，v1.0.1）
//
// 用户要求：底栏导航只留「主页」「我的」，并搬到右上角那一排；
// 右上角去掉「私信」；这一排在「主页」和「我的」都显示；
// 导航比原来小一点，玻璃透明；5 秒不用自动缩成一个小球，
// 小球停在原来「设置」那个位置（最右端），小球是主页图标，
// 点一下弹出全部选项。
//
// 实现：
//   * AntunesTopNavState —— 共享状态：当前 tab、收起/展开、5 秒闲置
//     计时、快速切换账号弹窗。IOSMainWindow 的 selectedTab 与它
//     双向同步（见 patches/KumoneCore/TopNav.patch）。
//   * AntunesTopNavPill —— 顶部导航本身：展开是 5 个图标的玻璃胶囊，
//     收起是主页图标的小圆球。挂在 IOSMainWindow.customTabContent 的
//     顶部 overlay 里，只在 home/library 显示。
//   * AntunesQuickAccountPopover —— 原 IOSLibraryView 里快速切换账号
//     的弹窗内容，原样搬过来（IOSLibraryView 里的那份已不再用，
//     它的工具条由补丁关掉）。

@MainActor
public final class AntunesTopNavState: ObservableObject {

    public static let shared = AntunesTopNavState()

    /// 插件打开顶部导航。桥接文件只在插件构建里存在，
    /// 所以这里恒为 true；补丁里用它当开关，读起来比硬编码清楚。
    public static let topNavEnabled = true

    /// 5 秒不用就收起。
    public static let idleCollapseDelay: TimeInterval = 5

    @Published public var selectedTab: IOSTab = .library

    @Published public var isCollapsed = false

    @Published public var showAccountSwitcher = false

    private var idleTask: Task<Void, Never>?

    /// 任何一次对导航的操作都调它：展开并重起 5 秒计时。
    public func noteInteraction() {
        idleTask?.cancel()
        if isCollapsed {
            withAnimation(.spring(duration: 0.35)) { isCollapsed = false }
        }
        idleTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(Self.idleCollapseDelay))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(duration: 0.35)) { isCollapsed = true }
        }
    }

    public func select(_ tab: IOSTab) {
        if selectedTab != tab { selectedTab = tab }
        noteInteraction()
    }

    public func expand() {
        noteInteraction()
    }
}

public struct AntunesTopNavPill: View {

    @Environment(\.openSearch) private var openSearch

    @Environment(\.presentSettingsSheet) private var presentSettingsSheet

    @ObservedObject private var topNav = AntunesTopNavState.shared

    public init() {}

    public var body: some View {
        ZStack(alignment: .trailing) {
            if topNav.isCollapsed {
                orb
                    .transition(.scale(scale: 0.5, anchor: .trailing).combined(with: .opacity))
            } else {
                pill
                    .transition(.scale(scale: 0.6, anchor: .trailing).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.35), value: topNav.isCollapsed)
        .onAppear { topNav.noteInteraction() }
        .onChange(of: topNav.selectedTab) { _ in topNav.noteInteraction() }
        .shadow(color: .black.opacity(0.12), radius: 8, x: 0, y: 2)
    }

    private var pill: some View {
        HStack(spacing: 6) {
            navButton(icon: "person.2", label: "快速切换账号") {
                topNav.showAccountSwitcher = true
                topNav.noteInteraction()
            }
            .popover(isPresented: $topNav.showAccountSwitcher, attachmentAnchor: .rect(.bounds), arrowEdge: .top) {
                AntunesQuickAccountPopover()
            }

            tabButton(tab: .home, icon: "house")
            tabButton(tab: .library, icon: "person")

            navButton(icon: "magnifyingglass", label: "搜索音乐") {
                openSearch()
                topNav.noteInteraction()
            }

            navButton(icon: "gearshape", label: "设置") {
                presentSettingsSheet()
                topNav.noteInteraction()
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .topNavGlassCapsule()
    }

    private var orb: some View {
        Button {
            topNav.expand()
        } label: {
            Image(systemName: "house.fill")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 40, height: 40)
        }
        .buttonStyle(.plain)
        .topNavGlassCircle()
        .accessibilityLabel("打开导航")
    }

    private func tabButton(tab: IOSTab, icon: String) -> some View {
        let active = topNav.selectedTab == tab
        return Button {
            topNav.select(tab)
        } label: {
            Image(systemName: active ? icon + ".fill" : icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 30, height: 30)
                .background(active ? Theme.accent.opacity(0.16) : Color.clear, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab == .home ? "主页" : "我的")
    }

    private func navButton(icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 30, height: 30)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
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
                .overlay(Capsule().stroke(.white.opacity(0.25), lineWidth: 0.5))
        }
    }

    @ViewBuilder
    func topNavGlassCircle() -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular, in: Circle())
        } else {
            self
                .background(.ultraThinMaterial, in: Circle())
                .overlay(Circle().stroke(.white.opacity(0.25), lineWidth: 0.5))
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

public struct AntunesQuickAccountPopover: View {

    public init() {}

    public var body: some View {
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
