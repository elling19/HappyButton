-- 用模拟战斗事件验证物品按钮在脱战后重新同步拥有和可用状态。
local modules = {
    CONST = {
        ELEMENT_TYPE = { ITEM = "item", BAR = "bar" },
        ITEM_TYPE = { ITEM = 1, EQUIPMENT = 2, SPELL = 3, TOY = 4, MOUNT = 5, PET = 6 },
        EVENT = { HB_UPDATE_CONFIG = "HB_UPDATE_CONFIG", HB_GCD_UPDATE = "HB_GCD_UPDATE" },
        DefaultItemColor = {},
        ItemQualityColor = {},
    },
    Utils = { Table = {} },
    Item = {},
    ItemCache = {},
    Trigger = {},
    Api = {},
    Effect = {},
    Macro = {},
    AttachFrameCache = {},
    Btn = {},
    Skin = {},
    LoadCondition = {},
}
local addon = {}
function addon:GetModule(name) return assert(modules[name], name) end
function addon:NewModule(name)
    modules[name] = {}
    return modules[name]
end
function LibStub(name)
    if name == "AceLocale-3.0" then
        return { GetLocale = function() return {} end }
    end
    return { GetAddon = function() return addon end }
end

local combat, count, usable = false, 0, true
function InCombatLockdown() return combat end
function modules.Utils.Table.IsInArray(values, value)
    for _, v in ipairs(values) do if v == value then return true end end
    return false
end
function modules.Utils.Table.DeepCopy(value)
    if type(value) ~= "table" then return value end
    local copy = {}
    for k, v in pairs(value) do copy[k] = modules.Utils.Table.DeepCopy(v) end
    return copy
end
function modules.Item:IsLearned() return count > 0 end
function modules.Item:IsUsable() return usable end
function modules.Item:IsOutOfRange() return false end
function modules.Item:GetCooldown() return {} end
function modules.Item:IsCooldown() return false end
function modules.Api.GetItemCount() return count end
function modules.Api.GetItemInfo() return nil end
function modules.Effect:NewBtnHideEffect(status) return { type = "btnHide", status = status } end
function modules.Effect:NewBtnDesaturateEffect(status) return { type = "btnDesaturate", status = status } end
function modules.Effect:NewBtnVertexColorEffect(status) return { type = "btnVertexColor", status = status } end
function modules.LoadCondition:Pass() return true end

assert(loadfile("Src\\Element\\Element.lua"))("HappyButton", {})
assert(loadfile("Src\\Frame\\ElementCallback.lua"))("HappyButton", {})
assert(loadfile("Src\\Frame\\ElementFrame.lua"))("HappyButton", {})

local E, ECB, ElementFrame = modules.Element, modules.ElementCallback, modules.ElementFrame
function E:GetDisplayName() return "mock item" end
function modules.Btn:New(frame, cb)
    assert(not combat, "不能在战斗中创建按钮")
    return {
        UpdateByElementFrame = function(self, resultIndex) self.result = cb.r[resultIndex] end,
        UpdateBySelf = function(self, event, args)
            ECB:UpdateSelfTrigger(self.result, event, args)
            ECB:UseTrigger(cb.p, self.result, cb.root, event)
        end,
        Delete = function() assert(not combat, "不能在战斗中删除按钮") end,
    }
end

local function newFrame(itemType, nested)
    local item = {
        type = modules.CONST.ELEMENT_TYPE.ITEM,
        extraAttr = { type = itemType or modules.CONST.ITEM_TYPE.ITEM, id = 1 },
        displayRule = { unlearned = "hide", unusable = "gray" },
    }
    local config = nested and { type = modules.CONST.ELEMENT_TYPE.BAR, elements = { item } } or item
    local frame = setmetatable({
        Config = config,
        attachFrame = {},
        Events = E:GetEvents(config),
        UpdateFlyoutBindkey = function() end,
        SetWindowSize = function() end,
        ShowWindow = function() end,
        HideWindow = function() end,
        IsBuiltinFlyout = function() return false end,
    }, { __index = ElementFrame })
    frame.Cbs = frame:GetCbs(config)
    return frame, nested and frame.Cbs.c[1] or frame.Cbs
end

local frame = newFrame()
frame:Update("PLAYER_ENTERING_WORLD", {})
assert(#frame.Cbs.btns == 0, "未拥有时应隐藏按钮")

combat, count = true, 1
frame:Update("BAG_UPDATE", {})
assert(#frame.Cbs.btns == 0, "战斗中不应创建按钮")
combat = false
frame:Update("PLAYER_REGEN_ENABLED", {})
assert(#frame.Cbs.btns == 1, "战斗中拾取物品后，脱战应创建按钮")
assert(frame.Cbs.r[1].isLearned == true, "脱战应重新检查拥有状态")

combat, count = true, 0
frame:Update("BAG_UPDATE", {})
assert(#frame.Cbs.btns == 1, "战斗中不应删除按钮")
combat = false
frame:Update("PLAYER_REGEN_ENABLED", {})
assert(#frame.Cbs.btns == 0, "战斗中失去物品后，脱战应移除按钮")

count, usable = 1, false
frame:Update("BAG_UPDATE", {})
assert(frame.Cbs.r[1].isUsable == false, "不可用物品应标记为不可用")
combat, count = true, 0
frame:Update("BAG_UPDATE", {})
count, usable = 1, true
frame:Update("BAG_UPDATE", {})
combat = false
frame:Update("PLAYER_REGEN_ENABLED", {})
assert(frame.Cbs.r[1].isUsable == true, "脱战应重新检查可用状态")

for _, itemType in ipairs({ modules.CONST.ITEM_TYPE.ITEM, modules.CONST.ITEM_TYPE.EQUIPMENT }) do
    combat, count, usable = false, 0, true
    local bar, itemCb = newFrame(itemType, true)
    bar:Update("PLAYER_ENTERING_WORLD", {})
    assert(#itemCb.btns == 0, "按钮栏内未拥有的物品应隐藏")
    combat, count = true, 1
    bar:Update("BAG_UPDATE", {})
    assert(#itemCb.btns == 0, "按钮栏内的物品不能在战斗中创建")
    combat = false
    bar:Update("PLAYER_REGEN_ENABLED", {})
    assert(#itemCb.btns == 1, "按钮栏内的物品应在脱战后显示")
    combat, count = true, 0
    combat = false
    bar:Update("PLAYER_REGEN_ENABLED", {})
    assert(#itemCb.btns == 0, "脱战时应重新检查未收到背包事件的物品")
end

-- 技能不再监听目标切换或判断超距，物品和玩具仍保留原有行为。
local types = modules.CONST.ITEM_TYPE
assert(E:GetItemAttrEvents({ type = types.SPELL }).PLAYER_TARGET_CHANGED == nil,
    "技能不应仅为超距监听目标切换")
for _, itemType in ipairs({ types.ITEM, types.EQUIPMENT, types.TOY }) do
    assert(E:GetItemAttrEvents({ type = itemType }).PLAYER_TARGET_CHANGED ~= nil,
        "物品、装备和玩具仍需监听目标切换")
end
local rangeCalls = 0
function modules.Item:IsOutOfRange() rangeCalls = rangeCalls + 1; return true end
function modules.Api.GetSpellCharges() return nil end
local result = {
    item = { id = 1, type = types.SPELL },
    isLearned = true, isUsable = true, isCooldown = false, isOutOfRange = true,
}
ECB:UpdateSelfTrigger(result, "PLAYER_TARGET_CHANGED", {})
local effects = ECB:UseTrigger({}, result, nil, "PLAYER_TARGET_CHANGED")
assert(rangeCalls == 0 and result.isOutOfRange == nil and effects[1].status == false,
    "技能不应查询超距，且应清除宏切换前的物品超距颜色")
result.item.type = types.ITEM
ECB:UpdateSelfTrigger(result, "PLAYER_TARGET_CHANGED", {})
effects = ECB:UseTrigger({}, result, nil, "PLAYER_TARGET_CHANGED")
assert(rangeCalls == 1 and result.isOutOfRange == true and effects[1].status == true,
    "物品超距时仍应显示红色")
result.item.type = types.SPELL
ECB:UpdateSelfTrigger(result, "SPELLS_CHANGED", {})
effects = ECB:UseTrigger({}, result, nil, "SPELLS_CHANGED")
assert(rangeCalls == 1 and result.isOutOfRange == nil and effects[1].status == false,
    "从物品切回技能时不应沿用超距颜色")
result.item.type = types.TOY
ECB:UpdateSelfTrigger(result, "PLAYER_TARGET_CHANGED", {})
assert(rangeCalls == 2 and result.isOutOfRange == true, "玩具仍应保留超距判断")

-- 直接验证物品模块不会以技能类型调用范围 API。
modules.Result, modules.Client = {}, {}
local spellRangeCalls, itemRangeCalls = 0, 0
function UnitExists() return true end
C_Spell = { IsSpellInRange = function() spellRangeCalls = spellRangeCalls + 1; return false end }
C_Item = { IsItemInRange = function() itemRangeCalls = itemRangeCalls + 1; return false end }
assert(loadfile("Src\\Item.lua"))("HappyButton", {})
assert(not modules.Item:IsOutOfRange(1, types.SPELL) and spellRangeCalls == 0,
    "技能类型不应调用技能范围 API")
assert(modules.Item:IsOutOfRange(1, types.TOY) and spellRangeCalls == 1,
    "玩具范围行为不应改变")
assert(modules.Item:IsOutOfRange(1, types.ITEM) and itemRangeCalls == 1,
    "物品范围行为不应改变")
print("combat item refresh tests passed")
