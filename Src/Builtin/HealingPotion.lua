local _, addon = ...

local const = addon:GetModule("CONST")
local Client = addon:GetModule("Client")

-- 治疗药水：只接受明确维护的物品 ID，不通过本地化名称判断。
const:RegisterBuiltinDefinition({
    id = "healingPotion",
    label = "Healing Potions",
    flavors = const:GetAllBuiltinFlavors(),
    events = {
        BAG_UPDATE = {}, BAG_UPDATE_DELAYED = {}, GET_ITEM_INFO_RECEIVED = {},
        ITEM_DATA_LOAD_RESULT = {}, PLAYER_ENTERING_WORLD = {},
    },
    itemRanksByFlavor = {
        [Client.FLAVOR.RETAIL] = {
            [171267] = 10, -- 灵魂治疗药水
            [169451] = 20, -- 深渊治疗药水
            [152494] = 30, -- 海滨治疗药水
            [127834] = 40, -- 古代治疗药水
            [109223] = 50, -- 治疗滋补剂
        },
        [Client.FLAVOR.FOREVER] = {
            [13446] = 10, -- 特效治疗药水
            [23579] = 10, -- 强者特效药
            [223913] = 10, -- 特效治疗药水
            [3928] = 20, -- 超强治疗药水
            [1710] = 30, -- 强效治疗药水
            [223914] = 30, -- 强效治疗药水
            [929] = 40, -- 治疗药水
            [268883] = 40, -- 易腐坏的治疗药水
            [2456] = 50, -- 初级活力药水（同时恢复生命值与法力值）
            [858] = 60, -- 次级治疗药水
            [268882] = 60, -- 易腐坏的次级治疗药水
            [287967] = 60, -- 次级治疗药水
            [118] = 70, -- 初级治疗药水
            [268881] = 70, -- 易腐坏的初级治疗药水
            [287966] = 70, -- 初级治疗药水
        },
        [Client.FLAVOR.TBC] = {},
        [Client.FLAVOR.WOTLK] = {
            [43569] = 10, -- 无尽治疗药水
            [39671] = 20, -- 恢复治疗药水
            [33447] = 30, -- 符文治疗药水
        },
        [Client.FLAVOR.CATA] = {},
        [Client.FLAVOR.MOP_CLASSIC] = {[76097] = 10}, -- 强效治疗药水
        [Client.FLAVOR.CLASSIC] = {
            [13446] = 10, -- 特效治疗药水
            [3928] = 20, -- 超强治疗药水
            [1710] = 30, -- 强效治疗药水
            [929] = 40, -- 治疗药水
            [858] = 50, -- 次级治疗药水
            [118] = 60, -- 初级治疗药水
        },
    },
})
