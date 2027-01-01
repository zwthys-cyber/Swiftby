# Swiftby ED2K

在 Swiftby 的种子页右上角点「＋」→「ED2K 下载」。填入 HTTPS 服务地址和访问令牌，直接粘贴 ED2K 视频文件链接。下载完成后，文件以原文件名放进电影媒体目录的 `ED2K` 子目录。Emby 或 Jellyfin 通过文件监控或媒体库扫描发现下载的视频。

服务与播放器共享媒体目录，也兼容旧版按电影提交的任务。Compose 挂载的宿主机路径与当前 Swiftby 服务器一致。部署时用私有的 Compose 环境文件配置：

| 变量 | 值 |
| --- | --- |
| `MEDIA_UID`、`MEDIA_GID` | 可写入下载目录和电影库的媒体服务用户 |
| `ED2K_STATE` | 持久化任务和 aMule 配置的目录，需允许该用户写入 |
| `MEDIA_NETWORK` | Radarr 所在 Docker 网络 |
| `RADARR_URL` | 容器可访问的 Radarr 地址 |
| `AMULE_PASSWORD` | aMule 外部连接随机密码 |
| `ED2K_TOKEN` | Swiftby 使用的独立随机访问令牌 |

运行 `docker compose --env-file /path/to/private.env up -d --build`。HTTPS 代理把 `/swiftby-ed2k/jobs` 转发到 `http://127.0.0.1:8788/jobs`；Swiftby 填写地址时省略末尾的 `/jobs`。下载状态和下载后的匹配信息保存在 `ED2K_STATE`。下载片源需有在线的 ED2K 来源。

Radarr 电影详情的「删除服务器视频」按文件删除，确认时显示文件名。该操作使用已配置的 Radarr 账户权限。

独立 ED2K 任务下载完成后，可以在任务下方点击「删除服务器视频」。确认时会显示对应的文件名。
