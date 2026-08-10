# GMod AI HUD — 开发心得与经验

> 客户端数据覆盖层 · 半成品

## 项目定位
在游戏内叠加显示外部采集的数据（3D 坐标、雷达点云、2D 小地图、轨迹线、准星向量、NavMesh 节点），用于机器人/AI 行为可视化与数据观察。

## 核心技术要点
- **服务端推送（0.1s）**：`hud_server.lua` 每 0.1s 采集 pos/eye/vel、附近 2000 单位内实体（30 上限）、NavMesh 节点，序列化 JSON 通过 `net` 消息 `gmod_hud_data` 发给客户端。
- **NavMesh 缓存**：30s 才重建一次，节点上限 500（`navmesh.GetAllNavAreas()` 全量很大，直接发会爆网络）。
- **客户端绘制**：`HUDPaint` 绘制 6 类图层，配置集中在 `HUD.cfg`。

## 踩过的坑
1. **NavMesh 全量过大**：一次发送所有 nav 区域会超 net 消息上限 → 限制 500 节点 + 30s 缓存。
2. **实体数量**：`FindInSphere(2000)` 可能返回几百个 → 截断 30 个，避免 JSON 过大。
3. **序列化开销**：`util.TableToJSON` 每 0.1s 对每个玩家调用，注意避免在低端机掉帧。
4. **坐标基准**：数据是服务器坐标，客户端绘制需叠加 `EyePos()` 偏移做相对定位。

## 下一步规划
- [ ] 轨迹点上限（`trajectory_max=200`）自动清理，避免内存增长
- [ ] 小地图适配不同地图（bounds 动态获取）
- [ ] 与 `gmod-lidar-server` 数据源对接（替代服务端推送）

## 关联仓库
- `gmod-lidar-server` — 点云数据源
- `gmod-data-crawler` — 运动数据
