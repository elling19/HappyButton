-- 用模拟光环和配置界面验证内置设置、显示规则与脱战同步。
local modules = {
    CONST = {
        ELEMENT_TYPE = { ITEM = "item", BAR = "bar", BUILTIN = "builtin", MACRO = "macro", ITEM_GROUP = "group" },
        ITEM_TYPE = { ITEM = 1, EQUIPMENT = 2, SPELL = 3, TOY = 4, MOUNT = 5, PET = 6 },
        EVENT = { HB_UPDATE_CONFIG = "HB_UPDATE_CONFIG" },
        BAR_VISIBILITY_MODE = { FLYOUT = "flyout" },
        BuiltinDefinitionsById = {},
        DefaultItemColor = {}, ItemQualityColor = {},
    },
    Client = { FLAVOR = { RETAIL = "retail", FOREVER = "forever", TBC = "tbc", WOTLK = "wotlk",
        CATA = "cata", MOP_CLASSIC = "mop", CLASSIC = "classic" } },
    Utils = { Table = {} }, Item = {}, ItemCache = {}, Trigger = {}, Api = {}, Effect = {}, Macro = {},
    AttachFrameCache = {}, PlayerCache = {}, Btn = {}, Skin = {}, LoadCondition = {},
    GUI = { Colors = { rowEven = {}, rowOdd = {} } },
    HbFrame = {},
}
function modules.Client:GetFlavor() return self.FLAVOR.FOREVER end
local addon = { G = {} }
function addon:GetModule(name) return assert(modules[name], name) end
function addon:NewModule(name)
    modules[name] = {}
    return modules[name]
end
local locale = setmetatable({}, { __index = function(_, key) return key end })
function LibStub(name)
    if name == "AceLocale-3.0" then return { GetLocale = function() return locale end } end
    return { GetAddon = function() return addon end }
end
function wipe(t) for k in pairs(t) do t[k] = nil end end
StaticPopupDialogs = {}
function CreateFrame()
    return { RegisterEvent = function() end, SetScript = function() end }
end

local const = modules.CONST
function const:GetAllBuiltinFlavors() return {} end
function const:RegisterBuiltinDefinition(definition) self.BuiltinDefinitionsById[definition.id] = definition end
function const:IsBuiltinSupported(id) return self.BuiltinDefinitionsById[id] ~= nil end
-- 物品 ID 和背包数据均为本地模拟数据。
function const:GetBuiltinItemRanks(definition)
    local lists = definition and definition.itemRanksByFlavor
    return lists and lists[modules.Client:GetFlavor()] or { [1] = 1 }
end
function const:CompareBuiltinResults(a, b)
    if a.isUsable ~= b.isUsable then return a.isUsable == true end
    if a.sortId ~= b.sortId then
        if type(a.sortId) ~= "number" then return false end
        if type(b.sortId) ~= "number" then return true end
        return a.sortId < b.sortId
    end
    return a.item.id < b.item.id
end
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
local itemCount = 1
function modules.Item:IsLearned() return itemCount > 0 end
function modules.Item:IsUsable() return true end
function modules.Item:IsOutOfRange() return false end
function modules.Item:GetCooldown() return {} end
function modules.Item:IsCooldown() return false end
function modules.Api.GetItemCount() return itemCount end
function modules.Api.GetItemInfo() return nil end
function modules.Api.GetSpellInfo() return { name = "mock food buff", iconID = 1 } end
function modules.Effect:NewBtnHideEffect(status) return { type = "btnHide", status = status } end
function modules.Effect:NewBtnDesaturateEffect(status) return { type = "btnDesaturate", status = status } end
function modules.Effect:NewBtnVertexColorEffect(status) return { type = "btnVertexColor", status = status } end
function modules.Effect:NewPixelGlowEffect(status) return { type = "pixelGlow", status = status } end
function modules.LoadCondition:Pass() return true end

local combat, aura, itemPresent, now = false, nil, true, 100
local secret = {}
local timers = {}
C_Timer = {
    NewTimer = function(delay, callback)
        local timer = { due = now + delay, callback = callback }
        function timer:Cancel() self.cancelled = true end
        timers[#timers + 1] = timer
        return timer
    end,
}
local function advanceTo(time)
    now = time
    for _, timer in ipairs(timers) do
        if not timer.cancelled and timer.due <= now then
            timer.cancelled = true
            timer.callback()
        end
    end
end
function InCombatLockdown() return combat end
function issecretvalue(value) return value == secret end
function GetTime() return now end
function UnitLevel() return 1 end
GameRulesUtil = { GetEffectiveMaxLevelForPlayer = function() return 60 end }
Enum = { ItemClass = { Consumable = 0 }, ItemConsumableSubclass = {} }
NUM_BAG_SLOTS = 0
C_UnitAuras = { GetAuraDataByIndex = function(_, index) if index == 1 then return aura end end }
C_Container = {
    GetContainerNumSlots = function() return itemPresent and 1 or 0 end,
    GetContainerItemID = function() return 1 end,
}
C_Item = {
    GetItemInfo = function(id) return "mock item " .. id, nil, nil, nil, nil, nil, nil, nil, nil, id, nil, 0, 0 end,
    GetItemIconByID = function(id) return id end,
    RequestLoadItemDataByID = function() end,
    IsUsableItem = function() return true end,
}

assert(loadfile("Src\\Builtin\\BuffFood.lua"))("HappyButton", addon)
assert(loadfile("Src\\Builtin\\ExperienceFood.lua"))("HappyButton", addon)
assert(loadfile("Src\\Element\\Element.lua"))("HappyButton", addon)
assert(loadfile("Src\\Frame\\ElementCallback.lua"))("HappyButton", addon)
assert(loadfile("Src\\Frame\\ElementFrame.lua"))("HappyButton", addon)
assert(loadfile("Src\\Core.lua"))("HappyButton", addon)
assert(loadfile("Src\\UI\\ConfigFrame.lua"))("HappyButton", addon)

local E, ECB, ElementFrame, CF = modules.Element, modules.ElementCallback, modules.ElementFrame, modules.ConfigFrame
function modules.Btn:New(_, cb)
    assert(not combat, "不能在战斗中创建按钮")
    return {
        UpdateByElementFrame = function(self, index) self.result = cb.r[index] end,
        UpdateBySelf = function(self, event, args)
            ECB:UpdateSelfTrigger(self.result, event, args)
            ECB:UseTrigger(cb.p, self.result, cb.root, event)
        end,
        Delete = function() assert(not combat, "不能在战斗中删除按钮") end,
    }
end

local function newFrame(id, settings)
    local item = { type = const.ELEMENT_TYPE.BUILTIN, extraAttr = { builtinId = id, settings = settings } }
    local config = { type = const.ELEMENT_TYPE.BAR, elements = { item } }
    local frame = setmetatable({
        Config = config, attachFrame = {}, Events = E:GetEvents(config),
        UpdateFlyoutBindkey = function() end, SetWindowSize = function() end,
        ShowWindow = function() end, HideWindow = function() end,
        EnsureBuiltinFlyout = function() end, UpdateBuiltinFlyoutLayout = function() end,
    }, { __index = ElementFrame })
    frame.Cbs = frame:GetCbs(config)
    return frame, frame.Cbs.c[1]
end

local function setAura(value)
    aura = value
    now = now + 1
    ECB:InvalidateFoodAuraCache()
end

for _, id in ipairs({ "experienceFood", "buffFood" }) do
    setAura(nil)
    local frame, cb = newFrame(id, { onlyShowWhenBuffMissing = true })
    frame:Update("PLAYER_ENTERING_WORLD", {})
    assert(#cb.btns == 1, "增益缺失时应显示食物")
    setAura({ name = "mock food buff" })
    frame:Update("UNIT_AURA", { "player" })
    assert(#cb.btns == 0, "已有食物增益时应隐藏食物")
    setAura({ name = "mock eating", spellId = 1127 })
    frame:Update("UNIT_AURA", { "player" })
    assert(#cb.btns == 1, "进食时应继续显示食物")
    setAura(secret)
    frame:Update("UNIT_AURA", { "player" })
    assert(#cb.btns == 1, "无法读取增益时不应误隐藏食物")
    setAura(nil)
    frame:Update("UNIT_AURA", { "player" })
    combat = true
    setAura({ name = "mock food buff" })
    frame:Update("UNIT_AURA", { "player" })
    assert(#cb.btns == 1, "战斗中应保留原按钮")
    combat = false
    ECB:InvalidateFoodAuraCache()
    frame:Update("PLAYER_REGEN_ENABLED", {})
    assert(#cb.btns == 0, "战斗中获得增益应在脱战后隐藏")
    combat = true
    setAura(nil)
    frame:Update("UNIT_AURA", { "player" })
    assert(#cb.btns == 0, "战斗中不能创建按钮")
    combat = false
    ECB:InvalidateFoodAuraCache()
    frame:Update("PLAYER_REGEN_ENABLED", {})
    assert(#cb.btns == 1, "战斗中失去增益应在脱战后显示")
    itemPresent = false
    setAura({ name = "mock food buff" })
    frame:Update("UNIT_AURA", { "player" })
    assert(#cb.btns == 0, "已有增益时占位按钮也应隐藏")
    itemPresent = true
    local defaultFrame, defaultCb = newFrame(id)
    defaultFrame:Update("PLAYER_ENTERING_WORLD", {})
    assert(#defaultCb.btns == 0, "未保存设置时默认隐藏已有增益的食物")
    local emptyFrame, emptyCb = newFrame(id, {})
    emptyFrame:Update("PLAYER_ENTERING_WORLD", {})
    assert(#emptyCb.btns == 0, "空设置时默认隐藏已有增益的食物")
    local disabledFrame, disabledCb = newFrame(id, { onlyShowWhenBuffMissing = false })
    disabledFrame:Update("PLAYER_ENTERING_WORLD", {})
    assert(#disabledCb.btns == 1, "用户显式关闭时应继续显示食物")
end

-- 检查严格小于 30 秒的边界，以及没有新光环事件时的定时刷新。
for _, id in ipairs({ "experienceFood", "buffFood" }) do
    setAura({ name = "mock food buff", expirationTime = now + 61 })
    local frame, cb = newFrame(id)
    function modules.HbFrame:UpdateAllEframes(event, args) frame:Update(event, args) end
    frame:Update("PLAYER_ENTERING_WORLD", {})
    assert(#cb.btns == 0, "剩余时间大于 30 秒时应隐藏")
    now = aura.expirationTime - 30
    frame:Update("UNIT_AURA", { "player" })
    assert(#cb.btns == 0, "剩余时间恰好 30 秒时应隐藏")
    advanceTo(aura.expirationTime - 29.9)
    assert(#cb.btns == 1, "剩余时间小于 30 秒时应自动显示")

    setAura({ name = "mock food buff", expirationTime = now + 30.999 })
    frame:Update("UNIT_AURA", { "player" })
    assert(#cb.btns == 1, "剩余时间略小于 30 秒时应显示")
    setAura({ name = "mock food buff", expirationTime = now + 31.001 })
    frame:Update("UNIT_AURA", { "player" })
    assert(#cb.btns == 0, "剩余时间略大于 30 秒时应隐藏")

    setAura({ name = "mock food buff", expirationTime = now + 40 })
    frame:Update("UNIT_AURA", { "player" })
    assert(#cb.btns == 0, "增益刷新后应重新隐藏")
    local oldExpiration = aura.expirationTime
    setAura({ name = "mock food buff", expirationTime = now + 80 })
    frame:Update("UNIT_AURA", { "player" })
    advanceTo(oldExpiration - 29.9)
    assert(#cb.btns == 0, "增益续期后旧定时器不应提前显示按钮")
    combat = true
    advanceTo(aura.expirationTime - 29.9)
    assert(#cb.btns == 0, "战斗中不能创建按钮")
    combat = false
    ECB:InvalidateFoodAuraCache()
    frame:Update("PLAYER_REGEN_ENABLED", {})
    assert(#cb.btns == 1, "战斗中进入 30 秒范围应在脱战后显示")

    setAura({ name = "mock food buff", expirationTime = secret })
    frame:Update("UNIT_AURA", { "player" })
    assert(#cb.btns == 1, "剩余时间不可读取时应显示")
end

-- 不收到战斗内光环事件时，脱战事件也必须使旧缓存失效。
setAura({ name = "mock food buff" })
local regenFrame, regenCb = newFrame("buffFood", { onlyShowWhenBuffMissing = true })
regenFrame:Update("PLAYER_ENTERING_WORLD", {})
assert(#regenCb.btns == 0, "初始增益应隐藏按钮")
combat, aura = true, nil
regenFrame:Update("UNIT_AURA", { "player" })
combat = false
function modules.HbFrame:OnCombatEvent() end
function modules.HbFrame:UpdateAllEframes(event, args) regenFrame:Update(event, args) end
modules.BarCore:HandleEventSideEffects("PLAYER_REGEN_ENABLED", {})
modules.BarCore:DispatchUpdateEvent("PLAYER_REGEN_ENABLED", {}, {})
assert(#regenCb.btns == 1, "脱战事件应清除战前光环缓存并恢复按钮")

local tabs, controls, reloads = {}, {}, 0
function modules.GUI:CreateTabGroup(_, entries)
    tabs = entries
    return { frame = { SetPoint = function() end, Hide = function() end }, buttons = {} }
end
function modules.GUI:CreateSwitch(_, options)
    controls[#controls + 1] = options
    return { LayoutAsRow = function() end, GetHeight = function() return 32 end, SetPoint = function() end }
end
function modules.HbFrame:ReloadEframeUI() reloads = reloads + 1 end
CF.tabButtons = {}
CF.tabBar = { Hide = function() end, Show = function() end, GetWidth = function() return 800 end }
local experience = { type = const.ELEMENT_TYPE.BUILTIN, extraAttr = { builtinId = "experienceFood" } }
local buff = { type = const.ELEMENT_TYPE.BUILTIN, extraAttr = { builtinId = "buffFood" } }
CF:BuildTabs(experience)
assert(tabs[1].key == "builtin", "声明设置的内置类型应显示内置页签")
const.BuiltinDefinitionsById.drink = { id = "drink" }
CF:BuildTabs({ type = const.ELEMENT_TYPE.BUILTIN, extraAttr = { builtinId = "drink" } })
for _, tab in ipairs(tabs) do assert(tab.key ~= "builtin", "无设置的内置类型不应显示内置页签") end
CF:BuildTabs({ type = const.ELEMENT_TYPE.ITEM })
for _, tab in ipairs(tabs) do assert(tab.key ~= "builtin", "非内置类型不应显示内置页签") end

local texture = { SetTexture = function() end, SetPoint = function() end,
    SetSize = function() end, SetColorTexture = function() end }
local parent = { GetWidth = function() return 800 end, CreateTexture = function() return texture end,
    SetHeight = function() end }
unpack = unpack or table.unpack
CF:RenderBuiltinSettings(parent, experience, experience)
CF:RenderBuiltinSettings(parent, buff, buff)
assert(controls[1].get() == true and controls[2].get() == true, "默认设置应开启")
controls[1].set(false)
assert(controls[1].get() == false and controls[2].get() == true, "各实例设置应独立")
assert(reloads == 1, "更改设置应刷新按钮")
controls[1].set(true)
assert(controls[1].get() == true, "重新开启设置应正确保存")
-- 下拉内置设置应按实例保存，并在失效选项时回退到自动选项。
local dropdown
function modules.GUI:CreateDropdown(_, options)
    dropdown = options
    return {}
end
function modules.GUI:VGroup()
    return { LayoutAsRow = function() end, GetHeight = function() return 32 end, SetPoint = function() end }
end
const.BuiltinDefinitionsById.testSelect = {
    settings = {{ type = "select", key = "defaultAura", label = "Default Aura", default = 0,
        options = function() return {{value = 0}, {value = 1}} end }},
}
local selection = { type = const.ELEMENT_TYPE.BUILTIN, extraAttr = { builtinId = "testSelect" } }
CF:RenderBuiltinSettings(parent, selection, selection)
assert(dropdown.get() == 0, "未设置默认光环时应显示自动选项")
dropdown.set(1)
assert(dropdown.get() == 1 and selection.extraAttr.settings.defaultAura == 1, "选择默认光环应保存")
selection.extraAttr.settings.defaultAura = 2
assert(dropdown.get() == 0 and selection.extraAttr.settings.defaultAura == 2, "失效选择应显示回退项但不覆盖配置")

-- 无背包匹配物品时按优先级及 ID 稳定排序返回默认物品，并走未拥有规则。
const.BuiltinDefinitionsById.defaultList = {
    id = "defaultList",
    label = "Default List",
    itemRanksByFlavor = {[modules.Client.FLAVOR.FOREVER] = {[3] = 10, [2] = 10, [4] = 20}},
}
const.BuiltinDefinitionsById.defaultOverride = {
    id = "defaultOverride",
    label = "Default Override",
    defaultItemByFlavor = {[modules.Client.FLAVOR.FOREVER] = 8076},
}
itemPresent = false
itemCount = 0
local defaultListFrame, defaultListCb = newFrame("defaultList")
defaultListFrame.Config.displayRule = {unlearned = "gray"}
defaultListFrame:Update("PLAYER_ENTERING_WORLD", {})
local defaultListResult = defaultListCb.btns[1].result
assert(defaultListResult.icon == 2 and defaultListResult.text == "mock item 2",
    "无背包匹配物品时应显示优先级最低值及 ID 最小项")
assert(defaultListResult.item.id == 2 and defaultListResult.count == 0 and defaultListResult.isLearned == false,
    "无背包匹配的默认物品应沿用未拥有状态和零数量")
assert(defaultListResult.effects[1].type == "btnDesaturate",
    "默认物品应应用按钮栏的未拥有展示规则")

local defaultOverrideFrame, defaultOverrideCb = newFrame("defaultOverride")
defaultOverrideFrame:Update("PLAYER_ENTERING_WORLD", {})
local defaultOverrideResult = defaultOverrideCb.btns[1].result
assert(defaultOverrideResult.icon == 8076 and defaultOverrideResult.item.id == 8076
    and defaultOverrideResult.count == 0 and defaultOverrideResult.isLearned == false,
    "无数据列表时应使用当前服务器配置的显式默认物品")

-- 经验食物没有背包匹配物品时，仍须在食物增益缺失时设置发光效果。
setAura(nil)
local emptyExperienceFrame, emptyExperienceCb = newFrame("experienceFood")
emptyExperienceFrame:Update("PLAYER_ENTERING_WORLD", {})
local emptyExperienceResult = emptyExperienceCb.btns[1].result
assert(emptyExperienceResult.isFoodBuffMissing and emptyExperienceResult.foodAuraState == "missing",
    "无背包物品的经验食物仍应标记增益缺失")
local hasPixelGlow = false
for _, effect in ipairs(emptyExperienceResult.effects) do
    if effect.type == "pixelGlow" and effect.status then hasPixelGlow = true end
end
assert(hasPixelGlow, "无背包物品的经验食物仍应触发边框发光")
print("builtin settings tests passed")
