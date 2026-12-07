local _, addon = ...

local const = addon:GetModule("CONST")
local Client = addon:GetModule("Client")

-- 法力药水：只接受明确维护的物品 ID，不通过本地化名称判断。
const:RegisterBuiltinDefinition({
    id = "manaPotion",
    label = "Mana Potions",
    flavors = const:GetAllBuiltinFlavors(),
    events = {
        BAG_UPDATE = {}, BAG_UPDATE_DELAYED = {}, GET_ITEM_INFO_RECEIVED = {},
        ITEM_DATA_LOAD_RESULT = {}, PLAYER_ENTERING_WORLD = {},
    },
    itemRanksByFlavor = {
        [Client.FLAVOR.RETAIL] = {
            [171268] = 10, -- 灵魂法力药水
            [152495] = 20, -- 海滨法力药水
            [127835] = 30, -- 古代法力药水
            [109222] = 40, -- 德拉诺法力药水
        },
        [Client.FLAVOR.FOREVER] = {
            [13444] = 10, -- 特效法力药水
            [23578] = 10, -- 健怡特效药
            [13443] = 20, -- 优质法力药水
            [6149] = 30, -- 强效法力药水
            [3827] = 40, -- 法力药水
            [3385] = 50, -- 次级法力药水
            [2455] = 60, -- 初级法力药水
            [2456] = 60, -- 初级活力药水（同时恢复生命值与法力值）
        },
        [Client.FLAVOR.TBC] = {},
        [Client.FLAVOR.WOTLK] = {
            [43570] = 10, -- 无尽法力药水
            [33448] = 20, -- 符文法力药水
        },
        [Client.FLAVOR.CATA] = {},
        [Client.FLAVOR.MOP_CLASSIC] = {[76098] = 10}, -- 强效法力药水
        [Client.FLAVOR.CLASSIC] = {
            [13444] = 10, -- 特效法力药水
            [13443] = 20, -- 优质法力药水
            [6149] = 30, -- 强效法力药水
            [3827] = 40, -- 法力药水
            [3385] = 50, -- 次级法力药水
            [2455] = 60, -- 初级法力药水
        },
    },
})
