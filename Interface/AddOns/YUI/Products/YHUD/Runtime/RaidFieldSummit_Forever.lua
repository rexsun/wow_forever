local YUI = _G.YUI
local HUD = YUI and YUI.YHUD
local F = HUD and HUD.RaidField
if not F then return end
local API, Timeline, Context = HUD.RaidAPI, HUD.RaidTimeline, HUD.RaidContext

local BOUNCE, CHARGE, WRATH, MULTI, DREAM = 1272758, 1272771, 1306794, 1288961, 1270643
local abs = math.abs

-- 公开时长、终点都可以否定候选。字段受限时只用同条仍在读的经过时间。
local function fits(r, seconds)
    return (not r.length or abs(r.length - seconds) <= .2)
        and (not r.finish or abs(r.finish - r.at - seconds) <= .35)
end

local function active(r, now, seconds, left)
    return fits(r, seconds) and now - r.at <= seconds - left
        and (not r.finish or r.finish - now >= left)
end

-- 首发有 10.558 秒先读充能的反例。进入重叠区后，须有公开身份、时长或同源充能。
local function bounceWindow(p, s, r, age, slot)
    if not p.shotBlessingAt and age >= 8 and (age < 10.4 or p.legacy81 and age <= 10.6) then return true end
    local last = s.chargedSource == (r.guid or r.unit) and s.chargedAt or slot and slot.chargedAt
    return last and (r.guid or r.unit == "boss1" or r.unit:match("^nameplate%d+$"))
        and (not p.shotBlessingAt or last > p.shotBlessingAt)
        and r.at - last >= 4 and r.at - last < 14
end

F[3340] = function(p, s, edge, r, now)
    -- 只保留首发弹射之后、同一观察位尚未收尾的第一次长条。任何结束边沿都截断配对。
    local slot = s[r.unit]
    local prior = slot and slot.chargeOpen
    if prior and edge ~= "check" then slot.chargeOpen = nil end
    if r.heldBounce and (edge == "cancel" or edge == "stop" and now-r.at < 3.85
        or edge == "success" and (not F.Match(p,r,CHARGE) or abs(now-r.at-4) > .15)) then
        Timeline:HoldBounce(p, r, now, true)
    end
    if edge ~= "start" and edge ~= "check" and edge ~= "success" then return end
    if r.channel or not r.boss or not r.bar or p.shotActor or r.guid and not r.npc then return end
    local age = F.Age(p, r.at)
    if not age or age < 7 or p.shotBlessingAt and r.at < p.shotBlessingAt + 20 then return end
    -- 只记旧阶段最后一次完读的时刻，用来排除紧邻插招。清槽后不能据此认领新阶段技能。
    if edge == "start" and not p.legacy82 and slot and slot.guid == r.guid then r.previousBow = slot.at end
    -- 多个观察位可以同毫秒成功。按槽保存原条，切目标或移除姓名板时由共享入口清掉。
    if slot and (slot.guid ~= r.guid or r.at-slot.at > 24 or age >= 40 and slot.at < p.clockOrigin + 40
        or p.shotBlessingAt and slot.at <= p.shotBlessingAt) then
        s[r.unit], slot = nil, nil
    end
    local plate = not r.npc and age >= 40 and r.unit ~= "boss1" and not API.SameBoss(r.unit)
    if plate then
        if not r.unit:match("^nameplate%d+$") then return end
        if p.legacy81 then
            if s.chargedSource ~= r.unit or not s.chargedAt or r.at-s.chargedAt > 24 then return end
        elseif age < 50 or r.show ~= true or r.power ~= 1 then return end
    end
    local bow = not p.legacy82 and (r.npc == p.boss.npc or r.show == true and r.power == 1
        and (r.unit == "boss1" or r.unit:match("^nameplate%d+$")))
    if edge == "success" then
        if not p.legacy81 and r.stopAt and now-r.stopAt > .15 then return end
        if abs(now - r.at - 4) <= .15 and fits(r, 4) and F.Match(p, r, CHARGE) then
            if p.legacy81 then
                s.chargedAt, s.chargedSource = r.at, r.guid or r.unit
                return
            end
            if r.guid then s.chargedAt, s.chargedSource = r.at, r.guid end
            r.chargedAt, s[r.unit] = r.at, r
        elseif not p.legacy81 and abs(now - r.at - 2) <= .15 and fits(r, 2) and F.Match(p, r, BOUNCE) then
            if bow and not r.stopAt then Timeline:ChargeWindow(p, r.at, now, r.previousBow) end
            r.bounceAt, r.chargedAt, s[r.unit] = r.at, slot and slot.chargedAt, r
        elseif bow and r.chargeChecked and r.chargeFrom and not r.stopAt and F.Match(p,r,CHARGE)
            and abs(now-r.chargeFrom-4) <= .15 and now-r.at >= 2.25 then
            -- 拼接只给下一格参考，不能给随后弹射提供已确认的充能前招。
            Timeline:ChargeWindow(p, r.chargeFrom, now, nil, true)
        end
        return
    end
    -- 回场后匿名姓名板先验一次同条完读，再复查下一条。短条本身不能授权弹射。
    if plate and not slot and not p.legacy81 then return end
    if edge == "start" then
        local timed = r.length or r.finish
        if fits(r, 2) and F.Match(p, r, BOUNCE) and (timed or not p.legacy81 and (r.id or r.name and r.name ~= "")
            or bounceWindow(p, s, r, age, slot)) then
            r.arrow = BOUNCE
            F.After(p, r, .45)
        elseif fits(r, 4) and F.Match(p, r, CHARGE) and (age < 40 or p.legacy81 or Context:Observes(p.items.cue1272771)) then
            r.arrow = CHARGE
            if bow and slot and slot.bounceAt and not slot.chargedAt and age < 20 and not timed
                and not r.id and not r.token and not p.shotBlessingAt and r.at-slot.bounceAt <= 8 then
                if not prior then
                    slot.chargeOpen = r
                elseif prior.bar ~= r.bar and r.at-prior.at >= .3 and r.at-prior.at <= 1.75 then
                    r.chargeFrom = prior.at
                end
            end
            F.After(p, r, timed and .45 or 2.25)
        end
    elseif r.arrow and F.Match(p, r, r.arrow) then
        if r.arrow == BOUNCE then
            if active(r, now, 2, .8) then F.Cue(p, r, BOUNCE, now) end
        elseif active(r, now, 4, 1) and (r.length or r.finish or now - r.at >= 2.2) then
            if r.chargeFrom and bow and not (r.length or r.finish) then r.chargeChecked = true end
            if slot and slot.bounceAt and age < 40 then
                Timeline:HoldBounce(p, r, now, false, slot.bounceAt)
            end
            F.Cue(p, r, CHARGE, now)
        end
    end
end

-- 两名女猎手各验自己的原条。同波合声，不干预画面的双条交接。
F[3342] = function(p, s, edge, r, now)
    if edge == "success" and not p.legacy82 then
        -- 第二声落在长者本轮两秒条内才有额外旁证。另一种两秒条和女猎手均不得接入。
        local phase = p.phaseEvidence
        if phase and phase.nextYell and phase.nextYell >= r.at and phase.nextYell <= now
            and not (p.dead or p.recovered or p.thornsDown or r.channel or r.stopAt)
            and r.boss and r.bar and r.power == 1 and r.show == false and r.spellTarget == false
            and fits(r,2) and abs(now-r.at-2) <= .12 and F.Match(p,r,1289916) then
            phase.crystalLead = now
        end
        return
    end
    if edge ~= "start" and edge ~= "check" and edge ~= "channel" then return end
    if p.thornsDown or r.level ~= -1 or r.power ~= 0
        or r.npc and r.npc ~= 254160 and r.npc ~= 254161 or r.guid and not r.npc
        or not F.Match(p, r, WRATH) then return end
    local untargeted = false
    if not p.legacy77 then
        if r.spellTarget == true then return end
        if edge == "channel" then
            -- 五秒开读之后是十五秒引导，期间可能重启。只补整波漏掉的口令，
            -- 包括明确编号开读已经报过、引导才变匿名的情况。
            local last = p.cueLast[p.items.moonWrath]
            if r.channel and fits(r, 15) and (not last or now - last >= 20) then
                F.Cue(p, r, WRATH, now)
            end
            return
        end
        untargeted = r.spellTarget == false
        if not untargeted and r.show == true then return end
    elseif r.show ~= false then return end
    if r.channel or not r.bar or not active(r, now, 5, 1.25) then return end
    -- 公开无施法目标可以提前复核。不可读时等原条越过一秒的辉光射线。
    if edge == "start" then
        F.After(p, r, untargeted and .35 or 1.3)
    elseif untargeted or now - r.at >= 1.2 then
        F.Cue(p, r, WRATH, now)
    end
end

-- 静风的倒刺也是半秒条。只在本轮火焰武装的两发窗口内，跟踪由有目标到
-- 无目标的变化。停条只会取消复查，真正的同条成功才允许喊话和续排。
local function multiWindow(p, r)
    local m = Timeline.pull == p and Timeline.multi
    local phase = p.phaseEvidence
    if not m or not m.fireAt or r.at < m.fireAt or p.recovered
        or phase and phase.weapon == 1294274 and (p.legacy81 or not phase.changed or phase.changed > m.fireAt-40) then return end
    -- 第二发成功会清空 due，不能从已经更新的 shotAt 再推第三发。
    if m.shotAt then return m.due and abs(r.at - m.due) <= 2 end
    local age = r.at - m.fireAt
    return age >= 7 and age <= 14
end

F[3343] = function(p, s, edge, r, now)
    if not r.boss or not r.bar or p.dead or p.recovered then return end
    -- 换目标、移除姓名板会清理对应槽。不同观察位的同帧前招不能互相覆盖。
    local key = p.legacy81 and "fireLead" or r.unit
    local prior = s[key]
    if edge == "channel" or edge == "start" then s[key] = nil end
    if edge == "channel" then
        -- 不能读取当前目标时，以火焰武装窗口内的半秒前招成功配对紧随其后的引导。
        if not prior or not prior.fireLead or now-prior.at < .75 or now-prior.at > 1.75
            or prior.unit ~= r.unit or prior.guid ~= r.guid or not F.Match(p,r,MULTI)
            or not p.legacy81 and prior.currentTarget == true and r.currentTarget == true
                and prior.id ~= 1293958 and r.id ~= MULTI
            or not (multiWindow(p,prior) or Timeline:MultiLead(p,now)) then return end
        F.Cue(p,r,MULTI,now)
        F.Multi(p,now)
        return
    end
    if r.channel or p.legacy81 and not multiWindow(p,r) then return end
    if edge == "start" and prior and prior.windAt and prior.guid == r.guid and prior.bar ~= r.bar
        and r.at >= prior.windAt and r.at-prior.windAt <= 2.5 and fits(r,1) and F.Match(p,r,1288850) then
        r.windLead = prior.windAt
    elseif not p.legacy81 and edge == "success" and (not r.stopAt or now-r.stopAt <= .15) then
        if abs(now-r.at-3) <= .15 and fits(r,3) and F.Match(p,r,1285990) then
            r.windAt, s[r.unit] = now, r
            return
        elseif r.windLead and abs(now-r.at-1) <= .12 and fits(r,1) and F.Match(p,r,1288850) then
            Timeline:PrepareMulti(p,r.windLead,now)
            return
        end
    end
    if not fits(r,.5)
        or not (F.Match(p,r,MULTI) or F.Match(p,r,1293958)) then return end
    -- 换火只由前招预测时，保留完整的短条成功和同源引导，目标变化不能单独确认首发。
    if edge == "start" and multiWindow(p,r) and not Timeline.multi.pendingFire and F.Match(p,r,MULTI) then
        if r.currentTarget == true then
            r.multiTarget = true
            F.After(p,r,.42)
        end
    elseif edge == "check" and r.multiTarget then
        r.multiLost = r.currentTarget == false
    elseif edge == "success" and now-r.at >= .32 and now-r.at <= .72
        and (p.legacy81 or not r.stopAt or r.stopAt-r.at >= .32) then
        if r.multiTarget and multiWindow(p,r) and F.Match(p,r,MULTI)
            and (r.multiLost or not r.stopAt and API.TargetPresent(r.unit) == false) then
            F.Cue(p,r,MULTI,now)
            F.Multi(p,now)
        elseif F.Match(p,r,1293958) then
            r.fireLead, s[key] = true, r
        end
    end
end

-- 尼苏斯首轮入梦预计在开战 50–62 秒读完。原条持续越过三秒吐息后才给
-- 有法力条的玩家准备回蓝，不在这里确认入梦、本人增益或苏醒。
F[3348] = function(p, s, edge, r, now)
    if edge ~= "start" and edge ~= "check" then return end
    if r.channel or not r.boss or not r.bar or not F.Match(p, r, DREAM) or not API.UsesMana("player") then return end
    local age, phase = F.Age(p, r.at), p.phaseEvidence
    if not age or age < 45 or age > 57 or phase and (phase.dreamSuccess or phase.woke or phase.buff)
        or not active(r, now, 5, 1.15) then return end
    if edge == "start" then
        F.After(p, r, 3.3)
    elseif now - r.at >= 3.2 then
        F.Cue(p, r, DREAM, now)
    end
end
