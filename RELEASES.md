# Swiftby 2.0 整合预览

- iOS 主导航增加「发现」和「下载」，保留 Swiftfin 首页、搜索、媒体库和播放器。
- OrbixKit 作为本地 Swift Package 提供 Radarr、qBittorrent、字幕服务客户端及设备验证。下载页采用分段导航。
- 电影详情按 TMDB ID 匹配当前 Jellyfin 账号的可见影片，失败后可手动重查。播放入口打开原生详情，不自动开始播放。
- GitHub Actions 分开执行 iOS 模拟器测试及 ARM64 归档。IPA 未签名。使用前请检查对应提交的两项任务状态。
