local _, addon = ...

local const = addon:GetModule("CONST")
local Client = addon:GetModule("Client")

-- 绷带：扫描背包中的绷带消耗品。
const:RegisterBuiltinDefinition({
    id = "bandage",
    label = "Bandages",
    subclassId = 7, -- Enum.ItemConsumableSubclass.Bandage 的实际物品子分类ID
    includeUnknown = true,
    flavors = const:GetAllBuiltinFlavors(),
    events = {
        BAG_UPDATE = {}, BAG_UPDATE_DELAYED = {}, GET_ITEM_INFO_RECEIVED = {},
        ITEM_DATA_LOAD_RESULT = {}, PLAYER_ENTERING_WORLD = {},
    },
    itemRanksByFlavor = {
        [Client.FLAVOR.RETAIL] = {},
        [Client.FLAVOR.FOREVER] = {
            [23684] = 10, -- 晶纹绷带
            [14530] = 20, -- 厚符文布绷带
            [19307] = 20, -- 奥特兰克厚符文布绷带
            [19066] = 30, -- 战歌峡谷符文布绷带
            [20066] = 30, -- 阿拉希盆地符文布绷带
            [20234] = 30, -- 污染者的符文布绷带
            [20243] = 30, -- 高地符文布绷带
            [272058] = 30, -- 暗矛群岛符文布绷带
            [14529] = 40, -- 符文布绷带
            [19067] = 50, -- 战歌峡谷魔纹布绷带
            [20065] = 50, -- 阿拉希盆地魔纹布绷带
            [20232] = 50, -- 污染者的魔纹布绷带
            [20237] = 50, -- 高地魔纹布绷带
            [272057] = 50, -- 暗矛群岛魔纹布绷带
            [8545] = 60, -- 厚魔纹绷带
            [8544] = 70, -- 魔纹绷带
            [19068] = 80, -- 战歌峡谷丝质绷带
            [20067] = 80, -- 阿拉希盆地丝质绷带
            [20235] = 80, -- 污染者的丝质绷带
            [20244] = 80, -- 高地丝质绷带
            [272056] = 80, -- 暗矛群岛丝质绷带
            [6451] = 90, -- 厚丝质绷带
            [6450] = 100, -- 丝质绷带
            [3531] = 110, -- 厚绒线绷带
            [3530] = 120, -- 绒线绷带
            [2581] = 130, -- 厚亚麻绷带
            [1251] = 140, -- 亚麻绷带
        },
        [Client.FLAVOR.TBC] = {}, [Client.FLAVOR.WOTLK] = {},
        [Client.FLAVOR.CATA] = {}, [Client.FLAVOR.MOP_CLASSIC] = {},
        [Client.FLAVOR.CLASSIC] = {
            [14530] = 10, -- 厚符文布绷带
            [14529] = 20, -- 符文布绷带
            [8545] = 30, -- 厚魔纹绷带
            [8544] = 40, -- 魔纹绷带
            [6451] = 50, -- 厚丝质绷带
            [6450] = 60, -- 丝质绷带
            [3531] = 70, -- 厚绒线绷带
            [3530] = 80, -- 绒线绷带
            [2581] = 90, -- 厚亚麻绷带
            [1251] = 100, -- 亚麻绷带
        },
    },
})
