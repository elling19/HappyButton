-- 用模拟法力值检查饮料按钮的呼吸状态。
local modules = { Client = {} }
local addon = {}
function addon:GetModule(name) return assert(modules[name], name) end
function addon:NewModule(name)
    modules[name] = {}
    return modules[name]
end
function LibStub(name)
    if name == "AceLocale-3.0" then return { GetLocale = function() return {} end } end
    return { GetAddon = function() return addon end }
end
Enum = { PowerType = { Mana = 0 } }
local secret = {}
local current, maximum = 1000, 1000
function UnitPower() return current end
function UnitPowerMax() return maximum end
function issecretvalue(value) return value == secret end
function GetTime() return 0.5 end

assert(loadfile("Src\\Frame\\ManaRegen.lua"))("HappyButton", addon)
local regen = modules.ManaRegen
function regen:IsDrinking() return false end
local cropped, maskAlpha, percentText
local icon = {
    SetScale = function() end,
    SetTexCoord = function(_, ...) cropped = { ... } end,
}
local text = {
    SetFormattedText = function() end,
    SetText = function() end,
    SetTextColor = function() end,
}
local percent = {
    SetFormattedText = function(_, format, value) percentText = string.format(format, value) end,
    SetText = function(_, value) percentText = value end,
    SetTextColor = function() end,
}
local btn = {
    Icon = icon,
    ManaRegenOverlay = {
        frame = { IsShown = function() return true end },
        iconMask = { SetAlpha = function(_, alpha) maskAlpha = alpha end },
        countdown = text,
        percent = percent,
        baseTexCoords = { 0, 0, 0, 1, 1, 0, 1, 1 },
    },
}
local function update()
    cropped, maskAlpha = nil, nil
    regen:UpdateButton(btn, 0.05)
end

update()
assert(maskAlpha == 1 and cropped[1] == 0, "法力已满时不应呼吸")
assert(percentText == "100%", "满法力应显示 100%")
current = 999
update()
assert(maskAlpha < 1 and cropped[1] > 0, "法力未满时应保留呼吸")
assert(percentText ~= "100%", "未满法力不应四舍五入显示为 100%")
current = 956
update()
assert(percentText == "96%", "其他法力百分比仍应四舍五入")
current = secret
update()
assert(maskAlpha == 1 and cropped[1] == 0, "法力不可读取时不应误显示呼吸")
current, maximum = 1000, secret
update()
assert(maskAlpha == 1 and cropped[1] == 0, "最大法力不可读取时不应误显示呼吸")
current, maximum = 1000, 1000
update()
assert(maskAlpha == 1 and cropped[1] == 0 and percentText == "100%", "法力恢复满时应停止呼吸")
print("mana regen tests passed")
