-- 用模拟控件验证按钮栏选中状态不受悬停、主题刷新和导入页影响。
local modules = {
    Utils = {},
    CONST = {
        ELEMENT_TYPE = { BAR = 1, ITEM = 2, ITEM_GROUP = 3, BUILTIN = 4, MACRO = 5 },
        BAR_VISIBILITY_MODE = { FLYOUT = 1 },
        BuiltinDefinitionsById = {},
    },
    Element = { GetDisplayName = function(_, config) return config.title end },
    Client = {},
    Macro = {},
    HbFrame = {},
}
local addon = { G = { Config = {} } }
function addon:GetModule(name) return modules[name] end
function addon:NewModule(name)
    modules[name] = {}
    return modules[name]
end
function LibStub(name)
    if name == "AceLocale-3.0" then
        return { GetLocale = function() return setmetatable({}, { __index = function(_, key) return key end }) end }
    end
    return { GetAddon = function() return addon end }
end
C_AddOns = { IsAddOnLoaded = function() return false end }
function CreateColor() return { GenerateHexColor = function() return "ffffff" end } end
function GetPhysicalScreenSize() return 1920, 1080 end
function InCombatLockdown() return false end
UIParent = { GetEffectiveScale = function() return 1 end }
StaticPopupDialogs = {}

local function NewFrame()
    local frame = { hooks = {}, scripts = {}, enabled = true }
    function frame:SetSize() end
    function frame:SetWidth() end
    function frame:SetPoint() end
    function frame:ClearAllPoints() end
    function frame:Show() end
    function frame:Hide() end
    function frame:IsEnabled() return self.enabled end
    function frame:RegisterEvent() end
    function frame:SetBackdropBorderColor(r, g, b, a) self.border = { r, g, b, a } end
    function frame:HookScript(event, callback)
        self.hooks[event] = self.hooks[event] or {}
        self.hooks[event][#self.hooks[event] + 1] = callback
    end
    function frame:SetScript(event, callback) self.scripts[event] = callback end
    function frame:Fire(event, ...)
        for _, callback in ipairs(self.hooks[event] or {}) do callback(self, ...) end
        if self.scripts[event] then self.scripts[event](self, ...) end
    end
    return frame
end
function CreateFrame() return NewFrame() end

assert(loadfile("Src\\UI\\GUI.lua"))("HappyButton", addon)
local GUI = modules.GUI
function GUI:StyleControl(frame) frame:SetBackdropBorderColor(unpack(self.Colors.border)) end
function GUI:CreateText()
    local text = NewFrame()
    function text:SetJustifyH() end
    function text:SetWordWrap() end
    function text:SetTextColor() end
    function text:SetText(value) self.value = value end
    function text:GetText() return self.value end
    return text
end
assert(loadfile("Src\\UI\\ConfigFrame.lua"))("HappyButton", addon)
local CF = modules.ConfigFrame
CF:RefreshHeader()
function CF:RefreshHeader() end
function CF:RefreshPreview() end
function CF:BuildTabs() end
function CF:SelectTab() end
function CF:BindSortDrag() end

local function NewRow()
    local row = GUI:CreateButton({}, "", 100, 30)
    row.barIcon = { SetTexture = function() end }
    row.loadSwitch = { SetEnabledState = function() end }
    row.titleEdit = { Hide = function() end }
    return row
end
local function HasBorder(row, color)
    return row.border[1] == color[1] and row.border[2] == color[2]
        and row.border[3] == color[3] and row.border[4] == color[4]
end
local bar1 = { id = "bar1", type = modules.CONST.ELEMENT_TYPE.BAR, title = "first", elements = {} }
local child = { type = modules.CONST.ELEMENT_TYPE.ITEM }
local bar2 = { id = "bar2", type = modules.CONST.ELEMENT_TYPE.BAR, title = "second", elements = { child } }
addon.db = { profile = { elements = { bar1, bar2 } } }
local row1, row2 = NewRow(), NewRow()
CF.barListButtons = { row1, row2 }
CF.treeChild = { SetHeight = function() end }
CF.treeScroll = { Refresh = function() end }
CF:BuildTree()

row1:Fire("OnClick", "LeftButton")
row1:Fire("OnEnter")
row1:Fire("OnMouseUp")
row1:Fire("OnLeave")
assert(row1.isSelected and HasBorder(row1, GUI.Colors.border_highlight),
    "选中按钮栏后鼠标离开仍应高亮")
row1:RefreshHappyButtonStyle()
assert(HasBorder(row1, GUI.Colors.border_highlight), "主题刷新后选中边框应保留")

row2:Fire("OnClick", "LeftButton")
assert(not row1.isSelected and row2.isSelected and HasBorder(row2, GUI.Colors.border_highlight),
    "切换按钮栏时应更新高亮")
row2:Fire("OnEnter")
row2:Fire("OnMouseUp")
row2:Fire("OnLeave")
assert(CF.barListButtons[1] == row1 and CF.barListButtons[2] == row2
    and HasBorder(row2, GUI.Colors.border_highlight), "点击后复用列表控件并保留高亮")
CF:SelectNode({ eleConfig = child, topEleConfig = bar2, barIndex = 2, childIndex = 1 })
CF:BuildTree()
assert(row2.isSelected and not row1.isSelected, "选中子按钮及重建列表时应保留所属栏高亮")

function CF:ClearContent() end
function CF:RenderImport() end
CF.rightPanel = { GetWidth = function() return 500 end }
CF:ShowImportView()
assert(not row1.isSelected and not row2.isSelected, "进入导入页应清除按钮栏高亮")

-- 左侧栏右键只提供栏操作，添加按钮仍由预览区统一提供。
local menu, choicePanel, resetScroll
function GUI:OpenCascadingMenu(_, entries) menu = entries end
CF.previewAddPanel = {
    SetOptions = function(_, options, reset) choicePanel, resetScroll = options, reset end,
    SetBar = function(self, bar) self.bar = bar end,
}
function modules.CONST:GetSupportedBuiltinDefinitions()
    return {{ id = "example", label = "Example" }}
end
row1:Fire("OnClick", "RightButton")
assert(#menu == 2 and menu[1].text == "Export" and menu[2].text == "Delete",
    "左侧按钮栏右键不应提供添加按钮")
CF:ShowContextMenu(row2, { eleConfig = child, topEleConfig = bar2, barIndex = 2, childIndex = 1 })
assert(#menu == 3 and menu[1].text == "Copy" and menu[2].text == "Move" and menu[3].text == "Delete",
    "预览子按钮右键操作不应改变")
function modules.Element:New(_, elementType) return { type = elementType } end
function modules.HbFrame:ReloadEframeUI(bar) self.reloaded = bar end
function CF:SelectTab(tab) self.testTab = tab; self.selectedTabKey = tab end
CF:UpdatePreviewAddPanel(bar1)
assert(#choicePanel.choices == 1 and choicePanel.choices[1].text == "Example"
    and CF.previewAddPanel.bar == bar1 and resetScroll,
    "预览新增区应展示当前栏支持的内置类型")
choicePanel.choices[1].func()
assert(bar1.elements[1].extraAttr.builtinId == "example" and modules.HbFrame.reloaded == bar1,
    "预览区内置类型入口应向目标栏添加按钮")
CF:UpdatePreviewAddPanel(bar1)
assert(not resetScroll, "同一按钮栏刷新时应保留新增列表的滚动位置")
CF:UpdatePreviewAddPanel(bar2)
assert(resetScroll, "切换按钮栏时应重置新增列表的滚动位置")
choicePanel.choices[1].func()
assert(bar2.elements[2].extraAttr.builtinId == "example" and modules.HbFrame.reloaded == bar2,
    "新增区应绑定当前预览所属的按钮栏")

-- 打开设置时仅在没有选中项且有按钮栏时默认选择第一栏。
CF.frame = { shown = false }
function CF.frame:IsShown() return self.shown end
function CF.frame:Show() self.shown = true end
function CF.frame:Hide() self.shown = false end
CF.contentChild = { SetHeight = function() end }
CF.selectedNode, CF.selectedTabKey, CF.isImportView = nil, nil, false
CF:Toggle()
assert(CF.selectedNode and CF.selectedNode.eleConfig == bar1 and row1.isSelected
    and CF.selectedTabKey == "appearance", "打开设置时应默认选中并高亮第一栏")
CF:SelectNode({ eleConfig = child, topEleConfig = bar2, barIndex = 2, childIndex = 1 })
CF:Toggle()
CF:Toggle()
assert(CF.selectedNode.eleConfig == child and row2.isSelected, "重新打开时应保留已有的子按钮选择")
CF:ShowImportView()
assert(CF.selectedNode == nil, "窗口内主动打开导入页时不能自动选择按钮栏")
CF:Toggle()
CF:Toggle()
assert(CF.selectedNode and CF.selectedNode.eleConfig == bar1 and not CF.isImportView,
    "从没有选中栏的导入页关闭后重新打开应选择第一栏")
CF:Toggle()
CF.selectedNode, CF.selectedTabKey = nil, nil
addon.db.profile.elements = {}
CF:Toggle()
assert(CF.selectedNode == nil, "没有按钮栏时打开设置不应产生选中项")

-- 预览入口请求仅聚焦一次，普通创建页刷新不能再次抢占焦点。
modules.CONST.ITEM_TYPE = { ITEM = 1, SPELL = 2 }
function GUI:CreateDescription()
    local text = NewFrame()
    function text:SetTextColor() end
    function text:SetText() end
    return text
end
local input
function GUI:CreateInput()
    input = NewFrame()
    input.editbox = NewFrame()
    function input.editbox:SetFocus() self.focused = true end
    function input:GetHeight() return 30 end
    return input
end
function GUI:VGroup(_, _, widget) return widget end
local createParent = NewFrame()
function createParent:GetWidth() return 500 end
function createParent:SetHeight() end
function createParent:CreateTexture()
    return { SetTexture = function() end, SetPoint = function() end,
        SetSize = function() end, SetColorTexture = function() end }
end
CF._createSubTab = "spell"
CF._focusCreateInput = { bar = bar1, sub = "spell" }
CF:RenderCreate(createParent, bar1, 500)
assert(input.editbox.focused and CF._focusCreateInput == nil, "技能创建表单应消费焦点请求")
CF:RenderCreate(createParent, bar1, 500)
assert(not input.editbox.focused, "刷新创建表单不应自动抢占焦点")
print("config selection tests passed")
