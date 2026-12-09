# Antunes → Gnoix 插件

把 [Anyu1014/Antunes](https://github.com/Anyu1014/Antunes)（3.1 分支）做成可导入 Gnoix 的
`.gnoixplugin`。

## 成品怎么来（先看这段）

**实话先说：成品的二进制不在这个仓库里，也没法在这里编出来。**
这台机器是 Linux，没有 Xcode、没有 Swift、没有 iOS SDK，iOS 的 arm64 framework
只能在 macOS 上编。我认为最好的成品形态，是让成品在 GitHub 的 macOS runner
上自动编出来——你点一下，就能下载到 `.gnoixplugin`，不用自己装 Xcode、不用
手动建工程、不用猜哪一步漏了。

### 推荐：一键构建（不用 Mac）

1. 把本仓库推到你自己的 GitHub 仓库（公开或私有都行）。
2. 打开仓库的 **Actions** 页，点 **Build Antunes plugin → Run workflow**。
3. 跑完后在 **Artifacts** 里下载 `Antunes.gnoixplugin`，导入 Gnoix
   （设置 → 插件管理，或放进 `Documents/Plugins`）。

工作流（`.github/workflows/build-plugin.yml`）每次都会：拉 Antunes 3.1 和
Gnoix main → 把桥接文件拷进 Antunes、打存储补丁 → 用 XcodeGen 生成工程 →
`xcodebuild` 编 arm64 framework（未签名，侧载时由侧载工具重签）→ 打包并
校验 → 上传产物。跑一次大约十几分钟，具体看 runner。

### 备选：在 Mac 本机编

```sh
# 1. 准备源码（与本仓库平级放两个仓库）
git clone --branch 3.1 https://github.com/Anyu1014/Antunes.git
git clone https://github.com/oilycn/Gnoix.git

# 2. 把桥接文件拷进 Antunes（见 PORTING.md §3）
cp patches/KumoneCore/AntunesPluginBridge.swift Antunes/Sources/Kumone/
cd Antunes && git apply ../antunes-gnoix-plugin/patches/KumoneCore/KumonePaths.patch && cd ..

# 3. 一键编 + 打包（脚本里会装 XcodeGen、生成工程、编、打包、校验）
cd antunes-gnoix-plugin && ./scripts/build-plugin.sh
```

产物 `build/Antunes.gnoixplugin` 就是一个 zip：`manifest.json` +
`AntunesPlugin.framework/AntunesPlugin`。

## 为什么这样设计

- Antunes 的 iOS 核心已经是库：`Sources/Kumone` = `KumoneCore`（SwiftPM
  `.library(name: "KumoneCore")`，iOS 16.0），273 个 Swift 文件，`Sources` 5.5M。
- iOS 壳很薄：`ios/KumoneIOSPackage/Sources/KumoneIOSFeature/KumoneIOSFeature.swift`
  只有一行 `@_exported import KumoneCore`；`ios/KumoneIOS/KumoneIOSApp.swift`
  的 `@main` 只是 `WindowGroup { IOSMainWindow() }`。
- `app.js` / `app.css` 只在 `android/app/src/main/assets/`，iOS 端是原生 SwiftUI，
  移植时不用管 JS 桥。
- 官方 `MusicPlugin.gnoixplugin`（v1.3.35，`apiVersion: 1`，入口
  `GnoixMusicPlugin`）的符号表证实了插件形态：入口类是 `@objc` 的 NSObject 子类，
  带一个无参 `static func register()`；另有一个实现 `GnoixModuleRegistrar`
 （`registrationOrder` + `register(routing: GnoixHostRouting)`）的类型负责向
  `ModuleRegistry` 登记模块。本仓库照这个形态写。

## 目录

```
antunes-gnoix-plugin/
├── README.md                  # 本文件
├── PORTING.md                 # 详细移植清单：留 / 删 / 改，含已知阻塞点
├── manifest.json              # 插件清单（id: antunes，别用 music，会撞官方插件）
├── project.yml                # XcodeGen 工程定义（成品工程就从这里生成）
├── Package.swift              # 参考用依赖描述（PluginKit 不走 SwiftPM，见文件内注释）
├── .github/workflows/build-plugin.yml   # 一键构建：macOS runner 上出成品
├── Sources/AntunesPlugin/
│   ├── AntunesPluginEntry.swift      # @objc 入口类
│   ├── AntunesModuleRegistrar.swift  # GnoixModuleRegistrar
│   ├── AntunesModule.swift           # GnoixModule：根视图 / 设置 / 生命周期
│   ├── AntunesRootView.swift         # IOSMainWindow 的宿主适配层
│   └── AntunesNowPlaying.swift       # 迷你/全屏播放器桥（第二阶段再接）
├── patches/KumoneCore/
│   ├── AntunesPluginBridge.swift     # 拷进 Antunes Sources/Kumone/ 的公开桥
│   └── KumonePaths.patch             # 存储目录重定向的最小改动
├── Resources/Info.plist       # framework 的 Info.plist（含 Gnoix* 键）
└── scripts/
    ├── generate-xcodeproj.sh  # 跑 XcodeGen 生成 AntunesPlugin.xcodeproj
    ├── build-plugin.sh        # Mac 本机：生成工程 → 编 → 打包 → 校验
    ├── package-plugin.sh      # 把编好的 framework 打成 .gnoixplugin
    └── validate-plugin.sh     # 校验 manifest / Info.plist / 二进制
```

## 这个仓库故意没做的事

- **没包含 Antunes / Gnoix 的源码**：只引用本地 checkout 的路径，避免把
  LGPL-3.0 的 Antunes 代码和 AGPL-3.0 的 Gnoix 宿主代码混进本仓库。
  工作流每次从上游现拉，产物永远对应拉取时的上游代码。
- **没放一个假的二进制**：这里没有任何“看起来像成品、实际不能用”的
  `.gnoixplugin`。能导入 Gnoix 的那个文件，只能由 macOS runner 或你的 Mac
  编出来，见上面两条路径。
- **没绕过登录 / 账号体系**：网易云、QQ、酷狗、汽水、波点的登录与凭证仍走
  Antunes 自己的 `AccountStore` / `ExtraPlatformAuthStore`（Keychain），
  只是数据目录被重定向到宿主给的 `context.storage.dataDirectory`。
- **没动 StemKit**：那是 macOS 专用的 MLX 人声分离，iOS 插件直接排除。
- **没接宿主迷你播放器**：第一版 `ModuleRegistry.nowPlaying` 留空，音乐只在
  插件 tab 内播；接上是第二阶段，见 `PORTING.md` §5。

## 许可证

- 本仓库新增的代码建议用 MIT（与 Gnoix `PluginKit` 一致）。
- Antunes 本体 LGPL-3.0，上游 kumone / MeloX（GPL-3.0）/ Coda（AGPL-3.0）
  的部分仍受各自许可证约束；分发插件时要保留声明并按要求提供对应源码。
- 各音乐平台接口均为非官方实现，与平台官方无关，仅供个人学习与自用。
