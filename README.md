# GMod AI HUD — 客户端数据覆盖层

> 状态: **半成品 / 开发中**

游戏内叠加显示外部采集的数据：3D 坐标、雷达点云、2D 小地图、轨迹线、准星向量、NavMesh 节点。

## 安装
将 `gmod_hud` 文件夹放入 `garrysmod/addons/`。

## 组成
- `lua/autorun/server/hud_server.lua` — 服务端数据发送器
  - 每 0.1s 采集玩家 pos/eye/vel、附近 2000 单位内实体、NavMesh 节点（500 上限，30s 缓存）
  - 通过 net 消息 `gmod_hud_data` 推送 JSON 给客户端
- `lua/autorun/client/hud.lua` — 客户端覆盖层
  - 绘制: 3D坐标 / 雷达点云 / 2D小地图 / 轨迹线 / 准星向量 / NavMesh

## 配置（客户端 hud.lua）
- `trajectory_max` 200 — 轨迹最大点数
- `radar_range` 2000 — 雷达范围
- `minimap_scale` 0.15 — 小地图缩放
- `crosshair_len` 100 — 准星向量长度

## 用途
- 机器人 / AI 行为可视化
- 移动数据分析
- 场景结构观察
