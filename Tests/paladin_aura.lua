-- 用模拟姿态验证默认光环、实时显示和技能列表缓存。
local definitions = {}
local modules = {
    CONST = {
        CLASS = { PALADIN = "PALADIN" },
        ITEM_TYPE = { SPELL = "spell" },
        RegisterBuiltinDefinition = function(_, definition) definitions[definition.id] = definition end,
    },
    Client = { FLAVOR = { FOREVER = "forever" } },
}
local messages = {}
local updates = {}
modules.HbFrame = { UpdateAllEframes = function(_, event) updates[#updates + 1] = event end }
local addon = {
    GetModule = function(_, name) return assert(modules[name], name) end,
    Print = function(_, message) messages[#messages + 1] = message end,
}
function LibStub()
    return { GetLocale = function() return setmetatable({}, { __index = function(_, key) return key end }) end }
end
local secret = {}
function issecretvalue(value) return value == secret end
local forms = {
    { icon = 101, spellID = 1, active = false },
    { icon = 102, spellID = 2, active = false },
}
function GetNumShapeshiftForms() return #forms end
function GetShapeshiftFormInfo(index)
    local form = forms[index]
    -- 已激活姿态返回高亮纹理，而不是技能图标。
    return form.active == true and 999 or form.icon, form.active, true, form.spellID
end
local eventHandler, registered = nil, {}
function CreateFrame()
    return {
        RegisterUnitEvent = function(_, event, unit) registered[event] = unit end,
        RegisterEvent = function(_, event) registered[event] = true end,
        SetScript = function(_, _, handler) eventHandler = handler end,
    }
end
C_Timer = { After = function(_, callback) callback() end }
-- 模拟 TOC 顺序：内置类型先注册，Api 模块随后才加载。
assert(loadfile("Src\\Builtin\\PaladinAura.lua"))("HappyButton", addon)
modules.Api = {
    GetSpellInfo = function(id) return { name = "spell " .. id } end,
    GetSpellTexture = function(id) return 100 + id end,
}

local definition = assert(definitions.paladinAura)
assert(registered.UNIT_SPELLCAST_SUCCEEDED == "player", "施法事件必须由客户端过滤玩家单位")
eventHandler(nil, "UNIT_SPELLCAST_SUCCEEDED", "player", secret, secret)
assert(updates[#updates] == "HB_PALADIN_AURA", "施法成功应触发延迟姿态刷新")
local config = { extraAttr = {} }
local results = definition.getResults(config, {}, "PLAYER_ENTERING_WORLD")
assert(#results == 3 and results[1].item.id == 1, "未选择默认光环应使用第一项，flyout 包含全部光环")
assert(results[1].icon == 136116 and results[1].isPaladinAuraMissing, "没有激活时显示缺失纹理")
config.extraAttr.settings = { defaultAura = 2 }
results = definition.getResults(config, results, "HB_UPDATE_CONFIG")
assert(results[1].item.id == 2 and results[1].icon == 136116, "选择默认光环后仍显示缺失纹理并操作默认光环")

forms[1].active = true
definition.refreshPrimary(results[1])
assert(results[1].item.id == 2 and results[1].icon == 101 and not results[1].isPaladinAuraMissing,
    "外部激活其他光环时只改变图标，不能改变默认动作")
results = definition.getResults(config, results, "SPELLS_CHANGED")
assert(results[1].icon == 101 and results[2].icon == 101 and results[2].item.icon == 101,
    "刷新已激活光环时主按钮和 flyout 必须使用技能图标，而非姿态高亮纹理")
forms[1].active = false
definition.refreshPrimary(results[1])
assert(results[1].icon == 136116 and results[1].isPaladinAuraMissing, "取消光环后应恢复缺失纹理")
forms[1].active = secret
definition.refreshPrimary(results[1])
assert(results[1].icon == 136116 and results[1].isPaladinAuraMissing, "秘密状态不可判断时应保留原显示")
forms[1].active = false

forms[2] = { icon = 103, spellID = 3, active = false }
results = definition.getResults(config, results, "SPELLS_CHANGED")
assert(results[1].item.id == 1 and results[3].item.id == 3, "技能变化应更新列表，失效默认值回退第一项")
local options = definition.settings[1].options()
assert(#options == 3 and options[1].value == 0 and options[3].value == 3, "设置应列出自动选项及当前光环")

-- 技能数据异步加载时应请求、重试，并在加载失败时通知玩家。
local requested = {}
C_Spell = { RequestLoadSpellData = function(id) requested[#requested + 1] = id end }
local infoLoaded = false
modules.Api.GetSpellInfo = function(id)
    if id == 3 and not infoLoaded then return nil end
    return { name = "spell " .. id }
end
results = definition.getResults(config, results, "SPELLS_CHANGED")
assert(#requested == 1 and requested[1] == 3 and #results == 2, "缺少技能数据时应请求加载")
infoLoaded = true
eventHandler(nil, "SPELL_DATA_LOAD_RESULT", 3, true)
results = definition.getResults(config, results, "HB_PALADIN_AURA")
assert(#results == 3 and results[3].item.id == 3, "技能数据加载完成后应刷新 flyout")
local iconLoaded = false
modules.Api.GetSpellTexture = function(id)
    if id == 3 and not iconLoaded then return nil end
    return 100 + id
end
results = definition.getResults(config, results, "SPELLS_CHANGED")
assert(#requested == 2 and requested[2] == 3 and results[3].icon == 134400,
    "技能图标未加载时应请求数据并暂用占位图标")
iconLoaded = true
eventHandler(nil, "SPELL_DATA_LOAD_RESULT", 3, true)
results = definition.getResults(config, results, "HB_PALADIN_AURA")
assert(results[3].icon == 103, "技能图标加载完成后应刷新 flyout")
infoLoaded = false
definition.getResults(config, results, "SPELLS_CHANGED")
assert(#requested == 3, "后续技能数据缺失时应重新请求")
eventHandler(nil, "SPELL_DATA_LOAD_RESULT", 3, false)
assert(#messages == 1, "技能数据加载失败时应提示")
definition.getResults(config, results, "SPELLS_CHANGED")
assert(#requested == 3, "加载失败后不应无限重试")

config.extraAttr.settings.defaultAura = 0
modules.Api.GetSpellInfo = function(id)
    if id == 1 then return nil end
    return { name = "spell " .. id }
end
results = definition.getResults(config, results, "SPELLS_CHANGED")
assert(results[1].isBuiltinPlaceholder and results[1].icon == 136116 and not results[1].item,
    "第一项数据未加载时不能把其他光环设为默认动作")

forms = {}
results = definition.getResults(config, results, "SPELLS_CHANGED")
assert(#results == 1 and results[1].icon == 136116 and results[1].isBuiltinPlaceholder and results[1].isPaladinAuraMissing
    and not results[1].item, "未学会光环时应显示高亮的无动作占位")

-- 模拟战斗中的按钮更新：更新图标但不能写入安全宏。
forms = {
    { icon = 101, spellID = 1, active = true },
    { icon = 102, spellID = 2, active = false },
}
config.extraAttr.settings.defaultAura = 2
modules.Api.GetSpellInfo = function(id) return { name = "spell " .. id } end
results = definition.getResults(config, results, "SPELLS_CHANGED")
modules.CONST.BuiltinDefinitionsById = definitions
modules.CONST.ELEMENT_TYPE = { MACRO = "macro" }
modules.Utils = {}
modules.Element = { CompareEventParam = function() return true end }
modules.Item = {}
modules.ElementCallback = { UpdateSelfTrigger = function() end, UseTrigger = function() end }
modules.Skin = {}
modules.ManaRegen = { RefreshButton = function() end }
function modules.Client:IsRetail() return false end
local glowColor, glowStopped
local glow = {
    ButtonGlow_Stop = function() end,
    PixelGlow_Start = function(_, color) glowColor = color end,
    PixelGlow_Stop = function(_, key) glowStopped = key end,
}
RAID_CLASS_COLORS = { PALADIN = { r = 0.9, g = 0.4, b = 0.7 } }
function addon:NewModule(name)
    modules[name] = {}
    return modules[name]
end
function LibStub(name)
    if name == "AceAddon-3.0" then return { GetAddon = function() return addon end } end
    if name == "AceLocale-3.0" then
        return { GetLocale = function() return setmetatable({}, { __index = function(_, key) return key end }) end }
    end
    return glow
end
function InCombatLockdown() return true end
assert(loadfile("Src\\Frame\\Btn.lua"))("HappyButton", addon)

-- 所有按钮禁用冷却边缘亮线，技能按钮同时禁用结束闪光。
addon.G = { Masque = false }
function CreateFrame(frameType)
    assert(frameType == "Cooldown")
    return {
        SetAllPoints = function() end,
        SetFrameLevel = function() end,
        SetDrawSwipe = function(self, value) self.swipe = value end,
        SetDrawEdge = function(self, value) self.edge = value end,
        SetDrawBling = function(self, value) self.bling = value end,
        SetHideCountdownNumbers = function(self, value) self.hideNumbers = value end,
        GetCountdownFontString = function() return nil end,
        SetCooldown = function(self, startTime, duration) self.startTime, self.duration = startTime, duration end,
        SetCooldownFromDurationObject = function(self, duration) self.durationObject = duration end,
    }
end
local function NewCooldownButton(builtinId, itemType)
    return setmetatable({
        CbInfo = { p = { extraAttr = { builtinId = builtinId } } },
        CbResult = { item = { type = itemType }, itemCooldown = { startTime = 10, duration = 1.5 } },
        Button = { GetFrameLevel = function() return 1 end },
        EFrame = {},
    }, { __index = modules.Btn })
end
local auraCooldown = NewCooldownButton("paladinAura", modules.CONST.ITEM_TYPE.SPELL)
auraCooldown:SetCooldown()
assert(auraCooldown.Cooldown.bling == false and auraCooldown.Cooldown.edge == false and auraCooldown.Cooldown.swipe == true
    and auraCooldown.Cooldown.hideNumbers == false and auraCooldown.Cooldown.duration == 1.5,
    "光环按钮应关闭结束闪光并保留冷却遮罩和倒计时")
local otherCooldown = NewCooldownButton("drink", "item")
otherCooldown:SetCooldown()
assert(otherCooldown.Cooldown.bling == true and otherCooldown.Cooldown.edge == false
    and otherCooldown.Cooldown.swipe == true and otherCooldown.Cooldown.hideNumbers == false,
    "物品按钮应关闭边缘亮线，保留结束闪光、冷却遮罩和倒计时")
local spellCooldown = NewCooldownButton(nil, modules.CONST.ITEM_TYPE.SPELL)
spellCooldown:SetCooldown()
assert(spellCooldown.Cooldown.bling == false and spellCooldown.Cooldown.edge == false and spellCooldown.Cooldown.swipe == true
    and spellCooldown.Cooldown.hideNumbers == false and spellCooldown.Cooldown.duration == 1.5,
    "普通技能按钮应关闭结束闪光并保留冷却遮罩和倒计时")
spellCooldown.CbResult.item.type = "item"
spellCooldown:SetCooldown()
assert(spellCooldown.Cooldown.bling == true and spellCooldown.Cooldown.edge == false,
    "按钮切换为物品时应恢复结束闪光，但不能恢复边缘亮线")
spellCooldown.CbResult.item.type = modules.CONST.ITEM_TYPE.SPELL
spellCooldown:SetCooldown()
assert(spellCooldown.Cooldown.bling == false and spellCooldown.Cooldown.edge == false,
    "按钮切换回技能时应再次关闭结束闪光和边缘亮线")

local rendered
local btn = setmetatable({
    CbResult = results[1],
    CbInfo = { p = { extraAttr = { builtinId = "paladinAura" } }, e = { UNIT_AURA = {} }, root = {} },
    SetIcon = function(self) rendered = self.CbResult.icon end,
    SetCooldown = function() end,
    SetMacro = function() error("战斗中不能更改安全宏") end,
    UpdateTexts = function() end, UpdateEffects = function() end,
}, { __index = modules.Btn })
forms[1].active, forms[2].active = false, true
btn:UpdateBySelf("UNIT_AURA", {"player"})
assert(rendered == 102 and btn.CbResult.item.id == 2, "战斗中应显示当前光环且保留默认施法动作")
forms[2].active = false
btn:UpdateBySelf("UNIT_AURA", {"player"})
assert(rendered == 136116 and btn.CbResult.item.id == 2 and btn.CbResult.isPaladinAuraMissing,
    "战斗中取消光环后应显示缺失纹理且保留默认施法动作")
btn.Button = { SetAlpha = function() end }
btn.Icon = { SetDesaturated = function() end, SetVertexColor = function() end }
btn.effects = {}
modules.Btn.UpdateEffects(btn)
assert(glowColor[1] == 0.9 and glowColor[2] == 0.4 and glowColor[3] == 0.7,
    "光环缺失时应使用骑士职业色高亮")
btn.CbResult.isPaladinAuraMissing = false
modules.Btn.UpdateEffects(btn)
assert(glowStopped == "paladinAura", "光环激活后应移除缺失高亮")
forms[2] = { icon = 104, spellID = 4, active = false }
eventHandler(nil, "SPELLS_CHANGED")
options = definition.settings[1].options()
assert(options[3].value == 4, "技能变化应使未加载按钮的配置列表缓存失效")

-- 模拟战斗中技能冷却事件，验证实际回调与按钮渲染链路。
modules.ItemCache, modules.Trigger, modules.Macro = {}, {}, {}
modules.Effect = { NewBtnVertexColorEffect = function(_, status) return { type = "btnVertexColor", status = status } end }
modules.Utils.Table = {
    IsInArray = function(values, value)
        for _, v in ipairs(values) do if v == value then return true end end
        return false
    end,
}
local currentCooldown
function modules.Item:IsLearned() return true end
function modules.Item:IsUsable() return true end
function modules.Item:GetCooldown() return currentCooldown end
function modules.Item:IsCooldown() return false end
function modules.Api.GetSpellCharges() return nil end
local btnCallback = modules.ElementCallback
assert(loadfile("Src\\Frame\\ElementCallback.lua"))("HappyButton", addon)
btnCallback.UpdateSelfTrigger = modules.ElementCallback.UpdateSelfTrigger
btnCallback.UseTrigger = modules.ElementCallback.UseTrigger
local oldCooldown = { IsZero = function() error("不能比较战斗中的冷却秘密值") end }
local gcdCooldown = { IsZero = function() error("不能比较战斗中的冷却秘密值") end }
currentCooldown = gcdCooldown
btn.CbInfo.e = definition.events
btn.CbResult.itemCooldown = oldCooldown
btn.CbResult.isLearned, btn.CbResult.isUsable, btn.CbResult.isCooldown = true, true, false
btn.Cooldown = auraCooldown.Cooldown
btn.SetCooldown = modules.Btn.SetCooldown
btn:UpdateBySelf("SPELL_UPDATE_COOLDOWN", { secret, secret })
assert(btn.CbResult.itemCooldown == gcdCooldown and btn.Cooldown.durationObject == gcdCooldown,
    "战斗中的冷却事件应刷新光环按钮的 GCD 显示")
assert(btn.CbResult.item.id == 2, "刷新 GCD 不能改变战斗中的默认施法动作")
local updatedCooldown = { IsZero = function() error("不能比较战斗中的冷却秘密值") end }
currentCooldown = updatedCooldown
btn.IsBuiltinFlyoutExtra = true
btn.CbResult = results[2]
btn:UpdateBySelf("SPELL_UPDATE_COOLDOWN", { secret })
assert(btn.CbResult.item.id == 1 and btn.CbResult.icon == 101
    and btn.Cooldown.durationObject == updatedCooldown, "战斗中 flyout 光环也应刷新冷却并保留自身图标")
function InCombatLockdown() return false end
local outOfCombatResult = definition.getResults(config, results, "SPELL_UPDATE_COOLDOWN")[1]
modules.ElementCallback:UpdateSelfTrigger(outOfCombatResult, "SPELL_UPDATE_COOLDOWN", {})
assert(outOfCombatResult.itemCooldown == updatedCooldown, "战斗外重建光环结果时应读取最新冷却")
print("paladin_aura: ok")
