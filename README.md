# Swiftby 2.0 · Swiftfin + Orbix

本分支将 [Swiftfin](SWIFTFIN.md) 的 Jellyfin 浏览和播放功能与 [Orbix](https://github.com/zwthys-cyber/box/tree/f67fb6d0698c19e488d2d53b19d85fa17970c8af) 的 iOS 下载管理功能整合进一个 iPhone / iPad 应用。保留 Swiftfin 的播放器、媒体库、用户会话和 tvOS 源码。第三方整合版由本仓库维护。

## 安装与首次设置

1. 在 [GitHub Actions](https://github.com/zwthys-cyber/Swiftby/actions/workflows/ci.yml) 选择对应分支和提交。请确认模拟器测试和归档两个任务都通过。下载 Swiftby-Orbix-iPhone，解压并按 SHA256SUMS 核对 IPA。使用自己的签名配置签名安装。最低 iOS 18.6。
2. 打开 Swiftby，使用 Jellyfin 服务器地址和普通播放账号登录。原生搜索和媒体库只查询当前账号可见的内容。
3. 进入「发现」，点齿轮配置 Radarr 地址、端口、HTTPS 和 API Key。浏览排行榜或点放大镜搜索电影。无需先登录 qBittorrent。
4. 进入「下载」，添加 qBittorrent Web UI 地址和登录凭据。可查看任务与统计、搜索资源、切换服务器，并在「设置」中配置字幕服务和 Face ID。
5. [字幕服务](https://github.com/zwthys-cyber/box/tree/f67fb6d0698c19e488d2d53b19d85fa17970c8af/server/subtitle) 需要独立部署。整合版只包含其客户端。请仅处理有权访问的内容。

## 搜索、入库和播放

打开 Radarr 电影详情时，应用用当前 Jellyfin 用户查询电影，先按上映年份及前后一年查找，再尝试按片名查找。只在 TMDB 数字 ID 相同且影片可见时提供「已入库 · 前往播放」，轻点后打开 Swiftfin 影片详情，选择播放或续播。未匹配可能是缺少元数据、尚未完成扫描、年份和片名同时不同，或该账号无访问权限。

浏览不会自动发起下载。手动选择资源后由 Radarr 交给配置好的下载客户端处理。请在服务端确保 Radarr 已启用下载完成处理、下载路径映射正确，并让 Jellyfin 监控导入后的电影目录。扫描完成后回到详情点「重新检查」。直接添加到 qBittorrent 的任务不会自动登记到 Radarr。

## 数据与安全

- 整合包使用 `com.swiftby.player`，可能覆盖同包标识的旧版 Swiftby。与原版 Swiftfin 和 Orbix 分开保存配置，不会自动导入原 App 的钥匙串。
- Radarr 和 qBittorrent 使用设备上的独立配置。它们由整台设备共享，切换 Jellyfin 用户不会切换下载服务账号。请在个人设备上使用并开启应用锁。
- 使用可信 HTTPS 地址。不要公开 API Key、服务器密码或含凭据的日志。下载、删除和移除影片会实际操作服务端，请核对确认框。
- 在 GitHub 托管运行器执行模拟器测试和 IPA 构建，不需要在媒体服务器上安装 Xcode。模拟数据测试不等于已完成真机、真实下载或字幕服务联调。

## 源码

Swiftfin 基线为 `3c55f7e0`，保留 [MPL 2.0](LICENSE.md) 与原有版权声明。OrbixKit 来源于仓库所有者授权整合的 box 提交 `f67fb6d`。独立的 box 仓库及其服务端未作改动。详见 [变更记录](RELEASES.md)。
