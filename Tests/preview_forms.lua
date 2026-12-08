-- 验证常驻新增表单的创建、草稿、校验及异步取消。
local modules = {
    GUI = { Fonts = { size_normal = 12 } },
    CONST = { ELEMENT_TYPE = { BAR = 1, ITEM = 2, ITEM_GROUP = 3, BUILTIN = 4, MACRO = 5 },
        ITEM_TYPE = { ITEM = 1, SPELL = 2 } },
    Utils = { Table = { DeepCopy = function(value) return value end, DeepCopyDict = function(value) return value end } },
    Client = {}, HbFrame = {},
}
local addon = { G = { Config = {} } }
function addon:GetModule(name) return modules[name] end
function addon:NewModule(name) modules[name] = {}; return modules[name] end
function LibStub(name)
    if name == "AceLocale-3.0" then
        return { GetLocale = function() return setmetatable({}, { __index = function(_, key) return key end }) end }
    end
    return { GetAddon = function() return addon end }
end
function strtrim(value) return value:match("^%s*(.-)%s*$") end
local inCombat = false
function InCombatLockdown() return inCombat end
local delayed = {}
C_Timer = { After = function(_, callback) delayed[#delayed + 1] = callback end }
StaticPopupDialogs = {}
UIParent = {}
function CreateFrame()
    return { RegisterEvent = function() end, SetScript = function() end }
end

local GUI = modules.GUI
local function NewText()
    return { SetPoint = function() end, SetTextColor = function() end,
        SetText = function(self, value) self.value = value end,
        GetStringHeight = function() return 14 end }
end
function GUI:CreateText() return NewText() end
function GUI:CreateDescription() return NewText() end
function GUI:CreateScrollFrame()
    return { SetPoint = function() end, Refresh = function() end,
        content = { SetHeight = function() end } }
end
local function NewInput(options)
    local editbox = { text = "", hooks = {}, scripts = {} }
    function editbox:HookScript(name, callback) self.hooks[name] = callback end
    function editbox:SetScript(name, callback) self.scripts[name] = callback end
    function editbox:GetText() return self.text end
    function editbox:SetText(value)
        self.text = value
        if self.hooks.OnTextChanged then self.hooks.OnTextChanged(self) end
    end
    function editbox:SetFocus() self.focused = true end
    local input = { editbox = editbox, options = options }
    function input:SetPoint() end
    function input:SetValue(value) self.editbox:SetText(value) end
    function input:GetValue() return self.editbox:GetText() end
    function input:Submit()
        local value = self:GetValue()
        if self.options.validate and not self.options.validate(value) then return end
        if self.options.set then self.options.set(value) end
    end
    return input
end
function GUI:CreateInput(_, options) return NewInput(options) end
function GUI:CreateMultiLineInput(_, options) return NewInput(options) end

local validItem = true
function addon.G.Config.VerifyItemAttr(_, value)
    if validItem then
        return { is_ok = function() return true end, unwrap = function() return { id = value, icon = 1 } end }
    end
    return { is_ok = function() return false end, unwrap_err = function() return "invalid" end }
end
function addon.G.Config.GetNewElementTitle(title) return title end
modules.Element = {
    New = function(_, _, kind) return { type = kind, extraAttr = {} } end,
    ToItem = function(_, element) return element end,
    ToMacro = function(_, element) return element end,
}
modules.Macro = {
    Ast = function(_, value)
        if value == "bad" then return { is_err = function() return true end, unwrap_err = function() return "bad macro" end } end
        return { is_err = function() return false end, unwrap = function() return { value = value } end }
    end,
    GetEventsFromAst = function() return { "TEST_EVENT" } end,
}
function modules.HbFrame:ReloadEframeUI(bar) self.bar = bar end

assert(loadfile("Src\\UI\\ConfigFrame.lua"))("HappyButton", addon)
local CF = modules.ConfigFrame
CF.previewPanel = { IsVisible = function() return true end }
function CF:SelectPreviewElement(element) self.lastCreated = element end
local panel = { pages = { item = {}, spell = {}, macro = {} }, selectedTab = "item" }
CF:CreatePreviewAddForms(panel)
local bar1, bar2 = { elements = {} }, { elements = {} }
panel:SetBar(bar1)
panel.inputs.item:SetValue("123")
panel.inputs.item:Submit()
assert(#bar1.elements == 1 and bar1.elements[1].extraAttr.id == "123"
    and panel.inputs.item:GetValue() == "", "有效物品应创建并清空输入")
panel.selectedTab = "spell"
panel.inputs.spell:SetValue("spell:456")
panel.inputs.spell:Submit()
assert(#bar1.elements == 2 and bar1.elements[2].extraAttr.id == "456", "技能链接应使用技能 ID")

panel.inputs.item:SetValue("unfinished")
panel.inputs.macroTitle:SetValue("draft title")
panel.inputs.macro:SetValue("/say draft")
panel:SetBar(bar2)
assert(panel.inputs.item:GetValue() == "" and panel.inputs.macro:GetValue() == "",
    "切换按钮栏时不应将未提交内容带入新栏")
panel:SetBar(bar1)
assert(panel.inputs.item:GetValue() == "unfinished" and panel.inputs.macroTitle:GetValue() == "draft title"
    and panel.inputs.macro:GetValue() == "/say draft", "返回按钮栏应恢复其草稿")

panel.selectedTab = "macro"
assert(panel.inputs.macro.options.confirmOnly, "宏只能由确认按钮提交")
panel.inputs.macroTitle:SetValue("")
panel.inputs.macro:Submit()
assert(#bar1.elements == 2 and panel.errors.macro.value ~= "", "缺少标题应提示错误")
panel.inputs.macroTitle:SetValue("test")
panel.inputs.macro:SetValue("")
panel.inputs.macro:Submit()
assert(#bar1.elements == 2 and panel.errors.macro.value ~= "", "空宏应提示错误")
panel.inputs.macro:SetValue("bad")
panel.inputs.macro:Submit()
assert(#bar1.elements == 2 and panel.errors.macro.value == "bad macro", "无效宏应保留输入并显示解析错误")
panel.inputs.macro:SetValue("/say hello")
panel.inputs.macro:Submit()
assert(#bar1.elements == 3 and bar1.elements[3].extraAttr.ast.value == "/say hello"
    and bar1.elements[3].listenEvents[1] == "TEST_EVENT" and panel.inputs.macro:GetValue() == "",
    "有效宏确认后应创建按钮并清空草稿")

panel.selectedTab = "item"
validItem = false
panel.inputs.item:SetValue("pending")
panel.inputs.item:Submit()
assert(#delayed == 1, "物品数据未准备好时应重试")
panel:SetBar(bar2)
validItem = true
delayed[1]()
assert(#bar1.elements == 3 and #bar2.elements == 0, "切换按钮栏后旧请求不能创建按钮")
panel.inputs.item:SetValue("pending2")
validItem = false
panel.inputs.item:Submit()
inCombat = true
validItem = true
delayed[2]()
assert(#bar2.elements == 0, "进入战斗后异步重试不能创建按钮")
inCombat = false
validItem = false
panel.inputs.item:SetValue("later")
panel.inputs.item:Submit()
validItem = true
delayed[3]()
assert(#bar2.elements == 1 and bar2.elements[1].extraAttr.id == "later",
    "物品数据准备好后应在原按钮栏创建")
validItem = false
panel.inputs.item:SetValue("invalid")
panel.inputs.item:Submit()
local nextRetry = 4
while delayed[nextRetry] do
    delayed[nextRetry]()
    nextRetry = nextRetry + 1
end
assert(panel.errors.item.value == "Invalid item input, please check and re-enter."
    and panel.inputs.item:GetValue() == "invalid", "重试失败应显示错误并保留输入")
print("preview forms tests passed")
