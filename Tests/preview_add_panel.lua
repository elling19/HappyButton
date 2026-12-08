-- 用模拟控件验证预览新增区的列表、选择和滚动行为。
local modules = { Utils = {} }
local addon = {}
function addon:GetModule(name) return modules[name] end
function addon:NewModule(name) modules[name] = {}; return modules[name] end
function LibStub(name)
    if name == "AceLocale-3.0" then
        return { GetLocale = function() return setmetatable({}, { __index = function(_, key) return key end }) end }
    end
    return { GetAddon = function() return addon end }
end
C_AddOns = { IsAddOnLoaded = function() return false end }
function CreateColor() return { GenerateHexColor = function() return "ffffff" end } end
function GetPhysicalScreenSize() return 1920, 1080 end
UIParent = { GetEffectiveScale = function() return 1 end }
GameTooltip = { IsOwned = function() return false end }

local function NewFrame(parent)
    local frame = { parent = parent, scripts = {}, hooks = {}, shown = true, text = "", level = 1 }
    function frame:SetScript(name, callback) self.scripts[name] = callback end
    function frame:HookScript(name, callback) self.hooks[name] = callback end
    function frame:Fire(name, ...)
        if self.scripts[name] then self.scripts[name](self, ...) end
        if self.hooks[name] then self.hooks[name](self, ...) end
    end
    function frame:Show() self.shown = true end
    function frame:Hide()
        if self.shown then self.shown = false; self:Fire("OnHide") end
    end
    function frame:IsShown() return self.shown end
    function frame:SetShown(value) if value then self:Show() else self:Hide() end end
    function frame:SetText(value) self.text = value; self:Fire("OnTextChanged") end
    function frame:GetText() return self.text end
    function frame:SetParent(value) self.parent = value end
    function frame:GetFrameLevel() return self.level end
    function frame:SetFrameLevel(value) self.level = value end
    function frame:GetRegions() end
    function frame:HasFocus() return self.focused end
    function frame:ClearFocus() self.focused = false; self:Fire("OnEditFocusLost") end
    for _, method in ipairs({
        "EnableMouse", "SetPoint", "ClearAllPoints", "SetJustifyH", "SetWordWrap",
        "SetTextColor", "SetHeight", "SetWidth", "RegisterEvent", "SetSize",
        "SetAutoFocus", "SetFont", "SetBackdropBorderColor",
    }) do frame[method] = function() end end
    return frame
end
function CreateFrame(kind, _, parent)
    local frame = NewFrame(parent)
    if kind == "ScrollFrame" then frame.EditBox = NewFrame(frame) end
    return frame
end

assert(loadfile("Src\\UI\\GUI.lua"))("HappyButton", addon)
local GUI = modules.GUI
function GUI:StyleControl() end
function GUI:CreateText(parent, text)
    local frame = NewFrame(parent)
    frame.text = text or ""
    return frame
end
local lastButton
function GUI:CreateButton(parent, text)
    local frame = NewFrame(parent)
    frame.text = text
    lastButton = frame
    return frame
end
function GUI:CreateScrollFrame(parent)
    local frame = NewFrame(parent)
    frame.content = NewFrame(frame)
    function frame:ScrollToTop() self.scrollResets = (self.scrollResets or 0) + 1 end
    function frame:Refresh() self.refreshed = true end
    return frame
end
function GUI:CreateTabGroup(parent, tabs, options)
    return { frame = NewFrame(parent), definitions = tabs, onClick = options.onClick,
        Select = function(key) GUI.selectedTab = key end }
end

local selected
local choices = {
    { text = "Healing Potions", func = function() selected = "healing" end },
    { text = "Mana Potions", func = function() selected = "mana" end },
    { text = "食物", func = function() selected = "food" end },
}
local options = {
    title = "Add to: bar",
    emptyText = "No built-in types",
    choices = choices,
}
local parent = NewFrame()
local panel = GUI:CreateChoicePanel(parent, 300, function(key) selected = key end)
panel:SetOptions(options, true)
assert(panel.parent == parent and #panel.buttons == 3 and panel.buttons[3]:IsShown(),
    "面板应直接展示全部内置类型")
assert(panel.buttons[1].choice == choices[1] and panel.buttons[2].choice == choices[2]
    and panel.buttons[3].choice == choices[3] and not panel.search,
    "面板应按顺序展示所有类型且不提供搜索框")
panel.buttons[3]:Fire("OnClick")
assert(selected == "food" and panel:IsShown(), "点击内置类型应执行对应操作并保留新增区")

options.choices = {}
panel:SetOptions(options, false)
assert(panel.empty:IsShown() and not panel.buttons[1]:IsShown(), "没有内置类型时应显示提示")
options.choices = choices
panel:SetOptions(options, false)
assert(not panel.empty:IsShown() and panel.buttons[3]:IsShown() and panel.scroll.refreshed,
    "刷新时应恢复列表并刷新滚动区域")
assert(panel.scroll.scrollResets == 1, "同一按钮栏刷新不应重置列表滚动位置")
panel:SetOptions(options, true)
assert(panel.scroll.scrollResets == 2, "切换按钮栏时应重置列表滚动位置")
assert(#panel.tabs.definitions == 4 and panel.selectedTab == "item" and panel.pages.item:IsShown()
    and not panel.pages.builtin:IsShown(), "默认应显示物品页并提供四个页签")
panel.tabs.onClick("spell")
assert(selected == "spell" and panel.pages.spell:IsShown() and not panel.pages.item:IsShown(),
    "切换页签应只显示对应表单")
panel.tabs.onClick("builtin")
assert(panel.pages.builtin:IsShown() and not panel.pages.spell:IsShown(), "内置页签应显示内置列表")

-- 宏表单仅在确认时提交，失焦或切换页签不能意外创建。
local submissions = 0
local multiline = GUI:CreateMultiLineInput(parent, {
    confirmOnly = true, validate = function(value) return value ~= "" end,
    set = function() submissions = submissions + 1 end,
})
local confirm = lastButton
multiline.editbox:SetText("/say hello")
multiline.editbox:Fire("OnEditFocusLost")
assert(submissions == 0, "仅失焦不能提交宏")
confirm:Fire("OnMouseDown", "LeftButton")
assert(submissions == 1, "点击确认应提交一次宏")
multiline.editbox:SetText("")
confirm:Fire("OnMouseDown", "LeftButton")
assert(submissions == 1, "校验失败时不能提交宏")
print("preview add panel tests passed")
