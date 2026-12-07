local _, addon = ...

local const = addon:GetModule("CONST")
local Client = addon:GetModule("Client")

-- 治疗石：术士制造物不依赖消耗品子分类，仅按已核实的物品ID识别。
const:RegisterBuiltinDefinition({
    id = "healthstone", label = "Healthstones", flavors = const:GetAllBuiltinFlavors(),
    events = {BAG_UPDATE = {}, BAG_UPDATE_DELAYED = {}, GET_ITEM_INFO_RECEIVED = {}, ITEM_DATA_LOAD_RESULT = {}, PLAYER_ENTERING_WORLD = {}},
    itemRanksByFlavor = {
        [Client.FLAVOR.RETAIL] = {},
        [Client.FLAVOR.FOREVER] = {
            [19013] = 10, [19012] = 11, [9421] = 12, -- 特效治疗石（不同天赋等级）
            [19011] = 20, [19010] = 21, [5510] = 22, -- 强效治疗石（不同天赋等级）
            [19009] = 30, [19008] = 31, [5509] = 32, -- 治疗石（不同天赋等级）
            [19007] = 40, [19006] = 41, [5511] = 42, -- 次级治疗石（不同天赋等级）
            [19005] = 50, [19004] = 51, [5512] = 52, -- 初级治疗石（不同天赋等级）
        },
        [Client.FLAVOR.TBC] = {},
        [Client.FLAVOR.WOTLK] = {},
        [Client.FLAVOR.CATA] = {},
        [Client.FLAVOR.MOP_CLASSIC] = {},
        [Client.FLAVOR.CLASSIC] = {
            [19013] = 10, [19012] = 11, [9421] = 12, -- 特效治疗石（不同天赋等级）
            [19011] = 20, [19010] = 21, [5510] = 22, -- 强效治疗石（不同天赋等级）
            [19009] = 30, [19008] = 31, [5509] = 32, -- 治疗石（不同天赋等级）
            [19007] = 40, [19006] = 41, [5511] = 42, -- 次级治疗石（不同天赋等级）
            [19005] = 50, [19004] = 51, [5512] = 52, -- 初级治疗石（不同天赋等级）
        },
    },
})
