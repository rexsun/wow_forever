local YUI=_G.YUI
if not YUI or not YUI.IsForever then return end

local words={
    quest_id={"Quest %d","任务 %d","任務 %d"},
    reason_active={"Still needed for %s.","仍用于「%s」。","仍用於「%s」。"},
    reason_starter={"Starts %s.","可开启「%s」。","可開啟「%s」。"},
    reason_repeatable={"Used by the repeatable quest %s.","循环任务「%s」仍可使用。","循環任務「%s」仍可使用。"},
    reason_unfinished={"%s still needs this item.","「%s」尚未交付。","「%s」尚未交付。"},
    reason_reuse={"Still useful for repeat exchanges or reputation.","可用于重复兑换或声望交付。","可用於重複兌換或聲望交付。"},
    reason_reputation={"Used for %s. Turn in %d for %s reputation +%d.","关联%s，每交 %d 个，%s声望 +%d。","關聯%s，每交 %d 個，%s聲望 +%d。"},
    reason_vendor_reward={" Also used to buy quartermaster rewards.","也可向军需官兑换声望商品。","也可向軍需官兌換聲望商品。"},
    reputation_quest={"%s","【%s】","【%s】"},
    reputation_or={" or ","或","或"},
    quest_name_8466={"Feathers for Grazle","给格拉兹的羽毛","給格拉茲的羽毛"},
    quest_name_8467={"Feathers for Nafien","给纳菲恩的羽毛","給納菲恩的羽毛"},
    quest_name_93925={"Beads for Brerufa","给布莱鲁法的珠子","給布瑞魯法的珠串"},
    faction_576={"Timbermaw Hold","木喉要塞","木喉要塞"},
    faction_2747={"Barkskin Burrow","树皮地洞","樹皮地穴"},
    reason_marked={"This item is favorited or its slot is locked.","已收藏此物品或锁定此格位。","已收藏此物品或鎖定此格位。"},
    reason_guide={"Polestar lists this item for a guide.","Polestar 指南仍会用到。","Polestar 指南仍會用到。"},
    reason_guide_unknown={"Polestar guide requirements could not be checked.","暂无法核对 Polestar 指南用途。","暫無法核對 Polestar 指南用途。"},
    reason_done_quest={"%s has been turned in.","「%s」已交付。","「%s」已交付。"},
    reason_done={"All verified quests have been turned in.","已核实的关联任务均已交付。","已核實的關聯任務均已交付。"},
    reason_link_unknown={"Related quest: %s. Remaining uses are unconfirmed.","关联「%s」，剩余用途尚未确认。","關聯「%s」，剩餘用途尚未確認。"},
    reason_material_candidate={"May be used in a step leading to %s.","可能用于「%s」的前置步骤。","可能用於「%s」的前置步驟。"},
    reason_unknown={"The item's remaining uses could not be confirmed.","暂无法确认此物品的剩余用途。","暫無法確認此物品的剩餘用途。"},
    confirm_title={"Discard Quest Items","丢弃任务物品","丟棄任務物品"},
    confirm_summary={"%d stacks · %d items","%d 堆 · %d 件物品","%d 疊 · %d 件物品"},
    confirm_row={"%s × %d","%s × %d","%s × %d"},
    confirm_next={"Discard Next Stack","丢弃下一堆","丟棄下一疊"},
    confirm_discard={"Discard Stack","丢弃此堆","丟棄此疊"},
    confirm_keep={"These items still have a known use.","这些物品仍有已知用途。","這些物品仍有已知用途。"},
    confirm_unknown={"The uses of these items are unconfirmed.","这些物品的用途尚未确认。","這些物品的用途尚未確認。"},
    changed={"The bag or quest state changed. Review the items again.","背包或任务状态已变化，请重新查看清单。","背包或任務狀態已變化，請重新查看清單。"},
    blocked={"Discarding is unavailable during combat, item moves, or other interactions.","战斗、物品搬移或其他交互期间无法丢弃。","戰鬥、物品搬移或其他互動期間無法丟棄。"},
    failed={"The game did not confirm the discard.","游戏未确认丢弃。","遊戲未確認丟棄。"},
}
for i,locale in ipairs({"enUS","zhCN","zhTW"}) do
    if not YUI.Locale.ShouldLoad or YUI.Locale:ShouldLoad(locale) then
        local entries={}
        for key,values in pairs(words) do entries["quest_cleanup."..key]=values[i] end
        YUI.Locale:Register("YBags",locale,entries)
    end
end
