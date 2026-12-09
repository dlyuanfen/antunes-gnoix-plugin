# Antunes → Gnoix 移植清单

依据：Antunes 3.1 源码（`/tmp/Antunes`，2026-12-09 拉取）、Gnoix `main`
的 `PluginKit/Contract`（`GnoixModule` / `GnoixModuleContext` /
`GnoixModuleRegistrar` / `GnoixHostRouting` / `GnoixPluginManifest` /
`GnoixPluginEntryPoint`）、以及官方 `MusicPlugin.gnoixplugin` v1.3.35 的
`manifest.json`、`Info.plist` 与二进制符号表。

## 1. 插件契约（已核对）

| 项 | 值 |
| --- | --- |
| 插件包 | zip，改名 `.gnoixplugin` |
| 清单 | `manifest.json`：`id` / `name` / `version` / `apiVersion: 1` / `entryClass` / `binaryPath` / `updateURL?` |
| 二进制 | `*.framework/*.swiftmodule` + Mach-O arm64 动态库，iOS 16.0+，仅真机 |
| 入口 | `@objc(<entryClass>)` 的 NSObject 子类，实现 `GnoixPluginEntryPoint`（当前 main 里是空协议，标记作用），并暴露无参 `static func register()` |
| 注册 | 实现 `GnoixModuleRegistrar`：`static registrationOrder` + `register(routing: GnoixHostRouting)`，调 `ModuleRegistry.shared.register(RegisteredModule(descriptor:capabilities:makeModule:))` |
| 模块 | 实现 `GnoixModule`（`@MainActor`）：`descriptor`、`capabilities`、`makeRootView(context:)`、`makeSettingsView(context:)?`、`moduleDidActivate()`、`moduleDidDeactivate()`、`moduleWillUnload()` |
| 上下文 | `GnoixModuleContext` 只给 5 样东西：`preferences`、`theme`、`storage`（`dataDirectory` / `cacheDirectory`）、`network`、`logger`。没有音频会话、后台任务、安全存储的直接入口 |

本脚手架的 id 是 `antunes`（不要用 `music`：宿主内置音乐模块的 id 就是
`music`，`GnoixBuiltinModuleID.music = "music"`，manifest 注释说 id 冲突时
插件优先——用 `music` 等于直接替换官方音乐插件）。

## 2. Antunes 模块地图：留 / 删 / 改

实测结构（3.1）：

```
Sources/                 5.5M，273 个 Swift 文件
├── Kumone/              # KumoneCore，3.6M Core + 1.4M Features
│   ├── Core/API/        # MusicAPI / MusicClient / Providers / RequestCrypto
│   ├── Core/Player/     # PlayerServiceIOS / FLAC* / CustomSource(LX) /
│   │                    #   KugouAudioSourceProvider / Kuwo* / AudioOutputController
│   ├── Core/Storage/    # SettingsManager / AccountStore / DownloadManager /
│   │                    #   ExtraPlatformAuthStore / KumonePaths / KumoneDirectories
│   ├── Core/CarPlay/    # 删（宿主没有 CarPlay 场景入口）
│   ├── Core/Sync/       # 评估后删：iCloud 同步与宿主沙盒冲突风险高
│   ├── Features/        # Home / Explore / Pages / Detail / Player
│   │                    #   IOSMainWindow.swift（public，可直接复用）
│   │                    #   SettingsView.swift（internal，见 §3）
│   └── DesignSystem/    # Theme，留
├── KumoneAudioDSP/      # C11，留（SwiftUI 与实时音频 tap 之间的无锁参数交换）
├── KumoneObjC/          # macOS only，删
└── StemKit/             # macOS only（MLX），删
ios/KumoneIOS/           # KumoneIOSApp.swift（@main + CarPlay delegate），删
ios/KumoneIOSPackage/    # 只有 @_exported import KumoneCore 的薄壳，参考用
android/                 # 1.9M，整个不要；app.js/app.css 只在 Android assets 里
```

### 留：直接复用

- `IOSMainWindow`（`public struct`，`Features/IOSMainWindow.swift:5`）：
  首页 / 精选 / FM / 搜索 / 资料库五 tab、迷你播放条、歌词、横屏布局都在里面。
  它内部用 `PlayerService.shared` / `AccountStore.shared` /
  `QQMusicAuth.shared` / `SettingsManager.shared`，并在首帧后
  `await DownloadManager.shared.start()` + `await account.bootstrap()`——
  这些都在 `KumoneCore` 模块内部，外部只构造 `IOSMainWindow()` 就能用，
  不需要把单例一个个公开。
- `Core/API/Providers` + `Core/Player/CustomSource`：五平台解析与 LX Music 2.0
  自定义音源脚本运行时，是移植价值最高的部分。
- `FLACFilePlayer` / `FLACParser` / `FLACStreamSession`：无损按帧播放。
- `KumoneAudioDSP`：C target，iOS 16 可用。

### 删：宿主里没有对应物

- `KumoneApp.swift`（macOS `App` + `AppDelegate` + 菜单栏播放器 + Dock 菜单）。
- `KumoneIOSApp.swift` 的 `@main`、`DownloadAppDelegate`（后台 URLSession
  的 `handleEventsForBackgroundURLSession`——插件没有自己的 AppDelegate，
  后台下载要降级为前台下载或走宿主给的后台能力，见 §5）、CarPlay delegate。
- `Features/Player/DesktopLyrics.swift`、`MenuBarPlayer.swift`、`MenuBarIcon.swift`：
  桌面歌词 / 菜单栏在 iOS 宿主里不存在。注意它们和 `IOSMainWindow` 在同一个
  target 里：最省事的做法不是删文件，而是用 `#if os(macOS)` / 目标成员关系
  把它们排除在 iOS framework target 之外；如果 `KumoneCore` 的 iOS 构建
  本来就排除了它们，直接复用即可，编不过时再按报错逐个排除。
- `Core/CarPlay`、`Core/Sync`（iCloud 同步）、`StemKit`、`KumoneObjC`、Sparkle。

### 改：必须动手的三处

#### §3 桥接补丁（`patches/KumoneCore/`）

`PlayerService`、`AccountStore`、`SettingsManager`、`SettingsView` 都是
`internal`，插件 target（另一个模块）调不到。不要把它们全改成 `public`——
改动面太大。正确做法是在 `KumoneCore` 内部放一个公开桥：

- `patches/KumoneCore/AntunesPluginBridge.swift`：拷进
  `Antunes/Sources/Kumone/`，它与 `PlayerService` 等在同一个模块内，
  可以调 `PlayerService.shared.pause()` / `.checkpointPlayback()`、
  `DownloadManager.shared.start()`，并把 `SettingsView`（internal）包成
  `public func makeAntunesSettingsView() -> AnyView`。
- `patches/KumoneCore/KumonePaths.patch`：`KumonePaths.applicationSupport`
  现在硬编码 `Library/Application Support/Kumone`，
  `KumoneDirectories` 同理。补丁加一个 `static var overrideApplicationSupport: URL?`，
  有值时优先用宿主给的 `context.storage.dataDirectory`。不改这处，
  插件数据会写到宿主 App 的 `Application Support/Kumone`，卸载插件时
  残留、且与宿主的存储统计（`currentUsageBytes` / `clearCache`）对不上。
  `UserDefaults.standard` 的设置键（`SettingsManager` 大量使用）暂时不动：
  宿主没有给每个插件独立的 `UserDefaults` suite，第一版先接受与宿主共享
  `standard`，并在设置页里注明；要隔离的话再把 `SettingsManager` 的
  `UserDefaults.standard` 换成 `UserDefaults(suiteName: "antunes")`，那是
  第二阶段的活。

#### §4 音频与后台

- 能力声明：`capabilities = [.backgroundAudio, .largeCache]`。
  `GnoixCapability` 只有 `jit` / `backgroundAudio` / `localNetwork` /
  `largeCache` 四种，音乐模块对应的是 `backgroundAudio`。
- `moduleDidActivate()`：恢复轮询（歌词、下载进度）；不要在这里重建播放器。
- `moduleDidDeactivate()`：**不要停播**。宿主切走 tab 不等于用户想停音乐；
  只停掉前台轮询、记一次 `checkpointPlayback()`。`PlayerService.pause()`
  只留给宿主的迷你播放器 / 系统打断去调。
- `moduleWillUnload()`：`checkpointPlayback()` + 停掉 `DownloadManager` 的
  前台任务。后台下载（`BackgroundDownloadTransport`）依赖 AppDelegate 的
  后台 URLSession 回调，插件没有 AppDelegate，第一版先只保留前台下载，
  在设置页里写清楚。
- `Info.plist` 必须保留 `UIBackgroundModes: audio`（见 `Resources/Info.plist`），
  否则切后台就停。

#### §5 宿主迷你播放器

宿主通过 `GnoixNowPlayingProviding`（`hasTrack` / `trackChangedPublisher` /
`makeMiniPlayerView()` / `makeFullPlayerPresenter()`）渲染迷你播放器，
而不认识 `PlayerService`。`Sources/AntunesPlugin/AntunesNowPlaying.swift`
里给了适配器的骨架，但 `PlayerService` 是 internal，所以真正的
`hasTrack` / 曲目变化 publisher 必须由 `AntunesPluginBridge` 在
`KumoneCore` 内部接出来（`PlayerService.shared.$currentTrack` /
`.$isPlaying`）。第一版可以先不接：`ModuleRegistry.nowPlaying` 留空，
宿主就不显示迷你播放器，音乐只在插件 tab 内播；接上是第二阶段。

## 3. 构建与打包

1. macOS + Xcode 26+（Antunes 要求 Xcode 26+，插件的 `Info.plist` 是按
   官方插件的 Xcode 27.2 / iOS 27.2 SDK 写的；低版本 Xcode 可能要下调
   相关字段，功能不受影响）。GitHub Actions 用 `macos-26` + Xcode 27.2。
2. 工程不用手动建：`project.yml`（XcodeGen）定义了两个 target——
   `GnoixPluginKit`（源码直接引用 `../Gnoix/PluginKit/Contract` +
   `../Gnoix/PluginKit/Plugin`，`BUILD_LIBRARY_FOR_DISTRIBUTION=YES`）
   和 `AntunesPlugin`（依赖 `GnoixPluginKit` + SwiftPM 本地包
   `KumoneCore` / `KumoneAudioDSP`）。跑 `./scripts/generate-xcodeproj.sh`
   就生成 `AntunesPlugin.xcodeproj`。不要用 SwiftPM 动态库直接当插件：
   Gnoix 加载的是 `.framework` + `Info.plist` 的组合。
3. `scripts/build-plugin.sh`：生成工程 → `xcodebuild -sdk iphoneos
   -destination generic/platform=iOS` 编 arm64（未签名）→
   `scripts/package-plugin.sh` 把 `AntunesPlugin.framework` +
   `manifest.json` 打成 zip，改名 `Antunes.gnoixplugin`。
   GitHub Actions（`.github/workflows/build-plugin.yml`）做的就是同一套，
   只是前置的拉源码、打补丁也在工作流里。
4. `scripts/validate-plugin.sh`：校验 manifest 字段与 `Info.plist` 的
   `GnoixPluginID` / `GnoixPluginEntryClass` / `GnoixPluginAPIVersion` 一致、
   二进制是 arm64 Mach-O、含 `AntunesPluginEntry` 符号。

## 4. 已知阻塞点（编之前先确认）

1. **Gnoix 插件加载器的真实入口调用方式不在公开的 `PluginKit` 里**：
   `PluginKit/Plugin/GnoixPluginEntryPoint.swift` 在 main 上是个空协议，
   加载逻辑在宿主 `Gnoix/PluginHost/`。本脚手架的入口形态是反推官方插件
   二进制符号得到的（`GnoixMusicPluginEntry.register()` 无参静态方法 +
   `MusicModuleRegistrar` 实现 `GnoixModuleRegistrar`），大概率是对的，
   但必须在真机上以官方插件为对照验证一次：把入口改名、看宿主日志是否
   报 `loaded(moduleID:name:)`。
2. **`IOSMainWindow` 对 `scenePhase` 的依赖**：它在宿主 tab 里仍能收到
   `scenePhase`，但宿主切 tab 不会触发 `.background`，所以它的
   `PlaybackLifecycle()` 与前台刷新逻辑要按 §4 的语义复核一遍。
3. **汽水音乐的验证资源**：`Sources/Kumone/Resources/QishuiVerificationAssets`
   要作为 `KumoneCore` 的 resource 一起编进 framework，漏了会导致
   汽水登录验证码加载失败。
4. **签名**：插件 framework 与宿主 App 的签名主体要一致才能被宿主
   `dlopen`（自签 / 侧载场景下用同一证书签）。
