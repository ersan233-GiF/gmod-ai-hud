-- ============================================================
-- GMod AI HUD — 客户端覆盖层
-- 功能: 3D坐标 / 雷达点云 / 2D小地图 / 轨迹线 / 准星向量
-- ============================================================

local HUD = HUD or {}
HUD.enabled = true
HUD.alpha = 200  -- 透明度

-- 数据缓存 (由服务端 net 消息更新)
HUD.data = {
    pos = Vector(0, 0, 0),
    eye = Angle(0, 0, 0),
    vel = Vector(0, 0, 0),
    trail = {},        -- 轨迹点列表
    entities = {},     -- 附近实体位置
    navmesh = {},      -- NavMesh 节点 (由服务端发送)
}

-- 配置
HUD.cfg = {
    trajectory_max = 200,   -- 轨迹最大点数
    radar_range = 2000,     -- 雷达范围 (单位)
    minimap_scale = 0.15,   -- 小地图缩放 (单位→像素)
    crosshair_len = 100,    -- 准星向量长度
}

-- ====== 网络接收 ======
net.Receive("gmod_hud_data", function()
    local str = net.ReadString()
    local tbl = util.JSONToTable(str)
    if tbl then
        HUD.data.pos = Vector(tbl.px or 0, tbl.py or 0, tbl.pz or 0)
        HUD.data.eye = Angle(tbl.ep or 0, tbl.ey or 0, 0)
        HUD.data.vel = Vector(tbl.vx or 0, tbl.vy or 0, tbl.vz or 0)
        
        -- 轨迹
        table.insert(HUD.data.trail, {
            pos = HUD.data.pos,
            time = CurTime(),
            vel = HUD.data.vel:Length(),
        })
        -- 限制长度
        while #HUD.data.trail > HUD.cfg.trajectory_max do
            table.remove(HUD.data.trail, 1)
        end
        
        -- 实体位置
        if tbl.ents then
            HUD.data.entities = {}
            for _, e in ipairs(tbl.ents) do
                table.insert(HUD.data.entities, Vector(e.x, e.y, e.z))
            end
        end

        -- NavMesh 节点
        if tbl.nav then
            HUD.data.navmesh = {}
            for _, n in ipairs(tbl.nav) do
                table.insert(HUD.data.navmesh, {x = n.x, y = n.y, z = n.z})
            end
        end
    end
end)

-- ====== 绘制函数 ======

-- 世界坐标 → 屏幕坐标
local function WorldToScreen(pos)
    local screen = pos:ToScreen()
    return screen.x, screen.y, screen.visible
end

-- 3D 向量 → 2D 屏幕向量 (基于视角)
local function WorldVecToScreen2D(worldVec)
    local fwd = HUD.data.eye:Forward()
    local right = HUD.data.eye:Right()
    local dx = worldVec:Dot(right)
    local dy = worldVec:Dot(fwd)
    return dx, dy
end

-- ====== 左上角: 点状雷达 (Scanner Sombre 风格) ======
local function DrawDotRadar()
    local cx, cy = 180, 160  -- 雷达中心
    local radius = 120
    local range = HUD.cfg.radar_range
    
    -- 背景圆 (加深背景)
    draw.NoTexture()
    surface.DrawCircle(cx, cy, radius, 0, 0, 0, 200)

    -- 同心圆 (加亮)
    for r = 1, 4 do
        local rr = radius * r / 4
        surface.DrawCircle(cx, cy, rr, 0, 255, 0, 60)
    end

    -- 十字线 (加亮)
    surface.SetDrawColor(0, 255, 0, 120)
    surface.DrawLine(cx - radius, cy, cx + radius, cy)
    surface.DrawLine(cx, cy - radius, cx, cy + radius)
    
    -- 标签
    draw.SimpleText("RADAR", "HudHintTextSmall", cx, cy - radius - 14, Color(0,255,0,150), TEXT_ALIGN_CENTER)
    draw.SimpleText("← " .. range .. "u →", "HudHintTextSmall", cx, cy + radius + 4, Color(0,255,0,100), TEXT_ALIGN_CENTER)
    
    -- 玩家中心点 (亮绿)
    surface.DrawCircle(cx, cy, 4, 0, 255, 0, 255)
    surface.DrawCircle(cx, cy, 2, 0, 255, 0, 255)
    
    -- 视野锥形
    local eyeAng = HUD.data.eye.y
    local fovDeg = 90
    for i = -fovDeg/2, fovDeg/2, 5 do
        local ang = math.rad(eyeAng + i)
        local ex = cx + math.cos(ang) * radius * 0.3
        local ey = cy - math.sin(ang) * radius * 0.3
        surface.SetDrawColor(0, 200, 0, 60)
        surface.DrawLine(cx, cy, ex, ey)
    end
    
    -- 绘制实体点
    for _, entPos in ipairs(HUD.data.entities) do
        local relX = entPos.x - HUD.data.pos.x
        local relY = entPos.y - HUD.data.pos.y
        local dist = math.sqrt(relX*relX + relY*relY)
        if dist < range then
            local dx, dy = WorldVecToScreen2D(Vector(relX, relY, 0))
            local px = cx + (dx / range) * radius
            local py = cy - (dy / range) * radius
            local alpha = math.max(30, 255 - dist * 255 / range)
            if dist < 200 then
                surface.DrawCircle(px, py, 2, 255, 100, 0, alpha)  -- 近处橙色
            else
                surface.DrawCircle(px, py, 2, 0, 150, 255, alpha)  -- 远处蓝色
            end
        end
    end
    
    -- NavMesh 点云
    for _, node in ipairs(HUD.data.navmesh) do
        local relX = node.x - HUD.data.pos.x
        local relY = node.y - HUD.data.pos.y
        local dist = math.sqrt(relX*relX + relY*relY)
        if dist < range * 0.5 then
            local dx, dy = WorldVecToScreen2D(Vector(relX, relY, 0))
            local px = cx + (dx / range) * radius
            local py = cy - (dy / range) * radius
            surface.DrawCircle(px, py, 1, 255, 255, 255, 15)
        end
    end
end

-- ====== 右上角: 2D 平面小地图 ======
local function DrawMinimap()
    local mx, my = ScrW() - 210, 20  -- 小地图左上角
    local mw, mh = 190, 190          -- 小地图大小
    local scale = HUD.cfg.minimap_scale
    
    -- 背景
    surface.SetDrawColor(0, 0, 0, 180)
    surface.DrawRect(mx, my, mw, mh)
    
    -- 边框
    surface.SetDrawColor(0, 255, 0, 100)
    surface.DrawOutlinedRect(mx, my, mw, mh)
    
    -- 标签
    draw.SimpleText("MAP", "HudHintTextSmall", mx + mw/2, my - 12, Color(0,255,0,150), TEXT_ALIGN_CENTER)
    
    -- 坐标轴
    local cx = mx + mw / 2
    local cy = my + mh / 2
    surface.SetDrawColor(0, 255, 0, 60)
    surface.DrawLine(mx, cy, mx + mw, cy)  -- X轴
    surface.DrawLine(cx, my, cx, my + mh)  -- Y轴
    
    -- NavMesh 节点 (灰点)
    local clipLeft = HUD.data.pos.x - mw / (2 * scale)
    local clipTop = HUD.data.pos.y - mh / (2 * scale)
    local clipRight = HUD.data.pos.x + mw / (2 * scale)
    local clipBottom = HUD.data.pos.y + mh / (2 * scale)
    
    for _, node in ipairs(HUD.data.navmesh) do
        if node.x > clipLeft and node.x < clipRight and node.y > clipTop and node.y < clipBottom then
            local px = cx + (node.x - HUD.data.pos.x) * scale
            local py = cy - (node.y - HUD.data.pos.y) * scale
            -- 根据高度着色
            local h = math.Clamp((node.z + 500) / 1000, 0, 1)
            local r = 100 + 155 * h
            local g = 100 + 155 * (1 - h)
            surface.SetDrawColor(r, g, 100, 120)
            surface.DrawRect(px - 1, py - 1, 2, 2)
        end
    end
    
    -- 轨迹线 (白色)
    if #HUD.data.trail > 1 then
        for i = 1, #HUD.data.trail - 1 do
            local t1 = HUD.data.trail[i]
            local t2 = HUD.data.trail[i+1]
            local age = (CurTime() - t1.time) / 10
            local alpha = math.max(20, 255 - age * 255)
            local x1 = cx + (t1.pos.x - HUD.data.pos.x) * scale
            local y1 = cy - (t1.pos.y - HUD.data.pos.y) * scale
            local x2 = cx + (t2.pos.x - HUD.data.pos.x) * scale
            local y2 = cy - (t2.pos.y - HUD.data.pos.y) * scale
            surface.SetDrawColor(255, 255, 255, alpha)
            surface.DrawLine(x1, y1, x2, y2)
        end
    end
    
    -- 玩家位置 (绿色三角)
    local triSize = 6
    local ang = HUD.data.eye.y
    local px = cx
    local py = cy
    local tri = {
        {x = px + math.cos(math.rad(ang)) * triSize, y = py - math.sin(math.rad(ang)) * triSize},
        {x = px + math.cos(math.rad(ang + 140)) * triSize * 0.6, y = py - math.sin(math.rad(ang + 140)) * triSize * 0.6},
        {x = px + math.cos(math.rad(ang - 140)) * triSize * 0.6, y = py - math.sin(math.rad(ang - 140)) * triSize * 0.6},
    }
    surface.SetDrawColor(0, 255, 0, 255)
    surface.DrawPoly(tri)
    
    -- 玩家位置标签
    draw.SimpleText(string.format("%.0f, %.0f", HUD.data.pos.x, HUD.data.pos.y), 
        "HudHintTextSmall", cx, cy + 12, Color(255,255,255,200), TEXT_ALIGN_CENTER)
end

-- ====== 右上角地图下方: 3D 坐标 + 速度向量 ======
local function Draw3DInfo()
    local bx, by = ScrW() - 210, 225  -- 小地图下方 (小地图 y=20 h=190, 底部210, 留15px间距)
    local bw, bh = 190, 110
    
    -- 半透明背景
    surface.SetDrawColor(0, 0, 0, 150)
    surface.DrawRect(bx, by, bw, bh)
    surface.SetDrawColor(0, 255, 0, 100)
    surface.DrawOutlinedRect(bx, by, bw, bh)
    
    local p = HUD.data.pos
    local v = HUD.data.vel
    local speed2d = math.sqrt(v.x*v.x + v.y*v.y)
    
    -- 标签
    draw.SimpleText("POSITION", "HudHintTextSmall", bx + 8, by + 4, Color(0,255,0,180), TEXT_ALIGN_LEFT)
    
    -- 坐标
    draw.SimpleText(string.format("X: %8.1f", p.x), "HudHintTextSmall", bx + 12, by + 22, Color(255,255,255,220), TEXT_ALIGN_LEFT)
    draw.SimpleText(string.format("Y: %8.1f", p.y), "HudHintTextSmall", bx + 12, by + 38, Color(255,255,255,220), TEXT_ALIGN_LEFT)
    draw.SimpleText(string.format("Z: %8.1f", p.z), "HudHintTextSmall", bx + 12, by + 54, Color(255,255,255,220), TEXT_ALIGN_LEFT)
    
    -- 速度
    draw.SimpleText(string.format("SPD: %.0f u/s", speed2d), "HudHintTextSmall", bx + 12, by + 74, 
        Color(255, 200, 0, 240), TEXT_ALIGN_LEFT)
    
    -- 三维速度向量 (彩色箭头)
    local arrowCx = bx + bw - 40
    local arrowCy = by + bh / 2
    local arrowLen = 35
    if speed2d > 1 then
        local scale = math.min(arrowLen / speed2d, 0.1)
        local dx = v.x * scale
        local dy = -v.y * scale
        local sx = arrowCx
        local sy = arrowCy
        local ex = arrowCx + dx
        local ey = arrowCy + dy
        
        -- 箭头线
        surface.SetDrawColor(0, 255, 0, 200)
        surface.DrawLine(sx, sy, ex, ey)
        -- 箭头尖
        local ang = math.atan2(-dy, dx)
        surface.SetDrawColor(0, 255, 0, 255)
        surface.DrawLine(ex, ey, ex - math.cos(ang - 0.5)*8, ey - math.sin(ang - 0.5)*8)
        surface.DrawLine(ex, ey, ex - math.cos(ang + 0.5)*8, ey - math.sin(ang + 0.5)*8)
    end
    
    draw.SimpleText("VEL", "HudHintTextSmall", arrowCx, arrowCy - 22, Color(0,255,0,150), TEXT_ALIGN_CENTER)
end

-- ====== 屏幕中央: 视线方向指示 ======
local function DrawCrosshairVector()
    local cx, cy = ScrW() / 2, ScrH() / 2

    -- 视线方向箭头 (鼠标/视角指向)
    local fwd = HUD.data.eye:Forward()
    local arrLen = 40
    local ex = cx + fwd.x * arrLen * 0.3  -- 投影到屏幕2D
    local ey = cy - fwd.y * arrLen * 0.3

    -- 绿色视线指示线
    surface.SetDrawColor(0, 255, 100, 120)
    surface.DrawLine(cx, cy, ex, ey)

    -- 移动方向 (次级指示，较暗)
    local vel = HUD.data.vel
    local speed2d = math.sqrt(vel.x*vel.x + vel.y*vel.y)
    if speed2d > 10 then
        local velDir = vel:GetNormalized()
        local mx = cx + velDir.x * 25
        local my = cy - velDir.y * 25
        surface.SetDrawColor(255, 200, 0, 80)
        surface.DrawLine(cx, cy, mx, my)
    end
    
    -- 移动轨迹线 (拖尾效果)
    if #HUD.data.trail > 1 then
        local prevScreen = nil
        for i = math.max(1, #HUD.data.trail - 100), #HUD.data.trail do
            local t = HUD.data.trail[i]
            local sx, sy, vis = WorldToScreen(t.pos)
            if vis and prevScreen then
                local age = (CurTime() - t.time) / 5
                local alpha = math.max(10, 180 - age * 180)
                local r = math.Clamp(t.vel / 500 * 255, 0, 255)
                surface.SetDrawColor(r, 200 - r, 255 - r, alpha)
                surface.DrawLine(prevScreen.x, prevScreen.y, sx, sy)
            end
            if vis then
                prevScreen = {x = sx, y = sy}
            end
        end
    end
end

-- ====== 顶部: 状态栏 ======
local function DrawStatusBar()
    local w = ScrW()
    surface.SetDrawColor(0, 0, 0, 120)
    surface.DrawRect(0, 0, w, 22)
    surface.SetDrawColor(0, 255, 0, 60)
    surface.DrawLine(0, 22, w, 22)
    
    local speed = math.sqrt(HUD.data.vel.x^2 + HUD.data.vel.y^2)
    local posStr = string.format("POS [%.0f, %.0f, %.0f]", HUD.data.pos.x, HUD.data.pos.y, HUD.data.pos.z)
    local velStr = string.format("SPD %.0f u/s", speed)
    local angStr = string.format("ANG [%.0f°, %.0f°]", HUD.data.eye.p, HUD.data.eye.y)
    local entityStr = string.format("ENT %d", #HUD.data.entities)
    
    draw.SimpleText(posStr, "HudHintTextSmall", 8, 4, Color(0,255,0,200), TEXT_ALIGN_LEFT)
    draw.SimpleText(velStr, "HudHintTextSmall", w/3, 4, Color(255,200,0,200), TEXT_ALIGN_CENTER)
    draw.SimpleText(angStr, "HudHintTextSmall", w*2/3, 4, Color(100,200,255,200), TEXT_ALIGN_CENTER)
    draw.SimpleText(entityStr, "HudHintTextSmall", w - 60, 4, Color(255,100,100,200), TEXT_ALIGN_RIGHT)
end

-- ====== 主渲染钩子 ======
hook.Add("HUDPaint", "GMOD_AI_HUD", function()
    if not HUD.enabled then return end
    if not HUD.data.pos then return end
    
    DrawStatusBar()
    Draw3DInfo()
    DrawDotRadar()
    DrawMinimap()
    DrawCrosshairVector()
end)

-- ====== 控制台命令 ======
concommand.Add("ai_hud_toggle", function()
    HUD.enabled = not HUD.enabled
    print("[AI HUD] " .. (HUD.enabled and "ON" or "OFF"))
end)

concommand.Add("ai_hud_alpha", function(ply, cmd, args)
    HUD.alpha = tonumber(args[1]) or 200
    print("[AI HUD] Alpha: " .. HUD.alpha)
end)

print("[AI HUD] 客户端HUD已加载 — 雷达/小地图/坐标/轨迹/向量")
