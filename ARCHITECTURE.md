# GMod AI HUD — 架构说明

## 数据流
```
GMod 服务端 (hud_server.lua)
  ├─ 每 0.1s 采集: pos / eye / vel / 附近实体(30) / NavMesh(500, 30s缓存)
  └─ net.Start("gmod_hud_data") → JSON → net.Send(玩家)

GMod 客户端 (hud.lua)
  └─ net.Receive → 更新 HUD.data → HUDPaint 绘制 6 类图层
```

## 文件结构
```
gmod_hud/
└── lua/
    └── autorun/
        ├── client/hud.lua        # 客户端覆盖层（绘制逻辑）
        └── server/hud_server.lua # 服务端数据发送器（0.1s 采集）
```

## 客户端绘制内容（HUD.cfg 可配）
| 图层 | 说明 | 配置项 |
|------|------|--------|
| 3D 坐标 | 屏幕左上 | — |
| 雷达点云 | 附近实体相对位置 | `radar_range=2000` |
| 2D 小地图 | 俯视缩略 | `minimap_scale=0.15` |
| 轨迹线 | 历史位置连线 | `trajectory_max=200` |
| 准星向量 | 视线方向 | `crosshair_len=100` |
| NavMesh | 节点图 | 服务端下发 |

## 网络消息
- `gmod_hud_data`（Server → Client）：JSON 载荷（px/eye/vel/ents/nav）

## 依赖
- 仅 GMod，无第三方
