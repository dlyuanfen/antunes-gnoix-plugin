# imusic — Antunes 的 Gnoix 插件版

把 Anyu1014/Antunes（聚合音乐客户端：网易云 / QQ / 酷狗 / 汽水 / 波点）
做成 Gnoix 插件。插件 id `antunes`，显示名 **imusic**，当前版本 **1.6.0**。


## 1.6.0 是什么

跟随上游 Antunes **4.0**：五平台聚合搜索（默认聚合、合并去重）、
本地聚合歌单（跨平台混合、自定义封面简介、排序，iOS 可 iCloud
同步）、跨平台收藏与加歌单（多匹配手动选）、Apple Music 风格
播放器（设置开启，默认关）、设置搜索、允许与其他应用同时播放、
歌手页渐变柔光、播放器手势与封面画质优化、汽水登录验证修复等，
全部跟上游原样。上游新增的应用内更新已改指本仓库（插件版下载
`imusic.gnoixplugin` 手动导入，不会更新成上游原版）；插件
updateURL 换 raw 直链 `update.json`，不再吃 GitHub API 限流；
下载文件名改为 `imusic.gnoixplugin`。imusic 底栏（小房子与播放栏
同排等高、歌词在下整行宽、震动反馈、小号灰色按钮）、汽水简单
宫格、插件 id 与登录数据继承不变。未经手机验证。

## 1.5.0 是什么

跟随上游 Antunes **3.9**：动态封面（设置开启，播放页大封面
动态播放，默认关）、Wi-Fi 与移动数据分开设音质、全局字体大小
85%–135%、评论跨平台查看、分平台热搜、听歌排行合并本地记录、
登录方式补齐、歌单页查找与横屏改进、歌词视图记忆，全部跟
上游原样。imusic 底栏（小房子与播放栏同排等高、歌词在下整行
宽、震动反馈、小号灰色按钮）、汽水简单宫格、插件 id 与登录
数据继承不变。未经手机验证。

## 1.4.3 是什么

播放控制栏按钮恢复旧版小一号灰色样式，占宽收窄，歌名歌手
区域变宽。未经手机验证。

## 1.4.2 是什么

关闭底栏歌词时播放控制栏保持向左缩进，不再右移与小房子
重叠；小房子与弹出选项点按加入震动反馈。手机实测可以。

## 1.4.1 是什么

小房子始终与播放控制栏同排等高齐平、相距约一毫米，播放栏
向左缩进；底栏歌词换到播放栏下面，整行宽。手机实测可以。

## 1.4.0 是什么

抛弃旧补丁链，直接基于上游 Antunes **3.8** 改：自研双播放器
交叉淡化与 AutoMix 设置组全部撤掉，混音换上游 3.8 自动混音
（BeatNet 节拍匹配、智能/固定淡化、背景流光、曲目直达专辑与
歌手、歌词配色、存储明细均跟上游原样）。只保留两处 imusic
样子：底部控制栏（小房子折叠导航）与汽水主页简单宫格/模块
图标。插件 id、数据目录、登录继承不变。BeatNet 模型随插件包
分发（CI 从上游 checkout 拷入 `Resources/BeatNet`，`BeatNetFix.patch` 改多路查找，
避免插件里 `Bundle.module` fatalError）。手机实测可以。

## 1.3.2 是什么

设置/关于/免责声明/存储里的 Antunes 字样改 imusic。手机实测
发布。

## 1.3.1 是什么

自定义音源落盘缓存（AnTunes-SharedCustomAudio-v1）纳入「歌曲缓存」
统计与清除（分类互斥，不与应用数据重复）；启动时按修改时间扫旧
文件，跨重启也守 6 首/600MB LRU 上限，正在播放/预装载持有的
文件清除时保留。1.3.0 双播放器交叉淡化手机实测无缝完美。
未经手机验证。

## 1.3.0 是什么

1.2.9 手机实测过渡依然卡顿：接力点 100–200ms 近静默断档，源于
advance 时才解析/装载新歌的停顿，尾巴重叠修不掉。改为真正的
双播放器交叉淡化：当前歌剩约过渡长度+10 秒时把下一首预解析并
装载到第二播放器（静音、等就绪+缓冲足够）；到过渡点第二播放器
直接 play 淡入、当前播放器淡出真正重叠，淡化开始即交换 engine
引用提升新歌（状态/队列/歌词/锁屏同步切换），旧播放器淡出后
变回备用。频谱/EQ 给预装载 item 独立 store 的 tap，提升时 adopt。
预解析只走窄路径（本地→缓存→官方→自定义），跨官方/账号层/
音质优先/FLAC 下一首不预装载；预装载失败回退 1.2.9 尾巴路径。
不用 preroll、不搬活 item。未经手机验证。

## 1.2.9 是什么

1.2.8 手机实测交叉淡化生效了，但接力瞬间有约 100ms 断档、
淡出后新歌出声前有约 1 秒静默。改为：提前 2 秒开始准备尾巴
（不提前切歌）；接力时尾巴先出声、引擎重叠播到确认尾巴真正在播
才摘（最多 500ms）；尾巴 play 立刻出声不等缓冲。绝不用 preroll。
未经手机验证。

## 1.2.8 是什么

1.2.7 手机实测不闪退了，但交叉淡化没生效（播到结尾才切歌）。
根因：尾巴 seek 完成瞬间立刻判 item readyToPlay，新 item 状态多半
还是 .unknown，于是每次都放弃淡化。改为轮询等 item 真正就绪
（准备看门狗兜底，留至少 1 秒淡化窗口），就绪后按引擎当前进度
重新对齐 seek 再接力；绝不用 preroll。未经手机验证。

## 1.2.7 是什么

1.2.6 手机实测交叉淡化过渡依然闪退（插件与 IPA 均有，关过渡不闪退）。
回到 1.2.4 已验证不闪退的接力骨架：剩余进入过渡窗口才准备，尾巴用
同一 asset 新建干净 item 静音 seek 到当前进度附近，seek 成功且就绪才
摘引擎提前切歌。砍掉 1.2.5 新增的提前 2 秒 arm、未来接力点 seek、
preroll 预热与 15ms 轮询换手（preroll 在尾巴 item 未 readyToPlay 时
调用为最可疑崩溃点）。保留按真实时间的淡化曲线。宁可略卡不闪退。
未经手机验证。

## 1.2.6 是什么

修复 1.2.5 交叉淡化过渡点闪退（插件与 IPA 均手机实测）：尾巴播放器
改用独立 AVURLAsset，不再与引擎 item 共用同一 asset 实例；取消
150ms 双播重叠，接力时同一 runloop 同步摘引擎；新增 readyToPlay、
剩余时长/接力点落在真实时长内、preroll 成功等守卫，不满足放弃
淡化正常切歌。手机实测依然闪退，已由 1.2.7 回退接力骨架。

## 1.2.5 是什么

修复 1.2.4 过渡卡顿（断流/音量坑）；小房子弹出菜单补回搜索
（账号切换→搜索→主页→我的）。手机实测过渡点闪退，1.2.6 仍闪退，1.2.7 回退 1.2.4 骨架。

## 1.2.3 是什么

基于 Antunes **3.6** 重新移植，功能与界面保持上游原样，只改三处：

1. **底部导航折叠**：迷你播放栏贴最底并向左收缩；竖屏导航折叠成与
   播放栏同一排等高齐平的小房子胶囊（相距约一毫米），点一下向上弹出
   竖排胶囊选板块（账号切换、搜索、主页、我的），点选/点外自动收起，
   不再占一整排挡内容（横屏保持上游左右布局；歌词条开启时歌词胶囊
   仍在播放栏上面占一排）。
2. **关于页**：作者 dlyuanfen、仓库指向本仓库、软件名 imusic、
   版本号读插件 framework 的 Info.plist。
3. **AutoMix 交叉淡化（简化版）**：设置里新增 AutoMix 一组（交叉淡化
   开关默认开、过渡长度 3/6/10 秒默认 6、跳过安静的开头、淡化曲线
   等功率/线性）。剩余时间进入过渡窗口时提前切歌，上一首移交尾巴
   播放器与新歌重叠淡化；手动切歌、单曲循环、睡眠定时、短歌
   （≤45 秒）、离线时不淡化，失败自动退回正常切歌。

旧 imusic 1.1.0 的小房子胶囊、剪贴板登录转移、路径优先、汽水连播等
改动**没有**带过来。插件 id 不变，旧版登录数据原样继承。

## 补丁链（patches/KumoneCore/，按序套到 Antunes 4.0）

| 补丁 | 作用 |
|---|---|
| `KumonePaths.patch` | 存储重定向：`KumonePaths.overrideApplicationSupport` 注入宿主 dataDirectory（本身、不拼子目录，保旧数据落点）；存储统计只算插件目录；下载镜像加 `imusic/` 命名空间 |
| `QishuiFix.patch` | 汽水防崩+简单宫格：`Bundle.module`（插件里求值即 fatalError）改 `Bundle(for:)` 从 framework 根目录找验证 JS 与模式图标；汽水主页改简单宫格 |
| `BeatNetFix.patch` | 上游 3.8 自动混音防崩：BeatNet 模型查找改 `Bundle(for:)`/`Bundle.main`/`Kumone_KumoneCore.bundle` 多路查找，不碰 `Bundle.module` |
| `BottomSwap.patch` | 底部互换+导航折叠：`IOSMainWindow` 两块抽成 slot 函数、竖屏播放栏贴底、导航折叠为与播放栏齐平的小房子胶囊、向上弹出竖排胶囊（`FoldedNavSlot`，含账号切换入口）、clearance 按实际占位减小；`bottomOffset` 改 Theme 的 bottomMargin（6）避开宿主底栏；横屏不再锚物理屏幕底；两个歌单详情页定位按钮 clearance 取整组 chrome |
| `About.patch` | 关于页作者/仓库/名字/版本来源；去掉上游交流群行；图标换系统符号（上游 AboutIcon 不在 framework 里）；上游 4.0 应用内更新改指本仓库、资产 `imusic.gnoixplugin`、版本读 framework Info.plist，raw `update.json` 兜底解码 |
| `AntunesPluginBridge.swift` | 不是补丁：拷进 `Antunes/Sources/Kumone/`，在 KumoneCore 内部暴露存储注入/设置页/播放检查点/暂停 + 两个专辑详情构造器 |

## 构建

GitHub Actions（`.github/workflows/build-plugin.yml`）：
平级 checkout 本仓库、Antunes（tag `4.0`）、Gnoix（main），
按上表套补丁 + 拷桥接文件，XcodeGen 生成工程后 xcodebuild，
产物 `imusic.gnoixplugin`。

构建设置铁律（Kmusic dlopen 教训）：
`GnoixPluginKit` target `BUILD_LIBRARY_FOR_DISTRIBUTION=YES`、
插件 target `=NO`、工作流不传全局标志；Kingfisher 只链 GnoixPluginKit。
汽水 JS + 48 个模式图标 + BeatNet 模型以 `type: folder` sources 进 framework
（xcodegen 忽略 `resources:` 键）。

本地构建（需 Mac）：三个仓库平级放好、套完补丁后 `./scripts/build-plugin.sh`，
校验 `./scripts/validate-plugin.sh build/imusic.gnoixplugin`。

## 许可

上游 Antunes 为 LGPL-3.0，本仓库同。
