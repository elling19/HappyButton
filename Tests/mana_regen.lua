-- 用模拟法力值检查饮料按钮的呼吸状态与皮肤坐标恢复。
local modules = { Client = {} }
local addon = {}
function addon:GetModule(name) return assert(modules[name], name) end
function addon:NewModule(name)
    modules[name] = {}
    return modules[name]
end
function LibStub(name)
    if name == "AceLocale-3.0" then return { GetLocale = function() return { Drinking = "Drinking" } end } end
    return { GetAddon = function() return addon end }
end
Enum = { PowerType = { Mana = 0 } }
local secret = {}
local current, maximum = 1000, 1000
local secretRatio, now, drinking = 1, 0.5, false
function UnitPower() return current end
function UnitPowerMax() return maximum end
function issecretvalue(value) return value == secret end
function GetTime() return now end
local manaMaskCurve = {}
function UnitPowerPercent(_, _, _, curve)
    assert(curve == manaMaskCurve)
    return secretRatio < 1 and 1 or 0
end

assert(loadfile("Src\\Frame\\ManaRegen.lua"))("HappyButton", addon)
local regen = modules.ManaRegen
function InCombatLockdown() return false end
local activeAura = { name = "喝水", spellId = 431, icon = "buff-icon" }
C_UnitAuras = {
    GetBuffDataByIndex = function(_, index)
        if index == 1 then return activeAura end
    end,
}
local detected, detectedIcon = regen:IsDrinking()
assert(detected and detectedIcon == "buff-icon", "饮水状态应返回当前 Buff 图标")
now = now + 0.1
detected, detectedIcon = regen:IsDrinking()
assert(detected and detectedIcon == "buff-icon", "缓存饮水状态应保留 Buff 图标")
activeAura = nil
now = now + 0.5
assert(not regen:IsDrinking(), "饮水 Buff 消失后应结束饮水状态")
activeAura = { name = "喝水", spellId = 431, icon = secret }
now = now + 0.5
detected, detectedIcon = regen:IsDrinking()
assert(detected and detectedIcon == nil, "图标为秘密值时不应读取或替换")
C_UnitAuras = nil
function UnitBuff(_, index)
    if index == 1 then return "喝水", "legacy-buff-icon", nil, nil, nil, nil, nil, nil, nil, 431 end
end
now = now + 0.5
detected, detectedIcon = regen:IsDrinking()
assert(detected and detectedIcon == "legacy-buff-icon", "旧版光环接口应返回 Buff 图标")
UnitBuff = nil
now = 0.5
local drinkIcon
function regen:IsDrinking() return drinking, drinkIcon end
local coords = { 0.08, 0.08, 0.08, 0.92, 0.92, 0.08, 0.92, 0.92 }
local maskAlpha, maskVisibility, percentText = nil, 1, nil
local displayedIcon = "item-icon"
local icon = {
    GetTexCoord = function() return unpack(coords) end,
    SetTexCoord = function(_, ...) coords = { ... } end,
    SetTexture = function(_, texture) displayedIcon = texture end,
}
local text = {
    SetFont = function() end,
    SetFormattedText = function() end,
    SetText = function() end,
}
local percent = {
    SetFormattedText = function(_, format, value) percentText = string.format(format, value) end,
    SetText = function(_, value) percentText = value end,
    SetTextColor = function() end,
}
local frame = {
    IsShown = function() return true end,
    Show = function() end,
    Hide = function() end,
    SetParent = function() end,
}
local btn = {
    Icon = icon,
    Button = {},
    CbInfo = { p = { extraAttr = { builtinId = "drink" } } },
    CbResult = { icon = "item-icon" },
    SetIcon = function(self) self.Icon:SetTexture(self.CbResult.icon) end,
    ManaRegenOverlay = {
        frame = frame,
        iconMask = {
            SetAlpha = function(_, alpha) maskAlpha = alpha end,
            Hide = function() end,
        },
        maskFrame = {
            SetAlpha = function(_, alpha) maskVisibility = alpha end,
            Show = function() end,
            Hide = function() end,
            SetParent = function() end,
        },
        manaMaskCurve = manaMaskCurve,
        countdown = text,
        percent = percent,
    },
}
local function update()
    regen:UpdateButton(btn, 0.05)
end
local function near(a, b) return math.abs(a - b) < 0.000001 end
local function baseCoords()
    assert(near(coords[1], 0.08) and near(coords[8], 0.92), "应恢复皮肤原始坐标")
end

update()
assert(maskAlpha * maskVisibility == 0, "法力已满时应移除遮罩")
baseCoords()
assert(percentText == "100%", "满法力应显示 100%")
current = 999
update()
assert(maskAlpha * maskVisibility > 0 and maskAlpha * maskVisibility < 1, "法力未满时应显示遮罩呼吸")
assert(coords[1] > 0.08 and coords[8] < 0.92, "呼吸时应缩放纹理坐标")
assert(percentText ~= "100%", "未满法力不应四舍五入显示为 100%")
local midAlpha, midCoord = maskAlpha * maskVisibility, coords[1]
now = 1
update()
assert(maskAlpha * maskVisibility > midAlpha and coords[1] > midCoord, "呼吸周期应同时改变遮罩和裁剪")
regen.UntilTime = GetTime() + 2
update()
assert(maskAlpha * maskVisibility == 1, "五秒倒计时期间不应显示呼吸效果")
baseCoords()
current = 1000
update()
assert(maskAlpha * maskVisibility == 0, "满法力时即使有倒计时也应移除遮罩")
regen.UntilTime = 0
current = 956
now = 0.5
drinking = true
drinkIcon = "buff-icon"
update()
assert(maskAlpha * maskVisibility > 0 and maskAlpha * maskVisibility < 1, "饮水时也应按法力状态呼吸")
assert(displayedIcon == "buff-icon", "饮水时应显示 Buff 图标")
btn.CbResult.icon = "new-item-icon"
btn:SetIcon()
function modules.Client:IsCamelot() return true end
regen:RefreshButton(btn)
update()
assert(displayedIcon == "buff-icon", "按钮刷新后仍应显示 Buff 图标")
assert(percentText == "96%", "法力百分比仍应四舍五入")
drinkIcon = "other-buff-icon"
update()
assert(displayedIcon == "other-buff-icon", "饮水 Buff 更换时应刷新图标")
drinking = false
update()
assert(displayedIcon == "new-item-icon", "饮水结束后应恢复当前物品图标")
drinking, drinkIcon = true, "buff-icon"
update()
drinkIcon = nil
update()
assert(displayedIcon == "new-item-icon", "饮水图标不可读取时应恢复物品图标")
drinkIcon = "buff-icon"
update()
btn.CbInfo.p.extraAttr.builtinId = "food"
regen:RefreshButton(btn)
assert(displayedIcon == "new-item-icon", "切换到其他类型时应恢复物品图标")
btn.CbInfo.p.extraAttr.builtinId = "drink"
drinking = false
current, maximum = secret, secret
secretRatio = 1
update()
assert(maskAlpha * maskVisibility == 0, "秘密法力满时应通过曲线移除遮罩")
baseCoords()
secretRatio = 0.5
update()
assert(maskAlpha * maskVisibility > 0 and maskAlpha * maskVisibility < 1, "秘密法力未满时也应显示遮罩呼吸")
regen.UntilTime = now + 2
update()
assert(maskAlpha * maskVisibility == 1, "秘密法力未满且有倒计时时应停止呼吸")
secretRatio = 1
update()
assert(maskAlpha * maskVisibility == 0, "秘密法力满时倒计时不应遮挡图标")
regen.UntilTime = 0
current, maximum = 500, 1000
update()
coords = { 0.2, 0.3, 0.2, 0.7, 0.8, 0.3, 0.8, 0.7 }
update()
assert(coords[1] > 0.2 and coords[8] < 0.7, "皮肤更新后应从新坐标继续呼吸")
current = 1000
update()
assert(near(coords[1], 0.2) and near(coords[8], 0.7), "应恢复更新后的皮肤坐标")
current = 500
update()
coords = { 0.1, 0.1, 0.1, 0.9, 0.9, 0.1, 0.9, 0.9 }
regen:DetachButton(btn)
assert(near(coords[1], 0.1) and near(coords[8], 0.9), "卸载时不应覆盖其他组件的新坐标")

-- 模拟真实创建路径，验证阶梯曲线与蒙版层随饮料按钮一起显示、隐藏。
Enum.LuaCurveType = { Linear = 0, Step = 1 }
C_CurveUtil = {
    CreateCurve = function()
        return {
            points = {},
            SetType = function(self, value) self.curveType = value end,
            AddPoint = function(self, x, y) table.insert(self.points, { x, y }) end,
        }
    end,
}
local function newRegion()
    return {
        SetAllPoints = function() end,
        SetColorTexture = function() end,
        SetFont = function() end,
        SetJustifyH = function() end,
        SetJustifyV = function() end,
        SetPoint = function() end,
        Show = function(self) self.shown = true end,
        Hide = function(self) self.shown = false end,
    }
end
function CreateFrame()
    local result = newRegion()
    result.EnableMouse = function() end
    result.SetMouseClickEnabled = function() end
    result.SetMouseMotionEnabled = function() end
    result.SetFrameLevel = function(self, level) self.level = level end
    result.SetScript = function() end
    result.CreateTexture = function() return newRegion() end
    result.CreateFontString = function() return newRegion() end
    return result
end
function modules.Client:IsCamelot() return true end
function regen:EnsureEventFrame() end
local realBtn = {
    Icon = icon,
    Button = {
        GetFrameLevel = function() return 5 end,
        GetWidth = function() return 48 end,
        GetHeight = function() return 48 end,
    },
    CbInfo = { p = { extraAttr = { builtinId = "drink" } } },
}
regen:RefreshButton(realBtn)
local attached = realBtn.ManaRegenOverlay
assert(attached.manaMaskCurve.curveType == Enum.LuaCurveType.Step)
assert(attached.manaMaskCurve.points[1][1] == 0 and attached.manaMaskCurve.points[1][2] == 1)
assert(attached.manaMaskCurve.points[2][1] == 1 and attached.manaMaskCurve.points[2][2] == 0)
assert(attached.maskFrame.shown and attached.frame.shown and attached.maskFrame.level < attached.frame.level)
realBtn.CbInfo.p.extraAttr.builtinId = "food"
regen:RefreshButton(realBtn)
assert(not attached.maskFrame.shown and not attached.frame.shown)
print("mana regen tests passed")
