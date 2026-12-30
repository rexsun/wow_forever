local YUI = _G.YUI
if not (YUI and YUI.IsForever and YUI.Locale and YUI.Locale.Register) then return end
if YUI.Locale.ShouldLoad and not YUI.Locale:ShouldLoad("enUS") then return end

YUI.Locale:Register("YHUD", "enUS", {
    ["bg.runtime.start"] = "Gates open",
    ["bg.runtime.res"] = "Next resurrection",
})
