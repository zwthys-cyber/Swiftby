import SwiftUI

enum OrbixStrings {
    /// OrbixKit 资源包（Localizable.xcstrings 所在 bundle），供测试与本地化查找使用
    static let bundle = Bundle.module


    // MARK: - Navigation titles
    static let navSettings = String(localized: "设置", bundle: .module, comment: "Settings tab")
    static let navAddTorrent = String(localized: "添加种子", bundle: .module, comment: "Add torrent")
    static let navEditServer = String(localized: "编辑服务器", bundle: .module, comment: "Edit server")
    static let navAddServer = String(localized: "添加服务器", bundle: .module, comment: "Add server")
    static let navDetails = String(localized: "详情", bundle: .module, comment: "Details")
    static let navFilePriority = String(localized: "文件优先级", bundle: .module, comment: "File priority")
    static let navTrackerManagement = String(localized: "Tracker 管理", bundle: .module, comment: "Tracker management")
    static let navAdvancedControl = String(localized: "高级控制", bundle: .module, comment: "Advanced control")
    static let navTransferStats = String(localized: "传输统计", bundle: .module, comment: "Transfer stats tab")
    static let navGlobalControl = String(localized: "全局控制", bundle: .module, comment: "Global control")

    static let navServerManagement = String(localized: "服务器管理", bundle: .module, comment: "Server management")

    // MARK: - Tab bar
    static let tabTorrents = String(localized: "种子", bundle: .module, comment: "Torrents tab")

    // MARK: - Section headers
    static let sectionAddress = String(localized: "地址", bundle: .module, comment: "Address")
    static let sectionUser = String(localized: "用户", bundle: .module, comment: "User")
    static let sectionTransfer = String(localized: "传输", bundle: .module, comment: "Transfer")
    static let sectionInfo = String(localized: "信息", bundle: .module, comment: "Info")
    static let sectionTime = String(localized: "时间", bundle: .module, comment: "Time")
    static let sectionMode = String(localized: "模式", bundle: .module, comment: "Mode")
    static let sectionGlobalSpeedLimit = String(localized: "全局速度限制", bundle: .module, comment: "Global speed limit")
    static let sectionSpeedLimit = String(localized: "速度限制", bundle: .module, comment: "Speed limit")
    static let sectionDownloadMode = String(localized: "下载模式", bundle: .module, comment: "Download mode")
    static let sectionLocation = String(localized: "位置", bundle: .module, comment: "Location")
    static let sectionRename = String(localized: "重命名", bundle: .module, comment: "Rename")
    static let sectionAddTracker = String(localized: "添加 Tracker", bundle: .module, comment: "Add tracker")
    static let sectionCurrentTrackers = String(localized: "当前 Trackers", bundle: .module, comment: "Current trackers")
    static let sectionAddMethod = String(localized: "添加方式", bundle: .module, comment: "Add method")
    static let sectionTorrentFile = String(localized: "种子文件", bundle: .module, comment: "Torrent file")
    static let sectionAdvancedOptions = String(localized: "高级选项", bundle: .module, comment: "Advanced options")

    // MARK: - DetailRow labels
    static let labelDownloadSpeed = String(localized: "下载速度", bundle: .module, comment: "Download speed")
    static let labelUploadSpeed = String(localized: "上传速度", bundle: .module, comment: "Upload speed")
    static let labelDownloaded = String(localized: "已下载", bundle: .module, comment: "Downloaded")
    static let labelUploaded = String(localized: "已上传", bundle: .module, comment: "Uploaded")
    static let labelRatio = String(localized: "分享率", bundle: .module, comment: "Ratio")
    static let labelETA = String(localized: "预计完成", bundle: .module, comment: "ETA")
    static let labelSeeds = String(localized: "种子/吸血", bundle: .module, comment: "Seeds/leechers")
    static let labelTotalSize = String(localized: "总大小", bundle: .module, comment: "Total size")
    static let labelSavePath = String(localized: "保存路径", bundle: .module, comment: "Save path")
    static let labelCategory = String(localized: "分类", bundle: .module, comment: "Category")
    static let labelTags = String(localized: "标签", bundle: .module, comment: "Tags")
    static let labelAddTime = String(localized: "添加时间", bundle: .module, comment: "Add time")
    static let labelCompleteTime = String(localized: "完成时间", bundle: .module, comment: "Complete time")
    static let labelDownloadLimit = String(localized: "下载限速", bundle: .module, comment: "Download limit")
    static let labelUploadLimit = String(localized: "上传限速", bundle: .module, comment: "Upload limit")
    static let labelAltSpeedMode = String(localized: "备用限速模式", bundle: .module, comment: "Alt speed mode")

    // MARK: - Stats labels
    static let statsDownloading = String(localized: "下载中", bundle: .module, comment: "Downloading")
    static let statsSeeding = String(localized: "做种中", bundle: .module, comment: "Seeding")
    static let statsPaused = String(localized: "已暂停", bundle: .module, comment: "Paused")
    static let statsError = String(localized: "错误", bundle: .module, comment: "Error")

    // MARK: - Buttons
    static let btnCancel = String(localized: "取消", bundle: .module, comment: "Cancel")
    static let btnDone = String(localized: "完成", bundle: .module, comment: "Done")
    static let btnClose = String(localized: "关闭", bundle: .module, comment: "Close")
    static let btnAdd = String(localized: "添加", bundle: .module, comment: "Add")
    static let btnEdit = String(localized: "编辑", bundle: .module, comment: "Edit")
    static let btnDelete = String(localized: "删除", bundle: .module, comment: "Delete")
    static let btnConnect = String(localized: "连接", bundle: .module, comment: "Connect")
    static let btnManage = String(localized: "管理", bundle: .module, comment: "Manage")
    static let btnRetry = String(localized: "重试", bundle: .module, comment: "Retry")
    static let btnSwitchServer = String(localized: "切换服务器", bundle: .module, comment: "Switch server")
    static let btnCheckUpdate = String(localized: "检查更新", bundle: .module, comment: "Check update")
    static let btnDownloadInstall = String(localized: "下载并安装", bundle: .module, comment: "Download and install")
    static let btnStartSetup = String(localized: "开始配置", bundle: .module, comment: "Start setup")
    static let btnManageServers = String(localized: "管理服务器", bundle: .module, comment: "Manage servers")
    static let btnAddToQueue = String(localized: "添加到队列", bundle: .module, comment: "Add to queue")
    static let btnCopyMagnet = String(localized: "复制磁力链接", bundle: .module, comment: "Copy magnet link")
    static let btnApplyPath = String(localized: "应用路径", bundle: .module, comment: "Apply path")
    static let btnApplyName = String(localized: "应用名称", bundle: .module, comment: "Apply name")
    static let btnApplyLimit = String(localized: "应用限速", bundle: .module, comment: "Apply speed limit")
    static let btnToggleSequential = String(localized: "切换顺序下载", bundle: .module, comment: "Toggle sequential download")
    static let btnStart = String(localized: "启动", bundle: .module, comment: "Start")
    static let btnPause = String(localized: "暂停", bundle: .module, comment: "Pause")
    static let btnForce = String(localized: "强制", bundle: .module, comment: "Force")
    static let btnRecheck = String(localized: "校验", bundle: .module, comment: "Recheck")
    static let btnAnnounce = String(localized: "汇报", bundle: .module, comment: "Announce")
    static let btnWait = String(localized: "请稍候", bundle: .module, comment: "Please wait")
    static let btnDeleteWithLibrary = String(localized: "彻底删除（含媒体库和字幕）", bundle: .module, comment: "Delete task, downloads and Radarr movie folder")
    static let btnDeleteTaskOnly = String(localized: "仅删除任务", bundle: .module, comment: "Delete task only")
    static let btnDeleteTaskFiles = String(localized: "删除任务及文件", bundle: .module, comment: "Delete task and files")
    static let btnIgnore = String(localized: "忽略", bundle: .module, comment: "Ignore")
    static let btnNormal = String(localized: "正常", bundle: .module, comment: "Normal")
    static let btnHigh = String(localized: "高", bundle: .module, comment: "High")
    static let btnMax = String(localized: "最高", bundle: .module, comment: "Maximum")

    // MARK: - Error / Status
    static let errLoadFailed = String(localized: "加载失败", bundle: .module, comment: "Load failed")
    static let errCantLoadTorrent = String(localized: "无法加载种子信息", bundle: .module, comment: "Cannot load torrent info")
    static let msgConnecting = String(localized: "连接中", bundle: .module, comment: "Connecting") + "..."
    static let msgAdding = String(localized: "添加中...", bundle: .module, comment: "Adding...")
    static let msgDownloading = String(localized: "正在下载...", bundle: .module, comment: "Downloading...")
    static let msgDownloadingDot = String(localized: "下载中", bundle: .module, comment: "Downloading") + "..."
    static let msgReadyToUpload = String(localized: "准备上传", bundle: .module, comment: "Ready to upload")
    static let msgClickSelectTorrent = String(localized: "点击选择 .torrent 文件", bundle: .module, comment: "Click to select .torrent file")
    static let msgUpToDate = String(localized: "已是最新版本", bundle: .module, comment: "Already up to date")
    static let msgNoTorrents = String(localized: "暂无种子", bundle: .module, comment: "No torrents")
    static let msgNoMatchingTorrents = String(localized: "没有匹配的种子", bundle: .module, comment: "No matching torrents")
    static let msgNoBookmarked = String(localized: "没有收藏的种子", bundle: .module, comment: "No bookmarked torrents")
    static let msgNoServer = String(localized: "暂无服务器", bundle: .module, comment: "No servers")

    // MARK: - Placeholders
    static let phMagnet = String(localized: "输入 magnet 链接或 URL，每行一个", bundle: .module, comment: "Enter magnet link or URL")
    static let phCategoryPlaceholder = String(localized: "分类", bundle: .module, comment: "Category")
    static let phTagsPlaceholder = String(localized: "标签 (逗号分隔)", bundle: .module, comment: "Tags (comma separated)")
    static let phSavePathPlaceholder = String(localized: "保存路径", bundle: .module, comment: "Save path")
    static let phNewSavePath = String(localized: "输入新的保存路径", bundle: .module, comment: "Enter new save path")
    static let phRename = String(localized: "重命名", bundle: .module, comment: "Rename")
    static let phTrackerURL = String(localized: "输入 Tracker URL ...", bundle: .module, comment: "Enter tracker URL")
    static let phNoLimit = String(localized: "不限", bundle: .module, comment: "Unlimited")

    // MARK: - Help / Info text
    static let infoSSLHint = String(localized: "确保你的 qBittorrent 已配置 SSL 证书", bundle: .module, comment: "SSL hint")
    static let infoDeleteConfirm = String(localized: "确定要删除此种子吗？", bundle: .module, comment: "Confirm delete torrent")
    static let infoEmptyZeroHint = String(localized: "留空或填 0 表示不限速", bundle: .module, comment: "Empty or 0 means unlimited")
    static let infoSequentialHint = String(localized: "按文件顺序下载，适合预览媒体文件", bundle: .module, comment: "Sequential download hint")
    static let infoAltSpeedHint = String(localized: "开启后使用备用限速方案", bundle: .module, comment: "Alt speed hint")
    static let infoEmptyZeroGlobalHint = String(localized: "空或 0 表示不限制", bundle: .module, comment: "Empty or 0 means no limit")
    static let infoConfigHint = String(localized: "配置 qBittorrent 连接", bundle: .module, comment: "Configure qBittorrent connection")

    // MARK: - Welcome
    static let welcomeQBittorrent = String(localized: "qBittorrent 客户端", bundle: .module, comment: "qBittorrent client")
    static let welcomeAddServer = String(localized: "建立连接", bundle: .module, comment: "Establish connection")
    static let welcomeManageTorrents = String(localized: "管理种子", bundle: .module, comment: "Manage torrents")

    // MARK: - Server
    static let serverSelect = String(localized: "选择服务器", bundle: .module, comment: "Select server")
    static let serverNotAdded = String(localized: "还没有添加服务器", bundle: .module, comment: "No servers added yet")

    // MARK: - Filters
    static let filterAll = String(localized: "全部", bundle: .module, comment: "All")

    // MARK: - Misc
    static let miscQBVersion = String(localized: "qBittorrent 版本", bundle: .module, comment: "qBittorrent version")
    static let miscCountResults = String(localized: "%d 个结果", bundle: .module, comment: "N results")
    static let miscDeleteTorrentTitle = String(localized: "删除种子", bundle: .module, comment: "Delete torrent title")
    static let miscAddModeLink = String(localized: "链接", bundle: .module, comment: "Link")
    static let miscAddModeFile = String(localized: "文件", bundle: .module, comment: "File")
    static let miscBatch = String(localized: "批量", bundle: .module, comment: "Batch")
    static let miscBookmark = String(localized: "收藏", bundle: .module, comment: "Bookmark")
    static let miscUnbookmark = String(localized: "取消收藏", bundle: .module, comment: "Unbookmark")
    static let miscUpdateAvailable = String(localized: "更新可用", bundle: .module, comment: "Update available")

    // MARK: - Batch / Edit mode
    static let btnSelectAll = String(localized: "全选", bundle: .module, comment: "Select all")
    static let btnDeselectAll = String(localized: "取消全选", bundle: .module, comment: "Deselect all")
    static let btnBatchPause = String(localized: "批量暂停", bundle: .module, comment: "Batch pause")
    static let btnBatchResume = String(localized: "批量恢复", bundle: .module, comment: "Batch resume")
    static let btnBatchDelete = String(localized: "批量删除", bundle: .module, comment: "Batch delete")
    static let miscSelectedCount = String(localized: "已选 %d 项", bundle: .module, comment: "Selected %d items")
    static let infoBatchDeleteConfirm = String(localized: "确定要删除选中的 %d 个种子吗？此操作不可撤销。", bundle: .module, comment: "Confirm batch delete")

    // MARK: - Filter / Sort extras
    static let filterActive = String(localized: "活动中", bundle: .module, comment: "Active")
    static let filterCompleted = String(localized: "已完成", bundle: .module, comment: "Completed")

    // MARK: - Connection / Service

    // MARK: - App Lock
    static let lockUnlockReason = String(localized: "解锁 Orbix", bundle: .module, comment: "Unlock reason")
    static let lockFallbackTitle = String(localized: "输入密码", bundle: .module, comment: "Enter password")

    // MARK: - Credentials / Connection test

    // MARK: - Placeholders (extended)

    // MARK: - Labels
    static let labelMagnetURL = String(localized: "Magnet / URL", bundle: .module, comment: "Magnet/URL input label")
    static let labelHash = String(localized: "Hash", bundle: .module, comment: "Hash label")
    static let labelTrackersCount = String(localized: "Trackers (%d)", bundle: .module, comment: "Trackers count header")
    static let labelPeersCount = String(localized: "Peers (%d)", bundle: .module, comment: "Peers count header")

    // MARK: - Welcome tiles
    static let welcomeSubtitle1 = String(localized: "配置你的 qBittorrent 服务器地址", bundle: .module, comment: "Configure server address")
    static let welcomeSubtitle2 = String(localized: "快速连接到远程或本地服务器", bundle: .module, comment: "Quick connect to server")
    static let welcomeSubtitle3 = String(localized: "轻松管理和监控所有种子任务", bundle: .module, comment: "Manage torrent tasks")
}
