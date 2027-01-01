return function(test, _, ok)
  local function has(file, needles)
    local handle = assert(io.open(ADDON_ROOT .. "../YUI/" .. file, "rb"))
    local text = handle:read("*a"):gsub("\r\n", "\n")
    handle:close()
    for _, needle in ipairs(needles) do ok(text:find(needle, 1, true), file .. ": " .. needle) end
  end

  -- v385 turns the raid monitor's advance calls on for every profile, which would talk over DBM if
  -- the monitor itself ever stopped being a per-character opt-in.
  test("YUI v385 advance raid calls are on by default but need the raid monitor opt-in", function()
    has("Products/YHUD/Product/Defaults.lua", { "local clean = { version = 1, enabled = true }" })
    has("Components/Voice/Service.lua", {
      "    return field == 'raidLeaderAll'\n",
      "return not self.raidFaulted and RaidEnabled(RaidCharacter(), 'raidBetaOptIn')" })
    has("Components/Voice/RaidRules.lua", {
      "return S.IsRaidMonitorEnabled ~= nil and S:IsRaidMonitorEnabled() == true" })
    has("Products/YHUD/Runtime/RaidContext_Forever.lua", {
      "if not Context.active or not Context.monitoring or YUI.Sound:IsRaidMonitorEnabled() ~= true then return end" })
  end)
end
