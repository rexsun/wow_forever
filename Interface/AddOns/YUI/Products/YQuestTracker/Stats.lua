local YUI = _G.YUI
local P = YUI and YUI.YQuestTracker
if not P then return end

function P:SetStatsEnabled(enabled)
    self.stats = enabled == true and { reads = 0, renders = 0, clocks = 0, recipeReads = 0, extraObjectiveReads = 0 } or nil
end

function P:GetStats()
    local stats = self.stats
    return {
        active = self.active == true,
        reads = stats and stats.reads or 0,
        renders = stats and stats.renders or 0,
        clocks = stats and stats.clocks or 0,
        recipeReads = stats and stats.recipeReads or 0,
        extraObjectiveReads = stats and stats.extraObjectiveReads or 0,
        pendingRefresh = self.refresh ~= nil,
        clockRunning = self.clock ~= nil,
    }
end
