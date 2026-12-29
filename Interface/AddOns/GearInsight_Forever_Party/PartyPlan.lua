-- HOLD：队长分配 · 服务目录 / 分配模型 / 自动建议（11-25 用户「有效帮助队长能够掌控并提醒所有应该加的BUFF，分配」）
--   设计稿 docs/forever/party-status-design.md（第 1 期：BUFF 分配闭环）。按需子插件 GearInsight_Forever_Party，由 _BuffCheck 末尾的桩加载：
--     收到第一条 GIFPS1 插件消息 / 我是队长或助理且在团队、副本里 / 点「分配」、/gi ps。没有分配表时检查器和以前一模一样。
--   ① 服务目录：检查器 B.TYPES 里的 7 种（耐力 / 智力 / 野性印记 / 神圣之灵 / 王者 / 力量 / 智慧），服务键 fort int motw spirit bless.kings bless.might bless.wis
--   ② 分配表 plan = { v = 1, rev, by, tpl, a = { { s = 服务键, who = 负责人, to = 目标写法, m = 1（手改过）}, … } }
--      目标写法：*（全队）· c:职业,…· g:小队号,…· n:名字,…· r:tank|healer|mana|melee
--      PP.Expand(plan, roster) → { [服务键] = { [队员名] = 负责人 } }（纯函数；更具体的写法优先：n > c / g / r > *）
--   ③ 自动建议 PP.Suggest(roster, flags)（纯函数）：圣骑士按名字排 #1 #2 #3 配王者 / 力量 / 智慧；
--      耐力 / 智力 / 野性印记 / 神圣之灵：5 人队给等级最高的一个人管全队；团队按小队切成连续几段，各管一段（尽量管自己所在的那段）
--      手改过的条目（m = 1）重新出建议时原样保留
-- ⛔ 状态都放这张表里的字段 / 局部变量，不往 ns / BA 加键（只多 ns.PartyPlan 一个，子插件加载后才有）；不建框体、不建 OnUpdate
local _, ns = ...; ns = _G.GearInsightForever or ns
local B = ns and ns.BuffCheck
if not B or ns.PartyPlan then return end

local PP = { V = 1, caps = {} }
ns.PartyPlan = PP
local function L(zh, en) return ns.L and ns.L(zh, en) or zh end
local function secret(v) return v ~= nil and ns.Secret ~= nil and ns.Secret(v) end
local function ask(f, ...)
    if type(f) ~= "function" then return nil end
    local ok, v = pcall(f, ...)
    if not ok or secret(v) then return nil end
    return v
end
local function short(n) return type(n) == "string" and (n:match("^([^%-]+)") or n) or n end
PP.Short, PP.Ask = short, ask
function PP.Me() return short(ask(UnitName, "player")) end

-- ---------- 设置（ns.db.party；nil = 默认）----------
function PP.DB()
    if type(ns.db) ~= "table" then return {} end
    if type(ns.db.party) ~= "table" then ns.db.party = {} end
    return ns.db.party
end
-- 默认开的项：存 false = 关；默认关的项（lead）：存 true = 开
function PP.Opt(k)
    local v = PP.DB()[k]
    if k == "lead" then return v == true end
    return v ~= false
end
function PP.SetOpt(k, on)
    local d = PP.DB()
    if k == "lead" then d[k] = on and true or nil
    elseif on then d[k] = nil else d[k] = false end
end

-- ---------- 服务目录（常规 BUFF / 圣骑祝福 / 圣骑光环 / 术士诅咒 / 灵魂石；严守无限 1.60.1 技能红线，无拯救/暗影诅咒）----------
PP.SVC, PP.BYK = {}, {}
PP.CLASSES = { "WARRIOR", "ROGUE", "HUNTER", "MAGE", "WARLOCK", "PRIEST", "DRUID", "PALADIN", "SHAMAN" }
local CLS_MAP = "|WARRIOR=战士/Warrior|ROGUE=盗贼/Rogue|HUNTER=猎人/Hunter|MAGE=法师/Mage|WARLOCK=术士/Warlock|PRIEST=牧师/Priest|DRUID=德鲁伊/Druid|PALADIN=圣骑士/Paladin|SHAMAN=萨满/Shaman|"
do
    local byT = {}
    for _, t in ipairs(B.TYPES) do byT[t.k] = t end
    local function addEx(s) PP.SVC[#PP.SVC + 1] = s; PP.BYK[s.k] = s end
    for k, tk, sub, pb, sid, cat in ("fort|fort|||21562|buff;int|int|||23028|buff;motw|motw|||21849|buff;spirit|spirit|||27681|buff;shadow|shadow|||27683|buff;bless.kings|bless|kings|K|25898|bless;bless.might|bless|might|M|25782|bless;bless.wis|bless|wis|W|25894|bless"):gmatch("([^|;]+)|([^|]+)|([^|]*)|([^|]*)|(%d+)|([^;]+)") do
        local t = byT[tk]
        if t then
            local x = t
            if sub ~= "" then for _, s in ipairs(t.sub or {}) do if s.k == sub then x = s end end end
            addEx({ k = k, t = t, sub = sub ~= "" and sub or nil, pb = pb ~= "" and pb or nil, sid = tonumber(sid) or (x.ids and x.ids[1]), cat = cat,
                cls = t.cls, lv = x.lv, mana = x.mana, melee = x.melee, cn = x.cn, en = x.en, talent = t.talent })
        end
    end
    -- 圣骑士光环（对应 BuffAura.lua 6 光环）+ 术士诅咒（无暗影诅咒）+ 灵魂石：紧凑字面量解包省字节码
    for k, ak, cn, en, lv, sid, rw in ("aura.dev|dev|虔诚光环|Devotion Aura|1|465|;aura.ret|ret|惩罚光环|Retribution Aura|16|7294|;aura.con|con|专注光环|Concentration Aura|22|19746|;aura.fir|fir|火抗光环|Fire Res Aura|36|19891|1;aura.fro|fro|冰抗光环|Frost Res Aura|32|19888|1;aura.sha|sha|暗抗光环|Shadow Res Aura|28|19876|1"):gmatch("([^|;]+)|([^|]+)|([^|]+)|([^|]+)|(%d+)|(%d+)|([^;]*)") do
        addEx({ k = k, auraKey = ak, cls = "PALADIN", lv = tonumber(lv), sid = tonumber(sid), cat = "aura", raidWide = rw == "1", cn = cn, en = en, selfOnly = true })
    end
    for k, cn, en, lv, sid in ("curse.elem|元素诅咒|CoE|32|1490;curse.reck|鲁莽诅咒|CoR|14|704;curse.weak|虚弱诅咒|CoW|4|702;curse.tong|语言诅咒|CoT|26|1714"):gmatch("([^|;]+)|([^|]+)|([^|]+)|(%d+)|(%d+)") do
        addEx({ k = k, cls = "WARLOCK", lv = tonumber(lv), sid = tonumber(sid), cat = "warlock", boss = true, cn = cn, en = en })
    end
    addEx({ k = "ss", cls = "WARLOCK", lv = 18, sid = 20707, cat = "warlock", ss = true, cn = "灵魂石", en = "Soulstone" })
end
local BYK = PP.BYK
function PP.SvcName(k, chat)
    local s = BYK[k]
    if not s then return L("？（需要更新）", "? (update needed)") end
    if chat and ns.ChatL then return ns.ChatL(s.cn, s.en) end
    return L(s.cn, s.en)
end
function PP.ClsName(c, chat)
    if not c then return "?" end
    local zh, en = CLS_MAP:match("|" .. c .. "=([^/]+)/([^|]+)|")
    if not zh then return c end
    if chat and ns.ChatL then return ns.ChatL(zh, en) end
    return L(zh, en)
end

-- ---------- 队伍名单：{ name, cls, lv, g（小队号）, rank（2 队长 / 1 助理 / 0）, online, me, role }，roster.raid ----------
function PP.Roster(members)
    members = members or B.Members()
    local raid = ask(IsInRaid) and true or false
    local info = {}
    if raid and GetRaidRosterInfo then
        for i = 1, 40 do
            local ok, n, rank, g = pcall(GetRaidRosterInfo, i)
            if ok and type(n) == "string" and not secret(n) and not secret(rank) and not secret(g) then info[n:match("^[^%- ]+") or n] = { rank = tonumber(rank) or 0, g = tonumber(g) or 1 } end
        end
    end
    local out = { raid = raid }
    for _, m in ipairs(members) do
        local n = short(m.name)
        local i = info[n]
        local r = { name = n, full = m.full or m.name, cls = m.cls, lv = m.lv or 0, online = m.online ~= false, me = m.me and true or false, g = i and i.g or 1 }
        if i then r.rank = i.rank else r.rank = ask(UnitIsGroupLeader, m.unit) and 2 or 0 end
        local role = UnitGroupRolesAssigned and ask(UnitGroupRolesAssigned, m.unit)
        if role == "TANK" or role == "HEALER" then r.role = role end
        out[#out + 1] = r
    end
    return out
end
function PP.Find(roster, name)
    for _, m in ipairs(roster) do if m.name == name then return m end end
end
-- 我能不能改 / 下发分配：团队 = 团长，助理要「助理也能改」开着；5 人队 = 谁都行（表号大的算数）
function PP.MayEdit(roster, name)
    local m = PP.Find(roster, name or PP.Me())
    if not m then return false end
    if not roster.raid then return true end
    return m.rank >= 2 or (m.rank == 1 and PP.Opt("asst"))
end

-- ---------- 目标写法 ----------
local function has(list, v)
    for x in list:gmatch("[^,]+") do if x == v then return true end end
    return false
end
function PP.Match(to, m)
    if to == "*" then return true end
    local kind, list = to:match("^(%a):(.*)$")
    if not kind then return false end
    if kind == "c" then return m.cls ~= nil and has(list, m.cls) end
    if kind == "g" then return has(list, tostring(m.g or 1)) end
    if kind == "n" then return has(list, m.name) end
    if kind == "r" then
        for r in list:gmatch("[^,]+") do
            if r == "mana" and m.cls and not B.NO_MANA[m.cls] then return true end
            if r == "melee" and m.cls and B.MELEE[m.cls] then return true end
            if r == "tank" and m.role == "TANK" then return true end
            if r == "healer" and m.role == "HEALER" then return true end
        end
    end
    return false
end
local PRI = { n = 3, c = 2, g = 2, r = 2 }
function PP.Expand(plan, roster)
    local out, pri = {}, {}
    for _, e in ipairs(plan and plan.a or {}) do
        local s = BYK[e.s]
        if s and s.t and type(e.to) == "string" and type(e.who) == "string" then
            local p = e.to == "*" and 1 or PRI[e.to:sub(1, 1)] or 0
            for _, m in ipairs(roster) do
                if B.Useful(s, m.cls) and PP.Match(e.to, m) then
                    local o, q = out[e.s], pri[e.s]
                    if not o then o, q = {}, {}; out[e.s], pri[e.s] = o, q end
                    if not o[m.name] or p > q[m.name] then o[m.name], q[m.name] = e.who, p end
                end
            end
        end
    end
    return out
end
-- ---------- 谁能给 ----------
function PP.Can(s, m)
    if m.cls ~= s.cls or not m.online or (m.lv or 0) < s.lv then return false end
    if s.talent then
        local c = PP.caps[m.name]
        if c and c.cap then return c.cap[s.k] == true end              -- 他的插件报过会不会
        if m.me then return B.Knows(s.t) end
        return B.seenTalent[s.t.k] == true                              -- 没装插件的：这次组队看见过这个 BUFF 才算
    end
    return true
end
function PP.Providers(s, roster)
    local out = {}
    for _, m in ipairs(roster) do if PP.Can(s, m) then out[#out + 1] = m end end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

-- ---------- 自动建议 + ToNames + Wire（按需编译，普通队员平时不占内存）----------
local SUG_SRC = [=[
local PP,B,BYK,ns,L=...
function PP.ToText(to,chat,sk)
 local function T(zh,en) if chat and ns.ChatL then return ns.ChatL(zh,en) end return L(zh,en) end
 local sObj=sk and BYK[sk]
 if to=="*" then
  if sObj and sObj.boss then return T("全程首领","Boss") end
  if sObj and sObj.selfOnly then return sObj.raidWide and T("全团","Raid") or T("本小队","Party") end
  return T("全队","all")
 end
 local kind,list=tostring(to):match("^(%a):(.*)$");if not kind then return tostring(to) end
 local p={}
 for x in list:gmatch("[^,]+") do
  if kind=="c" then p[#p+1]=PP.ClsName(x,chat)
  elseif kind=="r" then p[#p+1]=({tank=T("坦克","tanks"),healer=T("治疗","healers"),mana=T("有蓝的","mana users"),melee=T("近战","melee")})[x] or x
  else p[#p+1]=x end
 end
 local s=table.concat(p,T("、","/"))
 if kind=="g" then return T(s.." 队","G"..s) end;return s
end
function PP.ToNames(e,r,exp,chat)
 local function T(zh,en) if chat and ns.ChatL then return ns.ChatL(zh,en) end return L(zh,en) end
 local sObj=BYK[e.s]
 if e.to=="*" or (sObj and (sObj.boss or sObj.selfOnly)) then return PP.ToText(e.to,chat,e.s) end
 local kind=tostring(e.to):match("^(%a):")
 if r and r.raid then
  if kind=="g" or kind=="r" then return PP.ToText(e.to,chat,e.s) end
  if kind=="c" then
   local na,hc,o=0,0,exp and exp[e.s] or {}
   for _,m in ipairs(r) do if not sObj or B.Useful(sObj,m.cls) then na=na+1;if o[m.name]==e.who and PP.Match(e.to,m) then hc=hc+1 end end end
   if na>0 and hc==na and hc>=6 then return T("全团","Raid") end
   if hc>4 then return PP.ToText(e.to,chat,e.s) end
  end
 end
 if sObj and sObj.ss and kind=="n" then
  local p={}
  for x in e.to:sub(3):gmatch("[^,]+") do local m=PP.Find(r or {},x);p[#p+1]=m and (m.name..T("（","(")..PP.ClsName(m.cls,chat)..T("）",")")) or x end
  return p[1] and table.concat(p,T("、",", ")) or PP.ToText(e.to,chat,e.s)
 end
 local o,p=exp and exp[e.s] or {},{}
 for _,m in ipairs(r or {}) do if o[m.name]==e.who and PP.Match(e.to,m) then p[#p+1]=m.name..T("（","(")..PP.ClsName(m.cls,chat)..T("）",")") end end
 return p[1] and table.concat(p,T("、",", ")) or PP.ToText(e.to,chat,e.s)
end
local function pieces(e,room)
 local one=e.s..">"..e.who..">"..e.to..(e.m and ">m" or "")
 if #one<=room then return {one} end
 local kind,list=e.to:match("^(%a):(.*)$");if not kind then return {one} end
 local out,cur,head,tail={},nil,e.s..">"..e.who..">"..kind..":",e.m and ">m" or ""
 for x in list:gmatch("[^,]+") do
  if cur and #head+#cur+1+#x+#tail>room then out[#out+1]=head..cur..tail;cur=nil end
  cur=cur and (cur..","..x) or x
 end
 if cur then out[#out+1]=head..cur..tail end;return out
end
function PP.Wire(plan,max)
 max=max or PP.MAX
 local tpl=plan.tpl and tostring(plan.tpl):gsub("[|;>=]","") or nil
 local room=max-46-(tpl and (#tpl+5) or 0);local items={}
 for _,e in ipairs(plan.a or {}) do for _,p in ipairs(pieces(e,room)) do items[#items+1]=p end end
 local chunks,cur={},nil
 for _,it in ipairs(items) do if cur and #cur+1+#it>room then chunks[#chunks+1]=cur;cur=nil end;cur=cur and (cur..";"..it) or it end
 chunks[#chunks+1]=cur or "";local sum=PP.Sum(table.concat(chunks,";"));local out={}
 for i,c in ipairs(chunks) do out[i]=string.format("P|v=%d|rev=%d|i=%d/%d%s%s|d=%s",PP.V,plan.rev or 0,i,#chunks,tpl and ("|tpl="..tpl) or "",i==#chunks and ("|h="..sum) or "",c) end
 return out
end
local GRP={WARRIOR="A",ROGUE="A",MAGE="B",WARLOCK="B",PRIEST="B",HUNTER="C",DRUID="C",PALADIN="C",SHAMAN="C"}
local AURA_O={"aura.dev","aura.ret","aura.con","aura.fir","aura.sha","aura.fro"}
local CURSE_O={"curse.elem","curse.reck","curse.weak"}
local function sBless(roster,out,raid)
 local P=PP.Providers(BYK["bless.might"],roster);local n=#P;if n==0 then return end
 if n>=2 and P[1].lv<20 then for j=2,n do if P[j].lv>=20 then P[1],P[j]=P[j],P[1];break end end end
 local kings=n>=2 and P[1].lv>=20;local acc,pres={},{}
 local function put(k,p,c) local key=k.."\1"..p.name;if not acc[key] then acc[key]={} end;acc[key][#acc[key]+1]=c end
 for _,m in ipairs(roster) do if m.cls then pres[m.cls]=true end end
 if raid and n>=4 and kings then
  for _,c in ipairs(PP.CLASSES) do local g=pres[c] and GRP[c]
   if g then put("bless.kings",P[1],c)
    if g=="A" then put("bless.might",P[2],c) elseif g=="B" then put("bless.wis",P[3],c)
    else put("bless.might",P[2],c);put("bless.wis",P[4],c) end
   end
  end
 else
  for _,c in ipairs(PP.CLASSES) do local g=pres[c] and GRP[c]
   if g then local ca=P[1];if kings then put("bless.kings",P[1],c);ca=P[2] end;local gave
    if g=="A" then put("bless.might",ca,c);gave="might" elseif ca.lv>=14 then put("bless.wis",ca,c);gave="wis" elseif g=="C" then put("bless.might",ca,c);gave="might" end
    if g=="C" and gave=="wis" then local th=kings and P[3] or (not kings and P[2]) or nil;if th then put("bless.might",th,c) end end
   end
  end
 end
 for _,k in ipairs({"bless.kings","bless.might","bless.wis"}) do
  for _,p in ipairs(P) do local cs=acc[k.."\1"..p.name];if cs then out[#out+1]={s=k,who=p.name,to="c:"..table.concat(cs,",")} end end
 end
end
local function sAura(roster,out)
 local P=PP.Providers(BYK["aura.dev"],roster);if #P<2 then return end
 for i,p in ipairs(P) do local ak=AURA_O[i];local s=ak and BYK[ak];if s and (p.lv or 0)>=s.lv then out[#out+1]={s=ak,who=p.name,to="*"} end end
end
local function sLock(roster,out)
 local W=PP.Providers(BYK["curse.weak"],roster);if #W==0 then return end
 for i,w in ipairs(W) do local ck=CURSE_O[i];local s=ck and BYK[ck];if s and (w.lv or 0)>=s.lv then out[#out+1]={s=ck,who=w.name,to="*"} end end
 local tgts={}
 for _,pr in ipairs({"PRIEST","DRUID"}) do for _,m in ipairs(roster) do if m.cls==pr and m.online~=false and (not m.role or m.role=="HEALER") then tgts[#tgts+1]=m end end end
 if #tgts==0 then for _,pr in ipairs({"PRIEST","DRUID"}) do for _,m in ipairs(roster) do if m.cls==pr and m.online~=false then tgts[#tgts+1]=m end end end end
 local idx=1;for _,w in ipairs(W) do local t=tgts[idx];if t and (w.lv or 0)>=18 then out[#out+1]={s="ss",who=w.name,to="n:"..t.name};idx=idx+1 end end
end
function PP.Suggest(roster,flags)
 local out,raid={},roster.raid;if flags and flags.raid~=nil then raid=flags.raid end
 local bks={"fort","int","motw","spirit"};if B.DB().sit==true then bks[#bks+1]="shadow" end
 for _,k in ipairs(bks) do
  local s=BYK[k];local prov=PP.Providers(s,roster);local grps,seen={},{}
  for _,m in ipairs(roster) do if B.Useful(s,m.cls) and not seen[m.g] then seen[m.g]=true;grps[#grps+1]=m.g end end
  table.sort(grps)
  if #prov>0 and #grps>0 then
   if not raid then local best=prov[1];for _,p in ipairs(prov) do if p.lv>best.lv then best=p end end;out[#out+1]={s=k,who=best.name,to="*"}
   else
    local n=math.min(#prov,#grps);local base,ext,at,segs=math.floor(#grps/n),#grps%n,1,{}
    for i=1,n do local sz=base+(i<=ext and 1 or 0);local seg={};for j=at,at+sz-1 do seg[#seg+1]=grps[j] end;at=at+sz;segs[i]=seg end
    local used={}
    for _,seg in ipairs(segs) do for _,p in ipairs(prov) do if not used[p.name] and not seg.who then for _,g in ipairs(seg) do if g==p.g then seg.who=p.name;used[p.name]=true;break end end end end end
    for _,seg in ipairs(segs) do if not seg.who then for _,p in ipairs(prov) do if not used[p.name] then seg.who=p.name;used[p.name]=true;break end end end
     out[#out+1]={s=k,who=seg.who,to=n==1 and "*" or ("g:"..table.concat(seg,","))} end
   end
  end
 end
 sBless(roster,out,raid)
 if raid then sAura(roster,out);sLock(roster,out) end
 return out
end
function PP.Resuggest(plan,roster,flags)
 local keep,man={},{}
 for _,e in ipairs(plan and plan.a or {}) do if e.m then keep[#keep+1]=e;man[e.s]=true end end
 for _,e in ipairs(PP.Suggest(roster,flags)) do if not man[e.s] then keep[#keep+1]=e end end
 local ord={};for i,s in ipairs(PP.SVC) do ord[s.k]=i end
 for i,e in ipairs(keep) do e._i=i end
 table.sort(keep,function(a,b) local x,y=ord[a.s] or 99,ord[b.s] or 99;if x~=y then return x<y end;return a._i<b._i end)
 for _,e in ipairs(keep) do e._i=nil end
 return {v=PP.V,rev=plan and plan.rev or 0,by=plan and plan.by,tpl=plan and plan.tpl,a=keep}
end
]=]
local function loadSug()
    if not SUG_SRC then return end
    local fn = (loadstring or load)(SUG_SRC, "=PartySug")
    SUG_SRC = nil
    if fn then fn(PP, B, BYK, ns, L) end
end
function PP.ToText(to, chat, sk) loadSug(); return PP.ToText(to, chat, sk) end
function PP.ToNames(e, r, exp, chat) loadSug(); return PP.ToNames(e, r, exp, chat) end
function PP.Wire(plan, max) loadSug(); return PP.Wire(plan, max) end
function PP.Suggest(roster, flags) loadSug(); return PP.Suggest(roster, flags) end
function PP.Resuggest(plan, roster, flags) loadSug(); return PP.Resuggest(plan, roster, flags) end
function PP.Copy(plan)
    local c = { v = plan.v or PP.V, rev = plan.rev or 0, by = plan.by, tpl = plan.tpl, a = {} }
    for i, e in ipairs(plan.a or {}) do c.a[i] = { s = e.s, who = e.who, to = e.to, m = e.m } end
    return c
end

-- ---------- 上线格式：P|v=1|rev=12|i=2/5|tpl=MC|h=校验|d=<服务键>><负责人>><目标>[>m];…（每条 ≤ 240 字节，只在条目边界切）----------
PP.MAX = 240
function PP.Sum(s)
    local h = 0
    for i = 1, #s do h = (h * 31 + s:byte(i)) % 65521 end
    return h
end
-- 一条消息 → 类型, 字段表（d = 正文）
function PP.Parse(text)
    if type(text) ~= "string" then return nil end
    local kind, rest = text:match("^(%a)|(.*)$")
    if not kind then return nil end
    local f = {}
    local head, d = rest:match("^(.-)|d=(.*)$")
    if not head then
        d = rest:match("^d=(.*)$")
        head = d and "" or rest
    end
    f.d = d
    for k, v in head:gmatch("([%a]+)=([^|]*)") do f[k] = v end
    return kind, f
end
-- 正文 → 条目表（不认识的服务键照收，面板上写「？（需要更新）」）
function PP.Entries(d)
    local a = {}
    for it in (d or ""):gmatch("[^;]+") do
        local s, who, to, m = it:match("^([^>]+)>([^>]+)>([^>]+)>?(m?)$")
        if s then
            local last = a[#a]
            local k1, l1 = to:match("^(%a):(.*)$")
            local k0 = last and last.to:match("^(%a):")
            if last and last.s == s and last.who == who and k1 and k0 == k1 and (last.m and "m" or "") == m then
                last.to = last.to .. "," .. l1            -- 发的时候因为太长切开的同一条：拼回去
            else
                a[#a + 1] = { s = s, who = who, to = to, m = m == "m" and 1 or nil }
            end
        end
    end
    return a
end
