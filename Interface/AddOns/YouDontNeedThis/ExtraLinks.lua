-- You Don't Need This - hand-kept item -> quest links that the quest database doesn't have.
-- Copyright (C) 2026 Nick. Licensed under the GNU GPL v3 or later; see LICENSE.md.
--
-- QuestieDB only knows the items a quest asks for or hands out. Some items are needed later in a
-- chain without the quest saying so (a disguise you must wear to talk to an NPC, say). Those links
-- are added here, on top of the generated SeedData.lua, so they survive regenerating it.
--
-- extra[itemID] = { questID, ... }  -- quests that still need the item

local _, ns = ...

local extra = {
    -- Amulet of Draconic Subversion: the disguise Emberstrife wants to see every time you talk to
    -- him, through the whole Horde Drakefire Amulet chain (Test of Skulls x4, Ascension...,
    -- Blood of the Black Dragon Champion).
    [16787] = { 6582, 6583, 6584, 6585, 6601, 6602 },
}

ns.SeedData = ns.SeedData or {}
local items = ns.SeedData.items or {}
ns.SeedData.items = items
for itemID, questIDs in pairs(extra) do
    local list = items[itemID] or {}
    items[itemID] = list
    local have = {}
    for _, qid in ipairs(list) do have[qid] = true end
    for _, qid in ipairs(questIDs) do
        if not have[qid] then list[#list + 1] = qid; have[qid] = true end
    end
end
