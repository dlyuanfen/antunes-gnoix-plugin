import SwiftUI

// QQAlbumDetailView 只有合成的 memberwise init（AlbumDetailView 上游 4.9 已自带 init(albumID:)，再补会重复声明），
// 而它们的 private 存储属性让这个合成 init 也是 private 的，
// 于是 Navigation / Collections / QQDiscovery / Search 里的跨文件调用
// 编不过（上游 3.1、3.6 都有这个问题，插件版靠桥接文件补）。
// 这里补一个 internal init，其余属性都有默认值或 wrapper 默认值。
// CI 把本文件拷进 Antunes/Sources/Kumone/ 后再打补丁。

extension QQAlbumDetailView {
    init(album: QQMusicAuth.AlbumSummary) {
        self.album = album
    }
}

// retrigger 2026-12-24
