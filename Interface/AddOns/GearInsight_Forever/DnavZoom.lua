-- 副本导航地图 · 缩放 / 平移 / 首领标记（11-18 用户截图克罗多克要塞：「需要标记boss位置」「需要可以放大缩小」，HOLD）
--   主插件 DungeonNavMap.lua 第一次画地图时调 ns.DnavZoomAttach(画布)（InfoStub.lua 的外壳 → 这里按需加载，主插件登录内存不涨）；
--   画布上挂 cv.zoomer = Z，之后每次画图 DungeonNavMap 问 Z.View 要「缩放后的 s / ox / oy」，画完调 Z.After。
--   ⛔ 副本里读不到玩家位置，这里不读任何单位坐标；只用光标位置（GetCursorPosition，不是保密值）
--   ⛔ 没坐标的首领不画点、不编坐标；一个坐标都没有的副本图上写一行说明
--
--   操作：
--     · 默认视图（100%）= 按这一层首领点的范围铺满地图区（留边、点不贴边；宽高比不同就裁图边，不留黑边）—— 11-18「优化视图」
--     · 鼠标滚轮：以鼠标所在点为中心缩放，一格 × 1.25；最大 ZMAX 倍，最小缩到整张图刚好铺满地图区
--     · 按住左键拖动：平移（不越界，图边不露空）
--     · 左下角半透明小缩放条「- 100% +」：点 - / + 以图中心缩放，点百分比回默认视图；「复位」按钮（缩放过才出现）同样回默认
--     · 换步：缩放过（≠100%）→ 档位不变、当前首领居中；100% 时保持默认视图（所有点都看得见）
--     · 换副本 / 换「羊皮纸 / 小地图」：回默认视图；换楼层：档位不变，居中当前首领（不在这层 = 这层默认中心）
--   标记（11-18 用户参考图「学下这个」：交互 / 信息组织照学，⛔ 美术素材不照搬，只用游戏自带贴图和纯色）：
--     · 首领圆形头像：DnavPortraitData.lua（encounterID → 冒险手册首领模型 ID，已核对《无限》客户端有）+ SetPortraitTextureFromCreatureDisplayID；
--       没有模型 ID（《无限》新副本 / 冒险手册对不上）或接口不在 → 退回序号圆点，⛔ 不猜
--     · 头像左下品红描边序号小圆；已击杀 = 红色圆底白叉；当前 = 金圈（比原来小，不盖邻点）；可选 = 半透明
--     · 点太近（重叠）：非当前点（都不是当前就编号大的）往外错开；名字标签在右 / 左 / 上 / 下里挑不压别的点、别的标签的一边
--     · 名字：100% 时只给当前目标；放大到 NAME_Z 倍以上才给所有看得见的首领
--   路线（11-18「画出曲线，人物行进路线」）：
--     · 有手工路线（DnavRouteData.lua：我们自己看小地图贴图沿路描的途经点）→ 按它画；
--       没有 → 从入口按击杀顺序把有坐标的首领连起来（示意，「?」里写明）；原来就有手写路线（黑暗深渊 / 沉没的神庙）的用原来的
--     · 三种都用 Catmull-Rom 平滑成曲线（每段拆成小线段）；分段配色在 DungeonNavMap.lua：粉 = 走过 / 橙 = 当前段 / 黄 = 后面
--   文字（11-18「字太多没必要」）：面板底部图例只留一行，完整说明收进地图右上「?」按钮的悬停提示
--   剧情 NPC 气泡 / 任务「!」：副本里没有这些点的坐标数据 → 不标
local _, ns = ...; ns = _G.GearInsightForever or ns
-- ⛔ 合并打包时这个文件排在主插件 toc 里 DungeonNavMap.lua 前面 → 地图层用到时再取 ns.DungeonNavMap，别在文件头缓存
local L = function(cn, en) return ns.L(cn, en) end
local function TW(s) if type(s) ~= "string" then return s end if ns.TD then return ns.TD(s) end return s end

local Z = { ZMAX = 6, STEP = 1.25, NAME_Z = 1.8, SUB = 8 }
ns.DnavZoom = Z

local function call(f, ...)
    if type(f) ~= "function" then return nil end
    local r = { pcall(f, ...) }
    if r[1] then return unpack(r, 2) end
    return nil
end

-- ---------- 纯计算（离线测试直接调） ----------
function Z.Clamp(z, zmin)
    z, zmin = tonumber(z) or 1, tonumber(zmin) or 1
    if z < zmin then return zmin end
    if z > Z.ZMAX then return Z.ZMAX end
    return z
end

-- 视图 → 变换：v = { z, cx, cy }（cx / cy = 窗口中心对着的图内像素）；s = 100% 时的缩放；w × h 画布；mw × mh 图
--   返回 S（图内 1 像素 = 画布 S 像素）、OX、OY（图内 (0,0) 在画布里的位置），并把 v.cx / v.cy 夹回不越界的位置
function Z.Xform(v, s, w, h, mw, mh)
    local S = s * v.z
    local function axis(c, size, span, isX)
        -- 这个方向图比窗口小（差 1 像素内算放得下）：横向居中取整、纵向贴顶
        if span <= size + 1 then return isX and math.floor((size - span) / 2 + 0.5) or 0 end
        local o = size / 2 - c * S
        if o > 0 then o = 0 elseif o < size - span then o = size - span end
        return o
    end
    local OX, OY = axis(v.cx, w, mw * S, true), axis(v.cy, h, mh * S)
    v.cx, v.cy = (w / 2 - OX) / S, (h / 2 - OY) / S
    return S, OX, OY
end

-- 以画布点 (mx, my)（左上为原点、向下为正）为中心把档位乘 f：鼠标下那一点缩放前后不动（夹住时尽量不动）
function Z.ZoomAt(v, f, mx, my, s, w, h, mw, mh)
    local S, OX, OY = Z.Xform(v, s, w, h, mw, mh)
    local ix, iy = (mx - OX) / S, (my - OY) / S
    v.z = Z.Clamp(v.z * f, v.zmin)
    local S2 = s * v.z
    v.cx, v.cy = ix + (w / 2 - mx) / S2, iy + (h / 2 - my) / S2
    return Z.Xform(v, s, w, h, mw, mh)
end

-- 拖动平移：画布上移动了 (dx, dy)（向右 / 向下为正），图跟着手走
function Z.Pan(v, dx, dy, s, w, h, mw, mh)
    local S = s * v.z
    v.cx, v.cy = v.cx - dx / S, v.cy - dy / S
    return Z.Xform(v, s, w, h, mw, mh)
end

-- 回默认视图：100%、中心 = 首领范围中心（没算过 = 图中心）
function Z.Reset(v, mw, mh) v.z, v.cx, v.cy, v.panned = 1, v.hx or mw / 2, v.hy or mh / 2, nil end

-- 默认视图（11-18「优化视图」）：这一层首领点（+ 入口）的范围，四周留边，按画布宽高比扩成同比例的框 → 铺满画布
--   返回 sHome（100% 的缩放）、中心 hx / hy、zmin（最小档位 = 整张图刚好铺满画布）
--   铺满 = 不留黑边：缩放至少要让整张图盖住画布（sCover）；点范围比这还大时宁可裁掉一点范围外的地形
function Z.Home(mp, layer, w, h)
    local mw, mh = mp.w, mp.h
    local x0, y0, x1, y1
    local function add(x, y)
        if not x0 then x0, y0, x1, y1 = x, y, x, y
        else x0, y0, x1, y1 = math.min(x0, x), math.min(y0, y), math.max(x1, x), math.max(y1, y) end
    end
    for _, p in pairs(mp.points or {}) do if p[1] == layer then add(p[2], p[3]) end end
    for _, e in ipairs(mp.extras or {}) do if e.k == "start" and e.layer == layer then add(e.x, e.y) end end
    local sCover = math.max(w / mw, h / mh)
    if not x0 then return sCover, mw / 2, mh / 2, 1 end
    local bw, bh = x1 - x0, y1 - y0
    local minSide = 0.3 * math.max(mw, mh)         -- 点挤成一团时别放得太大
    local pad = math.max(0.14 * math.max(bw, bh), 0.05 * math.min(mw, mh), 24)
    bw, bh = math.max(bw + 2 * pad, minSide), math.max(bh + 2 * pad, minSide)
    local sFit = math.min(w / bw, h / bh)
    local sHome = math.max(sFit, sCover)
    return sHome, (x0 + x1) / 2, (y0 + y1) / 2, math.min(1, sCover / sHome)
end

-- 线段裁到矩形 [x0, x1] × [y0, y1]（Liang-Barsky）：全在外面 → nil
function Z.Clip(ax, ay, bx, by, x0, y0, x1, y1)
    local t0, t1, dx, dy = 0, 1, bx - ax, by - ay
    for _, e in ipairs({ { -dx, ax - x0 }, { dx, x1 - ax }, { -dy, ay - y0 }, { dy, y1 - ay } }) do
        local p, q = e[1], e[2]
        if p == 0 then
            if q < 0 then return nil end
        else
            local r = q / p
            if p < 0 then if r > t1 then return nil elseif r > t0 then t0 = r end
            else if r < t0 then return nil elseif r < t1 then t1 = r end end
        end
    end
    return ax + t0 * dx, ay + t0 * dy, ax + t1 * dx, ay + t1 * dy
end

-- Catmull-Rom：pts = { {x, y}, … } 过每个点的平滑曲线，每段拆 n 小段；返回 { {x, y}, … }（含首尾）
function Z.Catmull(pts, n)
    n = n or Z.SUB
    local out = {}
    local m = #pts
    if m < 2 then for _, p in ipairs(pts) do out[#out + 1] = { p[1], p[2] } end return out end
    for i = 1, m - 1 do
        local p0, p1, p2, p3 = pts[math.max(1, i - 1)], pts[i], pts[i + 1], pts[math.min(m, i + 2)]
        for k = 0, n - 1 do
            local t = k / n
            local t2, t3 = t * t, t * t * t
            local function f(j) return 0.5 * (2 * p1[j] + (-p0[j] + p2[j]) * t + (2 * p0[j] - 5 * p1[j] + 4 * p2[j] - p3[j]) * t2 + (-p0[j] + 3 * p1[j] - 3 * p2[j] + p3[j]) * t3) end
            out[#out + 1] = { f(1), f(2) }
        end
    end
    out[#out + 1] = { pts[m][1], pts[m][2] }
    return out
end

-- 路线节点 → 平滑后的节点（同一层连续的一串一起平滑；首领节点 {s = i} 原样留在曲线上，DungeonNavMap.Segments 靠它分段配色）
--   nodes：{ s = 步号 } / { 层, x, y } / { go = 层 }（换层，断开）
function Z.Smooth(mp, nodes)
    local out, run = {}, {}
    local function pos(nd)
        if nd.s then local p = mp.points and mp.points[nd.s]; if p then return p[1], p[2], p[3] end return nil end
        if nd[1] then return nd[1], nd[2], nd[3] end
        return nil
    end
    local function flush()
        if #run == 0 then return end
        local pts = {}
        for j, r in ipairs(run) do pts[j] = { r.x, r.y } end
        local c = Z.Catmull(pts)
        for j = 1, #run do
            out[#out + 1] = run[j].nd
            if j < #run then
                for k = (j - 1) * Z.SUB + 2, j * Z.SUB do out[#out + 1] = { run[j].ly, c[k][1], c[k][2] } end
            end
        end
        run = {}
    end
    for _, nd in ipairs(nodes) do
        local ly, x, y = pos(nd)
        if not ly then
            flush()
            if nd.go then out[#out + 1] = nd end
        else
            if #run > 0 and run[#run].ly ~= ly then flush() end
            run[#run + 1] = { nd = nd, ly = ly, x = x, y = y }
        end
    end
    flush()
    return out
end

-- 这张图的路线（一次）：手工路线（DnavRouteData.lua）> 原来的手写路线 > 入口 + 按击杀顺序的首领；最后统一平滑
--   mp._zr = "hand" / "ref" / "order"（「?」提示用）；⛔ 不加任何不是来自数据的点
function Z.Route(mp, steps, iid, kind)
    if rawget(mp, "_zr") ~= nil then return mp.route end
    local nodes, src
    local hr = ns.DnavRoutes and ns.DnavRoutes[iid]
    if hr and hr.kind == kind then
        nodes, src = {}, "hand"
        for _, nd in ipairs(hr) do
            if nd.s then nodes[#nodes + 1] = { s = nd.s } else nodes[#nodes + 1] = { hr.layer or 1, nd[1], nd[2] } end
        end
    elseif type(mp.route) == "table" then
        nodes, src = mp.route, "ref"
    else
        nodes, src = {}, "order"
        for _, e in ipairs(mp.extras or {}) do
            if e.k == "start" and e.layer and e.x and e.y then nodes[1] = { e.layer, e.x, e.y }; break end
        end
        for i = 1, #(steps or {}) do
            if mp.points and mp.points[i] then nodes[#nodes + 1] = { s = i } end
        end
        if #nodes < 2 then mp._zr = false; return mp.route end
    end
    mp.route, mp._segs, mp._zr = Z.Smooth(mp, nodes), nil, src
    return mp.route
end

-- ---------- 画布接口 ----------
-- DungeonNavMap.DrawKind 每次画图调：返回缩放后的 s / ox / oy（默认视图按首领范围铺满画布）
function Z.View(cv, iid, kind, layer, cur, w, h, s, ox, mp, d)
    local v = cv.zv
    Z.Route(mp, d and d.steps, d and d.iid or iid, kind)
    local key = tostring(iid) .. ":" .. tostring(kind)
    local pts = mp.points or {}
    local sh, hx, hy, zmin = Z.Home(mp, layer, w, h)
    v.hx, v.hy, v.zmin = hx, hy, zmin
    local function centerOn(i)
        local p = pts[i]
        if p and p[1] == layer then v.cx, v.cy = p[2], p[3]; return true end
        return false
    end
    if v.key ~= key then                       -- 换副本 / 换种类：默认视图
        Z.Reset(v, mp.w, mp.h)
        v.key, v.layer, v.cur = key, layer, cur
    elseif v.layer ~= layer then               -- 换楼层：档位不变，居中当前首领（不在这层 = 这层默认中心）
        if not centerOn(cur) then v.cx, v.cy = hx, hy end
        v.layer, v.cur = layer, cur
    elseif v.cur ~= cur then                   -- 换步：缩放过才跟着当前首领居中；100% 保持默认（点都看得见）
        if math.abs(v.z - 1) > 0.001 then centerOn(cur) else v.cx, v.cy = hx, hy end
        v.cur = cur
    end
    if v.z < zmin then v.z = zmin end
    v.s, v.w, v.h, v.mw, v.mh = sh, w, h, mp.w, mp.h
    local S, OX, OY = Z.Xform(v, sh, w, h, mp.w, mp.h)
    v.S, v.OX, v.OY = S, OX, OY
    return S, OX, OY
end

function Z.Redraw(cv)
    local a = rawget(cv, "args")
    local M = ns.DungeonNavMap
    if a and M and M.DrawKind then call(M.DrawKind, a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9]) end
end

-- 光标在画布里的位置（左上为原点、向下为正）
local function cursor(cv)
    local x, y = GetCursorPosition()
    local sc = (cv.GetEffectiveScale and cv:GetEffectiveScale()) or 1
    if not sc or sc == 0 then sc = 1 end
    return x / sc - (cv:GetLeft() or 0), (cv:GetTop() or 0) - y / sc
end

function Z.Wheel(cv, delta)
    local v = cv.zv
    if not v.s then return end
    local mx, my = cursor(cv)
    Z.ZoomAt(v, (delta or 0) > 0 and Z.STEP or 1 / Z.STEP, mx, my, v.s, v.w, v.h, v.mw, v.mh)
    Z.Redraw(cv)
end

-- 画布中心按 f 缩放（缩放条的 - / +）
function Z.ZoomBtn(cv, f)
    local v = cv.zv
    if not v.s then return end
    Z.ZoomAt(v, f, v.w / 2, v.h / 2, v.s, v.w, v.h, v.mw, v.mh)
    Z.Redraw(cv)
end

function Z.DoReset(cv)
    local v = cv.zv
    Z.Reset(v, v.mw or 0, v.mh or 0)
    Z.Redraw(cv)
end

-- 拖动：按下记光标，之后每帧（最多 30 次 / 秒）按移动量平移并重画
function Z.DragStart(cv)
    local v = cv.zv
    if not v.s then return end
    v.drag = { cursor(cv) }
    cv.zdrv:Show()
end
function Z.DragStep(cv)
    local v = cv.zv
    if not v.drag then cv.zdrv:Hide(); return end
    local mx, my = cursor(cv)
    local dx, dy = mx - v.drag[1], my - v.drag[2]
    if dx == 0 and dy == 0 then return end
    v.drag = { mx, my }
    v.panned = true
    Z.Pan(v, dx, dy, v.s, v.w, v.h, v.mw, v.mh)
    Z.Redraw(cv)
end
function Z.DragStop(cv)
    cv.zv.drag = nil
    cv.zdrv:Hide()
end

local function tip(owner, a, lines)
    local tt = rawget(_G, "GameTooltip")
    if not tt then return end
    call(tt.SetOwner, tt, owner, "ANCHOR_RIGHT")
    call(tt.SetText, tt, a, 1, 0.82, 0, 1, true)
    for _, b in ipairs(type(lines) == "table" and lines or { lines }) do call(tt.AddLine, tt, b, 1, 1, 1, true) end
    call(tt.Show, tt)
end
local function untip() local tt = rawget(_G, "GameTooltip"); if tt then call(tt.Hide, tt) end end

-- 「?」提示：完整图例 + 操作 + 路线来源（11-18「字太多」：从面板底部挪进来）
function Z.HelpLines(cv)
    local mp = rawget(cv, "mp")
    local src = mp and rawget(mp, "_zr")
    local route = (src == "hand" and L("路线：我们看小地图沿路手工描的大致走法（约）", "Route: hand-traced along the minimap roads (approx.)"))
        or (src == "ref" and L("路线：经典常规推进路线（参考）", "Route: classic usual route (reference)"))
        or (src == "order" and L("路线：按击杀顺序把首领连起来的示意，不是实际走法", "Route: kill order sketch, not the walking path"))
        or L("路线：这张图没有路线数据", "Route: no route data for this map")
    return {
        L("金圈 = 当前目标　红叉 = 已击杀　灰勾 = 已过（机制点）　半透明 = 可选", "Gold ring = current, red X = killed, tick = passed, faded = optional"),
        L("线：粉 = 走过　橙 = 当前这一段　黄 = 后面", "Line: pink = done, orange = current leg, yellow = ahead"),
        route,
        L("滚轮缩放（以鼠标为中心）　按住拖动平移　左下角 - / + / 点百分比回默认", "Wheel zooms at the cursor, drag to pan, bottom-left - / + / click % to reset"),
        L("首领击杀自动打勾、跳下一步；机制点 / 没刷的稀有点「下一步」", "Boss kills tick automatically; use Next for mechanics / missing rares"),
        L("首领位置标「约」的是攻略 / 数据库坐标换算的大致位置；副本里读不到你的位置", "Approximate boss spots come from guides / database coordinates; your own position is unavailable in dungeons"),
    }
end

-- 样式：只用游戏自带贴图 + 纯色，⛔ 不照搬别的插件的美术
Z.TEX_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
Z.RING = { cur = { 1, 0.82, 0, 1 }, todo = { 0.16, 0.55, 0.85, 1 }, opt = { 0.6, 0.6, 0.6, 0.6 }, kill = { 0.45, 0.45, 0.45, 1 }, pass = { 0.45, 0.45, 0.45, 1 } }
Z.PORTRAIT_K = 1.4      -- 有头像的标记比纯圆点大这么多倍
Z.PORTRAIT_K_CUR = 1.15 -- 当前目标本来就大一号，头像只再放大一点（11-18「金圈别盖住相邻的点」）

local function circle(owner, tex)
    if not (owner.CreateMaskTexture and tex.AddMaskTexture) then return end
    local m = call(owner.CreateMaskTexture, owner)
    if not m then return end
    call(m.SetTexture, m, Z.TEX_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    call(m.SetAllPoints, m, tex)
    call(tex.AddMaskTexture, tex, m)
end

-- 首领头像：本副本这个首领在 DnavPortraitData.lua 里有模型 ID、客户端有 SetPortraitTextureFromCreatureDisplayID、调用成功 → true
function Z.Portrait(b, eid)
    local did = eid and ns.DnavPortrait and ns.DnavPortrait[eid]
    local f = rawget(_G, "SetPortraitTextureFromCreatureDisplayID")
    if not (did and type(f) == "function") then return false end
    if not rawget(b, "zpor") then
        b.zpor = b:CreateTexture(nil, "ARTWORK", nil, 3)
        b.zpor:SetPoint("CENTER")
        circle(b, b.zpor)
    end
    if rawget(b, "zporId") ~= did then
        if not pcall(f, b.zpor, did) then b.zporId = nil; return false end
        b.zporId = did
    end
    return true
end

-- 已击杀：红色圆底 + 白叉（两条白线）
local function killMark(b, r)
    if not rawget(b, "zkill") then
        local k = CreateFrame("Frame", nil, b)
        k:SetFrameLevel((b.GetFrameLevel and b:GetFrameLevel() or 1) + 2)
        k:SetPoint("CENTER")
        k.bg = k:CreateTexture(nil, "ARTWORK"); k.bg:SetAllPoints(); call(k.bg.SetColorTexture, k.bg, 0.78, 0.08, 0.08, 0.9); circle(k, k.bg)
        k.l1 = k.CreateLine and call(k.CreateLine, k, nil, "OVERLAY")
        k.l2 = k.CreateLine and call(k.CreateLine, k, nil, "OVERLAY")
        b.zkill = k
    end
    local k = b.zkill
    local sz = math.max(10, math.floor(r * 0.62 + 0.5))
    k:SetSize(sz, sz)
    local a = sz * 0.28
    for j, ln in ipairs({ k.l1, k.l2 }) do
        if ln then
            call(ln.SetColorTexture, ln, 1, 1, 1, 1); call(ln.SetThickness, ln, 2)
            call(ln.SetStartPoint, ln, "CENTER", k, -a, (j == 1) and a or -a)
            call(ln.SetEndPoint, ln, "CENTER", k, a, (j == 1) and -a or a)
        end
    end
    k:Show()
    return k
end

-- 途经点序号小圆（品红描边），挂在头像左下
local function badge(b, i)
    if not rawget(b, "zbadge") then
        local g = CreateFrame("Frame", nil, b)
        g:SetFrameLevel((b.GetFrameLevel and b:GetFrameLevel() or 1) + 3)
        g:SetSize(13, 13); g:SetPoint("CENTER", b, "BOTTOMLEFT", 3, 3)
        g.ring = g:CreateTexture(nil, "BORDER"); g.ring:SetAllPoints(); call(g.ring.SetColorTexture, g.ring, 0.9, 0.15, 0.75, 1); circle(g, g.ring)
        g.fill = g:CreateTexture(nil, "ARTWORK"); g.fill:SetPoint("CENTER"); g.fill:SetSize(10, 10); call(g.fill.SetColorTexture, g.fill, 0.08, 0.06, 0.1, 1); circle(g, g.fill)
        g.num = g:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); g.num:SetPoint("CENTER", 0, 0)
        if g.num.SetFont then
            local fnt = rawget(_G, "STANDARD_TEXT_FONT")
            if fnt then pcall(g.num.SetFont, g.num, fnt, 9, "OUTLINE") end
        end
        b.zbadge = g
    end
    b.zbadge.num:SetText(tostring(i))
    b.zbadge:Show()
end

-- ---------- 重叠处理（纯计算，离线测试直接调） ----------
-- 点错开：ds = { { x, y, r, cur = bool, i = 步号 }, … }（画布坐标）；两点圆心距 < 半径和 + gap → 非当前点（都不是当前 = 编号大的）往外推开
function Z.Spread(ds, gap, w, h)
    gap = gap or 2
    for _ = 1, 3 do
        local moved = false
        for a = 1, #ds do
            for b = a + 1, #ds do
                local p, q = ds[a], ds[b]
                local need = (p.r + q.r) / 2 + gap
                local dx, dy = q.x - p.x, q.y - p.y
                local dd = math.sqrt(dx * dx + dy * dy)
                if dd < need then
                    local mv = q
                    if q.cur or (not p.cur and p.i > q.i) then mv, dx, dy = p, -dx, -dy end
                    if dd < 0.01 then dx, dy, dd = 0.7071, -0.7071, 1 end
                    local k = (need - dd) / dd
                    mv.x, mv.y = mv.x + dx * k, mv.y + dy * k
                    if w then mv.x = math.max(mv.r / 2, math.min(w - mv.r / 2, mv.x)) end
                    if h then mv.y = math.max(mv.r / 2, math.min(h - mv.r / 2, mv.y)) end
                    moved = true
                end
            end
        end
        if not moved then break end
    end
    return ds
end

-- 名字标签放哪边：右 / 左 / 上 / 下 里第一个不压别的点、已放好的标签、不出画布的；都压 → 右
--   d = { x, y, r }；lw / lh 标签宽高；others = 别的点；placed = 已放好的标签矩形 { x0, y0, x1, y1 }
function Z.LabelSide(d, lw, lh, others, placed, w, h)
    local function rect(side)
        local g = d.r / 2 + 2
        if side == "R" then return d.x + g, d.y - lh / 2, d.x + g + lw, d.y + lh / 2 end
        if side == "L" then return d.x - g - lw, d.y - lh / 2, d.x - g, d.y + lh / 2 end
        if side == "T" then return d.x - lw / 2, d.y - g - lh, d.x + lw / 2, d.y - g end
        return d.x - lw / 2, d.y + g, d.x + lw / 2, d.y + g + lh
    end
    local function hit(x0, y0, x1, y1)
        if w and (x0 < 0 or x1 > w or y0 < 0 or y1 > h) then return true end
        for _, o in ipairs(others) do
            local rr = o.r / 2
            if o ~= d and o.x + rr > x0 and o.x - rr < x1 and o.y + rr > y0 and o.y - rr < y1 then return true end
        end
        for _, q in ipairs(placed) do
            if q[3] > x0 and q[1] < x1 and q[4] > y0 and q[2] < y1 then return true end
        end
        return false
    end
    for _, side in ipairs({ "R", "L", "T", "B" }) do
        local x0, y0, x1, y1 = rect(side)
        if not hit(x0, y0, x1, y1) then return side, { x0, y0, x1, y1 } end
    end
    local x0, y0, x1, y1 = rect("R")
    return "R", { x0, y0, x1, y1 }
end

local ANCH = { R = { "LEFT", "RIGHT", 2, 0 }, L = { "RIGHT", "LEFT", -2, 0 }, T = { "BOTTOM", "TOP", 0, 2 }, B = { "TOP", "BOTTOM", 0, -2 } }

function ns.DnavZoomAttach(cv)
    if not cv or rawget(cv, "zoomer") then return end
    cv.zv = { z = 1 }
    if cv.EnableMouseWheel then cv:EnableMouseWheel(true) end
    cv:SetScript("OnMouseWheel", function(self, delta) Z.Wheel(self, delta) end)
    cv:SetScript("OnMouseDown", function(self, btn) if btn == "LeftButton" then Z.DragStart(self) end end)
    cv:SetScript("OnMouseUp", function(self) Z.DragStop(self) end)
    cv:SetScript("OnHide", function(self) if rawget(self, "zdrv") then Z.DragStop(self) end end)
    cv.zdrv = CreateFrame("Frame", nil, cv)
    cv.zdrv:Hide()
    local acc = 0
    cv.zdrv:SetScript("OnUpdate", function(_, el)
        acc = acc + (tonumber(el) or 0)
        if acc < 0.033 then return end
        acc = 0
        Z.DragStep(cv)
    end)
    -- 底板：羊皮纸色底 + 深色边框（纯色）
    if cv.bg then call(cv.bg.SetColorTexture, cv.bg, 0.27, 0.22, 0.15, 0.96) end
    cv.zedge = {}
    for j, pt in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local e = cv:CreateTexture(nil, "OVERLAY", nil, 7)
        call(e.SetColorTexture, e, 0.1, 0.07, 0.04, 1)
        e:SetPoint(pt[1], cv, pt[1]); e:SetPoint(pt[2], cv, pt[2])
        if j <= 2 then e:SetHeight(2) else e:SetWidth(2) end
        cv.zedge[j] = e
    end
    -- 复位（缩放 / 拖过才显示，「放大」按钮左边）
    local b = CreateFrame("Button", nil, cv, "UIPanelButtonTemplate")
    if ns.SkinButton then pcall(ns.SkinButton, b) end
    b:SetSize(40, 16); b:SetText(L("复位", "Reset"))
    b:SetScript("OnClick", function() Z.DoReset(cv) end)
    b:SetScript("OnEnter", function(self) tip(self, L("回到默认视图", "Back to the default view")) end)
    b:SetScript("OnLeave", untip)
    if cv.zoom then b:SetPoint("RIGHT", cv.zoom, "LEFT", -3, 0) else b:SetPoint("TOPRIGHT", cv, "TOPRIGHT", -50, -3) end
    b:Hide()
    cv.zreset = b
    -- 「?」：完整说明（放大按钮下面）
    local q = CreateFrame("Button", nil, cv, "UIPanelButtonTemplate")
    if ns.SkinButton then pcall(ns.SkinButton, q) end
    q:SetSize(16, 16); q:SetText("?")
    if cv.zoom then q:SetPoint("TOPRIGHT", cv.zoom, "BOTTOMRIGHT", 0, -3) else q:SetPoint("TOPRIGHT", cv, "TOPRIGHT", -3, -22) end
    q:SetScript("OnEnter", function(self) tip(self, L("地图说明", "Map help"), Z.HelpLines(cv)) end)
    q:SetScript("OnLeave", untip)
    cv.zhelp = q
    -- 左下角半透明小缩放条「- 100% +」（11-18「优化视图」：别挡地形 → 更小、更淡，鼠标移上去才清楚）
    local bar = CreateFrame("Frame", nil, cv)
    bar:SetFrameLevel((cv.GetFrameLevel and cv:GetFrameLevel() or 1) + 8)
    bar:SetSize(70, 14); bar:SetPoint("BOTTOMLEFT", cv, "BOTTOMLEFT", 3, 3)
    bar.bg = bar:CreateTexture(nil, "BACKGROUND"); bar.bg:SetAllPoints(); call(bar.bg.SetColorTexture, bar.bg, 0, 0, 0, 0.35)
    local function fade(on) call(bar.SetAlpha, bar, on and 1 or 0.55) end
    local function zb(txt, f, anchor, dx)
        local x = CreateFrame("Button", nil, bar)
        x:SetSize(16, 14); x:SetPoint(anchor, bar, anchor, dx, 0)
        x.t = x:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); x.t:SetPoint("CENTER", 0, 1); x.t:SetText(txt)
        x:SetScript("OnClick", function() Z.ZoomBtn(cv, f) end)
        x:SetScript("OnEnter", function() fade(true) end)
        x:SetScript("OnLeave", function() fade(false) end)
        return x
    end
    bar.minus = zb("-", 1 / Z.STEP, "LEFT", 1)
    bar.plus = zb("+", Z.STEP, "RIGHT", -1)
    bar.pct = CreateFrame("Button", nil, bar)
    bar.pct:SetSize(36, 14); bar.pct:SetPoint("CENTER")
    bar.pct.t = bar.pct:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); bar.pct.t:SetPoint("CENTER")
    bar.pct:SetScript("OnClick", function() Z.DoReset(cv) end)
    bar.pct:SetScript("OnEnter", function(self) fade(true); tip(self, L("缩放", "Zoom"),
        L("滚轮：以鼠标为中心缩放\n按住左键拖动：平移\n点这里：回到默认视图", "Wheel: zoom at the cursor\nDrag: pan\nClick: back to the default view")) end)
    bar.pct:SetScript("OnLeave", function() fade(false); untip() end)
    fade(false)
    cv.zbar = bar
    -- 楼层名（左下「小地图」等字样）挡地形：收起（多层的楼层按钮在左上，照样能看能切）
    if cv.floor then cv.floor:Hide() end
    if cv.floorBg then cv.floorBg:Hide() end
    -- 一个首领坐标都没有时的说明（图中间偏上）
    -- 11-21「UI优化下」：原来贴顶 -24 一行不限宽 → 压住「?」、两头被截；挪到按钮下面、限宽折行、垫半透明底
    cv.znop = cv:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    cv.znop:SetPoint("TOP", cv, "TOP", 0, -46)
    cv.znop:SetJustifyH("CENTER")
    cv.znop:Hide()
    cv.znopBg = cv:CreateTexture(nil, "OVERLAY", nil, 6)
    call(cv.znopBg.SetColorTexture, cv.znopBg, 0, 0, 0, 0.6)
    cv.znopBg:SetPoint("TOPLEFT", cv.znop, "TOPLEFT", -6, 4); cv.znopBg:SetPoint("BOTTOMRIGHT", cv.znop, "BOTTOMRIGHT", 6, -4)
    cv.znopBg:Hide()
    -- 面板底部一行图例（只改我们自己的表字段，不碰暴雪全局）
    local M = ns.DungeonNavMap
    if M and not rawget(M, "_zLegend") then
        M._zLegend = M.Legend
        M.Legend = function()
            return L("金圈 = 当前　红叉 = 已击杀　|cff8c8c8c地图右上「?」看说明|r", "Gold = current, red X = killed |cff8c8c8c(see ? on the map)|r")
        end
    end
    cv.zoomer = Z
end

-- 画完之后：复位 / 缩放条 / 头像 / 击杀叉 / 序号 / 错开重叠点 / 名字（避让）/ 没坐标说明
function Z.After(cv, d, info)
    local v = cv.zv
    local home = math.abs(v.z - 1) < 0.001 and not v.panned
    if cv.EnableMouse then cv:EnableMouse(true) end
    if home then cv.zreset:Hide() else cv.zreset:Show() end
    if cv.floor then cv.floor:Hide() end
    if cv.floorBg then cv.floorBg:Hide() end
    cv.zbar.pct.t:SetText(string.format("%d%%", math.floor(v.z * 100 + 0.5)))
    if cv.zbar.minus.SetEnabled then cv.zbar.minus:SetEnabled(v.z > (v.zmin or 1) + 0.001); cv.zbar.plus:SetEnabled(v.z < Z.ZMAX - 0.001) end
    local steps = (d and d.steps) or {}
    local mp = rawget(cv, "mp")
    local S, OX, OY = v.S or 1, v.OX or 0, v.OY or 0
    local ds, npor = {}, 0
    for _, b in ipairs(cv.dots or {}) do
        if b:IsShown() and b.step then
            local s = steps[b.step]
            local st = b.state
            local r0 = (b.GetWidth and b:GetWidth()) or 15
            local por = Z.Portrait(b, s and s.eid)
            local r = por and math.floor(r0 * ((st == "cur") and Z.PORTRAIT_K_CUR or Z.PORTRAIT_K) + 0.5) or r0
            if por then
                npor = npor + 1
                b:SetSize(r, r); b.ring:SetSize(r, r); b.fill:SetSize(r - 4, r - 4)
                b.zpor:SetSize(r - 4, r - 4); b.zpor:Show()
                if b.zpor.SetDesaturated then b.zpor:SetDesaturated(st == "kill" or st == "pass") end
                call(b.zpor.SetAlpha, b.zpor, (st == "opt") and 0.55 or 1)
                local c = Z.RING[st] or Z.RING.todo
                call(b.ring.SetColorTexture, b.ring, c[1], c[2], c[3], c[4])
                b.num:SetText("")
                badge(b, b.step)
            else
                if rawget(b, "zpor") then b.zpor:Hide() end
                if rawget(b, "zbadge") then b.zbadge:Hide() end
                call(b.ring.SetColorTexture, b.ring, 0, 0, 0, 0.95)
            end
            if st == "cur" then b.glow:SetSize(r + 6, r + 6) end   -- 金色光圈只比点大一圈（原来 +12 会盖住邻点）
            b.zhasPor = por
            if st == "kill" then
                killMark(b, r)
                b.check:Hide()
            elseif rawget(b, "zkill") then
                b.zkill:Hide()
            end
            local p = mp and mp.points and mp.points[b.step]
            if p then ds[#ds + 1] = { x = OX + p[2] * S, y = OY + p[3] * S, r = r, cur = (st == "cur"), i = b.step, b = b, s = s, st = st } end
        end
    end
    -- 点太近：错开（只动画布上的位置，不改数据）
    Z.Spread(ds, 2, v.w, v.h)
    for _, e in ipairs(ds) do
        e.b:ClearAllPoints(); e.b:SetPoint("CENTER", cv, "TOPLEFT", e.x, -e.y)
    end
    -- 名字：当前目标先放；放大到 NAME_Z 以上其余也放；四个方向挑不压东西的一边
    table.sort(ds, function(a, b) if a.cur ~= b.cur then return a.cur end return a.i < b.i end)
    local placed, names = {}, 0
    for _, e in ipairs(ds) do
        local b = e.b
        if not rawget(b, "zname") then b.zname = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall") end
        local nm = e.s and (e.s.boss or e.s.title)
        if nm and (e.cur or v.z >= Z.NAME_Z) then
            local col = (e.st == "cur" and "|cffffd100") or ((e.st == "kill" or e.st == "pass") and "|cff999999") or (e.st == "opt" and "|cffaaaaaa") or "|cffffffff"
            b.zname:SetText(col .. TW(nm) .. "|r")
            local lw = tonumber(b.zname.GetStringWidth and b.zname:GetStringWidth()) or 0
            if lw <= 0 then lw = 12 * #tostring(nm) / 3 end
            local side, rc = Z.LabelSide(e, lw, 12, ds, placed, v.w, v.h)
            placed[#placed + 1] = rc
            local a = ANCH[side]
            b.zname:ClearAllPoints(); b.zname:SetPoint(a[1], b, a[2], a[3], a[4])
            b.zname:Show()
            b.zside = side
            names = names + 1
        else
            b.zname:Hide()
        end
    end
    local any = false
    for _ in pairs((mp and mp.points) or {}) do any = true; break end
    if not any then
        cv.znop:SetText(L("这个副本暂时没有可靠的首领坐标，不标点，先按下方文字走",
            "No reliable boss coordinates for this dungeon yet; follow the text below"))
        cv.znop:SetWidth(math.max(120, (tonumber(v.w) or 300) - 40))
        cv.znop:Show(); cv.znopBg:Show()
    else
        cv.znop:Hide(); cv.znopBg:Hide()
    end
    info.zoom, info.names, info.portraits, info.route = v.z, names, npor, mp and rawget(mp, "_zr")
end
