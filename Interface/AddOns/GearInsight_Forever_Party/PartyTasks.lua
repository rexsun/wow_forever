-- HOLD：队长分配 · 当前分配表 / 我的任务 / 按分配表提醒 / 队长汇总（设计稿 docs/forever/party-status-design.md 第 4 节）
--   PP.cur = 现在生效的分配表（nil = 没有 → 检查器和以前一模一样）。只在这支队伍里有效：离队就清；存一份在 ns.db.party.last（/reload 后 2 小时内接得上）
--   ① 给检查器：PP.Own() → 负责表 { [服务键] = { [队员名] = 负责人 } }, 只提醒负责人（设置 party.onlymine）
--   ② 我的任务：收到 / 变更时本地一行「XX 分配给你：耐力 → 2、3 队；神圣之灵 → 全队」；小面板底下一行「我的任务 2/3：…」
--   ③ 队长：负责人离队 / 掉线 60 秒 → 本地一行提示（⛔ 不自动改派：面板上点「按建议改派」才改、才下发）；
--      就位确认 / 进副本 / 点「检查」→ 一行汇总；「有人缺超过 2 分钟提醒我」默认关
--   ④ 圣骑士：PP.BlessFor(职业) 给 PallyBless.lua 的 PB.ClassPref 问（队长分的祝福压过自己设的；⛔ 不写 ns.db.pally；设置 party.accept 可关）
-- ⛔ 全部只在本地显示（B.Tell / ns.Print），没有任何聊天发言；不建框体、不建 OnUpdate
local _, ns = ...; ns = _G.GearInsightForever or ns
local PP = ns and ns.PartyPlan
local B = ns and ns.BuffCheck
if not (PP and B and PP.Sync) or PP.Set then return end

local S = PP.Sync
local BYK, short, ask = PP.BYK, PP.Short, PP.Ask
local function L(zh, en) return ns.L and ns.L(zh, en) or zh end
local function gt() return (GetTime and GetTime()) or 0 end
local function wall() return (time and time()) or 0 end
local ownCache, rosterDirty = nil, true
PP.gone = {}            -- [负责人] = "left" | "off"
local ST = { off = {}, said = {}, miss = {}, at = -999, due = false }

-- ---------- 我的条目 / 文字 ----------
function PP.MyEntries(plan)
    local out, me = {}, PP.Me()
    for _, e in ipairs(plan and plan.a or {}) do if e.who == me then out[#out + 1] = e end end
    return out
end
local function mineText(plan)
    local p = {}
    for _, e in ipairs(PP.MyEntries(plan)) do p[#p + 1] = PP.SvcName(e.s) .. " → " .. PP.ToText(e.to, false, e.s) end
    return table.concat(p, L("；", "; "))
end
function PP.MineText(plan)
    plan = plan or PP.cur
    local t = plan and mineText(plan) or ""
    if t == "" then return nil end
    return string.format(L("%s 分配给你：", "%s assigned you: "), plan.by or "?") .. t
end

-- ---------- 当前表 ----------
function PP.Set(plan, why)
    local before = PP.cur and mineText(PP.cur) or ""
    PP.cur, ownCache = plan, nil
    PP.gone, ST.said, ST.miss = {}, {}, {}
    if type(ns.db) == "table" then PP.DB().last = { at = wall(), plan = PP.Copy(plan) } end
    local now = mineText(plan)
    if why ~= "restore" and now ~= before and plan.by ~= PP.Me() and PP.Opt("mine") then
        if now == "" then B.Tell(string.format(L("%s 改了分配：你现在没有任务", "%s changed assignments: nothing for you now"), plan.by or "?"))
        else B.Tell(PP.MineText(plan)) end
    end
    local PB = ns.PallyBless
    if PB and PB.Refresh then pcall(PB.Refresh); if PB.Broadcast then pcall(PB.Broadcast, true) end end
    if why ~= "restore" then pcall(B.Update, "plan") end
    local UI = ns.PartyUI
    if UI and UI.OnPlan then pcall(UI.OnPlan, why) end
    return plan
end
function PP.Clear()
    if not PP.cur and not PP.DB().last then return end
    PP.cur, ownCache = nil, nil
    PP.gone, ST.said, ST.miss, ST.off = {}, {}, {}, {}
    PP.DB().last = nil
    local PB = ns.PallyBless
    if PB and PB.Refresh then pcall(PB.Refresh) end
    local UI = ns.PartyUI
    if UI and UI.OnPlan then pcall(UI.OnPlan, "clear") end
end

-- ---------- 给检查器的负责表 ----------
function PP.Own(members)
    local plan = PP.cur
    if not plan then return nil end
    if not ownCache or rosterDirty then
        ownCache, rosterDirty = PP.Expand(plan, PP.Roster(members)), false
    end
    return ownCache, PP.Opt("onlymine")
end

-- ---------- 团本方案模板 + 团长未刷盯防 + 离队改派 + /gi ps probe（按需编译，普通队员平时不占内存）----------
local EXTRA_SRC = [=[
local PP,B,S,ns,L,wall,BYK,gt,ST=...
local SS_IDS={[20707]=true,[20762]=true,[20763]=true,[20764]=true,[20765]=true,[27239]=true}
local function isLead(plan,r)
 if not plan then return false end
 if r.raid then return PP.MayEdit(r) end
 local m=PP.Find(r,PP.Me())
 return (m and m.rank>=2) or plan.by==PP.Me()
end
function PP.Slackers(rows,plan,roster)
 plan=plan or PP.cur;if not plan then return {} end
 roster=roster or PP.Roster(B.members)
 local by,order,seenT={},{},{}
 local function rec(who,tag,detail,sev)
  local o=by[who]
  if not o then
   local m=PP.Find(roster,who)
   o={who=who,cls=m and m.cls,items={},sev=sev or 2}
   by[who]=o;order[#order+1]=o
  end
  if (sev or 2)<o.sev then o.sev=sev end
  o.items[#o.items+1]={tag=tag,detail=detail,sev=sev or 2}
 end
 for _,e in ipairs(plan.a or {}) do
  local s=BYK[e.s]
  local g=PP.gone and PP.gone[e.who]
  if g or not PP.Find(roster,e.who) then
   rec(e.who,PP.SvcName(e.s)..(g=="off" and L("掉线"," off") or L("离队"," left")),PP.SvcName(e.s)..(g=="off" and L("（掉线）"," (offline)") or L("（离队）"," (left)")),0)
  elseif s and s.t then
   local dk=e.who.."\0"..s.t.k
   if not seenT[dk] then
    seenT[dk]=true
    for _,row in ipairs(rows or {}) do
     if row.t==s.t then
      local w=row.who and row.who[e.who]
      local nm=B.Name(row.t)
      if w and #w.miss>0 then
       rec(e.who,nm..string.format(L("缺%d","-%d"),#w.miss),nm..string.format(L("缺%d（%s）"," miss %d (%s)"),#w.miss,table.concat(w.miss,L("、",", "))),1)
      elseif w and #w.soon>0 then
       local sn={};for _,x in ipairs(w.soon) do sn[#sn+1]=PP.Short(x.name) end
       rec(e.who,nm..string.format(L("快到期%d"," exp %d"),#w.soon),nm..string.format(L("快到期（%s）"," expiring (%s)"),table.concat(sn,L("、",", "))),2)
      end
     end
    end
   end
  elseif s and s.auraKey then
   for _,row in ipairs(rows or {}) do
    if row.t and row.t.k=="aura" and row.qs then
     for _,q in ipairs(row.qs) do
      if q.n==e.who then
       if q.st=="off" then rec(e.who,L("光环未开","no aura"),PP.SvcName(e.s)..L("未开"," off"),1)
       elseif q.st=="on" and q.s and q.s.k~=s.auraKey then local wn=L(q.s.cn,q.s.en);rec(e.who,L("开错:","wrong:")..wn,string.format(L("应开%s，开了%s","need %s, on %s"),PP.SvcName(e.s),wn),2) end
      end
     end
    end
   end
  elseif s and s.ss then
   local tgt=tostring(e.to or ""):match("^n:([^,]+)")
   if tgt and PP.Find(roster,tgt) then
    local has=false
    for _,m in ipairs(B.members or {}) do
     if PP.Short(m.name)==tgt and m.auras then for _,a in ipairs(m.auras) do if a.sid and SS_IDS[a.sid] then has=true end end end
    end
    if not has then rec(e.who,L("灵魂石待绑","SS pend"),string.format(L("灵魂石待绑→%s","SS pending -> %s"),tgt),2) end
   end
  end
 end
 table.sort(order,function(a,b) if a.sev~=b.sev then return a.sev<b.sev end return a.who<b.who end)
 return order
end
function PP.MissCount(rows)
 local plan=PP.cur;if not plan then return nil end
 local r=PP.Roster(B.members)
 if not isLead(plan,r) then return nil end
 return #PP.Slackers(rows,plan,r)
end
function PP.MissTip(rows)
 local plan=PP.cur;if not plan then return nil end
 local r=PP.Roster(B.members)
 local sl=PP.Slackers(rows,plan,r)
 local out={{#sl>0 and string.format(L("|cfffb7185未刷盯防|r · %d 人未就绪","|cfffb7185Unbuffed|r · %d pending"),#sl) or L("|cff4ade80未刷盯防|r · 全员已刷 √","|cff4ade80Monitor|r · All buffed √"),1,1,1}}
 for _,o in ipairs(sl) do
  local d={};for _,it in ipairs(o.items) do d[#d+1]=it.detail end
  out[#out+1]={o.who.."："..table.concat(d,L("；","; ")),o.sev<=1 and 1 or 1,o.sev<=1 and 0.45 or 0.82,o.sev<=1 and 0.45 or 0.25}
 end
 out[#out+1]={L("左键点此打开「未刷」列表（可一键催补）","Click to open Unbuffed list"),0.62,0.72,0.84}
 return out
end
function PP.MineLine(rows)
 local plan=PP.cur;if not plan then return nil end
 local r=PP.Roster(B.members)
 local lines={}
 if PP.Opt("mine") then
  local mine=PP.MyEntries(plan)
  if #mine>0 then
   local me,done,p=PP.Me(),0,{}
   local exp=PP.Expand(plan,r)
   for _,e in ipairs(mine) do
    local s,ok=BYK[e.s],true
    if s and s.t then
     for _,row in ipairs(rows or {}) do
      if row.t==s.t then local w=row.who and row.who[me];if w and #w.miss>0 then ok=false end end
     end
    elseif s and s.auraKey then
     for _,row in ipairs(rows or {}) do
      if row.t and row.t.k=="aura" and row.qs then for _,q in ipairs(row.qs) do if q.n==me then ok=(q.st=="on" and q.s and q.s.k==s.auraKey) end end end
     end
    end
    if ok then done=done+1 end
    p[#p+1]=PP.SvcName(e.s).."→"..PP.ToNames(e,r,exp)..(ok and " |cff33ff66√|r" or " |cffff4d40×|r")
   end
   lines[#lines+1]=string.format(L("|cff66ccff我的任务 %d/%d|r：","|cff66ccffMy tasks %d/%d|r: "),done,#mine)..table.concat(p,"  ")
  end
 end
 if isLead(plan,r) then
  local sl=PP.Slackers(rows,plan,r)
  if #sl>0 then
   local ps={}
   for i=1,math.min(#sl,4) do
    local o=sl[i];local t={};for _,it in ipairs(o.items) do t[#t+1]=it.tag end
    ps[#ps+1]=o.who.."("..table.concat(t,"/")..")"
   end
   if #sl>4 then ps[#ps+1]=string.format(L("…共%d人"," +%d"),#sl) end
   lines[#lines+1]=string.format(L("|cfffb7185未刷(%d人)：|r","|cfffb7185Unbuffed(%d): |r"),#sl)..table.concat(ps," · ")
  else
   lines[#lines+1]=L("|cff4ade80未刷监控：全员已刷 √|r","|cff4ade80Monitor: all buffed √|r")
  end
 end
 return #lines>0 and table.concat(lines,"\n") or nil
end
function PP.LeadText(rows)
 local parts,planned={},false
 for _,row in ipairs(rows or {}) do
  if row.planned then
   planned=true
   local p,n={},0
   for who,r in pairs(row.who or {}) do if #r.miss>0 then p[#p+1]=who.." "..#r.miss;n=n+#r.miss end end
   table.sort(p)
   if n>0 then parts[#parts+1]=string.format(L("%s 缺 %d（%s）","%s missing %d (%s)"),B.Name(row.t),n,table.concat(p,L("、",", "))) end
  end
 end
 if not planned and not PP.cur then return nil end
 if PP.cur then
  for _,e in ipairs(PP.cur.a or {}) do
   local s=BYK[e.s]
   if s and s.auraKey then
    for _,row in ipairs(rows or {}) do
     if row.t and row.t.k=="aura" and row.qs then
      for _,q in ipairs(row.qs) do
       if q.n==e.who then
        if q.st=="off" then parts[#parts+1]=e.who..L(" 光环未开"," aura off")
        elseif q.st=="on" and q.s and q.s.k~=s.auraKey then parts[#parts+1]=e.who..L(" 光环开错"," wrong aura") end
       end
      end
     end
    end
   end
  end
 end
 if #parts==0 then return L("分配检查：都加上了","Assignments: all covered") end
 return L("分配检查：","Assignments: ")..table.concat(parts,L("；","; "))
end
function PP.Templates() local d=PP.DB();if type(d.tpls)~="table" then d.tpls={} end;return d.tpls end
function PP.SaveTemplate(n,p)
 n=type(n)=="string" and n:gsub("^%s+",""):gsub("%s+$","") or ""
 if n=="" or not(p and p.a and #p.a>0) then return false end
 PP.Templates()[n]={a=PP.Copy(p).a,at=wall()};return true
end
function PP.LoadTemplate(n)
 local t=PP.Templates()[n];if not(t and type(t.a)=="table") then return nil end
 local c=PP.Copy({v=PP.V,rev=PP.cur and PP.cur.rev or 0,tpl=n,a=t.a})
 for _,e in ipairs(c.a) do e.m=1 end;return c
end
function PP.DeleteTemplate(n) local t=PP.Templates();if not t[n] then return false end;t[n]=nil;return true end
function PP.Reassign(name,plan,roster)
 plan=PP.Copy(plan or PP.cur);roster=roster or PP.Roster(B.members)
 local redo,man,keep={},{},{}
 for _,e in ipairs(plan.a) do if e.who==name then redo[e.s]=true end end
 for _,e in ipairs(plan.a) do if e.who~=name then if not redo[e.s] then keep[#keep+1]=e elseif e.m then keep[#keep+1]=e;man[e.s]=true end end end
 local left={raid=roster.raid};for _,m in ipairs(roster) do if m.name~=name then left[#left+1]=m end end
 for _,e in ipairs(PP.Suggest(left)) do if redo[e.s] and not man[e.s] then keep[#keep+1]=e end end
 plan.a=keep;return plan
end
function PP.Probe()
 local tot,got=0,0
 for _,m in ipairs(B.members or B.Members()) do if not m.me then for _,a in ipairs(m.auras or {}) do tot=tot+1;if a.exp and a.exp>0 then got=got+1 end end end end
 ns.Print(string.format(L("探针 · 别人身上认得的 BUFF：%d 个，其中读得到到期时间 %d 个","Probe · known buffs on others: %d, with readable expiry: %d"),tot,got))
 local st=S.stat
 ns.Print(string.format(L("探针 · 插件消息：队伍频道发出 %d · 密语发出 %d · 失败 %d · 收到别人 %d · 不认的 %d · 最近返回 %s · 收到自己的回声 %s · 队伍频道 %s","Probe · addon msgs: group sent %d · whispers %d · failed %d · received %d · dropped %d · last result %s · own echo %s · group channel %s"),st.sent,st.whisper,st.fail,st.recv,st.drop,tostring(st.code or "-"),S.echo and L("有","yes") or L("还没有","not yet"),S.groupOk==false and L("不通（改逐个密）","down (whispering)") or S.groupOk and L("通","ok") or L("还没验出来","unknown")))
 local n=0;for _ in pairs(PP.caps) do n=n+1 end
 ns.Print(string.format(L("探针 · 报到过的队友 %d 个；现在的分配表：%s","Probe · mates who said hello: %d; current plan: %s"),n,PP.cur and string.format("#%d %s（%d）",PP.cur.rev,PP.cur.by or "?",#PP.cur.a) or L("没有","none")))
 S.Hello(true)
 ns.Print(L("探针 · 刚发了一条报到，几秒后再打一次 /gi ps probe 看「回声」和「最近返回」","Probe · sent a hello; run /gi ps probe again in a few seconds"))
 return true
end
function PP.BlessFor(c)
 local plan=PP.cur;if not plan or not PP.Opt("accept") then return nil end
 local me,any,mine,fuzzy=PP.Me(),false,nil,false
 for _,e in ipairs(plan.a) do
  local s=BYK[e.s]
  if s and s.pb then
   any=true
   if e.who==me then
    if e.to=="*" then mine=mine or s.pb
    elseif e.to:sub(1,2)=="c:" then for x in e.to:sub(3):gmatch("[^,]+") do if x==c then mine=mine or s.pb end end
    else fuzzy=true end
   end
  end
 end
 if not any then return nil end;if mine then return mine end;if fuzzy then return nil end;return "0"
end
function PP.Tick(rows,me,why,members)
 local UI=ns.PartyUI;if UI and UI.OnTick then pcall(UI.OnTick) end
 local plan=PP.cur;if not plan then return end
 local roster,now,gone,fresh=PP.Roster(members),gt(),{},{}
 for _,e in ipairs(plan.a) do
  local m=PP.Find(roster,e.who)
  if not m then gone[e.who]="left"
  elseif not m.online then ST.off[e.who]=ST.off[e.who] or now;if now-ST.off[e.who]>=60 then gone[e.who]="off" end
  else ST.off[e.who]=nil end
 end
 for n in pairs(gone) do if not ST.said[n] then ST.said[n]=true;fresh[#fresh+1]=n end end
 for n in pairs(ST.said) do if not gone[n] then ST.said[n]=nil end end
 PP.gone=gone
 local lead=PP.MayEdit(roster) and (roster.raid or plan.by==PP.Me())
 if lead and #fresh>0 then
  table.sort(fresh)
  for _,n in ipairs(fresh) do
   local sv,seen={},{}
   for _,e in ipairs(plan.a) do if e.who==n and not seen[e.s] then seen[e.s]=true;sv[#sv+1]=PP.SvcName(e.s) end end
   B.Tell(string.format(L("%s %s：%s 没人负责（/gi ps 里点「按建议改派」）","%s %s: %s uncovered (/gi ps > Reassign)"),n,gone[n]=="left" and L("走了","left") or L("掉线了","is offline"),table.concat(sv,L("、",", "))))
  end
  if UI and UI.OnPlan then pcall(UI.OnPlan,"gone") end
 end
 if not lead then return end
 if why=="ready" or ST.due then ST.due=false;B.Tell(PP.LeadText(rows))
 elseif PP.Opt("lead") then
  local late=false
  for _,row in ipairs(rows) do
   if row.planned and #row.miss>0 then ST.miss[row.t.k]=ST.miss[row.t.k] or now;if now-ST.miss[row.t.k]>=120 then late=true end
   else ST.miss[row.t.k]=nil end
  end
  if late and now-ST.at>=B.REPEAT then ST.at=now;B.Tell(PP.LeadText(rows)) end
 end
end
function PP.Slash(rest)
 if rest=="probe" or rest=="探针" then return PP.Probe() end
 if rest=="未刷" or rest=="miss" or rest=="缺口" then if ns.PartyUI and ns.PartyUI.OpenMiss then ns.PartyUI.OpenMiss();return true end end
 if rest=="检查" or rest=="check" then pcall(B.Update,"check");ns.Print(PP.LeadText(B.rows) or L("还没有分配表（/gi ps 打开面板出一份）","No assignments yet (/gi ps)"));return true end
 return false
end
]=]
local function loadExtra()
    if not EXTRA_SRC then return end
    local fn = (loadstring or load)(EXTRA_SRC, "=PartyExtra")
    EXTRA_SRC = nil
    if fn then fn(PP, B, S, ns, L, wall, BYK, gt, ST) end
end
for k in ("Slackers MissCount MissTip MineLine LeadText Templates SaveTemplate LoadTemplate DeleteTemplate Reassign Probe BlessFor Tick Slash"):gmatch("%S+") do
    PP[k] = function(...) loadExtra(); return PP[k](...) end
end
function PP.OnEvent(e)
    if e == "GROUP_ROSTER_UPDATE" then rosterDirty = true; S.Group()
    elseif e == "PLAYER_ENTERING_WORLD" then
        rosterDirty = true
        S.Group()
        local ok, inInst = pcall(IsInInstance or function() end)
        if ok and inInst and not (ns.Secret and ns.Secret(inInst)) then ST.due = true end
    end
end

-- ---------- 设置：加载后补进「要 BUFF」组（总开关在 _Group 的 BuffCheckHook.lua）----------
do
    local g, all = ns.SettingsGroup and ns.SettingsGroup("buffask"), ns._SettingsItems
    if g and all then
        local keys = "分配 队长 团长 做水 灵魂石 祝福 任务 就位 assign leader water task"
        local function apply(k, v)
            PP.SetOpt(k, v); ownCache = nil
            local PB = ns.PallyBless
            if k == "accept" and PB and PB.Refresh then pcall(PB.Refresh) end
            pcall(B.Update, "set")
        end
        for k, zh, en in ("suggest|队长分配：我是队长时自动出分配建议|Assignments: suggest a plan when I lead;asst|队长分配：团队助理也能改分配|Assignments: assistants may edit;mine|队长分配：收到分配时提示我的任务|Assignments: tell me my tasks when assigned;onlymine|队长分配：有分配表时只提醒我负责的人|Assignments: with a plan, only remind me about my targets;lead|队长分配：有人缺超过 2 分钟提醒我（队长）|Assignments: leader alert when something stays missing;accept|队长分配：队长分的祝福覆盖我自己的设置（只在这支队伍里）|Assignments: leader's blessing plan overrides my own picks (this group only)"):gmatch("([^|;]+)|([^|]+)|([^;]+)") do
            local id = "party." .. k
            if not all[id] then
                local it = { type = "check", id = id, indent = 18, keys = keys, group = g, text = L(zh, en),
                    get = function() return PP.Opt(k) end, set = function(v) apply(k, v) end }
                g.items[#g.items + 1] = it; all[id] = it
            end
        end
    end
end

-- ---------- 加载时：接上 /reload 前的表（2 小时内、发表的人还在队里），报到，8 秒没表就要一份 ----------
do
    local last = type(ns.db) == "table" and type(ns.db.party) == "table" and ns.db.party.last
    if type(last) == "table" and type(last.plan) == "table" and type(last.plan.a) == "table" and ask(IsInGroup) and wall() - (tonumber(last.at) or 0) < 7200 then
        local ok = type(last.plan.rev) == "number"
        for _, e in ipairs(last.plan.a) do
            if not (type(e) == "table" and type(e.s) == "string" and type(e.who) == "string" and type(e.to) == "string") then ok = false end
        end
        local r = ok and PP.Roster(B.members)
        if ok and (last.plan.by == PP.Me() or PP.Find(r, last.plan.by)) then
            PP.seenRev = last.plan.rev
            PP.Set(PP.Copy(last.plan), "restore")
        end
    end
    S.Group()
end
