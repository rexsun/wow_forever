local _, addon = ...
local YUI = _G.YUI or addon
if not (YUI and YUI.IsForever) then return end

YUI.Data = YUI.Data or {}
YUI.Data.Forever = YUI.Data.Forever or {}

-- Indexed by world GameObject ID. Multiple spawn locations can share an ID.
YUI.Data.Forever.LibraryBooks = YUI.Data.Forever.LibraryBooks or {
    [386691] = { itemID = 203754, questID = 79091 },
    [386759] = { itemID = 203755, questID = 79092 },
    [405149] = { itemID = 207972, questID = 79094 },
    [405879] = { itemID = 208185, questID = 79095 },
    [407566] = { itemID = 208800, questID = 79097 },
    [408014] = { itemID = 208860, questID = 79093 },
    [409496] = { itemID = 209843, questID = 78124 },
    [409501] = { itemID = 209844, questID = 78127 },
    [409562] = { itemID = 209845, questID = 78142 },
    [409692] = { itemID = 209846, questID = 78143 },
    [409700] = { itemID = 209847, questID = 78145 },
    [409711] = { itemID = 209851, questID = 78149 },
    [409717] = { itemID = 209848, questID = 78146 },
    [409731] = { itemID = 209850, questID = 78148 },
    [409735] = { itemID = 209849, questID = 78147 },
    [410299] = { itemID = 210177, questID = 79096 },
    [421526] = { itemID = 213165, questID = 79535 },
    [423895] = { itemID = 215683, questID = 79947 },
    [423896] = { itemID = 215815, questID = 79948 },
    [423897] = { itemID = 215816, questID = 79949 },
    [423898] = { itemID = 215817, questID = 79950 },
    [423899] = { itemID = 215820, questID = 79951 },
    [423900] = { itemID = 215822, questID = 79952 },
    [423901] = { itemID = 215824, questID = 79953 },
    [441247] = { itemID = 220345, questID = 81947 },
    [441248] = { itemID = 220346, questID = 81949 },
    [441249] = { itemID = 220347, questID = 81951 },
    [441250] = { itemID = 220348, questID = 81952 },
    [441251] = { itemID = 220349, questID = 81953 },
    [441252] = { itemID = 220350, questID = 81954 },
    [441253] = { itemID = 220352, questID = 81955 },
    [441254] = { itemID = 220353, questID = 81956 },
    [463206] = { itemID = 228133, questID = 84396 },
    [463207] = { itemID = 228135, questID = 84398 },
    [463208] = { itemID = 228138, questID = 84400 },
    [463209] = { itemID = 228134, questID = 84397 },
    [463211] = { itemID = 228141, questID = 84402 },
    [463212] = { itemID = 228140, questID = 84401 },
    [463213] = { itemID = 228132, questID = 84395 },
    [463214] = { itemID = 228136, questID = 84399 },
}
