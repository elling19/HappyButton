-- 验证空预览与常驻新增区并排时，拖入只在预览列内产生占位。
local modules = {
    GUI = { Fonts = { size_normal = 12, size_title = 16, size_header = 14 },
        Colors = { header = {}, rowOdd = {}, text = {}, disabled = {} } },
    CONST = { ELEMENT_TYPE = { BAR = 1, ITEM = 2, ITEM_GROUP = 3, BUILTIN = 4, MACRO = 5 },
        ITEM_TYPE = { ITEM = 1, SPELL = 2 } },
    Element = {}, Utils = {}, Client = {}, Macro = {}, HbFrame = {},
}
local addon = { G = { Config = {}, iconWidth = 32, iconHeight = 32 } }
function addon:GetModule(name) return modules[name] end
function addon:NewModule(name) modules[name] = {}; return modules[name] end
function LibStub(name)
    if name == "AceLocale-3.0" then
        return { GetLocale = function() return setmetatable({}, { __index = function(_, key) return key end }) end }
    end
    return { GetAddon = function() return addon end }
end
function InCombatLockdown() return false end
function GetCursorInfo() return "item", 123 end
function GetCursorPosition() return 0, 0 end
StaticPopupDialogs = {}
UIParent = {}

local function NewFrame(parent)
    local frame = { parent = parent, scripts = {}, shown = true, width = 240, height = 0, inside = false }
    function frame:SetScript(name, callback) self.scripts[name] = callback end
    function frame:Fire(name, ...) if self.scripts[name] then self.scripts[name](self, ...) end end
    function frame:Show() self.shown = true end
    function frame:Hide() self.shown = false end
    function frame:IsShown() return self.shown end
    function frame:SetShown(value) self.shown = value end
    function frame:SetSize(width, height) self.width, self.height = width, height end
    function frame:SetWidth(width) self.width = width end
    function frame:SetHeight(height) self.height = height end
    function frame:GetWidth() return self.width end
    function frame:GetHeight() return self.height end
    function frame:SetPoint(...) self.point = { ... } end
    function frame:GetPoint() return unpack(self.point) end
    function frame:GetEffectiveScale() return 1 end
    function frame:GetLeft() return 0 end
    function frame:GetTop() return 0 end
    function frame:IsMouseOver() return self.inside end
    for _, method in ipairs({
        "ClearAllPoints", "SetClipsChildren", "EnableMouse", "SetScale", "RegisterEvent",
        "SetText", "SetTextColor", "SetJustifyH", "SetWordWrap", "SetFrameLevel",
    }) do frame[method] = function() end end
    function frame:GetFrameLevel() return 1 end
    return frame
end
function CreateFrame(_, _, parent) return NewFrame(parent) end

local GUI = modules.GUI
function GUI:CreateSurface() end
function GUI:CreateText(parent) return NewFrame(parent) end
function GUI:CreateCloseButton(parent) return NewFrame(parent) end
local helpButtons = 0
function GUI:CreateHelpButton(parent) helpButtons = helpButtons + 1; return NewFrame(parent) end
function GUI:CreateScrollFrame(parent)
    local frame = NewFrame(parent)
    frame.content = NewFrame(frame)
    function frame:Refresh() end
    return frame
end
function GUI:CreateChoicePanel(parent, width)
    local frame = NewFrame(parent)
    frame:SetWidth(width)
    function frame:SetOptions(options) self.options = options end
    return frame
end
function modules.CONST:GetSupportedBuiltinDefinitions() return {} end

assert(loadfile("Src\\UI\\ConfigFrame.lua"))("HappyButton", addon)
local CF = modules.ConfigFrame
function CF:CreatePreviewAddForms(panel)
    function panel:SetBar(bar) self.bar = bar end
end
CF:CreateRightPanel(NewFrame())
assert(helpButtons == 0, "预览区不应再创建问号提示")
assert(CF.previewAddPanel.parent == CF.previewPanel and CF.previewAddPanel:GetWidth() == 300,
    "新增区应直接位于预览面板内")
assert(CF.previewScroll.point[2] == CF.previewAddPanel and CF.previewScroll.point[3] == "BOTTOMLEFT",
    "预览滚动区应在新增区左侧")

local bar = { type = modules.CONST.ELEMENT_TYPE.BAR, title = "bar", elements = {} }
CF.selectedNode = { eleConfig = bar, topEleConfig = bar, barIndex = 1 }
function CF:ReceiveCursorContent(target) self.dropTarget = target end
CF:RefreshPreview()
assert(CF.previewAddPanel.options and CF.previewAddPanel.bar == bar,
    "空按钮栏也应显示绑定该栏的常驻新增区")
local group = CF.previewGroups[1]
assert(group.addAction and not group.addAction.text, "空预览拖入槽位不应显示加号菜单")
CF.previewScroll.inside = true
group:Fire("OnUpdate", 0.1)
assert(CF.externalDropPreview and CF.externalDropPreview.bar == bar,
    "拖入预览列时应提供所属栏的插入占位")
CF.previewScroll:Fire("OnReceiveDrag")
assert(CF.dropTarget == bar, "预览列应继续接收拖入物品")
CF.previewScroll.inside = false
group:Fire("OnUpdate", 0.1)
assert(CF.externalDropPreview == nil, "离开预览列时应清除拖入占位")
print("preview columns tests passed")
