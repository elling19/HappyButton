local _, addon = ...

local const = addon:GetModule("CONST")
local Client = addon:GetModule("Client")
local L = LibStub("AceLocale-3.0"):GetLocale("HappyButton")

local auraList
local pendingSpellData = {}
-- 客户端姿态条的光环高亮纹理，用于表示未开启光环。
local MISSING_AURA_ICON = 136116

-- 缓存姿态条中的已学会光环，技能变化后重新读取。
local function GetAuras(refresh)
    if auraList and not refresh then return auraList end
    -- 内置类型先于 Api 模块加载，需在实际查询时获取。
    local Api = addon:GetModule("Api")
    local entries = {}
    for index = 1, GetNumShapeshiftForms() do
        local _, _, _, spellID = GetShapeshiftFormInfo(index)
        if spellID then
            local info = Api.GetSpellInfo(spellID)
            local name = info and info.name
            -- 激活姿态的纹理可能是高亮图案，须缓存技能本身的图标。
            local icon = Api.GetSpellTexture(spellID)
            entries[#entries + 1] = { index = index, id = spellID, name = name, icon = icon or 134400 }
            if (not name or not icon) and pendingSpellData[spellID] == nil then
                -- 技能数据尚未缓存时请求加载，等待结果事件后重新生成列表。
                pendingSpellData[spellID] = true
                C_Spell.RequestLoadSpellData(spellID)
            end
        end
    end
    auraList = entries
    return entries
end

-- 当前姿态只用于显示，不能改变战斗中的安全按钮动作。
local function RefreshActive(result)
    for index = 1, GetNumShapeshiftForms() do
        local _, active = GetShapeshiftFormInfo(index)
        if issecretvalue and issecretvalue(active) then return end
        if active then
            -- 通过姿态索引查找缓存图标，战斗中无需判断可能受限的技能 ID。
            result.icon = 134400
            for _, entry in ipairs(GetAuras()) do
                if entry.index == index then
                    result.icon = entry.icon
                    break
                end
            end
            result.isPaladinAuraMissing = false
            return
        end
    end
    result.icon = MISSING_AURA_ICON
    result.isPaladinAuraMissing = true
end

-- 在可用光环中解析默认值，失效时使用姿态条第一项。
local function GetDefaultAura(element, entries)
    local settings = element.extraAttr.settings
    local spellID = settings and settings.defaultAura
    for _, entry in ipairs(entries) do
        if entry.id == spellID then return entry end
    end
    return entries[1]
end

local function GetResults(element, _, event)
    local refresh = event == "PLAYER_ENTERING_WORLD" or event == "SPELLS_CHANGED"
        or event == "PLAYER_REGEN_ENABLED"
    local entries = GetAuras(refresh)
    local default = GetDefaultAura(element, entries)
    if not default then
        return {{ icon = MISSING_AURA_ICON, text = L["Paladin Auras"], isLearned = false,
            isUsable = false, isBuiltinPlaceholder = true, isPaladinAuraMissing = true }}
    end

    local function NewResult(entry)
        return {
            icon = entry.icon,
            text = entry.name,
            item = { id = entry.id, type = const.ITEM_TYPE.SPELL, name = entry.name, icon = entry.icon },
        }
    end
    -- 默认光环名称未加载时保留其位置，不误将其他光环设为主按钮动作。
    local primary
    if default.name then
        primary = NewResult(default)
    else
        primary = { icon = default.icon, text = L["Paladin Auras"], isLearned = false,
            isUsable = false, isBuiltinPlaceholder = true }
    end
    RefreshActive(primary)
    local results = { primary }
    for _, entry in ipairs(entries) do
        if entry.name then results[#results + 1] = NewResult(entry) end
    end
    return results
end

-- 复用通用下拉设置行，始终保留自动选择第一项的选项。
local function GetOptions()
    local options = {{ value = 0, text = L["First Available Aura"] }}
    for _, entry in ipairs(GetAuras()) do
        if entry.name then options[#options + 1] = { value = entry.id, text = entry.name } end
    end
    return options
end

const:RegisterBuiltinDefinition({
    id = "paladinAura",
    label = "Paladin Auras",
    flavors = { [Client.FLAVOR.FOREVER] = true },
    loadCond = { ClassCond = { const.CLASS.PALADIN } },
    primaryTooltipKey = "Paladin Aura Tooltip Primary",
    extraTooltipKey = "Paladin Aura Tooltip Extra",
    flyoutTooltipKey = "Paladin Aura Tooltip Flyout",
    settings = {{ key = "defaultAura", type = "select", label = "Default Aura",
        help = "Default Aura Help", default = 0, options = GetOptions }},
    events = {
        PLAYER_ENTERING_WORLD = {}, PLAYER_REGEN_ENABLED = {}, SPELLS_CHANGED = {},
        -- 复用技能冷却更新事件，确保战斗中的 GCD 按钮显示及时刷新。
        SPELL_UPDATE_COOLDOWN = {},
        HB_PALADIN_AURA = {}, UNIT_AURA = {},
    },
    getResults = GetResults,
    refreshPrimary = RefreshActive,
})

-- 单位事件由客户端过滤玩家，避免比较战斗中的施法事件秘密参数。
local eventFrame = CreateFrame("Frame")
eventFrame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
eventFrame:RegisterEvent("UPDATE_SHAPESHIFT_FORMS")
eventFrame:RegisterEvent("UPDATE_SHAPESHIFT_USABLE")
eventFrame:RegisterEvent("SPELL_DATA_LOAD_RESULT")
eventFrame:RegisterEvent("SPELLS_CHANGED")
eventFrame:SetScript("OnEvent", function(_, event, ...)
    if event == "SPELLS_CHANGED" then
        -- 即使按钮栏未加载，也要使配置界面的光环缓存失效。
        auraList = nil
        return
    elseif event == "SPELL_DATA_LOAD_RESULT" then
        local spellID, success = ...
        if not pendingSpellData[spellID] then return end
        if success then
            pendingSpellData[spellID] = nil
        else
            pendingSpellData[spellID] = false
            addon:Print(string.format(L["Paladin Aura Spell Load Failed"], spellID))
        end
        auraList = nil
    elseif event == "UPDATE_SHAPESHIFT_FORMS" then
        auraList = nil
    end
    -- 下一帧重新查询姿态，避免施法事件先于姿态状态更新。
    C_Timer.After(0, function()
        addon:GetModule("HbFrame"):UpdateAllEframes("HB_PALADIN_AURA", {})
    end)
end)
