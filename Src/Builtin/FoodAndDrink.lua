local _, addon = ...

local const = addon:GetModule("CONST")
local Client = addon:GetModule("Client")

-- 食物与饮料：直接使用官方消耗品子类型扫描背包，不维护任何物品 ID 列表。
const:RegisterBuiltinDefinition({
    id = "foodAndDrink",
    label = "Food & Drink",
    defaultItemByFlavor = {
        [Client.FLAVOR.FOREVER] = 8076, -- 魔法甜面包
    },
    subclassId = 5, -- 官方物品子类型：Enum.ItemConsumableSubclass.Fooddrink
    includeUnknown = true,
    flavors = const:GetAllBuiltinFlavors(),
    events = {
        BAG_UPDATE = {}, BAG_UPDATE_DELAYED = {}, GET_ITEM_INFO_RECEIVED = {},
        ITEM_DATA_LOAD_RESULT = {}, PLAYER_ENTERING_WORLD = {},
    },
})
