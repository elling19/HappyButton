local _, addon = ...

local const = addon:GetModule("CONST")
local Client = addon:GetModule("Client")

-- 合剂：扫描背包中的合剂消耗品。
const:RegisterBuiltinDefinition({
    id = "flask",
    label = "Flasks",
    subclassId = 3, -- Enum.ItemConsumableSubclass.Flasksphials 的实际物品子分类ID
    includeUnknown = true,
    flavors = const:GetAllBuiltinFlavors(),
    events = {
        BAG_UPDATE = {}, BAG_UPDATE_DELAYED = {}, GET_ITEM_INFO_RECEIVED = {},
        ITEM_DATA_LOAD_RESULT = {}, PLAYER_ENTERING_WORLD = {},
    },
    itemRanksByFlavor = {
        [Client.FLAVOR.RETAIL] = {},
        [Client.FLAVOR.FOREVER] = {
            [274273] = 10, -- 自然精准合剂
            [274274] = 10, -- 自然侵攻合剂
            [274275] = 10, -- 自然精确合剂
            [274276] = 10, -- 自然迅捷合剂
            [13506] = 10, -- 石化合剂
            [13510] = 10, -- 泰坦合剂
            [13511] = 10, -- 精炼智慧合剂
            [13512] = 10, -- 超级能量合剂
            [13513] = 10, -- 多重抗性合剂
        },
        [Client.FLAVOR.CLASSIC] = {},
        [Client.FLAVOR.TBC] = {}, [Client.FLAVOR.WOTLK] = {}, [Client.FLAVOR.CATA] = {},
        [Client.FLAVOR.MOP_CLASSIC] = {},
    },
})
