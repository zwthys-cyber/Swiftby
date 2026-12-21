import SwiftUI

enum OrbixStrings {

    // MARK: - Navigation titles
    static let navSettings = String(localized: "设置", comment: "Settings tab")
    static let navAddTorrent = String(localized: "添加种子", comment: "Add torrent")
    static let navEditServer = String(localized: "编辑服务器", comment: "Edit server")
    static let navAddServer = String(localized: "添加服务器", comment: "Add server")
    static let navDetails = String(localized: "详情", comment: "Details")
    static let navFilePriority = String(localized: "文件优先级", comment: "File priority")
    static let navTrackerManagement = String(localized: "Tracker 管理", comment: "Tracker management")
    static let navAdvancedControl = String(localized: "高级控制", comment: "Advanced control")
    static let navTransferStats = String(localized: "传输统计", comment: "Transfer stats tab")
    static let navGlobalControl = String(localized: "全局控制", comment: "Global control")

    static let navServerManagement = String(localized: "服务器管理", comment: "Server management")

    // MARK: - Tab bar
    static let tabTorrents = String(localized: "种子", comment: "Torrents tab")

    // MARK: - Section headers
    static let sectionAddress = String(localized: "地址", comment: "Address")
    static let sectionUser = String(localized: "用户", comment: "User")
    static let sectionTransfer = String(localized: "传输", comment: "Transfer")
    static let sectionInfo = String(localized: "信息", comment: "Info")
    static let sectionTime = String(localized: "时间", comment: "Time")
    static let sectionMode = String(localized: "模式", comment: "Mode")
    static let sectionGlobalSpeedLimit = String(localized: "全局速度限制", comment: "Global speed limit")
    static let sectionSpeedLimit = String(localized: "速度限制", comment: "Speed limit")
    static let sectionDownloadMode = String(localized: "下载模式", comment: "Download mode")
    static let sectionLocation = String(localized: "位置", comment: "Location")
    static let sectionRename = String(localized: "重命名", comment: "Rename")
    static let sectionAddTracker = String(localized: "添加 Tracker", comment: "Add tracker")
    static let sectionCurrentTrackers = String(localized: "当前 Trackers", comment: "Current trackers")
    static let sectionAddMethod = String(localized: "添加方式", comment: "Add method")
    static let sectionTorrentFile = String(localized: "种子文件", comment: "Torrent file")
    static let sectionAdvancedOptions = String(localized: "高级选项", comment: "Advanced options")

    // MARK: - DetailRow labels
    static let labelDownloadSpeed = String(localized: "下载速度", comment: "Download speed")
    static let labelUploadSpeed = String(localized: "上传速度", comment: "Upload speed")
    static let labelDownloaded = String(localized: "已下载", comment: "Downloaded")
    static let labelUploaded = String(localized: "已上传", comment: "Uploaded")
    static let labelRatio = String(localized: "分享率", comment: "Ratio")
    static let labelETA = String(localized: "预计完成", comment: "ETA")
    static let labelSeeds = String(localized: "种子/吸血", comment: "Seeds/leechers")
    static let labelTotalSize = String(localized: "总大小", comment: "Total size")
    static let labelSavePath = String(localized: "保存路径", comment: "Save path")
    static let labelCategory = String(localized: "分类", comment: "Category")
    static let labelTags = String(localized: "标签", comment: "Tags")
    static let labelAddTime = String(localized: "添加时间", comment: "Add time")
    static let labelCompleteTime = String(localized: "完成时间", comment: "Complete time")
    static let labelDownloadLimit = String(localized: "下载限速", comment: "Download limit")
    static let labelUploadLimit = String(localized: "上传限速", comment: "Upload limit")
    static let labelAltSpeedMode = String(localized: "备用限速模式", comment: "Alt speed mode")

    // MARK: - Stats labels
    static let statsDownloading = String(localized: "下载中", comment: "Downloading")
    static let statsSeeding = String(localized: "做种中", comment: "Seeding")
    static let statsPaused = String(localized: "已暂停", comment: "Paused")
    static let statsError = String(localized: "错误", comment: "Error")

    // MARK: - Buttons
    static let btnCancel = String(localized: "取消", comment: "Cancel")
    static let btnDone = String(localized: "完成", comment: "Done")
    static let btnClose = String(localized: "关闭", comment: "Close")
    static let btnAdd = String(localized: "添加", comment: "Add")
    static let btnEdit = String(localized: "编辑", comment: "Edit")
    static let btnDelete = String(localized: "删除", comment: "Delete")
    static let btnConnect = String(localized: "连接", comment: "Connect")
    static let btnManage = String(localized: "管理", comment: "Manage")
    static let btnRetry = String(localized: "重试", comment: "Retry")
    static let btnSwitchServer = String(localized: "切换服务器", comment: "Switch server")
    static let btnCheckUpdate = String(localized: "检查更新", comment: "Check update")
    static let btnDownloadInstall = String(localized: "下载并安装", comment: "Download and install")
    static let btnStartSetup = String(localized: "开始配置", comment: "Start setup")
    static let btnManageServers = String(localized: "管理服务器", comment: "Manage servers")
    static let btnAddToQueue = String(localized: "添加到队列", comment: "Add to queue")
    static let btnCopyMagnet = String(localized: "复制磁力链接", comment: "Copy magnet link")
    static let btnApplyPath = String(localized: "应用路径", comment: "Apply path")
    static let btnApplyName = String(localized: "应用名称", comment: "Apply name")
    static let btnApplyLimit = String(localized: "应用限速", comment: "Apply speed limit")
    static let btnToggleSequential = String(localized: "切换顺序下载", comment: "Toggle sequential download")
    static let btnStart = String(localized: "启动", comment: "Start")
    static let btnPause = String(localized: "暂停", comment: "Pause")
    static let btnForce = String(localized: "强制", comment: "Force")
    static let btnRecheck = String(localized: "校验", comment: "Recheck")
    static let btnAnnounce = String(localized: "汇报", comment: "Announce")
    static let btnWait = String(localized: "请稍候", comment: "Please wait")
    static let btnDeleteTaskOnly = String(localized: "仅删除任务", comment: "Delete task only")
    static let btnDeleteTaskFiles = String(localized: "删除任务及文件", comment: "Delete task and files")
    static let btnIgnore = String(localized: "忽略", comment: "Ignore")
    static let btnNormal = String(localized: "正常", comment: "Normal")
    static let btnHigh = String(localized: "高", comment: "High")
    static let btnMax = String(localized: "最高", comment: "Maximum")

    // MARK: - Error / Status
    static let errLoadFailed = String(localized: "加载失败", comment: "Load failed")
    static let errCantLoadTorrent = String(localized: "无法加载种子信息", comment: "Cannot load torrent info")
    static let msgConnecting = String(localized: "连接中...", comment: "Connecting...")
    static let msgAdding = String(localized: "添加中...", comment: "Adding...")
    static let msgDownloading = String(localized: "正在下载...", comment: "Downloading...")
    static let msgDownloadingDot = String(localized: "下载中...", comment: "Downloading...")
    static let msgReadyToUpload = String(localized: "准备上传", comment: "Ready to upload")
    static let msgClickSelectTorrent = String(localized: "点击选择 .torrent 文件", comment: "Click to select .torrent file")
    static let msgUpToDate = String(localized: "已是最新版本", comment: "Already up to date")
    static let msgNoTorrents = String(localized: "暂无种子", comment: "No torrents")
    static let msgNoMatchingTorrents = String(localized: "没有匹配的种子", comment: "No matching torrents")
    static let msgNoBookmarked = String(localized: "没有收藏的种子", comment: "No bookmarked torrents")
    static let msgNoServer = String(localized: "暂无服务器", comment: "No servers")

    // MARK: - Placeholders
    static let phMagnet = String(localized: "输入 magnet 链接或 URL，每行一个", comment: "Enter magnet link or URL")
    static let phCategoryPlaceholder = String(localized: "分类", comment: "Category")
    static let phTagsPlaceholder = String(localized: "标签 (逗号分隔)", comment: "Tags (comma separated)")
    static let phSavePathPlaceholder = String(localized: "保存路径", comment: "Save path")
    static let phNewSavePath = String(localized: "输入新的保存路径", comment: "Enter new save path")
    static let phRename = String(localized: "重命名", comment: "Rename")
    static let phTrackerURL = String(localized: "输入 Tracker URL ...", comment: "Enter tracker URL")
    static let phNoLimit = String(localized: "不限", comment: "Unlimited")

    // MARK: - Help / Info text
    static let infoSSLHint = String(localized: "确保你的 qBittorrent 已配置 SSL 证书", comment: "SSL hint")
    static let infoDeleteConfirm = String(localized: "确定要删除此种子吗？", comment: "Confirm delete torrent")
    static let infoEmptyZeroHint = String(localized: "留空或填 0 表示不限速", comment: "Empty or 0 means unlimited")
    static let infoSequentialHint = String(localized: "按文件顺序下载，适合预览媒体文件", comment: "Sequential download hint")
    static let infoAltSpeedHint = String(localized: "开启后使用备用限速方案", comment: "Alt speed hint")
    static let infoEmptyZeroGlobalHint = String(localized: "空或 0 表示不限制", comment: "Empty or 0 means no limit")
    static let infoConfigHint = String(localized: "配置 qBittorrent 连接", comment: "Configure qBittorrent connection")

    // MARK: - Welcome
    static let welcomeQBittorrent = String(localized: "qBittorrent 客户端", comment: "qBittorrent client")
    static let welcomeAddServer = String(localized: "建立连接", comment: "Establish connection")
    static let welcomeManageTorrents = String(localized: "管理种子", comment: "Manage torrents")

    // MARK: - Server
    static let serverSelect = String(localized: "选择服务器", comment: "Select server")
    static let serverNotAdded = String(localized: "还没有添加服务器", comment: "No servers added yet")

    // MARK: - Filters
    static let filterAll = String(localized: "全部", comment: "All")

    // MARK: - Misc
    static let miscQBVersion = String(localized: "qBittorrent 版本", comment: "qBittorrent version")
    static let miscCountResults = String(localized: "%d 个结果", comment: "N results")
    static let miscDeleteTorrentTitle = String(localized: "删除种子", comment: "Delete torrent title")
    static let miscSeedsPrefix = String(localized: "种子 ", comment: "Seeds prefix")
    static let miscAddModeLink = String(localized: "链接", comment: "Link")
    static let miscAddModeFile = String(localized: "文件", comment: "File")
    static let miscBatch = String(localized: "批量", comment: "Batch")
    static let miscBookmark = String(localized: "收藏", comment: "Bookmark")
    static let miscUnbookmark = String(localized: "取消收藏", comment: "Unbookmark")
    static let miscUpdateAvailable = String(localized: "更新可用", comment: "Update available")

    // MARK: - Batch / Edit mode
    static let btnSelectAll = String(localized: "全选", comment: "Select all")
    static let btnDeselectAll = String(localized: "取消全选", comment: "Deselect all")
    static let btnBatchPause = String(localized: "批量暂停", comment: "Batch pause")
    static let btnBatchResume = String(localized: "批量恢复", comment: "Batch resume")
    static let btnBatchDelete = String(localized: "批量删除", comment: "Batch delete")
    static let miscSelectedCount = String(localized: "已选 %d 项", comment: "Selected %d items")
    static let infoBatchDeleteConfirm = String(localized: "确定要删除选中的 %d 个种子吗？此操作不可撤销。", comment: "Confirm batch delete")

    // MARK: - Filter / Sort extras
    static let filterActive = String(localized: "活动中", comment: "Active")
    static let filterCompleted = String(localized: "已完成", comment: "Completed")

    // MARK: - Connection / Service

    // MARK: - App Lock
    static let lockUnlockReason = String(localized: "解锁 Orbix", comment: "Unlock reason")
    static let lockFallbackTitle = String(localized: "输入密码", comment: "Enter password")

    // MARK: - Credentials / Connection test

    // MARK: - Placeholders (extended)

    // MARK: - Labels
    static let labelMagnetURL = String(localized: "Magnet / URL", comment: "Magnet/URL input label")
    static let labelHash = String(localized: "Hash", comment: "Hash label")
    static let labelTrackersCount = String(localized: "Trackers (%d)", comment: "Trackers count header")
    static let labelPeersCount = String(localized: "Peers (%d)", comment: "Peers count header")

    // MARK: - Welcome tiles
    static let welcomeSubtitle1 = String(localized: "配置你的 qBittorrent 服务器地址", comment: "Configure server address")
    static let welcomeSubtitle2 = String(localized: "快速连接到远程或本地服务器", comment: "Quick connect to server")
    static let welcomeSubtitle3 = String(localized: "轻松管理和监控所有种子任务", comment: "Manage torrent tasks")
}
