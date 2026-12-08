local _, addon = ...

local const = addon:GetModule("CONST")
local Client = addon:GetModule("Client")

-- 按职业判断法力使用资格，避免变形或战斗中的资源状态影响加载。
local manaClasses = {
    const.CLASS.PALADIN, const.CLASS.PRIEST, const.CLASS.SHAMAN, const.CLASS.MAGE,
    const.CLASS.WARLOCK, const.CLASS.MONK, const.CLASS.DRUID, const.CLASS.EVOKER,
}
local flavor = Client:GetFlavor()
if flavor == Client.FLAVOR.FOREVER or flavor == Client.FLAVOR.CLASSIC
    or flavor == Client.FLAVOR.TBC or flavor == Client.FLAVOR.WOTLK then
    -- 猎人在大地的裂变之前使用法力，之后改为集中值。
    manaClasses[#manaClasses + 1] = const.CLASS.HUNTER
end

-- 饮料：双恢复物品可同时出现在饮料与食物表中。
const:RegisterBuiltinDefinition({
    id = "drink", label = "Drinks",
    tooltipDescriptionKey = "Drink Mana Regen Tooltip",
    flavors = const:GetAllBuiltinFlavors(),
    loadCond = {ClassCond = manaClasses},
    events = {BAG_UPDATE = {}, BAG_UPDATE_DELAYED = {}, GET_ITEM_INFO_RECEIVED = {}, ITEM_DATA_LOAD_RESULT = {}, PLAYER_ENTERING_WORLD = {}},
    itemRanksByFlavor = {
        [Client.FLAVOR.RETAIL] = {},
        [Client.FLAVOR.FOREVER] = {
            [8079] = 10, -- 魔法晶水
            [18300] = 10, -- 海加尔蜜酒
            [8766] = 20, -- 晨露酒
            [1645] = 30, -- 草莓汁
            [8077] = 30, -- 魔法矿泉水
            [19300] = 30, -- 冬泉之水
            [1708] = 40, -- 蜂蜜饮料
            [3772] = 40, -- 魔法泉水
            [4791] = 40, -- 魔法水
            [1205] = 50, -- 果汁
            [2136] = 50, -- 魔法纯净水
            [9451] = 50, -- 泡沫水
            [19299] = 50, -- 泡沫饮料
            [1179] = 60, -- 冰镇牛奶
            [2288] = 60, -- 魔法淡水
            [159] = 70, -- 清凉的泉水
            [5350] = 70, -- 魔法水
        },
        [Client.FLAVOR.TBC] = {},
        [Client.FLAVOR.WOTLK] = {
            [42999] = 10, -- 熏烤龙鳞鱼：同时恢复生命值与法力值
        },
        [Client.FLAVOR.CATA] = {},
        [Client.FLAVOR.MOP_CLASSIC] = {},
        [Client.FLAVOR.CLASSIC] = {
            [8766] = 10, -- 晨露酒
            [1645] = 20, -- 月莓汁
            [1708] = 30, -- 甜蜜的花蜜
            [1205] = 40, -- 果汁
            [1179] = 50, -- 冰镇牛奶
            [159] = 60, -- 清凉的泉水
        },
    },
})
