-- ============================================================
-- GMod AI HUD — 服务端数据发送器
-- 每 0.1s 采集数据并发送给客户端
-- ============================================================

if SERVER then
    util.AddNetworkString("gmod_hud_data")
    
    -- 缓存 NavMesh 节点
    local navCache = {}
    local navCacheTime = 0
    
    local function updateNavCache()
        if CurTime() - navCacheTime < 30 then return end
        navCacheTime = CurTime()
        navCache = {}
        local areas = navmesh.GetAllNavAreas()
        if not areas then return end
        local maxAreas = math.min(#areas, 500)
        for i = 1, maxAreas do
            local a = areas[i]
            if a then
                local c = a:GetCenter()
                table.insert(navCache, {x = c.x, y = c.y, z = c.z})
            end
        end
        print("[AI HUD Server] NavMesh cached: " .. #navCache .. " nodes")
    end
    
    local function sendHudData()
        for _, ply in ipairs(player.GetAll()) do
            if not ply:Alive() then continue end
            
            local pos = ply:GetPos()
            local eye = ply:EyeAngles()
            local vel = ply:GetVelocity()
            
            -- 收集附近实体
            local nearby = ents.FindInSphere(pos, 2000)
            local entData = {}
            local count = 0
            for _, ent in ipairs(nearby) do
                if ent ~= ply and ent:GetClass() ~= "worldspawn" and count < 30 then
                    local ep = ent:GetPos()
                    table.insert(entData, {x = ep.x, y = ep.y, z = ep.z})
                    count = count + 1
                end
            end
            
            -- 构建数据表
            local data = {
                px = pos.x, py = pos.y, pz = pos.z,
                ep = eye.p, ey = eye.y,
                vx = vel.x, vy = vel.y, vz = vel.z,
                ents = entData,
                nav = navCache,
            }
            
            local json = util.TableToJSON(data)
            if json then
                net.Start("gmod_hud_data")
                net.WriteString(json)
                net.Send(ply)
            end
        end
    end
    
    -- 定时更新
    timer.Create("AI_HUD_Sender", 0.1, 0, function()
        updateNavCache()
        sendHudData()
    end)
    
    -- 启动时缓存 NavMesh
    timer.Simple(5, updateNavCache)
    
    print("[AI HUD Server] 数据发送器已启动 (0.1s间隔)")
end
