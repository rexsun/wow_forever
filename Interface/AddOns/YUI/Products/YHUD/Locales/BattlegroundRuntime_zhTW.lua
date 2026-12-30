local YUI = _G.YUI
if not (YUI and YUI.IsForever and YUI.Locale and YUI.Locale.Register) then return end
if YUI.Locale.ShouldLoad and not YUI.Locale:ShouldLoad("zhTW") then return end

YUI.Locale:Register("YHUD", "zhTW", {
    ["bg.runtime.start"] = "戰場開門",
    ["bg.runtime.res"] = "下一次復活",
})
