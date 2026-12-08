local _, addon = ...

local const = addon:GetModule("CONST")
local Client = addon:GetModule("Client")

-- 增益食物：只收录已核实的物品ID；排序值越小，代表该服务器中越优先使用。
const:RegisterBuiltinDefinition({
    id = "buffFood",
    label = "Buff Foods",
    flavors = const:GetAllBuiltinFlavors(),
    settings = {
        { key = "onlyShowWhenBuffMissing", type = "boolean", default = true,
            label = "Show when food buff is missing or expiring", help = "Food buff visibility help" },
    },
    events = {
        BAG_UPDATE = {}, BAG_UPDATE_DELAYED = {}, GET_ITEM_INFO_RECEIVED = {},
        ITEM_DATA_LOAD_RESULT = {}, PLAYER_ENTERING_WORLD = {}, UNIT_AURA = {{"player"}},
        PLAYER_REGEN_ENABLED = {},
    },
    itemRanksByFlavor = {
        [Client.FLAVOR.RETAIL] = {},
        [Client.FLAVOR.FOREVER] = {
            [20452] = 10, -- 沙漠肉丸子
            [250070] = 10, -- 熊肉普切塔
            [250071] = 10, -- 冒热气的雄鹿排
            [13928] = 20, -- 烤鱿鱼
            [13930] = 20, -- 油炸红腮鱼
            [13931] = 20, -- 夜鳞鱼汤
            [16766] = 20, -- 安德麦蚌肉杂烩
            [17222] = 20, -- 蜘蛛肉肠
            [18045] = 20, -- 嫩狼肉排
            [4594] = 30, -- 石鳞鳕鱼
            [6038] = 30, -- 烧烤巨蚌
            [12215] = 30, -- 科多肉杂烩
            [12216] = 30, -- 辣椒蟹肉
            [13851] = 30, -- 热狼排
            [20074] = 30, -- 鳄鱼炖肉
            [274976] = 30, -- 普通的苍牙野猪
            [3664] = 40, -- 鳄鱼浓汤
            [3665] = 40, -- 美味煎蛋卷
            [3666] = 40, -- 蜘蛛蛋糕
            [3727] = 40, -- 烤狮排
            [3729] = 40, -- 海龟汤
            [5480] = 40, -- 瘦鹿肉
            [5527] = 40, -- 地精芥末蘸蚌肉
            [12209] = 40, -- 瘦狼排
            [12214] = 40, -- 神秘杂烩
            [2683] = 50, -- 蟹肉蛋糕
            [2687] = 50, -- 猪肉干
            [3220] = 50, -- 血肠
            [3662] = 50, -- 鳄鱼肉排
            [3726] = 50, -- 大块的熊排
            [5479] = 50, -- 脆炸蜥蜴尾
            [5526] = 50, -- 杂烩蚌肉
            [12213] = 50, -- 腐肉大餐
            [263512] = 50, -- 钳嘴龟块
            [268912] = 50, -- 快变质的蟹肉蛋糕
            [268913] = 50, -- 快变质的鳄鱼排
            [2888] = 60, -- 啤酒烤猪排
            [3663] = 60, -- 鱼人鳍汤
            [5472] = 60, -- 卡多雷蜘蛛烤肉
            [5474] = 60, -- 烤科多肉
            [5477] = 60, -- 炖陆行鸟
            [5525] = 60, -- 水煮蚌肉
            [6888] = 60, -- 草药烘蛋
            [6890] = 60, -- 熏熊肉
            [12224] = 60, -- 香脆翅根
        },
        [Client.FLAVOR.TBC] = {},
        [Client.FLAVOR.WOTLK] = {
            [42999] = 10, -- 熏烤龙鳞鱼
        },
        [Client.FLAVOR.CATA] = {},
        [Client.FLAVOR.MOP_CLASSIC] = {},
        [Client.FLAVOR.CLASSIC] = {
            [13928] = 10, -- 烤鱿鱼
            [20452] = 20, -- 沙漠肉丸子
            [12209] = 30, -- 瘦狼排
        },
    },
})
