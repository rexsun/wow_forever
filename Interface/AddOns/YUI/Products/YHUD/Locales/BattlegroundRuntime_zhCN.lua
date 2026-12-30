local YUI = _G.YUI
if not (YUI and YUI.IsForever and YUI.Locale and YUI.Locale.Register) then return end
if YUI.Locale.ShouldLoad and not YUI.Locale:ShouldLoad("zhCN") then return end

YUI.Locale:Register("YHUD", "zhCN", {
    ["bg.runtime.start"] = "战场开门",
    ["bg.runtime.res"] = "下一次复活",
})
