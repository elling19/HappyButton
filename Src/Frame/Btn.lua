local addonName, _ = ...

---@class HappyButton: AceAddon
---@field G table | nil
local addon = LibStub('AceAddon-3.0'):GetAddon(addonName)

local L = LibStub("AceLocale-3.0"):GetLocale(addonName)

---@class CONST: AceModule
local const = addon:GetModule('CONST')

---@class Utils: AceModule
local U = addon:GetModule('Utils')

---@class E: AceModule
local E = addon:GetModule("Element")

---@class Item: AceModule
local Item = addon:GetModule("Item")

---@class ElementCallback: AceModule
local ECB = addon:GetModule('ElementCallback')

---@class Client: AceModule
local Client = addon:GetModule("Client")

---@class Api: AceModule
local Api = addon:GetModule("Api")

---@class Skin: AceModule
---@field GetSkinProvider fun(self: Skin, btn: Btn | nil): string
---@field ApplySkin fun(self: Skin, btn: Btn | nil, provider: string | nil): boolean
---@field BindSkinReferences fun(self: Skin, btn: Btn | nil)
local Skin = addon:GetModule("Skin")

---@class ManaRegen: AceModule
local ManaRegen = addon:GetModule("ManaRegen", true)

---@type LibCustomGlow
---@diagnostic disable-next-line: assign-type-mismatch
local LCG = LibStub("LibCustomGlow-1.0")

local FONT_PATH = DAMAGE_TEXT_FONT or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local COOLDOWN_FONT_PATH = DAMAGE_TEXT_FONT or FONT_PATH
local TEXT_COLOR_WHITE = { 1, 1, 1, 1 }
local classGlowColor

-- 所有按钮发光统一使用当前玩家的职业颜色。
local function GetClassGlowColor()
    if classGlowColor == nil then
        classGlowColor = { U:GetPlayerClassColor() }
    end
    return classGlowColor
end


---@class Btn: AceModule
---@diagnostic disable-next-line: undefined-doc-name
---@field Button table|Button|SecureActionButtonTemplate
---@field EFrame ElementFrame
---@field Icon Texture  -- 图标纹理
---@field Texts table[] -- 文字提示(存储文本frame和对应的FontString)
---@diagnostic disable-next-line: undefined-doc-name
---@field Cooldown table|Cooldown|CooldownFrameTemplate  -- 冷却倒计时
---@field Border table | Frame -- 边框
---@field IconBorder Texture | nil -- Masque边框层（用于品质色）
---@field ProfessionQualityOverlay Texture | nil -- 制造/采集物品星级品质覆盖层
---@field CbResult CbResult
---@field CbInfo ElementCbInfo
---@field effects table<EffectType, boolean>
---@field BindkeyString FontString | nil  -- 显示绑定快捷键信息
---@field BindKey string | nil
---@field MasqueGroup table | nil
---@field isMasqueSkinned boolean | nil
---@field SkinProvider string | nil
---@field isSkinApplied boolean | nil
---@field didRenderSkinApply boolean | nil
---@field didDeferredSkinApply boolean | nil
---@field BindkeyEventHandler Frame | nil
local Btn = addon:NewModule("Btn")

-- 按键绑定相关事件：仅监听战斗状态切换
local bindkeyListenEvents = {
    ["PLAYER_REGEN_DISABLED"] = true,
    ["PLAYER_REGEN_ENABLED"] = true,
}

---@return number
function Btn:GetIconBaseSize()
    local w = self.Button and self.Button:GetWidth() or self.EFrame.IconWidth or 0
    local h = self.Button and self.Button:GetHeight() or self.EFrame.IconHeight or 0
    local base = math.min(w, h)
    if base <= 0 then
        base = math.min(self.EFrame.IconWidth or 36, self.EFrame.IconHeight or 36)
    end
    return base
end

---@param ratio number
---@param minSize number
---@param maxSize number
---@return number
function Btn:GetDynamicFontSize(ratio, minSize, maxSize)
    local size = math.floor(self:GetIconBaseSize() * ratio + 0.5)
    if size < minSize then
        return minSize
    end
    if size > maxSize then
        return maxSize
    end
    return size
end

---@param ratio number
---@param minMargin number
---@param maxMargin number
---@return number
function Btn:GetDynamicMargin(ratio, minMargin, maxMargin)
    local margin = math.floor(self:GetIconBaseSize() * ratio + 0.5)
    if margin < minMargin then
        return minMargin
    end
    if margin > maxMargin then
        return maxMargin
    end
    return margin
end

---@param fString FontString
---@param fontSize number
---@param isDim boolean|nil
function Btn:ApplyFontStyleBySize(fString, fontSize, isDim)
    if fString == nil then
        return
    end
    local size = math.max(1, math.floor((fontSize or 12) + 0.5))
    fString:SetFont(FONT_PATH, size, "")
    fString:SetTextColor(unpack(TEXT_COLOR_WHITE))
    fString:SetShadowColor(0, 0, 0, 0)
    fString:SetShadowOffset(0, 0)
end

---@param fString FontString
---@param ratio number
---@param minSize number
---@param maxSize number
---@param isDim boolean|nil
function Btn:ApplyFontStyle(fString, ratio, minSize, maxSize, isDim)
    local fontSize = self:GetDynamicFontSize(ratio, minSize, maxSize)
    self:ApplyFontStyleBySize(fString, fontSize, isDim)
end

---@return string
function Btn:GetSkinProvider()
    return Skin:GetSkinProvider(self)
end

---@param provider string
function Btn:ResetSkinApplyState(provider)
    local prevProvider = self.SkinProvider
    if prevProvider == "masque" and provider ~= "masque" then
        if self.isMasqueSkinned and self.MasqueGroup and self.MasqueGroup.RemoveButton and self.Button then
            pcall(self.MasqueGroup.RemoveButton, self.MasqueGroup, self.Button)
        end
        self.isMasqueSkinned = nil
    end
    self.SkinProvider = provider
    self.isSkinApplied = nil
    self.didRenderSkinApply = nil
    self.didDeferredSkinApply = nil
end

---@return string
function Btn:SyncSkinProviderState()
    local provider = self:GetSkinProvider()
    if self.SkinProvider ~= provider then
        self:ResetSkinApplyState(provider)
    end
    return provider
end

---@param phase "create"|"render"
---@return boolean
function Btn:ApplyButtonSkin(phase)
    local provider = self:SyncSkinProviderState()
    if self.isSkinApplied then
        return true
    end

    if phase == "create" then
        local applied = Skin:ApplySkin(self, provider)
        if provider == "native" then
            self.isSkinApplied = applied
            self.didRenderSkinApply = true
            self.didDeferredSkinApply = true
        end
        return applied
    end

    if self.didRenderSkinApply then
        return false
    end

    self.didRenderSkinApply = true
    local applied = Skin:ApplySkin(self, provider)
    if provider == "native" then
        self.isSkinApplied = applied
        self.didDeferredSkinApply = true
        return applied
    end

    if not self.didDeferredSkinApply then
        self.didDeferredSkinApply = true
        C_Timer.After(0, function()
            if self.Button ~= nil and self.Icon ~= nil then
                local currentProvider = self:SyncSkinProviderState()
                self.isSkinApplied = Skin:ApplySkin(self, currentProvider)
            end
        end)
    end

    return applied
end

function Btn:EnsureSkinAppliedOnRender()
    self:ApplyButtonSkin("render")
end

---@param eFrame ElementFrame
--- @param cbInfo ElementCbInfo
---@param cbIndex number
---@return Btn
function Btn:New(eFrame, cbInfo, cbIndex)
    local obj = setmetatable({}, { __index = self })
    obj.EFrame = eFrame
    obj.CbInfo = cbInfo
    obj.CbResult = cbInfo.r[cbIndex]
    obj.Button = CreateFrame("Button", ("HB-%s-%s-%s"):format(eFrame.Config.id, cbInfo.p.id, cbIndex),
        eFrame.Bar.BarFrame,
        "SecureActionButtonTemplate,SecureHandlerEnterLeaveTemplate")
    obj.Button:SetSize(eFrame.IconWidth, eFrame.IconHeight)
    obj.effects = {}
    Btn.CreateIcon(obj)
    Btn.CreateBorder(obj)
    if addon.G.Masque then
        Btn.CreateCoolDown(obj)
    end
    Btn.UpdateRegisterForClicks(obj)
    Btn.SetMouseEvent(obj)
    Btn.RegisterBindkeyEvents(obj)
    obj.Button:SetAttribute("type", "macro")
    obj.Button:SetAttribute("macrotext", "")
    obj:ResetSkinApplyState(obj:GetSkinProvider())
    obj:ApplyButtonSkin("create")
    return obj ---@type Btn
end

-- 注册按钮自身监听事件，用于按键绑定抢先刷新
function Btn:RegisterBindkeyEvents()
    if self.BindkeyEventHandler ~= nil then
        return
    end
    self.BindkeyEventHandler = CreateFrame("Frame", nil, self.Button)
    for eventName, _ in pairs(bindkeyListenEvents) do
        self.BindkeyEventHandler:RegisterEvent(eventName)
    end
    self.BindkeyEventHandler:SetScript("OnEvent", function(_, event, ...)
        -- 战斗中无法修改安全绑定，进入战斗事件仅作为边界信号处理
        if InCombatLockdown() then
            return
        end
        self:UpdateBindkey(event)
    end)
end

function Btn:UnregisterBindkeyEvents()
    if self.BindkeyEventHandler == nil then
        return
    end
    self.BindkeyEventHandler:UnregisterAllEvents()
    self.BindkeyEventHandler:SetScript("OnEvent", nil)
    self.BindkeyEventHandler:SetParent(nil)
    self.BindkeyEventHandler = nil
end

--- 按钮🔘从Frame中获取CbResult并更新
--- @param cbIndex number 当前callback的下标
--- @param btnIndex number 当前按钮下标，用来更新位置
---@param event EventString
---@param eventArgs any[]
function Btn:UpdateByElementFrame(cbIndex, btnIndex, event, eventArgs, isBuiltinExtra)
    self.CbResult = self.CbInfo.r[cbIndex]
    self.IsBuiltinFlyoutExtra = isBuiltinExtra == true
    local bar = self.EFrame.Bar
    local anchorFrame = bar.BarFrame
    if isBuiltinExtra and self.CbInfo.builtinFlyoutFrame then
        anchorFrame = self.CbInfo.builtinFlyoutFrame
    elseif self.EFrame:IsFlyoutEnabled() and bar.FlyoutFrame then
        anchorFrame = bar.FlyoutFrame
    end
    if self.Button:GetParent() ~= anchorFrame then
        self.Button:SetParent(anchorFrame)
    end
    self.Button:ClearAllPoints()
    if isBuiltinExtra then
        -- 中文注释：内置剩余结果的位置由 ElementFrame 按屏幕半区统一计算。
    elseif self.EFrame.Config.elesGrowth == const.GROWTH.LEFTTOP or self.EFrame.Config.elesGrowth == const.GROWTH.LEFTBOTTOM then
        self.Button:SetPoint("RIGHT", anchorFrame, "RIGHT", -self.EFrame.IconWidth * (btnIndex - 1), 0)
    elseif self.EFrame.Config.elesGrowth == const.GROWTH.TOPLEFT or self.EFrame.Config.elesGrowth == const.GROWTH.TOPRIGHT then
        self.Button:SetPoint("BOTTOM", anchorFrame, "BOTTOM", 0, self.EFrame.IconHeight * (btnIndex - 1))
    elseif self.EFrame.Config.elesGrowth == const.GROWTH.BOTTOMLEFT or self.EFrame.Config.elesGrowth == const.GROWTH.BOTTOMRIGHT then
        self.Button:SetPoint("TOP", anchorFrame, "TOP", 0, -self.EFrame.IconHeight * (btnIndex - 1))
    elseif self.EFrame.Config.elesGrowth == const.GROWTH.RIGHTBOTTOM or self.EFrame.Config.elesGrowth == const.GROWTH.RIGHTTOP then
        self.Button:SetPoint("LEFT", anchorFrame, "LEFT", self.EFrame.IconWidth * (btnIndex - 1), 0)
    else
        -- 默认右下
        self.Button:SetPoint("LEFT", anchorFrame, "LEFT", self.EFrame.IconWidth * (btnIndex - 1), 0)
    end
    if isBuiltinExtra and not InCombatLockdown() and not self.builtinFlyoutClickWrapped then
        self.Button:SetPropagateMouseMotion(true)
        self.Button:SetFrameRef("BuiltinFlyout", self.CbInfo.builtinFlyoutFrame)
        self.Button:WrapScript(self.Button, "OnClick", [=[
            return nil, "close"
        ]=], [=[
            local flyout = self:GetFrameRef("BuiltinFlyout")
            if flyout then flyout:Hide() end
        ]=])
        self.builtinFlyoutClickWrapped = true
    end
    self:EnsureSkinAppliedOnRender()
    if self.CbInfo.e[event] == nil or not E:CompareEventParam(self.CbInfo.e[event], eventArgs) then
        return
    end
    self:Update(event, eventArgs)
end

-- 按钮自身更新CbResult
---@param event EventString
---@param eventArgs any[]
function Btn:UpdateBySelf(event, eventArgs)
    if self.CbInfo.e[event] == nil or not E:CompareEventParam(self.CbInfo.e[event], eventArgs) then
        return
    end
    -- 战斗中只刷新主按钮显示，不更改预先配置的安全施法动作。
    local attr = self.CbInfo.p.extraAttr
    local definition = attr and const.BuiltinDefinitionsById[attr.builtinId]
    if definition and definition.refreshPrimary and not self.IsBuiltinFlyoutExtra then
        definition.refreshPrimary(self.CbResult)
    end
    -- SPELL_UPDATE_USABLE 是全局广播，没有携带具体技能 ID
    -- 先检查本按钮绑定的技能可用性是否实际发生变化，未变化则跳过完整渲染，避免无效开销
    if event == "SPELL_UPDATE_USABLE" then
        local item = self.CbResult and self.CbResult.item
        if item == nil or item.type ~= const.ITEM_TYPE.SPELL then
            return
        end
        local newUsable = Item:IsUsable(item.id, item.type)
        if newUsable == self.CbResult.isUsable then
            return
        end
    end
    -- 宏在更新的时候需要改变宏图标
    if self.CbInfo.p.type == const.ELEMENT_TYPE.MACRO then
        self.CbResult.item = ECB.UpdateMacroItemInfo(self.CbInfo.p)
    end
    ECB:UpdateSelfTrigger(self.CbResult, event, eventArgs)
    ECB:UseTrigger(self.CbInfo.p, self.CbResult, self.CbInfo.root, event)
    self:Update(event, eventArgs)
end

---@param event EventString
---@param eventArgs any[]
function Btn:Update(event, eventArgs)
    if not InCombatLockdown() then
        self:UpdateBindkey(event)
    end
    if self.CbResult == nil then
        return
    end
    self:SetIcon()
    if self.CbResult.item ~= nil then
        self:SetCooldown()
        -- ⚠️ 非战斗状态才能更新macro
        if not InCombatLockdown() then
            self:SetMacro()
        end
    else
        if not InCombatLockdown() then
            self:SetScriptEvent()
        end
    end
    self:UpdateTexts()
    self:UpdateEffects()
    -- 内置饮料复用当前按钮承载五秒回蓝显示，不重复创建图标、动作或快捷键。
    if ManaRegen then ManaRegen:RefreshButton(self) end
end

-- 当修改Cvar的时候改变绑定事件
function Btn:UpdateRegisterForClicks()
    if (C_CVar.GetCVar("ActionButtonUseKeyDown") == "1") then
        -- 鼠标点击执行
        self.Button:RegisterForClicks("AnyDown")
    else
        -- 鼠标弹起执行
        self.Button:RegisterForClicks("AnyUp")
    end
end

-- 快捷键与数量文字的字号和边距随图标尺寸自动计算，不提供手动设置。
---@param baseSize number|nil 图标较短边长度，缺省按 12 号字处理
---@return number fontSize
---@return number margin
function Btn:GetOverlayMetrics(baseSize)
    if not baseSize or baseSize <= 0 then return 12, 2 end
    local fontSize = math.min(18, math.max(9, math.floor(baseSize * 0.34 + 0.5)))
    local margin = math.min(4, math.max(1, math.floor(baseSize * 0.06 + 0.5)))
    return fontSize, margin
end

-- 参考 EllesmereUI 普通动作条，覆盖文字统一为描边白字且不叠加阴影。
-- 使用本地字体与通用 OUTLINE 标志，保持中文字体兼容且不依赖其他插件。
function Btn:ApplyOverlayFont(fontString, baseSize)
    local fontSize = self:GetOverlayMetrics(baseSize)
    fontString:SetFont(FONT_PATH, fontSize, "OUTLINE")
    fontString:SetTextColor(1, 1, 1, 1)
    fontString:SetShadowColor(0, 0, 0, 0)
    fontString:SetShadowOffset(0, 0)
end

-- 按锚点方位计算朝图标内侧的边距，使文字不贴边也不越界。
function Btn:GetOverlayOffset(anchor, margin)
    local x = anchor:find("LEFT") and margin or anchor:find("RIGHT") and -margin or 0
    local y = anchor:find("TOP") and -margin or anchor:find("BOTTOM") and margin or 0
    return x, y
end

-- 快捷键与数量共用方位设置，字号与边距按图标大小自动决定。
function Btn:ApplyOverlayPosition(fontString, kind, defaultAnchor)
    local config = E:UseRootTextSettings(self.CbInfo.p, kind) and self.EFrame.Config or self.CbInfo.p
    local settings = config.overlayText and config.overlayText[kind] or {}
    local anchor = settings.anchor or defaultAnchor
    local baseSize = self:GetIconBaseSize()
    local _, margin = self:GetOverlayMetrics(baseSize)
    local x, y = self:GetOverlayOffset(anchor, margin)
    self:ApplyOverlayFont(fontString, baseSize)
    fontString:ClearAllPoints()
    fontString:SetPoint(anchor, self.Button, anchor, x, y)
    fontString:SetJustifyH(anchor:find("LEFT") and "LEFT" or anchor:find("RIGHT") and "RIGHT" or "CENTER")
end
-- 按键绑定
---@param event EventString
function Btn:UpdateBindkey(event)
    local bindKey = self.CbInfo.p.bindKey
    if not bindKey then
        self:ClearOverrideBinding()
        return
    end
    if self:PassBindKeyCond(event) then
        if self.BindkeyString == nil then
            self.BindkeyString = self.Button:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            local bindKeyMargin = self.EFrame.BindkeyMargin or self:GetDynamicMargin(0.06, 2, 8)
            self.BindkeyString:SetPoint("TOPRIGHT", self.Button, "TOPRIGHT", -bindKeyMargin, -bindKeyMargin)
            self:ApplyFontStyleBySize(self.BindkeyString, self.EFrame.BindkeyFontSize or self:GetDynamicFontSize(0.38, 11, 24))
            -- 仅按键文字保留轻微阴影，提升纯白字体可读性
            self.BindkeyString:SetShadowColor(0, 0, 0, 0.95)
            self.BindkeyString:SetShadowOffset(1, -1)
        end
        local margin = self.EFrame.BindkeyMargin or self:GetDynamicMargin(0.06, 2, 8)
        self:ApplyOverlayPosition(self.BindkeyString, "keybind", "TOPRIGHT")
        -- 仅隐藏快捷键文字，按键绑定本身仍然生效。
        self.BindkeyString:SetShown(E:IsKeybindTextShown(self.CbInfo.p, self.EFrame.Config))
        if self.BindKey ~= bindKey.key then
            self:SetOverrideBinding(bindKey.key)
            self.BindkeyString:SetText(self:GetBindKeyShort(bindKey.key))
        else
            self.BindkeyString:SetText(self:GetBindKeyShort(bindKey.key))
        end
    else
        self:ClearOverrideBinding()
    end
end

-- 判断是否满足按键绑定条件
---@param event EventString
function Btn:PassBindKeyCond(event)
    local bindKey = self.CbInfo.p.bindKey
    -- 中文注释：内置 flyout 剩余按钮不复用主按钮绑定，避免隐藏项抢占同一快捷键。
    if self.IsBuiltinFlyoutExtra then return false end
    -- Flyout bar 下，子按钮仅在 flyout 展开时允许按键触发
    if self.EFrame:IsFlyoutEnabled() then
        local bar = self.EFrame.Bar
        local flyoutShown = bar and bar.FlyoutFrame and bar.FlyoutFrame:IsShown()
        if not flyoutShown then
            -- 战斗边界预绑定：进入战斗前一瞬允许建立 override binding
            -- 否则 flyout 收起时会被条件拦截，导致战斗内完全没有按键绑定
            if event ~= "PLAYER_REGEN_DISABLED" then
                return false
            end
        end
    end
    -- 是否设置了绑定按键
    if bindKey == nil or bindKey.key == nil or bindKey.key == "" then
        return false
    end
    -- 角色/职业范围：空表按“未限制(账号级)”处理，避免默认空表导致绑定永远不生效
    local hasCharacterScope = bindKey.characters ~= nil and next(bindKey.characters) ~= nil
    local hasClassScope = bindKey.classes ~= nil and next(bindKey.classes) ~= nil
    if hasCharacterScope or hasClassScope then
        local playerGuid = UnitGUID("player")
        local playerClass = select(2, UnitClassBase("player"))
        local inCharacterScope = hasCharacterScope and bindKey.characters[playerGuid] == true
        local inClassScope = hasClassScope and bindKey.classes[playerClass] == true
        if not inCharacterScope and not inClassScope then
            return false
        end
    end
    -- 战斗中加载条件不满足
    if bindKey.combat ~= nil then
        if event == "PLAYER_REGEN_DISABLED" then
            if bindKey.combat == false then
                return false
            end
        else
            if bindKey.combat ~= InCombatLockdown() then
                return false
            end
        end
    end
    -- 依附框体显示条件不满足
    if bindKey.attachFrame ~= nil then
        if self.EFrame.attachFrame == nil then
            return false
        end
        if bindKey.attachFrame ~= self.EFrame.attachFrame:IsShown() then
            return false
        end
    end
    return true
end

-- 设置绑定按键
---@param key string 绑定按键
function Btn:SetOverrideBinding(key)
    ---@diagnostic disable-next-line: param-type-mismatch
    SetOverrideBinding(self.Button, true, key, "CLICK " .. self.Button:GetName() .. ":LeftButton")
    self.BindKey = key
end

-- 取消绑定按键
function Btn:ClearOverrideBinding()
    if self.BindKey ~= nil then
        ---@diagnostic disable-next-line: param-type-mismatch
        SetOverrideBinding(self.Button, true, self.BindKey, nil)
        self.BindKey = nil
    end
    if self.BindkeyString ~= nil then
        self.BindkeyString:SetText("")
    end
end

-- 获取绑定按键的缩写
function Btn:GetBindKeyShort(bindkey)
    -- 定义修饰键与简写的映射
    local modifierMap = {
        ["ALT"] = "A",
        ["CTRL"] = "C",
        ["SHIFT"] = "S",
        ["MOUSEWHEELUP"] = "MU",
        ["MOUSEWHEELDOWN"] = "MD"
    }

    -- 使用 "-" 来分割键位
    local parts = {}
    for modifier in string.gmatch(bindkey, "[^%-]+") do
        table.insert(parts, modifier)
    end

    -- 处理修饰键部分并转换为简写
    for i, part in ipairs(parts) do
        if modifierMap[part] then
            parts[i] = modifierMap[part]
        end
    end

    -- 合并修饰键和数字/字母，不使用连接符（例如 A1、CS2）
    return table.concat(parts, "")
end

-- 创建图标Icon
function Btn:CreateIcon()
    if self.Icon == nil then
        self.Icon = self.Button:CreateTexture(nil, "ARTWORK")
        self.Icon:SetTexture(134400)
        self.Icon:SetSize(self.Button:GetWidth(), self.Button:GetHeight())
        self.Icon:SetPoint("CENTER")
        Skin:BindSkinReferences(self)
        Skin:ApplyIconCropByProvider(self, self:GetSkinProvider())
    end
    if self.ProfessionQualityOverlay == nil then
        self.ProfessionQualityOverlay = self.Button:CreateTexture(nil, "OVERLAY")
        self.ProfessionQualityOverlay:SetPoint("BOTTOM", self.Icon, "BOTTOM", 0, 1)
        self.ProfessionQualityOverlay:Hide()
    end
end

-- 创建文本Text
function Btn:UpdateTexts()
    if self.Texts == nil then
        self.Texts = {}
    end
    local texts = self.EFrame.Config.texts or {}
    if not E:UseRootTextSettings(self.CbInfo.p, "texts") then
        texts = self.CbInfo.p.texts or {}
    end
    -- 中文注释：显示名称表达式已移除，历史配置中的 %n 在渲染时直接略过。
    local supportedTexts = {}
    for _, text in ipairs(texts) do
        if text.text ~= "%n" then table.insert(supportedTexts, text) end
    end
    texts = supportedTexts
    for tIndex, text in ipairs(texts) do
        if tIndex > #self.Texts then
            local textFrame = CreateFrame("Frame", nil, self.Button)
            local fString = textFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            fString:SetPoint("CENTER", textFrame, "CENTER")
            if text.text == "%s" then
                -- 创建时按字体大小计算固定尺寸，避免战斗中 GetStringWidth 返回秘密值
                local countFontSize = 12
                self:ApplyFontStyleBySize(fString, countFontSize)
                textFrame:SetSize(countFontSize * 4, countFontSize * 1.5)
            end
            table.insert(self.Texts, {textFrame, fString})
        end
        local textFrame, fString = unpack(self.Texts[tIndex])
        if text.text == "%s" then
            if self.CbResult.count ~= nil then
                fString:SetText(tostring(self.CbResult.count))
            else
                fString:SetText("")
            end
            textFrame:ClearAllPoints()
            textFrame:SetAllPoints(self.Button)
            self:ApplyOverlayPosition(fString, "count", "BOTTOMRIGHT")
        end
    end
    if #texts < #self.Texts then
        for i = #self.Texts, #texts + 1, -1 do
            local textFrame, fString = unpack(self.Texts[i])
            textFrame:Hide()
            textFrame:SetParent(nil)
            textFrame = nil
            self.Texts[i] = nil
        end
    end
end

-- 更新效果
function Btn:UpdateEffects()
    local effects = {} ---@type table<EffectType, EffectConfig>
    if self.CbResult.effects then
        for _, effect in ipairs(self.CbResult.effects) do
            effects[effect.type] = effect
        end
    end
    local btnDesaturate = effects["btnDesaturate"]
    local btnHide = effects["btnHide"]
    local btnAlpha = effects["btnAlpha"]
    local btnVertexColor = effects["btnVertexColor"]
    local borderGlow = effects["borderGlow"]
    local pixelGlow = effects["pixelGlow"]
    -- 透明和隐藏需要在一起处理，因为都是改变button的透明度
    if btnAlpha or btnHide then
        if btnHide and btnHide.status == true then
            -- ⚠️ 关于按钮隐藏的特殊说明：
            -- 如果设置了按钮隐藏，当在战斗外的时候ElementFrame🍃会监测到隐藏按钮并且会移除按钮，因此战斗外的按钮隐藏等于🟰移除按钮
            -- 当战斗中的时候，由于API限制，无法设置移除按钮，因此战斗中隐藏按钮的设置为“透明度为0”，这样同样实现了按钮隐藏，但是实际上按钮还是可以被点击的
            self.Button:SetAlpha(0)
        elseif btnAlpha and btnAlpha.status == true then
            self.Button:SetAlpha(0.5)
        else
            self.Button:SetAlpha(1)
        end
    else
        self.Button:SetAlpha(1)
    end
    -- 不满足子按钮战斗加载条件时不可见；战斗外同时关闭鼠标响应，避免点到看不见的按钮。
    if self.CbResult.isCombatHidden then
        self.Button:SetAlpha(0)
    end
    if not InCombatLockdown() then
        self.Button:EnableMouse(not self.CbResult.isCombatHidden)
    end
    if btnDesaturate and btnDesaturate.status == true then
        self.Icon:SetDesaturated(true)
    else
        self.Icon:SetDesaturated(false)
    end
    if btnVertexColor and btnVertexColor.status == true then
        self.Icon:SetVertexColor(1, 0, 0, 1) -- 红色背景
    else
        self.Icon:SetVertexColor(1, 1, 1, 1) -- 清除效果
    end
    if borderGlow and borderGlow.status == true then
        if Client:IsRetail() then
            if not self.effects.borderGlow then
                LCG.ProcGlow_Start(self.Button, { color = GetClassGlowColor() })
                self.effects.borderGlow = true
            end
        else
            if not self.effects.borderGlow then
                LCG.ButtonGlow_Start(self.Button, GetClassGlowColor(), 0.5)
                self.effects.borderGlow = true
            end
        end
    else
        if Client:IsRetail() then
            LCG.ProcGlow_Stop(self.Button)
            self.effects.borderGlow = false
        else
            LCG.ButtonGlow_Stop(self.Button)
            self.effects.borderGlow = false
        end
    end
    if pixelGlow and pixelGlow.status == true then
        if not self.effects.pixelGlow then
            LCG.PixelGlow_Start(self.Button, GetClassGlowColor(), 8, 0.25, 8, 2, 0, 0, false, "builtinFood")
            self.effects.pixelGlow = true
        end
    elseif self.effects.pixelGlow then
        LCG.PixelGlow_Stop(self.Button, "builtinFood")
        self.effects.pixelGlow = false
    end
    -- 光环缺失时也使用全局职业色发光。
    if self.CbResult.isPaladinAuraMissing then
        if not self.effects.paladinAuraGlow then
            LCG.PixelGlow_Start(self.Button, GetClassGlowColor(), 8, 0.25, 8, 2, 0, 0, false, "paladinAura")
            self.effects.paladinAuraGlow = true
        end
    elseif self.effects.paladinAuraGlow then
        LCG.PixelGlow_Stop(self.Button, "paladinAura")
        self.effects.paladinAuraGlow = false
    end
end

-- 创建边框背景框架
function Btn:CreateBorder()
    if self.Border == nil then
        self.Border = CreateFrame("Frame", nil, self.Button, "BackdropTemplate")
        self.Border:SetSize(self.EFrame.IconWidth, self.EFrame.IconHeight)
        self.Border:SetPoint("CENTER")
        self.Border:SetFrameLevel(self.Button:GetFrameLevel() + 1)
        if addon.G.Masque then
            -- Masque 模式下使用IconBorder承载品质色，避免方形Backdrop边框
            if self.IconBorder == nil then
                self.IconBorder = self.Button:CreateTexture(nil, "OVERLAY")
                self.IconBorder:SetAllPoints(self.Icon)
                self.IconBorder:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
                self.IconBorder:SetBlendMode("ADD")
                self.IconBorder:Hide()
            end
            self.Border:Hide()
            return
        end
        self.Border:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8x8",   -- 背景色
            edgeFile = "Interface\\Buttons\\WHITE8x8", -- 边框纹理
            tile = false,
            tileSize = 0,
            edgeSize = 1, -- 边框大小
            insets = { left = 0, right = 0, top = 0, bottom = 0 },
        })
        self.Border:SetBackdropColor(0, 0, 0, 0) -- 背景透明（灰色）
        self.Border:SetBackdropBorderColor(unpack(const.DefaultItemColor))
    end
end

-- 创建冷却计时条
function Btn:CreateCoolDown()
    if self.Cooldown == nil then
        self.Cooldown = CreateFrame("Cooldown", nil, self.Button, "CooldownFrameTemplate")
        self.Cooldown:SetAllPoints()                -- 设置冷却效果覆盖整个按钮
        self.Cooldown:SetFrameLevel(self.Button:GetFrameLevel() + 10) -- 高于按钮文本层
        pcall(self.Cooldown.SetDrawSwipe, self.Cooldown, true) -- 关闭圆形遮罩
        -- 禁用所有按钮冷却遮罩边缘的金色亮线。
        self.Cooldown:SetDrawEdge(false)
        pcall(self.Cooldown.SetDrawBling, self.Cooldown, true)
        self.Cooldown:SetHideCountdownNumbers(false) -- 使用系统倒计时数字
        local cdFont = self.Cooldown:GetCountdownFontString()
        if cdFont then
            cdFont:SetFont(COOLDOWN_FONT_PATH, self.EFrame.CooldownFontSize, "OUTLINE")
        end

        if addon.G.Masque then
            Skin:ApplyMasqueSkin(self)
        end
    end
end

function Btn:UpdateCraftingQualityOverlay()
    if self.ProfessionQualityOverlay then
        self.ProfessionQualityOverlay:Hide()
    end
    local r = self.CbResult
    if r == nil or r.item == nil then
        return
    end
    if not Client:IsRetail() or type(SetItemCraftingQualityOverlay) ~= "function" then
        return
    end
    local itemType = r.item.type
    if itemType ~= const.ITEM_TYPE.ITEM and itemType ~= const.ITEM_TYPE.EQUIPMENT and itemType ~= const.ITEM_TYPE.TOY then
        return
    end
    local itemInfo = r.item.id
    if C_Item and C_Item.GetItemLinkByID and r.item.id then
        itemInfo = C_Item.GetItemLinkByID(r.item.id) or r.item.id
    end
    if itemInfo == nil then
        return
    end
    pcall(SetItemCraftingQualityOverlay, self.Button, itemInfo)
    if self.ProfessionQualityOverlay and self.ProfessionQualityOverlay:GetAtlas() == nil then
        self.ProfessionQualityOverlay:Hide()
    end
end

function Btn:SetIcon()
    local r = self.CbResult
    if r == nil then
        return
    end
    if self.Icon == nil then
        self:CreateIcon()
    end
    self.Icon:SetTexture(r.icon or (r.item and r.item.icon) or 134400)
    -- 任务角标独立于图标与品质边框，结果切换时同步显示或清除。
    addon:GetModule("Item"):UpdateQuestOverlay(self.Button, r.item)
    local isDesaturated = false
    if r.effects then
        for _, effect in ipairs(r.effects) do
            if effect.type == "btnDesaturate" and effect.status == true then
                isDesaturated = true
                break
            end
        end
    end
    -- 子按钮的品质边框可覆盖按钮栏默认值，继承时保留原来的自定义值。
    local child = self.CbInfo.p
    local showQuality = self.EFrame.Config.isShowQualityBorder == true
    if child.qualityBorderOverride ~= nil and child.qualityBorderInherit ~= true then
        showQuality = child.qualityBorderOverride
    end
    -- 设置物品边框
    if addon.G.Masque then
        self.Border:Hide()
        if (not isDesaturated) and showQuality and self.CbResult.borderColor and self.IconBorder then
            self.IconBorder:SetVertexColor(unpack(self.CbResult.borderColor))
            self.IconBorder:Show()
        elseif self.IconBorder then
            self.IconBorder:Hide()
        end
    elseif (not isDesaturated) and showQuality and self.CbResult.borderColor then
        self.Border:Show()
        self.Border:SetBackdropBorderColor(unpack(self.CbResult.borderColor))
    else
        self.Border:Show()
        self.Border:SetBackdropBorderColor(unpack(const.DefaultItemColor))
    end
    self:UpdateCraftingQualityOverlay()
end

-- 更新按钮的宏文案
function Btn:SetMacro()
    local r = self.CbResult
    if r == nil or r.item == nil then
        return
    end
    -- 设置宏命令
    self.Button:SetAttribute("type", "macro")
    if r.macro then
        self.Button:SetAttribute("macrotext", self:AppendFlyoutCloseMacro(r.macro))
        return
    end
    local macroText = ""
    if r.item.type == const.ITEM_TYPE.ITEM then
        macroText = "/use item:" .. r.item.id
    elseif r.item.type == const.ITEM_TYPE.EQUIPMENT then
        local isEquipped = Item:IsEquipped(r.item.id)
        if isEquipped then
            macroText = "/use item:" .. r.item.id
        else
            macroText = "/equip " .. r.item.name
        end
    elseif r.item.type == const.ITEM_TYPE.TOY then
        macroText = "/use item:" .. r.item.id
    elseif r.item.type == const.ITEM_TYPE.SPELL then
        macroText = "/cast " .. r.item.name
    elseif r.item.type == const.ITEM_TYPE.MOUNT then
        macroText = "/cast " .. r.item.name
    elseif r.item.type == const.ITEM_TYPE.PET then
        macroText = "/SummonPet " .. r.item.name -- 可以使用/sp替代 支持petNameOrGUID
    end
    self.Button:SetAttribute("macrotext", self:AppendFlyoutCloseMacro(macroText))
end

---@param macroText string
---@return string
function Btn:AppendFlyoutCloseMacro(macroText)
    if type(macroText) ~= "string" or macroText == "" then
        return macroText
    end
    local eFrame = self.EFrame
    -- Flyout 模式下默认点击按钮后收起，不再提供开关。
    if not eFrame or not eFrame.IsFlyoutEnabled or not eFrame:IsFlyoutEnabled() then
        return macroText
    end
    ---@diagnostic disable-next-line: undefined-field
    local closeHandler = eFrame.Bar and eFrame.Bar.CloseClickHandler
    if not closeHandler then
        return macroText
    end
    local handlerName = closeHandler:GetName()
    if type(handlerName) ~= "string" or handlerName == "" then
        return macroText
    end
    local clickLine = "/click " .. handlerName
    if string.find(macroText, clickLine, 1, true) then
        return macroText
    end
    return macroText .. "\n" .. clickLine
end

-- 设置按钮冷却
function Btn:SetCooldown()
    local r = self.CbResult
    if r == nil then
        return
    end
    local item = r.item
    if item == nil then
        return
    end
    if self.Cooldown == nil then
        self:CreateCoolDown()
    end
    -- 技能的公共冷却可能反复触发结束闪光；切换回非技能时恢复原有效果。
    if item.type == const.ITEM_TYPE.SPELL then
        if not self.spellCooldownBlingDisabled then
            self.Cooldown:SetDrawBling(false)
            self.spellCooldownBlingDisabled = true
        end
    elseif self.spellCooldownBlingDisabled then
        self.Cooldown:SetDrawBling(true)
        self.spellCooldownBlingDisabled = false
    end
    local itemCooldown = r.itemCooldown
    if r.foodAuraState == "buff" or r.foodAuraState == "eating" then
        itemCooldown = r.foodAuraCooldown
    end
    -- 更新冷却倒计时
    if itemCooldown then
        -- 判断是否是DurationObject类型
        if itemCooldown.IsZero ~= nil then
            self.Cooldown:SetCooldownFromDurationObject(itemCooldown)
        else
            local startTime = itemCooldown.startTime or 0
            local duration = itemCooldown.duration or 0
            self.Cooldown:SetCooldown(startTime, duration)
        end
    else
        self.Cooldown:SetCooldown(0, 0)
    end
end

-- 设置脚本模式的点击事件
function Btn:SetScriptEvent()
    local r = self.CbResult
    if r == nil then
        return
    end
    if r.leftClickCallback then
        self.Button:SetScript("OnClick", function()
            r.leftClickCallback()
        end)
    elseif r.macro then
        self.Button:SetAttribute("type", "macro")
        local macroText = ""
        macroText = macroText .. r.macro
        self.Button:SetAttribute("macrotext", self:AppendFlyoutCloseMacro(macroText))
    else
        -- 中文注释：清空占位按钮的宏即可禁用动作，不能移除安全动作模板的 OnClick 处理。
        self.Button:SetAttribute("type", "macro")
        self.Button:SetAttribute("macrotext", "")
    end
end

-- 在游戏原生提示与插件追加的操作说明之间保留空行，不再显示插件归属文案。
function Btn:AddTooltipSeparator()
    GameTooltip:AddLine(" ")
end

-- 为内置物品按钮追加分类说明与玩家操作说明，保留原物品 Tooltip 内容。
function Btn:AddBuiltinTooltip()
    local config = self.CbInfo and self.CbInfo.p
    local attr = config and config.extraAttr
    if not config or config.type ~= const.ELEMENT_TYPE.BUILTIN or not attr or not attr.builtinId then return end

    Btn:AddTooltipSeparator()
    GameTooltip:AddLine(string.format(L["Built-in Tooltip Title"], E:GetDisplayName(config)), 0.25, 0.8, 1)
    local definition = const.BuiltinDefinitionsById[attr.builtinId]
    if definition and definition.tooltipDescriptionKey and L[definition.tooltipDescriptionKey] then
        -- 每个内置类型可通过定义参数追加专属功能说明，避免在通用按钮 Tooltip 中硬编码类型。
        GameTooltip:AddLine(L[definition.tooltipDescriptionKey], 0.45, 0.85, 1, true)
    end
    if not self.CbResult or self.CbResult.item == nil then return true end
    if self.IsBuiltinFlyoutExtra then
        GameTooltip:AddLine(L[definition and definition.extraTooltipKey or "Built-in Tooltip Use Extra"], 0.35, 1, 0.35, true)
    else
        GameTooltip:AddLine(L[definition and definition.primaryTooltipKey or "Built-in Tooltip Use Primary"], 0.35, 1, 0.35, true)
        if self.CbInfo.r and #self.CbInfo.r > 1 then
            GameTooltip:AddLine(L[definition and definition.flyoutTooltipKey or "Built-in Tooltip Open Flyout"], 0.35, 1, 0.35, true)
        end
    end
    return true
end

-- 设置button鼠标移入事件。
function Btn:SetShowGameTooltip()
    local r = self.CbResult
    if r == nil then return end
    local item = r.item
    ---@diagnostic disable-next-line: param-type-mismatch
    GameTooltip:SetOwner(self.Button, "ANCHOR_RIGHT") -- 设置提示显示的位置
    if item == nil then
        GameTooltip:ClearLines()
    elseif item.type == const.ITEM_TYPE.ITEM then
        GameTooltip:SetItemByID(item.id)
    elseif item.type == const.ITEM_TYPE.EQUIPMENT then
        GameTooltip:SetItemByID(item.id)
    elseif item.type == const.ITEM_TYPE.TOY then
        GameTooltip:SetToyByItemID(item.id)
    elseif item.type == const.ITEM_TYPE.SPELL then
        GameTooltip:SetSpellByID(item.id)
    elseif item.type == const.ITEM_TYPE.MOUNT then
        local name, spellID, icon, isActive, isUsable, sourceType, isFavorite, isFactionSpecific, faction, shouldHideOnChar, isCollected, mountID, isSteadyFlight =
            C_MountJournal.GetMountInfoByID(item.id)
        GameTooltip:SetMountBySpellID(spellID)
    elseif item.type == const.ITEM_TYPE.PET then
        local speciesName, speciesIcon, petType, companionID, tooltipSource, tooltipDescription, isWild, canBattle, isTradeable, isUnique, obtainable, creatureDisplayID =
            C_PetJournal.GetPetInfoBySpeciesID(item.id)
        local speciesId, petGUID = C_PetJournal.FindPetIDByName(speciesName)
        GameTooltip:SetCompanionPet(petGUID)
    end
    -- 配置预览传入轻量上下文表，直接调用模块方法以兼容其不继承 Btn 方法的情况。
    local hasBuiltinTooltip = Btn.AddBuiltinTooltip(self)
    GameTooltip:Show()
    return hasBuiltinTooltip == true
end

-- 设置button的鼠标移入移出事件
function Btn:SetMouseEvent()
    self.Button:SetScript("OnLeave", function(_)
        GameTooltip:Hide()
    end)
    self.Button:SetScript("OnEnter", function(_)
        self:SetShowGameTooltip()
    end)
end

function Btn:Delete()
    if ManaRegen then ManaRegen:DetachButton(self) end
    if self.effects and self.effects.paladinAuraGlow then
        LCG.PixelGlow_Stop(self.Button, "paladinAura")
        self.effects.paladinAuraGlow = false
    end
    if self.effects and self.effects.pixelGlow then
        LCG.PixelGlow_Stop(self.Button, "builtinFood")
        self.effects.pixelGlow = false
    end
    if self.isMasqueSkinned and self.MasqueGroup and self.MasqueGroup.RemoveButton and self.Button then
        pcall(self.MasqueGroup.RemoveButton, self.MasqueGroup, self.Button)
    end
    -- 删除文本
    if self.Texts then
        for _, text in ipairs(self.Texts) do
            local textFrame, fString = unpack(text)
            textFrame:Hide()
            textFrame:ClearAllPoints()
            textFrame = nil
        end
    end
    self.Texts = nil
    self:UnregisterBindkeyEvents()
    self:ClearOverrideBinding()
    self.Button:Hide()
    self.Button:ClearAllPoints()
    self.Border:Hide()
    self.Border:ClearAllPoints()
    self.Border = nil
    self.Icon = nil
    self.BindkeyString = nil
    self.Cooldown = nil
    self.IconBorder = nil
    self.ProfessionQualityOverlay = nil
    self.MasqueGroup = nil
    self.isMasqueSkinned = nil
    self.SkinProvider = nil
    self.isSkinApplied = nil
    self.didRenderSkinApply = nil
    self.didDeferredSkinApply = nil
    self.Button = nil
end
