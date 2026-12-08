local addonName, _ = ...

---@class HappyButton: AceAddon
local addon = LibStub("AceAddon-3.0"):GetAddon(addonName)

local L = LibStub("AceLocale-3.0"):GetLocale(addonName)

---@class Client: AceModule
local Client = addon:GetModule("Client")

---@class ManaRegen: AceModule
local ManaRegen = addon:NewModule("ManaRegen")

local UPDATE_INTERVAL = 0.05
local FIVE_SECOND_RULE_DURATION = 5
local MANA_POWER_TYPE = Enum and Enum.PowerType and Enum.PowerType.Mana or 0
local BREATH_CROP_RATIO = 0.06
local DRINK_AURA_IDS = {
    [430] = true, [431] = true, [432] = true,
    [1133] = true, [1135] = true, [1137] = true,
    [10250] = true, [22734] = true, [24355] = true, [25696] = true,
}

-- 判断值是否可由 Lua 安全读取，避免 12.0 战斗中的秘密值参与比较或格式化。
local function IsReadable(value)
    return not (issecretvalue and issecretvalue(value))
end

-- 检测玩家是否正在饮水；Aura API 在无限服可能直接拒绝受污染查询，因此仅此处保护调用。
function ManaRegen:IsDrinking()
    if InCombatLockdown() then
        self.DrinkingCached = false
        self.DrinkAuraNextScan = nil
        return false
    end
    local now = GetTime()
    if self.DrinkAuraNextScan and now < self.DrinkAuraNextScan then return self.DrinkingCached == true end
    self.DrinkAuraNextScan = now + 0.5
    self.DrinkingCached = false
    for index = 1, 40 do
        local name, spellID
        if C_UnitAuras and C_UnitAuras.GetBuffDataByIndex then
            local success, aura = pcall(C_UnitAuras.GetBuffDataByIndex, "player", index)
            if not success then return false end
            if not aura then break end
            name, spellID = aura.name, aura.spellId
        elseif UnitBuff then
            local success
            success, name, _, _, _, _, _, _, _, _, spellID = pcall(UnitBuff, "player", index)
            if not success then return false end
            if not name then break end
        else
            break
        end
        if IsReadable(name) and IsReadable(spellID)
            and (DRINK_AURA_IDS[spellID] or name == "Drink" or name == "饮水" or name == "喝水") then
            self.DrinkingCached = true
            return true
        end
    end
    return false
end

-- 读取技能当前的法力消耗；施法前采样可正确处理节能施法等免费效果。
function ManaRegen:GetManaCost(spellID)
    if not IsReadable(spellID) or spellID == nil then return nil end
    local api = C_Spell and C_Spell.GetSpellPowerCost or GetSpellPowerCost
    if api == nil then return nil end
    local costs = api(spellID)
    if not IsReadable(costs) or type(costs) ~= "table" then return nil end
    for _, costInfo in ipairs(costs) do
        if IsReadable(costInfo.type) and costInfo.type == MANA_POWER_TYPE then
            if IsReadable(costInfo.cost) and type(costInfo.cost) == "number" then
                return costInfo.cost
            end
            return nil
        end
    end
    return 0
end

-- 监听玩家施法并维护五秒回蓝窗口；该模块不扫描饮料，也不创建可点击按钮。
function ManaRegen:EnsureEventFrame()
    if self.EventFrame then return end
    if not Client:IsCamelot() then return end
    self.Casts = {}
    self.EventFrame = CreateFrame("Frame")
    for _, event in ipairs({
        "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_SUCCEEDED",
        "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED",
    }) do
        self.EventFrame:RegisterEvent(event)
    end
    self.EventFrame:SetScript("OnEvent", function(_, event, unit, a, b, c)
        if not IsReadable(unit) or unit ~= "player" then return end
        local castGUID, spellID = a, b
        if event == "UNIT_SPELLCAST_SENT" then castGUID, spellID = b, c end
        if not IsReadable(castGUID) or not IsReadable(spellID) or spellID == nil then return end
        if event == "UNIT_SPELLCAST_SENT" or event == "UNIT_SPELLCAST_START" then
            if castGUID then
                local cost = self:GetManaCost(spellID)
                local previous = self.Casts[castGUID]
                -- 后续受保护的读取不覆盖施法前已经取得的真实消耗。
                if cost ~= nil or previous == nil then self.Casts[castGUID] = { cost = cost } end
            end
        elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
            local sample = castGUID and self.Casts[castGUID]
            local cost = sample and sample.cost
            if cost == nil then cost = self:GetManaCost(spellID) end
            if IsReadable(cost) and type(cost) == "number" and cost > 0 then
                self.UntilTime = GetTime() + FIVE_SECOND_RULE_DURATION
            end
            if castGUID then self.Casts[castGUID] = nil end
        elseif castGUID then
            self.Casts[castGUID] = nil
        end
    end)
end

-- 为内置饮料主按钮创建显示层，复用 HappyButton 的尺寸、图标、点击动作和快捷键。
function ManaRegen:AttachButton(btn)
    if btn.ManaRegenOverlay or not btn.Button or not btn.Icon then return end
    self:EnsureEventFrame()
    local overlay = CreateFrame("Frame", nil, btn.Button)
    overlay:SetAllPoints(btn.Button)
    overlay:EnableMouse(false)
    overlay:SetMouseClickEnabled(false)
    overlay:SetMouseMotionEnabled(false)
    overlay:SetFrameLevel(btn.Button:GetFrameLevel() + 20)

    -- 复用原五秒回蓝模块的深色蒙版；蒙版锚定图标并随呼吸缩放，不创建额外底图。
    local iconMask = overlay:CreateTexture(nil, "ARTWORK", nil, 1)
    iconMask:SetAllPoints(btn.Icon)
    iconMask:SetColorTexture(0.035, 0.045, 0.055, 0.7)
    iconMask:Show()

    local countdown = overlay:CreateFontString(nil, "OVERLAY")
    countdown:SetAllPoints(overlay)
    local iconSize = math.min(btn.Button:GetWidth(), btn.Button:GetHeight())
    local countdownFontSize = math.max(8, math.floor(iconSize * 22 / 48 + 0.5))
    local percentFontSize = math.max(8, math.floor(iconSize * 19 / 48 + 0.5))
    local drinkingFontSize = math.max(8, math.floor(iconSize * 14 / 48 + 0.5))
    countdown:SetFont(DAMAGE_TEXT_FONT or STANDARD_TEXT_FONT, countdownFontSize, "THICKOUTLINE")
    countdown:SetJustifyH("CENTER")
    countdown:SetJustifyV("MIDDLE")

    local percent = overlay:CreateFontString(nil, "OVERLAY")
    percent:SetPoint("TOP", btn.Button, "BOTTOM", 0, -3)
    percent:SetFont(STANDARD_TEXT_FONT, percentFontSize, "OUTLINE")

    -- 保存皮肤已经应用的裁剪坐标，呼吸结束后必须恢复，不能覆盖 Masque 等皮肤设置。
    local baseTexCoords = { btn.Icon:GetTexCoord() }

    local colorCurves
    if C_CurveUtil and C_CurveUtil.CreateCurve and UnitPowerPercent then
        -- 颜色曲线在客户端内部把秘密法力百分比映射为红、黄、蓝，Lua 不读取或比较原始值。
        colorCurves = {}
        for channel, values in ipairs({
            { 0.95, 0.95, 1, 0.25 },
            { 0.20, 0.20, 0.80, 0.85 },
            { 0.20, 0.20, 0.15, 0.40 },
        }) do
            local curve = C_CurveUtil.CreateCurve()
            if Enum and Enum.LuaCurveType then curve:SetType(Enum.LuaCurveType.Linear) end
            for index, point in ipairs({ 0, 0.3, 0.5, 1 }) do
                curve:AddPoint(point, values[index])
            end
            colorCurves[channel] = curve
        end
    end

    btn.ManaRegenOverlay = {
        frame = overlay,
        iconMask = iconMask,
        countdown = countdown,
        percent = percent,
        colorCurves = colorCurves,
        baseTexCoords = baseTexCoords,
        countdownFontSize = countdownFontSize,
        drinkingFontSize = drinkingFontSize,
    }
    btn.ManaRegenElapsed = 0
    -- 刷新循环只挂在不可交互的显示层上，不向安全按钮添加任何脚本。
    overlay:SetScript("OnUpdate", function(_, elapsed)
        self:UpdateButton(btn, elapsed)
    end)
end

-- 在固定纹理区域内收紧采样坐标产生缩放感，不改变图标或边框的实际尺寸。
function ManaRegen:ApplyBreathCrop(btn, breath)
    local overlay = btn.ManaRegenOverlay
    local coords = overlay and overlay.baseTexCoords
    if not coords or #coords ~= 8 then return end
    local cropped = {}
    local amount = BREATH_CROP_RATIO * breath
    for index, value in ipairs(coords) do
        -- SetTexCoord 的八个值按 x/y 交替排列，统一向纹理中心收紧。
        cropped[index] = value + (0.5 - value) * amount
    end
    btn.Icon:SetTexCoord(unpack(cropped))
end

-- 恢复皮肤原始图标裁剪坐标。
function ManaRegen:ResetBreathCrop(btn)
    local overlay = btn.ManaRegenOverlay
    if overlay and overlay.baseTexCoords and #overlay.baseTexCoords == 8 then
        btn.Icon:SetTexCoord(unpack(overlay.baseTexCoords))
    end
end

-- 更新法力百分比、五秒倒计时和回蓝阶段呼吸提示。
function ManaRegen:UpdateButton(btn, elapsed)
    local overlay = btn.ManaRegenOverlay
    if not overlay or not overlay.frame:IsShown() then return end
    btn.ManaRegenElapsed = (btn.ManaRegenElapsed or 0) + elapsed
    if btn.ManaRegenElapsed < UPDATE_INTERVAL then return end
    btn.ManaRegenElapsed = 0

    local current, maximum = UnitPower("player", MANA_POWER_TYPE), UnitPowerMax("player", MANA_POWER_TYPE)
    local readableMana = IsReadable(current) and IsReadable(maximum)
    local isMissingMana = readableMana and maximum > 0 and current < maximum
    if readableMana and maximum > 0 then
        local percent = current / maximum * 100
        -- 未满法力时避免四舍五入成 100%，使显示与呼吸状态一致。
        if isMissingMana then percent = math.min(percent, 99) end
        overlay.percent:SetFormattedText("%.0f%%", percent)
    elseif UnitPowerPercent and CurveConstants and CurveConstants.ScaleTo100 then
        -- SetFormattedText 可直接接收客户端曲线结果，不在 Lua 中比较秘密值。
        overlay.percent:SetFormattedText("%.0f%%", UnitPowerPercent(
            "player", MANA_POWER_TYPE, false, CurveConstants.ScaleTo100))
    else
        overlay.percent:SetText("--%")
    end
    if readableMana and maximum > 0 then
        local ratio = current / maximum
        if ratio >= 0.5 then
            local t = math.min(1, (ratio - 0.5) / 0.5)
            overlay.percent:SetTextColor(1 - 0.75 * t, 0.8 + 0.05 * t, 0.15 + 0.25 * t)
        elseif ratio >= 0.3 then
            local t = (ratio - 0.3) / 0.2
            overlay.percent:SetTextColor(0.95 + 0.05 * t, 0.2 + 0.6 * t, 0.2 - 0.05 * t)
        else
            overlay.percent:SetTextColor(0.95, 0.2, 0.2)
        end
    elseif overlay.colorCurves then
        overlay.percent:SetTextColor(
            UnitPowerPercent("player", MANA_POWER_TYPE, false, overlay.colorCurves[1]),
            UnitPowerPercent("player", MANA_POWER_TYPE, false, overlay.colorCurves[2]),
            UnitPowerPercent("player", MANA_POWER_TYPE, false, overlay.colorCurves[3]))
    else
        overlay.percent:SetTextColor(1, 1, 1)
    end
    local remaining = (self.UntilTime or 0) - GetTime()
    local isDrinking = self:IsDrinking()
    if isDrinking then
        if overlay.centerTextMode ~= "drinking" then
            overlay.countdown:SetFont(DAMAGE_TEXT_FONT or STANDARD_TEXT_FONT,
                overlay.drinkingFontSize, "OUTLINE")
            overlay.centerTextMode = "drinking"
        end
        overlay.countdown:SetText(L["Drinking"])
        btn.Icon:SetScale(1)
        self:ResetBreathCrop(btn)
        overlay.iconMask:SetAlpha(1)
    elseif remaining > 0 then
        if overlay.centerTextMode ~= "countdown" then
            overlay.countdown:SetFont(DAMAGE_TEXT_FONT or STANDARD_TEXT_FONT,
                overlay.countdownFontSize, "THICKOUTLINE")
            overlay.centerTextMode = "countdown"
        end
        overlay.countdown:SetFormattedText("%d", math.ceil(remaining))
        btn.Icon:SetScale(1)
        self:ResetBreathCrop(btn)
        overlay.iconMask:SetAlpha(1)
    else
        overlay.centerTextMode = nil
        overlay.countdown:SetText("")
        -- 秘密值无法确认是否缺少法力，暂停呼吸以免满法力时误提示。
        if not isMissingMana then
            btn.Icon:SetScale(1)
            self:ResetBreathCrop(btn)
            overlay.iconMask:SetAlpha(1)
        else
            -- 固定图标尺寸，通过裁剪采样范围与蒙版明暗共同形成呼吸，不产生边框缝隙。
            local breath = (1 - math.cos(GetTime() * math.pi)) * 0.5
            btn.Icon:SetScale(1)
            self:ApplyBreathCrop(btn, breath)
            overlay.iconMask:SetAlpha(0.15 + 0.85 * breath)
        end
    end
end

-- 根据按钮所属元素切换组件，仅装饰内置饮料的主按钮。
function ManaRegen:RefreshButton(btn)
    if not btn.Button then return end
    local attr = btn.CbInfo and btn.CbInfo.p and btn.CbInfo.p.extraAttr
    local isDrink = attr and attr.builtinId == "drink" and not btn.IsBuiltinFlyoutExtra
    if not Client:IsCamelot() then return end
    -- 五秒回蓝属于饮料元素的状态显示；背包无饮料时仍保留监控，只让原按钮显示占位且不可使用。
    if isDrink then
        self:AttachButton(btn)
        btn.ManaRegenOverlay.frame:Show()
    elseif btn.ManaRegenOverlay then
        btn.ManaRegenOverlay.frame:Hide()
    end
end

-- 按钮销毁时解除显示层引用，避免已移除按钮继续参与更新。
function ManaRegen:DetachButton(btn)
    if not btn.ManaRegenOverlay then return end
    self:ResetBreathCrop(btn)
    if btn.Icon then btn.Icon:SetScale(1) end
    if btn.ManaRegenOverlay.iconMask then btn.ManaRegenOverlay.iconMask:Hide() end
    btn.ManaRegenOverlay.frame:Hide()
    btn.ManaRegenOverlay.frame:SetParent(nil)
    btn.ManaRegenOverlay = nil
end

