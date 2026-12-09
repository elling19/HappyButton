local addonName, _ = ... ---@type string, table
local addon = LibStub('AceAddon-3.0'):GetAddon(addonName)
local L = LibStub("AceLocale-3.0"):GetLocale(addonName, false)

---@class GUI: AceModule
local GUI = addon:GetModule("GUI")
---@class CONST: AceModule
local const = addon:GetModule("CONST")
---@class HbFrame: AceModule
local HbFrame = addon:GetModule("HbFrame")

---@class ConfigFrame: AceModule
local CF = addon:NewModule("ConfigFrame")

-- Lazy-loaded modules (avoid circular dependency on init)
local E, U, Config, Client, Macro
local function EnsureModules()
    if not E then E = addon:GetModule("Element") end
    if not U then U = addon:GetModule("Utils") end
    if not Config then Config = addon.G.Config end
    if not Client then Client = addon:GetModule("Client") end
    if not Macro then Macro = addon:GetModule("Macro") end
end

local tinsert, wipe, ipairs, pairs, type, tostring, tonumber = table.insert, wipe, ipairs, pairs, type, tostring, tonumber
local math_max, math_min, math_abs, math_floor = math.max, math.min, math.abs, math.floor
local CreateFrame, UIParent, InCombatLockdown = CreateFrame, UIParent, InCombatLockdown
local GetScreenWidth, GetScreenHeight = GetScreenWidth, GetScreenHeight
local StaticPopup_Show = StaticPopup_Show
local C_Timer = C_Timer

-------------------------------------------------------------------------------
-- Constants
-------------------------------------------------------------------------------
local FRAME_WIDTH  = 1080
local FRAME_HEIGHT = 720
local LEFT_WIDTH   = 250
local TITLE_BAR_HEIGHT = 42
local LEFT_CONTENT_INSET = 8
-- 顶部只保留当前元素名称，压缩横幅以增加正文可用空间。
local HEADER_HEIGHT = 64
local TREE_NODE_H  = 32
local TAB_HEIGHT   = 44
local PADDING      = 14
local INDENT       = 22
-- 预览与添加区沿用展开前的高度范围，超出内容分别滚动。
local PREVIEW_ADD_WIDTH = 300
local PREVIEW_MIN_HEIGHT = 250
local PREVIEW_MAX_HEIGHT = 280

local DEFAULT_ICON = 134400 -- Interface\Icons\INV_Misc_QuestionMark

-------------------------------------------------------------------------------
-- Item display helpers (mirrors Config.lua logic)
-------------------------------------------------------------------------------

local function GetCraftingQualityMarkup(itemID)
    EnsureModules()
    if not Client:IsRetail() or not itemID or not C_TradeSkillUI or not C_TradeSkillUI.GetItemReagentQualityInfo then
        return ""
    end
    local qualityInfo = C_TradeSkillUI.GetItemReagentQualityInfo(itemID)
    if qualityInfo == nil or qualityInfo.iconChat == nil then
        return ""
    end
    return " " .. CreateAtlasMarkup(qualityInfo.iconChat, 16, 16)
end

---@param item table|nil  extraAttr table
---@return { icon:string, name:string, qualityMarkup:string, text:string }
local function BuildItemDisplayView(item)
    local icon = ""
    local name = ""
    local qualityMarkup = ""
    if item then
        icon = item.icon and ("|T" .. tostring(item.icon) .. ":16|t") or ""
        -- 配置详情同样使用当前客户端名称，避免显示导入时的旧语言缓存。
        name = addon:GetModule("Element"):GetDisplayName({type=const.ELEMENT_TYPE.ITEM, extraAttr=item})
        qualityMarkup = GetCraftingQualityMarkup(item.id)
    end
    return {
        icon = icon,
        name = name,
        qualityMarkup = qualityMarkup,
        text = icon .. name .. qualityMarkup,
    }
end

-- Tab definitions per element type
local TAB_DEFS = {
    [const.ELEMENT_TYPE.BAR] = {
        { key = "appearance", label = L["Appearance"] },
        { key = "buttons", label = L["Buttons"] },
        { key = "position", label = L["Position"] },
        { key = "display", label = L["Rules"] },
    },
    [const.ELEMENT_TYPE.ITEM] = {
        { key = "settings", label = L["Button Content"] },
        { key = "bindkey",  label = L["Key Binding"] },
        { key = "appearance", label = L["Appearance"] },
        { key = "display", label = L["Rules"] },
    },
    [const.ELEMENT_TYPE.ITEM_GROUP] = {
        { key = "settings", label = L["Button Content"] },
        { key = "bindkey",  label = L["Key Binding"] },
        { key = "appearance", label = L["Appearance"] },
        { key = "display", label = L["Rules"] },
    },
    [const.ELEMENT_TYPE.BUILTIN] = {
        { key = "bindkey",  label = L["Key Binding"] },
        { key = "appearance", label = L["Appearance"] },
        { key = "display", label = L["Rules"] },
    },
    [const.ELEMENT_TYPE.MACRO] = {
        { key = "settings", label = L["Button Content"] },
        { key = "bindkey",  label = L["Key Binding"] },
        { key = "appearance", label = L["Appearance"] },
        { key = "display", label = L["Rules"] },
    },
}

-- 预览与左侧列表共用的紧凑启用条：亮色为启用，暗色为禁用，点击由调用方处理。
local function CreateEnableBar(parent, onClick)
    local bar = CreateFrame("Button", nil, parent, "BackdropTemplate")
    GUI:StyleControl(bar)
    bar.fill = bar:CreateTexture(nil, "ARTWORK")
    bar.fill:SetPoint("TOPLEFT", 1, -1)
    bar.fill:SetPoint("BOTTOMRIGHT", -1, 1)
    bar:SetScript("OnClick", onClick)
    bar:SetScript("OnEnter", function(control)
        control:SetBackdropBorderColor(unpack(GUI.Colors.border_highlight))
        GameTooltip:SetOwner(control, "ANCHOR_RIGHT")
        GameTooltip:SetText(L["Load"])
        GameTooltip:AddLine(control.helpText or L["Button Enable Help"], 1, 0.85, 0.55, true)
        GameTooltip:Show()
    end)
    bar:SetScript("OnLeave", function(control)
        control:SetBackdropBorderColor(unpack(GUI.Colors.border))
        if GameTooltip:IsOwned(control) then GameTooltip:Hide() end
    end)
    bar:SetScript("OnHide", function(control)
        if GameTooltip:IsOwned(control) then GameTooltip:Hide() end
    end)
    function bar:SetEnabledState(enabled)
        self.fill:SetColorTexture(unpack(enabled and GUI.Colors.accent or GUI.Colors.disabled))
    end
    return bar
end

local function GetTabsForElement(eleConfig)
    if not eleConfig then return nil end
    local baseTabs = TAB_DEFS[eleConfig.type]
    if not baseTabs then return nil end

    -- 只有声明了自定义设置的内置类型才显示内置页签。
    if eleConfig.type == const.ELEMENT_TYPE.BUILTIN then
        local id = eleConfig.extraAttr and eleConfig.extraAttr.builtinId
        local definition = id and const.BuiltinDefinitionsById[id]
        if definition and definition.settings and #definition.settings > 0 then
            local tabs = { { key = "builtin", label = L["Built-in"] } }
            for _, tab in ipairs(baseTabs) do table.insert(tabs, tab) end
            return tabs
        end
    end

    -- BAR 默认无绑定页，只有开启 flyout 时才开放绑定页。
    if eleConfig.type ~= const.ELEMENT_TYPE.BAR then
        return baseTabs
    end

    local tabs = {
        { key = "appearance", label = L["Appearance"] },
        { key = "buttons", label = L["Buttons"] },
        { key = "position", label = L["Position"] },
        { key = "display", label = L["Rules"] },
    }
    if eleConfig.displayMode == const.BAR_VISIBILITY_MODE.FLYOUT then
        table.insert(tabs, 4, { key = "bindkey", label = L["Key Binding"] })
    end
    return tabs
end

local function HasTab(tabs, key)
    if not tabs then return false end
    for _, tab in ipairs(tabs) do
        if tab.key == key then
            return true
        end
    end
    return false
end

-- 将元素类型转换成主面板标题可用的本地化名称。
local function GetElementTypeLabel(eleConfig)
    if not eleConfig then return "" end
    local labels = {
        [const.ELEMENT_TYPE.BAR] = L["Button Bar"],
        [const.ELEMENT_TYPE.ITEM] = L["Item"],
        [const.ELEMENT_TYPE.ITEM_GROUP] = L["ItemGroup"],
        [const.ELEMENT_TYPE.BUILTIN] = L["Built-in"],
        [const.ELEMENT_TYPE.MACRO] = L["Macro"],
    }
    return labels[eleConfig.type] or L["Element"]
end

-------------------------------------------------------------------------------
-- State
-------------------------------------------------------------------------------
CF.frame = nil
CF.treeButtons = {}
CF.treeButtonPool = {}
CF.tabButtons = {}
CF.expandedBars = {} -- [barIndex] = true/false
CF.selectedNode = nil -- { eleConfig, topEleConfig, barIndex, childIndex }
CF.selectedTabKey = nil
CF.contentChild = nil

-------------------------------------------------------------------------------
-- Static Popups
-------------------------------------------------------------------------------

StaticPopupDialogs["HAPPYBUTTON_CONFIRM_DELETE_BAR"] = {
    text = L["Delete"] .. "?",
    button1 = YES,
    button2 = NO,
    OnAccept = function(self, data)
        if data and data.onAccept then data.onAccept() end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

StaticPopupDialogs["HAPPYBUTTON_CONFIRM_DELETE_ELEMENT"] = {
    text = L["Delete"] .. "?",
    button1 = YES,
    button2 = NO,
    OnAccept = function(self, data)
        if data and data.onAccept then data.onAccept() end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

StaticPopupDialogs["HAPPYBUTTON_CONFIRM_IMPORT_OVERWRITE"] = {
    text = L["Detected existing configuration, overwrite it?"],
    button1 = YES,
    button2 = NO,
    OnAccept = function(self, data)
        if data and data.onAccept then data.onAccept() end
    end,
    OnCancel = function(self, data)
        if data and data.onCancel then data.onCancel() end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

-------------------------------------------------------------------------------
-- Main Frame Creation
-------------------------------------------------------------------------------

function CF:CreateMainFrame()
    GUI:RefreshTheme()
    local f = CreateFrame("Frame", "HappyButtonConfigFrame", UIParent, "BackdropTemplate")
    f:SetSize(FRAME_WIDTH, FRAME_HEIGHT)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetFrameLevel(100)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:SetResizable(true)
    if f.SetResizeBounds then
        f:SetResizeBounds(820, 560, 1600, 1000)
    end
    f:Hide()
    tinsert(UISpecialFrames, "HappyButtonConfigFrame")

    -- 设置窗口仅保留纯色底和细边框，取消石纹、金属包边与额外阴影。
    GUI:StyleFrame(f, false)

    -- 顶部标题栏统一承载插件名称、窗口控制与拖拽，避免正文控件误触窗口移动。
    local titleBar = CreateFrame("Frame", nil, f, "BackdropTemplate")
    titleBar:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
    titleBar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -1)
    titleBar:SetHeight(TITLE_BAR_HEIGHT)
    titleBar:EnableMouse(true)
    titleBar:RegisterForDrag("LeftButton")
    titleBar:SetScript("OnDragStart", function() f:StartMoving() end)
    titleBar:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)
    GUI:CreateSurface(titleBar, GUI.Colors.header)

    local title = GUI:CreateText(titleBar, "HappyButton", GUI.Fonts.size_title)
    title:SetPoint("LEFT", titleBar, "LEFT", 16, 0)
    title:SetTextColor(unpack(GUI.Colors.text_highlight))

    local closeButton = GUI:CreateCloseButton(titleBar, function() f:Hide() end, true)
    closeButton:SetSize(24, 24)
    closeButton:SetPoint("RIGHT", titleBar, "RIGHT", -10, 0)

    self.titleBar = titleBar

    local grip = CreateFrame("Button", nil, f)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -2, 2)
    -- 右下角用两条细线提示缩放，避免使用立体风格的原生抓手。
    for index = 1, 2 do
        local line = grip:CreateTexture(nil, "ARTWORK")
        line:SetColorTexture(unpack(GUI.Colors.disabled))
        line:SetSize(3 + index * 3, 1)
        line:SetPoint("BOTTOMRIGHT", -3, 3 + index * 3)
    end
    grip:SetScript("OnMouseDown", function() f:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function()
        f:StopMovingOrSizing()
        CF:OnResize()
    end)

    self:CreateLeftPanel(f)
    self:CreateRightPanel(f)

    -- Combat close
    -- 战斗中打开的界面会被关闭，并记录为离开战斗后自动重新打开。
    f:RegisterEvent("PLAYER_REGEN_DISABLED")
    f:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" and f:IsShown() then
            CF.openAfterCombat = true
            f:Hide()
        end
    end)

    -- On resize
    f:SetScript("OnSizeChanged", function() CF:OnResize() end)

    self.frame = f
    self:RefreshHeader()
    return f
end

function CF:OnResize()
    if not self.frame then return end
    -- Refresh scroll containers
    if self.treeScroll and self.treeScroll.Refresh then
        self.treeScroll:Refresh()
    end
    if self.contentScroll and self.contentScroll.Refresh then
        self.contentScroll:Refresh()
    end
    -- Rebuild tabs if visible
    if self.selectedNode then
        self:BuildTabs(self.selectedNode.eleConfig)
        if self.selectedTabKey then self:SelectTab(self.selectedTabKey) end
    elseif self.isImportView then
        self:ShowImportView()
    end
end

-- 切换强调色后同步刷新当前树节点和页签，不重建正在编辑的表单。
function CF:RefreshAccent()
    if self.frameAccent then
        self.frameAccent:SetColorTexture(unpack(GUI.Colors.border))
    end
    if self.headerAccent then
        self.headerAccent:SetColorTexture(unpack(GUI.Colors.border))
    end
    if self.treeTitle then
        self.treeTitle:SetTextColor(unpack(GUI.Colors.text_highlight))
    end
    for _, btn in ipairs(self.treeButtons) do
        if btn.selBg then
            btn.selBg:SetColorTexture(unpack(GUI.Colors.selected))
        end
        if btn.selBar then
            btn.selBar:SetColorTexture(unpack(GUI.Colors.accent))
        end
    end
    if self._tabGroup and self._tabGroup.RefreshAccent then
        self._tabGroup.RefreshAccent()
    end
    if self.previewAddPanel and self.previewAddPanel.tabs then
        self.previewAddPanel.tabs.RefreshAccent()
    end
end

-- 根据当前选中的元素或导入页更新主内容区标题。
function CF:RefreshHeader()
    -- 首次打开或直接刷新时，先初始化延迟模块，避免名称解析访问空的Element模块。
    EnsureModules()
    if not self.headerTitle then return end
    -- 只有选中按钮栏时显示直接添加入口，导入页和普通按钮不显示。
    if self.isImportView then
        self.headerTitle:SetText(L["Import Configuration"])
        return
    end

    local node = self.selectedNode
    local config = node and node.eleConfig
    if not config then
        self.headerTitle:SetText(L["Settings"])
        return
    end

    local title = E:GetDisplayName(config)
    self.headerTitle:SetText(title)
end

-------------------------------------------------------------------------------
-- Left Panel (Tree Navigation)
-------------------------------------------------------------------------------

-- 构建参考侧栏式导航，强调色自动跟随当前角色职业。
function CF:CreateLeftPanel(parent)
    local left = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    left:SetWidth(LEFT_WIDTH)
    left:SetPoint("TOPLEFT", parent, "TOPLEFT", 1, -(TITLE_BAR_HEIGHT + 1))
    left:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 1, 1)
    GUI:CreateSurface(left, GUI.Colors.nav)

    local sep = left:CreateTexture(nil, "OVERLAY")
    sep:SetWidth(GUI.mult or 1)
    sep:SetPoint("TOPRIGHT", 0, 0)
    sep:SetPoint("BOTTOMRIGHT", 0, 0)
    sep:SetColorTexture(unpack(GUI.Colors.border))

    -- 插件名称已由窗口顶部标题栏统一显示，左侧直接从功能入口开始。
    local actionGap = 8
    local actionInset = LEFT_CONTENT_INSET
    local actionWidth = (LEFT_WIDTH - actionInset * 2 - actionGap) / 2
    local addBtn = GUI:CreateButton(left, "+ " .. L["New Bar"], actionWidth, 30)
    addBtn:SetPoint("TOPLEFT", left, "TOPLEFT", actionInset, -18)
    addBtn:SetScript("OnClick", function() CF:OnAddBar() end)
    self.addBarBtn = addBtn

    local importBtn = GUI:CreateButton(left, L["Import"], actionWidth, 30)
    importBtn:SetPoint("TOPRIGHT", left, "TOPRIGHT", -actionInset, -18)
    importBtn:SetScript("OnClick", function() CF:ShowImportView() end)
    self.importBtn = importBtn

    local treeTitle = GUI:CreateText(left, L["Button Bar List"], GUI.Fonts.size_normal)
    treeTitle:SetPoint("TOPLEFT", left, "TOPLEFT", actionInset, -62)
    treeTitle:SetTextColor(unpack(GUI.Colors.text_highlight))
    self.treeTitle = treeTitle

    local treeScroll = GUI:CreateScrollFrame(left)
    treeScroll:SetPoint("TOPLEFT", left, "TOPLEFT", 8, -82)
    treeScroll:SetPoint("BOTTOMRIGHT", left, "BOTTOMRIGHT", -8, 8)

    self.leftPanel = left
    self.treeScroll = treeScroll
    self.treeChild = treeScroll.content
end

function CF:GetTreeButton()
    local btn = table.remove(self.treeButtonPool)
    if not btn then
        btn = self:CreateTreeButton()
    end
    tinsert(self.treeButtons, btn)
    btn:Show()
    return btn
end

function CF:ReleaseTreeButtons()
    for _, btn in ipairs(self.treeButtons) do
        btn:Hide()
        btn:ClearAllPoints()
        tinsert(self.treeButtonPool, btn)
    end
    wipe(self.treeButtons)
end

function CF:CreateTreeButton()
    local btn = CreateFrame("Button", nil, self.treeChild)
    btn:SetHeight(TREE_NODE_H)
    btn:EnableMouse(true)
    btn:RegisterForClicks("AnyUp")

    -- Selected bg
    local selBg = btn:CreateTexture(nil, "BACKGROUND", nil, 0)
    selBg:SetAllPoints()
    selBg:SetColorTexture(unpack(GUI.Colors.selected))
    selBg:Hide()
    btn.selBg = selBg

    local selBar = btn:CreateTexture(nil, "OVERLAY")
    selBar:SetTexture("Interface\\Buttons\\WHITE8x8")
    selBar:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
    selBar:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 0, 0)
    selBar:SetWidth(2)
    selBar:SetColorTexture(unpack(GUI.Colors.accent))
    selBar:Hide()
    btn.selBar = selBar

    -- Hover highlight
    local hl = btn:CreateTexture(nil, "BACKGROUND", nil, 1)
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.035)
    hl:Hide()
    btn.hl = hl

    -- Hover scripts
    btn:SetScript("OnEnter", function(self_btn)
        if not self_btn.isSelected then
            self_btn.hl:Show()
        end
    end)
    btn:SetScript("OnLeave", function(self_btn)
        self_btn.hl:Hide()
    end)

    -- Arrow (for expandable nodes)
    -- 展开标记统一使用共享古铜组件，替换原生红色加减按钮贴图。
    local arrow = GUI:CreateTreeExpander(btn)
    arrow:Hide()
    btn.arrow = arrow

    -- Icon (22x22, texCoord crop like PasteFlow)
    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetSize(22, 22)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    btn.icon = icon

    -- Title (12pt like PasteFlow)
    local title = GUI:CreateText(btn, "", 12)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    btn.title = title

    -- Type badge (11pt, center justified, fixed width like PasteFlow)
    local tag = GUI:CreateText(btn, "", 11)
    tag:SetPoint("RIGHT", -6, 0)
    tag:SetWidth(70)
    tag:SetJustifyH("RIGHT")
    tag:SetTextColor(unpack(GUI.Colors.disabled))
    btn.tag = tag

    return btn
end

-- 拖拽只改变列表内的临时布局，松开才写入配置；离开列表立即撤销。
-- 用屏幕坐标定位左侧可见目标栏，避免鼠标捕获和滚动裁切影响放置判断。
function CF:GetBarDropTarget(sourceRoot)
    local x,y=GetCursorPosition()
    local function Contains(frame)
        if not frame or not frame:IsShown() or not frame:GetLeft() then return false end
        local scale=frame:GetEffectiveScale()
        return x>=frame:GetLeft()*scale and x<=frame:GetRight()*scale and y>=frame:GetBottom()*scale and y<=frame:GetTop()*scale
    end
    if not Contains(self.treeScroll) then return nil end
    for frame, info in pairs(self.sortTargets or {}) do
        if not info.root and info.config~=sourceRoot and Contains(frame) then return frame,info.config end
    end
end

-- 预览排序以配置为单位命中目标，同一脚本的所有结果和边框随鼠标整体移动。
function CF:StartPreviewSortVisual(config, root)
    local state = {root=root, config=config, preview=true, snapshots={}, targets={}, positions={}, counts={}}
    state.cursorX, state.cursorY = GetCursorPosition()
    local indices = {}
    for index, entry in ipairs(root.elements or {}) do indices[entry]=index end
    local function Capture(frame, entry, ordinal)
        local point, relative, relativePoint, x, y = frame:GetPoint(1)
        local snapshot = {frame=frame, point=point, relative=relative, relativePoint=relativePoint,
            x=x, y=y, liveX=x, liveY=y, entry=entry, ordinal=ordinal, level=frame:GetFrameLevel()}
        state.snapshots[#state.snapshots+1] = snapshot
        if entry == config then frame:SetFrameLevel(snapshot.level + 20) end
    end
    for _, group in ipairs(self.previewGroups or {}) do
        if group:IsShown() then
            for _, button in ipairs(group.buttons) do
                local info = self.sortTargets[button]
                if info and info.root == root and button:IsShown() then
                    local scale = button:GetEffectiveScale()
                    state.targets[#state.targets+1] = {index=indices[info.config],
                        x=(button:GetLeft()+button:GetWidth()/2)*scale,
                        y=(button:GetBottom()+button:GetHeight()/2)*scale}
                    local ordinal = (state.counts[info.config] or 0) + 1
                    state.counts[info.config] = ordinal
                    local _, _, _, px, py = button:GetPoint(1)
                    state.positions[#state.positions+1] = {x=px, y=py}
                    Capture(button, info.config, ordinal)
                end
            end
            for _, source in ipairs(group.sourceGroups or {}) do
                if source:IsShown() then Capture(source, source.entry, source.firstResult or 1) end
            end
        end
    end
    self.sortLayout = state
    self.previewPanel:SetClipsChildren(false)
    if not self.sortUpdater then self.sortUpdater = CreateFrame("Frame", nil, self.frame) end
    GameTooltip:Hide()
    self.sortUpdater:Show()
    self.sortUpdater:SetScript("OnUpdate", function(_, elapsed)
        if InCombatLockdown() then self:StopSortVisual(); self.sortSource=nil; return end
        local x, y = GetCursorPosition()
        local nearest, distance
        -- 使用拖动开始时的固定命中位置，避免邻居让位动画导致目标反复跳变。
        for _, target in ipairs(state.targets) do
            local d = (x-target.x)^2+(y-target.y)^2
            if not distance or d < distance then nearest=target.index; distance=d end
        end
        if self.sortSource then self.sortSource.to=nearest end
        local order = {}
        for _, entry in ipairs(root.elements or {}) do
            if entry ~= config then order[#order+1] = entry end
        end
        table.insert(order, nearest or indices[config], config)
        -- 按每个配置的结果数量计算完整占位，拖动脚本时邻居让出整组空间。
        local starts, cursor = {}, 1
        for _, entry in ipairs(order) do
            starts[entry] = cursor
            cursor = cursor + (state.counts[entry] or 0)
        end
        local originalStarts, originalCursor = {}, 1
        for _, entry in ipairs(root.elements or {}) do
            originalStarts[entry] = originalCursor
            originalCursor = originalCursor + (state.counts[entry] or 0)
        end
        local blend = 1-math.exp(-18*elapsed)
        for _, snapshot in ipairs(state.snapshots) do
            local frame = snapshot.frame
            local tx, ty = snapshot.x, snapshot.y
            if snapshot.entry == config then
                local scale = frame:GetEffectiveScale()
                tx = tx+(x-state.cursorX)/scale
                ty = ty+(y-state.cursorY)/scale
                snapshot.liveX, snapshot.liveY = tx, ty
            else
                local ordinal = snapshot.ordinal - 1
                local target = state.positions[starts[snapshot.entry]+ordinal]
                local original = state.positions[originalStarts[snapshot.entry]+ordinal]
                if target and original then
                    tx, ty = tx+target.x-original.x, ty+target.y-original.y
                end
                snapshot.liveX = snapshot.liveX+(tx-snapshot.liveX)*blend
                snapshot.liveY = snapshot.liveY+(ty-snapshot.liveY)*blend
            end
            frame:ClearAllPoints()
            frame:SetPoint(snapshot.point, snapshot.relative, snapshot.relativePoint, snapshot.liveX, snapshot.liveY)
        end
    end)
end

function CF:StartSortVisual(config, root)
    if root then return self:StartPreviewSortVisual(config, root) end
    if self.sortFlash then self.sortFlash:SetScript("OnUpdate",nil); self.sortFlash:Hide() end
    local list = root and root.elements or addon.db.profile.elements
    local state = {items={}, order={}, config=config, root=root}
    state.cursorX, state.cursorY = GetCursorPosition()
    for i, entry in ipairs(list) do
        state.order[i] = entry
        for frame, info in pairs(self.sortTargets) do
            -- 连续图标自身就是唯一拖拽目标，不再依赖已移除的标题控件。
            if info.config == entry and info.root == root and frame:IsShown() then
                local point, relative, relativePoint, x, y = frame:GetPoint(1)
                local scale = frame:GetEffectiveScale()
                state.items[i] = {frame=frame, point=point, relative=relative, relativePoint=relativePoint, x=x, y=y, liveX=x, liveY=y, level=frame:GetFrameLevel(),
                    cx=(frame:GetLeft()+frame:GetWidth()/2)*scale, cy=(frame:GetBottom()+frame:GetHeight()/2)*scale}
                break
            end
        end
        if entry == config then state.from=i; state.to=i end
    end
    self.sortLayout = state
    -- 跨栏拖拽时临时解除预览裁切，否则元素离开预览就不可见；结束时统一恢复。
    if root then self.previewPanel:SetClipsChildren(false) end
    -- 源组件提升层级，在列表内部移动时覆盖正在让位的其他组件。
    if state.items[state.from] then state.items[state.from].frame:SetFrameLevel(state.items[state.from].level + 20) end
    if not self.sortUpdater then self.sortUpdater = CreateFrame("Frame",nil,self.frame) end
    GameTooltip:Hide()
    self.sortUpdater:Show()
    self.sortUpdater:SetScript("OnUpdate",function(_, elapsed)
        local region = root and self.previewScroll or self.treeScroll
        local x,y = GetCursorPosition()
        local rs = region:GetEffectiveScale()
        -- 拖动时鼠标由源按钮捕获，用屏幕坐标检查列表边界，避免误判为离开列表。
        local inside = region:IsShown() and region:GetLeft() and x >= region:GetLeft()*rs and x <= region:GetRight()*rs
            and y >= region:GetBottom()*rs and y <= region:GetTop()*rs
        -- 越过预览后仍更新真实组件坐标；目标栏高亮与面板间隙不能中断拖动视觉。
        local moving = state.items[state.from]
        if root and moving then
            local scale = moving.frame:GetEffectiveScale()
            moving.liveX = moving.x + (x-state.cursorX)/scale
            moving.liveY = moving.y + (y-state.cursorY)/scale
            moving.frame:ClearAllPoints()
            moving.frame:SetPoint(moving.point,moving.relative,moving.relativePoint,moving.liveX,moving.liveY)
        end
        -- 预览可跨过面板间隙移入左侧动作条；仅窗口外立即取消，空白处放下不提交。
        if state.transferFrame then
            local info=self.sortTargets[state.transferFrame]
            local selected=info and self.selectedNode and self.selectedNode.topEleConfig==info.config
            state.transferFrame:SetBackdropBorderColor(unpack(selected and GUI.Colors.border_highlight or GUI.Colors.border))
            state.transferFrame=nil
        end
        if root and not inside and not InCombatLockdown() then
            local targetFrame=self:GetBarDropTarget(root)
            if targetFrame then
                state.transferFrame=targetFrame
                targetFrame:SetBackdropBorderColor(unpack(GUI.Colors.border_highlight))
                return
            end
            local ws=self.frame:GetEffectiveScale()
            local inWindow=self.frame:IsShown() and x>=self.frame:GetLeft()*ws and x<=self.frame:GetRight()*ws
                and y>=self.frame:GetBottom()*ws and y<=self.frame:GetTop()*ws
            if inWindow then return end
        end
        if not inside or InCombatLockdown() then
            self:StopSortVisual()
            self.sortSource = nil
            return
        end
        local nearest, distance
        for index, slot in ipairs(state.items) do
            local d = (x-slot.cx)^2+(y-slot.cy)^2
            if not distance or d<distance then nearest=index; distance=d end
        end
        if not nearest then return end
        if self.sortSource then self.sortSource.to=nearest end
        local order = {}
        for _, entry in ipairs(state.order) do if entry ~= config then order[#order+1]=entry end end
        table.insert(order,nearest,config)
        -- 使用拖动开始时的固定槽位判定，避免元素让位后鼠标命中抖动。
        for index, entry in ipairs(order) do
            local frame, originalSlot
            for originalIndex, original in ipairs(state.order) do
                if original == entry and state.items[originalIndex] then originalSlot=state.items[originalIndex]; frame=originalSlot.frame; break end
            end
            local slot=state.items[index]
            if frame and slot then
                local anchor = slot
                if entry == config then
                    -- 直接移动真实预览组件而非生成鼠标卡片，标题和图标始终一起移动。
                    anchor = originalSlot
                    local scale = frame:GetEffectiveScale()
                    originalSlot.liveX = originalSlot.x + (root and (x-state.cursorX)/scale or 0)
                    originalSlot.liveY = originalSlot.y + (y-state.cursorY)/scale
                else
                    -- 邻居以约 0.1 秒的过渡让位，避免瞬间跳到目标槽位而看不到排序过程。
                    local blend = 1-math.exp(-18*elapsed)
                    originalSlot.liveX = originalSlot.liveX+(slot.x-originalSlot.liveX)*blend
                    originalSlot.liveY = originalSlot.liveY+(slot.y-originalSlot.liveY)*blend
                end
                frame:ClearAllPoints()
                frame:SetPoint(anchor.point,anchor.relative,anchor.relativePoint,originalSlot.liveX,originalSlot.liveY)
                frame:SetBackdropBorderColor(unpack(entry==config and GUI.Colors.border_highlight or GUI.Colors.border))
                if frame.heading then frame.heading:SetBackdropBorderColor(unpack(entry==config and GUI.Colors.border_highlight or GUI.Colors.border)) end
            end
        end
    end)
end

-- 恢复原槽位，成功放下后由刷新渲染新顺序，取消时则直接回到原列表。
function CF:StopSortVisual()
    if self.sortUpdater then self.sortUpdater:SetScript("OnUpdate",nil); self.sortUpdater:Hide() end
    local state=self.sortLayout
    self.sortLayout=nil
    if not state then return end
    if state.root and self.previewPanel then self.previewPanel:SetClipsChildren(true) end
    -- 取消或提交前恢复整组组件，提交后由刷新按新顺序重新布局。
    if state.preview then
        for _, snapshot in ipairs(state.snapshots) do
            local frame = snapshot.frame
            frame:SetFrameLevel(snapshot.level)
            frame:ClearAllPoints()
            frame:SetPoint(snapshot.point, snapshot.relative, snapshot.relativePoint, snapshot.x, snapshot.y)
        end
        return
    end
    if state.transferFrame then
        local info=self.sortTargets[state.transferFrame]
        local selected=info and self.selectedNode and self.selectedNode.topEleConfig==info.config
        state.transferFrame:SetBackdropBorderColor(unpack(selected and GUI.Colors.border_highlight or GUI.Colors.border))
    end
    for index, slot in ipairs(state.items) do
        slot.frame:SetFrameLevel(slot.level)
        slot.frame:ClearAllPoints()
        slot.frame:SetPoint(slot.point,slot.relative,slot.relativePoint,slot.x,slot.y)
        local selected=self.selectedNode and self.selectedNode.eleConfig==state.order[index]
        slot.frame:SetBackdropBorderColor(unpack(selected and GUI.Colors.border_highlight or GUI.Colors.border))
        if slot.frame.heading then slot.frame.heading:SetBackdropBorderColor(unpack(selected and GUI.Colors.border_highlight or GUI.Colors.border)) end
    end
end

-- 放下后对新的位置作短暂暖金高亮，帮助玩家确认排序已生效。
function CF:FlashSortTarget(config)
    for target, info in pairs(self.sortTargets) do
        if info.config == config and target:IsShown() then
            if not self.sortFlash then
                self.sortFlash = CreateFrame("Frame", nil, UIParent)
                self.sortFlash:SetFrameStrata("TOOLTIP")
                self.sortFlash:EnableMouse(false)
                local fill = self.sortFlash:CreateTexture(nil,"OVERLAY")
                fill:SetAllPoints()
                fill:SetColorTexture(GUI.Colors.accent[1],GUI.Colors.accent[2],GUI.Colors.accent[3],0.35)
            end
            local flash, elapsed = self.sortFlash, 0
            flash:ClearAllPoints()
            flash:SetAllPoints(target)
            flash:SetAlpha(1)
            flash:Show()
            flash:SetScript("OnUpdate",function(_,dt)
                elapsed=elapsed+dt
                flash:SetAlpha(math_max(0,1-elapsed/0.6))
                if elapsed>=0.6 or not target:IsShown() then flash:Hide(); flash:SetScript("OnUpdate",nil) end
            end)
            break
        end
    end
end

function CF:BindSortDrag(frame, config, root)
    self.sortTargets = self.sortTargets or setmetatable({}, {__mode="k"})
    self.sortTargets[frame] = {config=config, root=root}
    frame:RegisterForDrag("LeftButton")
    local click = frame:GetScript("OnClick")
    frame:SetScript("OnClick", function(button, ...)
        if button.sortDragging or button.suppressSortClick then return end
        if click then click(button, ...) end
    end)
    frame:SetScript("OnDragStart", function(button)
        if InCombatLockdown() then return end
        button.sortDragging = true
        self.sortSource = {config=config, root=root}
        self:StartSortVisual(config, root)
    end)
    frame:SetScript("OnDragStop", function(button)
        local source = self.sortSource
        self:StopSortVisual()
        self.sortSource = nil
        button.sortDragging = nil
        button:SetAlpha(1)
        button.suppressSortClick = true
        C_Timer.After(0, function() button.suppressSortClick = nil end)
        if not source or InCombatLockdown() then return end
        -- 松开时重新命中目标并核对配置仍存在，复用跨栏移动后选中已移动对象。
        if source.root then
            local _, targetBar=self:GetBarDropTarget(source.root)
            if targetBar then
                local sourceExists,targetExists=false,false
                for _, bar in ipairs(addon.db.profile.elements) do
                    if bar==source.root then sourceExists=true end
                    if bar==targetBar then targetExists=true end
                end
                if sourceExists and targetExists then
                    local exists=false
                    for _, child in ipairs(source.root.elements or {}) do if child==source.config then exists=true; break end end
                    if exists then
                        self:OnMoveTo({eleConfig=source.config,topEleConfig=source.root},targetBar)
                        self:SelectPreviewElement(source.config)
                        self:FlashSortTarget(source.config)
                    end
                end
                return
            end
        end
        local region = source.root and self.previewScroll or self.treeScroll
        -- 放下与拖动使用一致的坐标边界，不受按钮鼠标捕获影响。
        local x, y = GetCursorPosition()
        local scale = region:GetEffectiveScale()
        if not region:IsShown() or not region:GetLeft() or x < region:GetLeft()*scale or x > region:GetRight()*scale
            or y < region:GetBottom()*scale or y > region:GetTop()*scale then return end
        local bars = addon.db.profile.elements
        local list = source.root and source.root.elements or bars
        local from, to = nil, source.to
        for index, entry in ipairs(list) do if entry==source.config then from=index; break end end
        if not from or not to or from==to then return end
        table.insert(list, to, table.remove(list, from))
        -- 按对象重新计算选中索引，防止排序后右键操作指向旧位置。
        if self.selectedNode then
            for barIndex, bar in ipairs(bars) do
                if self.selectedNode.topEleConfig == bar then
                    self.selectedNode.barIndex = barIndex
                    for childIndex, child in ipairs(bar.elements or {}) do
                        if child == self.selectedNode.eleConfig then self.selectedNode.childIndex = childIndex end
                    end
                end
            end
        end
        if source.root then HbFrame:ReloadEframeUI(source.root) end
        self:Refresh()
        self:FlashSortTarget(source.config)
    end)
    -- 复用控件只注册一次隐藏清理，避免刷新预览时重复累积钩子。
    if not frame.sortHideHooked then
        frame.sortHideHooked = true
        frame:HookScript("OnHide", function(button)
            if button.sortDragging then
                self:StopSortVisual()
                self.sortSource = nil
                button.sortDragging = nil
                button:SetAlpha(1)
            end
        end)
    end
end

-- 根据当前选中节点刷新所属按钮栏，避免重建列表打断双击。
local function RefreshBarListSelection(self)
    local node = self.selectedNode
    for _, row in ipairs(self.barListButtons or {}) do
        row:SetSelected(node ~= nil and row.loadBar == node.topEleConfig)
    end
end

-- 左侧仅显示按钮栏列表，不展示展开按钮或子节点。
function CF:BuildTree()
    self:RefreshHeader()
    if not self.treeChild then return end
    self.barListButtons = self.barListButtons or {}
    for _, button in ipairs(self.barListButtons) do button:Hide() end
    local bars = addon.db and addon.db.profile and addon.db.profile.elements or {}
    for index, bar in ipairs(bars) do
        local button = self.barListButtons[index]
        if not button then
            -- 列表项与顶部操作按钮共用侧栏左右 8 像素边界。
            button = GUI:CreateButton(self.treeChild, "", LEFT_WIDTH - LEFT_CONTENT_INSET * 2, TREE_NODE_H)
            button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            button.text:ClearAllPoints()
            button.text:SetPoint("LEFT", button, "LEFT", 34, 0)
            button.text:SetPoint("RIGHT", button, "RIGHT", -54, 0)
            button.text:SetJustifyH("LEFT")

            button.barIcon = button:CreateTexture(nil, "ARTWORK")
            button.barIcon:SetSize(20, 20)
            button.barIcon:SetPoint("LEFT", button, "LEFT", 7, 0)
            button.barIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

            local titleEdit = CreateFrame("EditBox", nil, button, "BackdropTemplate")
            titleEdit:SetPoint("LEFT", button, "LEFT", 32, 0)
            titleEdit:SetPoint("RIGHT", button, "RIGHT", -52, 0)
            titleEdit:SetHeight(TREE_NODE_H - 6)
            titleEdit:SetAutoFocus(false)
            titleEdit:SetFont(GUI.Fonts.normal, GUI.Fonts.size_normal, "")
            titleEdit:SetTextInsets(7, 7, 0, 0)
            titleEdit:SetTextColor(unpack(GUI.Colors.text))
            GUI:StyleControl(titleEdit)
            titleEdit:Hide()
            button.titleEdit = titleEdit

            local function FinishTitleEdit(commit)
                if not titleEdit:IsShown() then return end
                local bar = titleEdit.bar
                titleEdit:Hide()
                button.text:Show()
                if commit and bar then bar.title = strtrim(titleEdit:GetText() or "") end
                titleEdit:ClearFocus()
                self:BuildTree()
                self:RefreshHeader()
            end
            titleEdit:SetScript("OnEnterPressed", function() FinishTitleEdit(true) end)
            titleEdit:SetScript("OnEscapePressed", function() FinishTitleEdit(false) end)
            titleEdit:SetScript("OnEditFocusLost", function() FinishTitleEdit(true) end)

            -- 按钮栏启用开关固定在列表右侧，让玩家无需进入载入规则页即可快速开关。
            local loadSwitch = CreateEnableBar(button, function()
                local currentBar = button.loadBar
                if not currentBar then return end
                local enabled = not currentBar.loadCond or currentBar.loadCond.LoadCond ~= false
                currentBar.loadCond = currentBar.loadCond or {}
                currentBar.loadCond.LoadCond = not enabled
                button.loadSwitch:SetEnabledState(not enabled)
                HbFrame:ReloadEframeUI(currentBar)
            end)
            loadSwitch.helpText = L["Button Bar Load Help"]
            loadSwitch:SetSize(30, 12)
            loadSwitch:SetPoint("RIGHT", button, "RIGHT", -8, 0)
            button.loadSwitch = loadSwitch
            -- 图标和标题沿用整行的点击区域，通过悬停检测显示说明，避免额外框体阻断双击操作。
            button:HookScript("OnUpdate", function(current)
                local region
                if current:IsMouseOver() and not current.titleEdit:IsShown() then
                    if current.barIcon:IsMouseOver() then
                        region = "icon"
                    elseif current.text:IsMouseOver() then
                        region = "title"
                    end
                end
                if current.tooltipRegion == region then return end
                if GameTooltip:IsOwned(current) then GameTooltip:Hide() end
                current.tooltipRegion = region
                if region == "icon" then
                    GameTooltip:SetOwner(current, "ANCHOR_RIGHT")
                    GameTooltip:SetText(L["Icon"])
                    GameTooltip:AddLine(L["Button Bar Icon Help"], 1, 0.85, 0.55, true)
                    GameTooltip:Show()
                elseif region == "title" then
                    GameTooltip:SetOwner(current, "ANCHOR_RIGHT")
                    GameTooltip:SetText(L["Title"])
                    GameTooltip:AddLine(L["Button Bar Title Help"], 1, 0.85, 0.55, true)
                    GameTooltip:Show()
                end
            end)
            button:HookScript("OnHide", function(current)
                current.tooltipRegion = nil
                if GameTooltip:IsOwned(current) then GameTooltip:Hide() end
            end)
            self.barListButtons[index] = button
        end
        button:Show()
        button:ClearAllPoints()
        local rowY = -(index-1)*(TREE_NODE_H+6)-4
        button:SetPoint("TOPLEFT", self.treeChild, "TOPLEFT", 0, rowY)
        button:SetPoint("TOPRIGHT", self.treeChild, "TOPRIGHT", 0, rowY)
        -- 中文注释：左侧列表分别绘制图标和标题，双击对应区域即可选择图标或原地编辑标题。
        button.barIcon:SetTexture(bar.icon or DEFAULT_ICON)
        button:SetText(E:GetDisplayName(bar))
        button.loadBar = bar
        button.loadSwitch:SetEnabledState(not bar.loadCond or bar.loadCond.LoadCond ~= false)
        button.titleEdit.bar = bar
        button.titleEdit:Hide()
        button.text:Show()
        local node = {eleConfig=bar, topEleConfig=bar, barIndex=index}
        -- 中文注释：回调从复用行按钮读取当前数据，避免捕获循环变量后误改其他按钮栏。
        button.node = node
        button:SetScript("OnClick", function(clicked, mouse)
            local currentNode = clicked.node
            if not currentNode then return end
            if mouse == "RightButton" then self:ShowContextMenu(clicked, currentNode)
            else
                self:SelectNode(currentNode)
            end
        end)
        button:SetScript("OnDoubleClick", function(clicked, mouse)
            if mouse ~= "LeftButton" then return end
            local currentBar = clicked.loadBar
            if not currentBar then return end
            if clicked.barIcon:IsMouseOver() then
                self:EditBarIcon(currentBar)
                return
            end
            clicked.text:Hide()
            clicked.titleEdit:SetText(currentBar.title or "")
            clicked.titleEdit:Show()
            clicked.titleEdit:SetFocus()
            clicked.titleEdit:HighlightText()
        end)
        self:BindSortDrag(button, bar, nil)
    end
    RefreshBarListSelection(self)
    self.treeChild:SetHeight(#bars*(TREE_NODE_H+6)+8)
    if self.treeScroll.Refresh then self.treeScroll:Refresh() end
    self:RefreshPreview()
end

-- 右侧展开当前按钮栏的完整预览；标题选择整栏，按钮选择子配置，右键复用管理菜单。
-- 复用下拉组件的子菜单能力，选择分类后直接创建内置列表。
-- 读取背包和技能书携带内容，技能游标第四项为技能ID，不能把技能书索引当ID。
local function GetDraggedContent()
    local kind, id, _, spellID = GetCursorInfo()
    if kind == "item" then return const.ITEM_TYPE.ITEM, id end
    if kind == "spell" and spellID then return const.ITEM_TYPE.SPELL, spellID end
end

-- 共用拖入入口；有替换目标时更新物品元素，否则在预览目标前插入新元素。
function CF:ReceiveCursorContent(bar, beforeEntry, replaceEntry)
    if self.sortSource or InCombatLockdown() or not bar then return false end
    local itemType, id = GetDraggedContent()
    if not id then return false end
    -- 提交时使用动画预留位置，避免让位后的图标改变鼠标命中对象。
    if not replaceEntry and self.externalDropPreview and self.externalDropPreview.bar == bar then
        beforeEntry = self.externalDropPreview.beforeEntry
    end
    EnsureModules()
    self.cursorDropRequest = (self.cursorDropRequest or 0) + 1
    local request, attempts = self.cursorDropRequest, 0
    -- 先接收游标内容再异步加载，避免重复点击创建多个请求。
    ClearCursor()
    local function Apply()
        if self.cursorDropRequest ~= request or InCombatLockdown() then return end
        local exists = false
        for _, current in ipairs(addon.db.profile.elements) do if current == bar then exists=true; break end end
        if not exists then return end
        attempts = attempts + 1
        local result = Config.VerifyItemAttr(itemType, tostring(id))
        if not result:is_ok() then
            if itemType == const.ITEM_TYPE.ITEM and attempts < 8 then C_Timer.After(0.2, Apply)
            else Config.ShowErrorDialog(result:unwrap_err()) end
            return
        end
        local element, index = replaceEntry, #bar.elements + 1
        if replaceEntry then
            local found = false
            for _, entry in ipairs(bar.elements) do if entry == replaceEntry then found=true; break end end
            if not found then return end
        else
            element = E:ToItem(E:New(nil, const.ELEMENT_TYPE.ITEM))
            for i, entry in ipairs(bar.elements) do if entry == beforeEntry then index=i; break end end
            table.insert(bar.elements, index, element)
        end
        element.extraAttr = U.Table.DeepCopyDict(result:unwrap())
        element.icon = element.extraAttr.icon
        element.title = nil
        if self._editItemStates then self._editItemStates[element] = nil end
        HbFrame:ReloadEframeUI(bar)
        self:SelectPreviewElement(element)
        self:BuildTree()
    end
    Apply()
    return true
end

function CF:GetBuiltinAddOptions(bar)
    local options = {}
    -- 添加菜单只读取当前服务器支持的内置定义，不显示 Flavor 信息。
    for _, entry in ipairs(const:GetSupportedBuiltinDefinitions()) do
        local builtinId, title = entry.id, L[entry.label]
        options[#options + 1] = {text = title, func = function()
            EnsureModules()
            local element = E:New(nil, const.ELEMENT_TYPE.BUILTIN)
            element.extraAttr = {builtinId = builtinId}
            tinsert(bar.elements, element)
            HbFrame:ReloadEframeUI(bar)
            -- 内置按钮创建成功后关闭添加弹窗，立即回到完整预览。
            if self.previewAddPanel then self.previewAddPanel:Hide() end
            self:SelectPreviewElement(element)
        end}
    end
    return options
end

-- 添加弹窗绑定当前预览所属按钮栏，并分别保留各栏未提交的输入。
function CF:UpdatePreviewAddPanel(bar)
    local panel = self.previewAddPanel
    local resetScroll = self.previewAddBar ~= bar
    self.previewAddBar = bar
    if resetScroll then
        -- 切换按钮栏时关闭旧栏的添加浮层，避免玩家误把内容提交到新栏。
        panel:Hide()
        panel:SetBar(bar)
    end
    panel:SetOptions({
        title = "",
        choices = self:GetBuiltinAddOptions(bar),
        emptyText = L["No built-in types available"],
    }, resetScroll)
    -- 弹窗不使用类型页签，标题由玩家点击的添加类型单独设置。
    panel.title:ClearAllPoints()
    panel.title:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -9)
    panel.title:SetPoint("RIGHT", panel, "RIGHT", -34, 0)
end

-- 只读取已执行的回调结果，不为预览额外运行脚本或宏；图标优先级与 Btn:SetIcon 保持一致。
function CF:GetPreviewResult(root, config)
    local runtime = HbFrame.EFrames and HbFrame.EFrames[root.id]
    if not runtime then return nil end
    local function Find(cb)
        if not cb then return nil end
        if cb.p and cb.p.id == config.id then
            -- 优先取实际渲染按钮对应的结果，没有按钮时再读缓存结果。
            for _, button in ipairs(cb.btns or {}) do
                if button.CbResult then return button.CbResult, cb.r end
            end
            return cb.r and cb.r[1], cb.r
        end
        for _, child in ipairs(cb.c or {}) do
            local result, results = Find(child)
            if result then return result, results end
        end
    end
    return Find(runtime.Cbs)
end

-- 子按钮是否启用：未配置时视为启用，与规则页原有判断一致。
function CF:IsElementEnabled(entry)
    return not entry.loadCond or entry.loadCond.LoadCond ~= false
end

-- 切换子按钮启用状态并刷新所属按钮栏。
function CF:SetElementEnabled(entry, bar, value)
    entry.loadCond = entry.loadCond or {}
    entry.loadCond.LoadCond = value
    HbFrame:ReloadEframeUI(bar)
end

-- 以连续图标展示配置，超出区域时复用滚动组件，避免条目增多后整体缩小。
function CF:RenderPreviewGroup()
    -- 首次打开或直接刷新时，先初始化延迟模块，避免名称解析访问空的Element模块。
    EnsureModules()
    self.previewGroups = self.previewGroups or {}
    for _, group in ipairs(self.previewGroups) do group:Hide() end
    local root = self.selectedNode.topEleConfig or self.selectedNode.eleConfig
    local bars = {root}
    local y = -4
    -- 扣除两侧内边距和中间间隔后，预览与添加按钮区域等宽。
    -- 添加表单是按需显示的浮层；预览列表始终使用右侧完整宽度。
    self.previewAddPanel:SetPanelWidth(math_max(240, self.previewPanel:GetWidth() - 24))
    local available = math_max(100, self.previewScroll:GetWidth() - 24)
    for barIndex, bar in ipairs(bars) do
        local group = self.previewGroups[barIndex]
        if not group then
            group = CreateFrame("Frame", nil, self.previewScroll.content, "BackdropTemplate")
            group.canvas = CreateFrame("Frame", nil, group)
            group.buttons = {}
            self.previewGroups[barIndex] = group
        end
        group:Show()
        group:ClearAllPoints()
        group:SetPoint("TOPLEFT", self.previewScroll.content, "TOPLEFT", 8, y)
        group:SetWidth(available)
        local entries = bar.elements or {}
        local w, h = bar.iconWidth or addon.G.iconWidth or 32, bar.iconHeight or addon.G.iconHeight or 32
        local growth = bar.elesGrowth or "RIGHTBOTTOM"
        local horizontal = growth:sub(1,4) == "LEFT" or growth:sub(1,5) == "RIGHT"
        local reverse = growth:sub(1,4) == "LEFT" or growth:sub(1,3) == "TOP"
        -- 最后保留透明拖入槽位，新增操作改由右侧常驻区域提供。
        -- 把脚本缓存结果展开为独立槽位，保留原配置索引用于点击和右键编辑。
        local slots = {}
        for childIndex, entry in ipairs(entries) do
            -- 不支持当前服务器的内置元素保留配置但不进入预览，避免跨客户端配置被删除。
            local isSupported = entry.type ~= const.ELEMENT_TYPE.BUILTIN
                or const:IsBuiltinSupported(entry.extraAttr and entry.extraAttr.builtinId)
            if isSupported then
                local result, results = self:GetPreviewResult(bar, entry)
                if entry.type == const.ELEMENT_TYPE.BUILTIN and results and #results > 0 then
                    -- 中文注释：内置类型预览与实际一致只占一格，剩余结果由鼠标移入 flyout 展示。
                    slots[#slots + 1] = {entry=entry, childIndex=childIndex, result=result or results[1], results=results, resultIndex=1}
                else
                    slots[#slots + 1] = {entry=entry, childIndex=childIndex, result=result, results=results}
                end
            end
        end
        -- 预览列表末尾固定追加物品、技能、宏、内置四种添加入口。
        local count = #slots + 4
        -- 所有预览元素只为单排类型预留高度，详细名称在悬停提示中显示。
        -- 图标上方预留分类文字，下方预留启用开关。
        local TOP_PAD, BOTTOM_PAD = 18, 22
        local cellW, cellH = w + 6, h + TOP_PAD + BOTTOM_PAD
        local columns = math_min(count, math_max(1, math_floor((available - 24) / cellW)))
        local rows = math.ceil(count / columns)
        if not horizontal then
            rows = math_min(count, math_max(1, math_floor(150 / cellH)))
            columns = math.ceil(count / rows)
            -- 纵向动作条过长时增加可滚动行数，避免横向溢出。
            local maxColumns = math_max(1, math_floor((available - 24) / cellW))
            if columns > maxColumns then
                columns = maxColumns
                rows = math.ceil(count / columns)
            end
        end
        local cw, ch = columns * cellW, rows * cellH
        group.canvas:SetSize(cw, ch)
        group.canvas:SetScale(1)
        group.canvas:ClearAllPoints()
        group.canvas:SetPoint("TOP", group, "TOP", 0, -12)
        -- 图标及末尾拖入槽位共用定位，保留左右、上下增长方向。
        local function PositionSlot(frame, index)
            local column = horizontal and index % columns or math_floor(index / rows)
            local row = horizontal and math_floor(index / columns) or index % rows
            if horizontal and reverse then column = columns - 1 - column end
            if not horizontal and reverse then row = rows - 1 - row end
            if horizontal and growth:sub(-3) == "TOP" then row = rows - 1 - row end
            if not horizontal and growth:sub(-4) == "LEFT" then column = columns - 1 - column end
            frame:ClearAllPoints()
            frame:SetPoint("TOPLEFT", group.canvas, "TOPLEFT", column * cellW, -row * cellH - TOP_PAD)
        end
        -- 分组装饰复用独立组件，刷新时隐藏旧分组并清除按钮关联。
        group.sourceGroups = group.sourceGroups or {}
        for _, source in ipairs(group.sourceGroups) do source:Hide() end
        for _, button in ipairs(group.buttons) do button.sourceGroup = nil; button:Hide() end
        local function HighlightSource(entry, highlighted)
            for _, source in ipairs(group.sourceGroups) do
                if source.entry == entry then
                    local selected = self.selectedNode and self.selectedNode.eleConfig == entry
                    source:SetBackdropBorderColor(unpack((highlighted or selected) and GUI.Colors.border_highlight or GUI.Colors.border))
                    source.titleBackground:SetColorTexture(unpack(highlighted and GUI.Colors.button_active or GUI.Colors.header))
                end
            end
        end
        for slotIndex, slot in ipairs(slots) do
            local entry, childIndex = slot.entry, slot.childIndex
            local result, results = slot.result, slot.results
            local button = group.buttons[slotIndex]
            if not button then
                button = CreateFrame("Button", nil, group.canvas, "BackdropTemplate")
                GUI:StyleControl(button)
                button.icon = button:CreateTexture(nil, "ARTWORK")
                button.icon:SetPoint("TOPLEFT", 2, -2)
                button.icon:SetPoint("BOTTOMRIGHT", -2, 2)
                button.icon:SetTexCoord(0.08,0.92,0.08,0.92)
                button.labels = {}
                group.buttons[slotIndex] = button
            end
            button:Show()
            button:SetSize(w,h)
            PositionSlot(button, slotIndex - 1)
            -- 优先使用配置标题，缺省才使用物品名或类型名称，宏/脚本/物品组均独立标识。
            local title = E:GetDisplayName(entry)
            -- 实际返回图标优先于物品图标；宏和脚本无结果时显示问号，不拿配置标题代替内容。
            local icon = result and (result.icon or (result.item and result.item.icon))
            if not icon and entry.type == const.ELEMENT_TYPE.ITEM then icon = entry.extraAttr and entry.extraAttr.icon end
            button.icon:SetTexture(icon or DEFAULT_ICON)
            -- 预览与实际按钮复用任务物品角标，未执行回调时读取配置物品信息。
            addon:GetModule("Item"):UpdateQuestOverlay(button, result and result.item or (entry.type == const.ELEMENT_TYPE.ITEM and entry.extraAttr or nil))
            -- 预览读取已有回调数量并直接交给文字控件，不比较或计算运行时数值。
            for _, label in ipairs(button.labels) do label:Hide() end
            local function PositionOverlay(label, kind, defaultAnchor)
                -- 预览和实际按钮共用字号与边距规则，均随图标大小自动计算。
                local Btn = addon:GetModule("Btn")
                local baseSize = math_min(w, h)
                Btn:ApplyOverlayFont(label, baseSize)
                local config = E:UseRootTextSettings(entry, kind) and bar or entry
                local settings = config.overlayText and config.overlayText[kind] or {}
                local point = settings.anchor or defaultAnchor
                local _, margin = Btn:GetOverlayMetrics(baseSize)
                local x, y = Btn:GetOverlayOffset(point, margin)
                label:ClearAllPoints()
                label:SetPoint(point, button, point, x, y)
                label:SetJustifyH(point:find("LEFT") and "LEFT" or point:find("RIGHT") and "RIGHT" or "CENTER")
            end
            local texts = (E:UseRootTextSettings(entry, "texts") and bar or entry).texts
            -- 中文注释：预览与实际按钮一致，忽略历史配置中残留的显示名称表达式。
            local supportedTexts = {}
            for _, text in ipairs(texts or {}) do
                if text.text ~= "%n" then tinsert(supportedTexts, text) end
            end
            texts = supportedTexts
            for textIndex, text in ipairs(texts or {}) do
                local label = button.labels[textIndex]
                if not label then label = GUI:CreateText(button, "", 12); button.labels[textIndex] = label end
                if text.text == "%s" then
                    label:SetText(result and result.count)
                else
                    label:SetText(text.text or "")
                end
                label:ClearAllPoints()
                if text.text == "%s" then PositionOverlay(label, "count", "BOTTOMRIGHT")
                elseif text.growth == "LEFT" then label:SetPoint("RIGHT", button, "LEFT", -3, 0)
                elseif text.growth == "RIGHT" then label:SetPoint("LEFT", button, "RIGHT", 3, 0)
                elseif text.growth == "TOP" then label:SetPoint("BOTTOM", button, "TOP", 0, 3)
                else label:SetPoint("TOP", button, "BOTTOM", 0, -3) end
                label:Show()
            end
            -- 快捷键预览复用实际按钮的缩写规则，不创建绑定或执行动作。
            if not button.keybindLabel then button.keybindLabel = GUI:CreateText(button, "", 12) end
            button.keybindLabel:Hide()
            if entry.bindKey and entry.bindKey.key and E:IsKeybindTextShown(entry, bar) then
                local Btn = addon:GetModule("Btn")
                button.keybindLabel:SetText(Btn:GetBindKeyShort(entry.bindKey.key))
                PositionOverlay(button.keybindLabel, "keybind", "TOPRIGHT")
                button.keybindLabel:Show()
            end
            -- 复用文字组件标识内置来源；缓存按钮重用时必须清除旧标签。
            if not button.sourceLabel then button.sourceLabel = GUI:CreateText(button, "", 10) end
            button.sourceLabel:Hide()
            local isBuiltin = entry.type == const.ELEMENT_TYPE.BUILTIN
            -- 启用开关放在预览图标下方；已禁用的按钮图标变灰。
            button.enableEntry, button.enableBar = entry, bar
            if not button.enableSwitch then
                local enableSwitch = CreateEnableBar(button, function()
                    local current = button.enableEntry
                    CF:SetElementEnabled(current, button.enableBar, not CF:IsElementEnabled(current))
                    CF:RefreshPreview()
                end)
                enableSwitch:SetPoint("TOP", button, "BOTTOM", 0, -5)
                button.enableSwitch = enableSwitch
            end
            do
                local enabled = self:IsElementEnabled(entry)
                local enableSwitch = button.enableSwitch
                enableSwitch:SetSize(w, 12)
                enableSwitch:SetEnabledState(enabled)
                button.icon:SetDesaturated(not enabled)
                button.icon:SetAlpha(enabled and 1 or 0.45)
            end
            local node = {eleConfig=entry, topEleConfig=bar, barIndex=self.selectedNode.barIndex, childIndex=childIndex}
            button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            button:SetScript("OnReceiveDrag", function() self:ReceiveCursorContent(bar, entry) end)
            button:SetScript("OnClick", function(clicked, mouse)
                if mouse == "LeftButton" and self:ReceiveCursorContent(bar, entry) then return end
                if mouse == "RightButton" then self:ShowContextMenu(clicked, node)
                else self:SelectPreviewElement(entry) end
            end)
            self:BindSortDrag(button, entry, bar)
            button:SetScript("OnEnter", function(hovered)
                HighlightSource(entry, true)
                hovered:SetBackdropBorderColor(unpack(GUI.Colors.border_highlight))
                if self.sortSource then return end
                GameTooltip:SetOwner(hovered, "ANCHOR_RIGHT")
                -- 预览复用运行时 Tooltip 内容与内置上下文，不执行物品、技能或脚本动作。
                local btnModule = addon:GetModule("Btn")
                local hasBuiltinTooltip = btnModule.SetShowGameTooltip({
                    Button = hovered,
                    CbResult = result or {},
                    CbInfo = {p = entry, r = results or (result and {result}) or {}},
                })
                if (not result or not result.item) and not isBuiltin then
                    GameTooltip:SetText(title)
                end
                if not hasBuiltinTooltip then btnModule:AddTooltipSeparator() end
                if not isBuiltin then GameTooltip:AddLine(L["Preview Navigation Help"], 1, 0.85, 0.55, true) end
                GameTooltip:Show()
            end)
            button:SetScript("OnLeave", function(hovered)
                HighlightSource(entry, false)
                hovered:SetBackdropBorderColor(unpack(self.selectedNode and self.selectedNode.eleConfig == entry and GUI.Colors.border_highlight or GUI.Colors.border))
                if GameTooltip:IsOwned(hovered) then GameTooltip:Hide() end
            end)
            button:SetScript("OnHide", function(hidden)
                if GameTooltip:IsOwned(hidden) then GameTooltip:Hide() end
            end)
            button:SetBackdropBorderColor(unpack(self.selectedNode and self.selectedNode.eleConfig == entry and GUI.Colors.border_highlight or GUI.Colors.border))
        end
        -- 同一来源按可见行或列分段包围，标题放在框内底部，跨行显示续接标记。
        group.addButtons = group.addButtons or {}
        local addDefinitions = {
            {key="item", label=L["Item"], help=L["Add Item Preview Help"]},
            {key="spell", label=L["Spell"], help=L["Add Spell Preview Help"]},
            {key="macro", label=L["Macro"], help=L["Add Macro Preview Help"]},
            {key="builtin", label=L["Built-in"], help=L["Add Built-in Preview Help"]},
        }
        for addIndex, definition in ipairs(addDefinitions) do
            local addButton = group.addButtons[addIndex]
            if not addButton then
                addButton = CreateFrame("Button", nil, group.canvas, "BackdropTemplate")
                -- 与现有预览控件复用统一的一像素边框，不再额外叠加首格补线。
                GUI:StyleControl(addButton, {0, 0, 0, 0})
                addButton:SetBackdropBorderColor(unpack(GUI.Colors.disabled))
                addButton.plus = GUI:CreateText(addButton, "+", 20)
                addButton.plus:SetPoint("CENTER", 0, 6)
                addButton.label = GUI:CreateText(addButton, "", 10)
                addButton.label:SetPoint("TOP", addButton.plus, "BOTTOM", 0, 1)
                addButton.label:SetTextColor(unpack(GUI.Colors.disabled))
                group.addButtons[addIndex] = addButton
            end
            addButton:SetSize(w, h)
            addButton.label:SetText(definition.label)
            addButton.definition = definition
            PositionSlot(addButton, #slots + addIndex - 1)
            addButton:SetScript("OnClick", function(clicked)
                local key = clicked.definition.key
                self.previewAddPanel:SelectTab(key)
                local popupTitles = {
                    item=L["Add Item"], spell=L["Add Spell"],
                    macro=L["Add Macro"], builtin=L["Add Built-in"],
                }
                self.previewAddPanel.title:SetText(popupTitles[key])
                self.previewAddPanel.title:ClearAllPoints()
                self.previewAddPanel.title:SetPoint("TOPLEFT", self.previewAddPanel, "TOPLEFT", 12, -9)
                self.previewAddPanel.title:SetPoint("RIGHT", self.previewAddPanel, "RIGHT", -34, 0)
                self.previewAddPanel:Show()
                self.previewAddPanel:Raise()
                if key == "item" or key == "spell" then
                    self.previewAddPanel.inputs[key].editbox:SetFocus()
                end
            end)
            addButton:SetScript("OnReceiveDrag", function() self:ReceiveCursorContent(bar) end)
            addButton:SetScript("OnEnter", function(hovered)
                GameTooltip:SetOwner(hovered, "ANCHOR_RIGHT")
                GameTooltip:SetText("+ " .. hovered.definition.label)
                GameTooltip:AddLine(hovered.definition.help, 1, 0.85, 0.55, true)
                GameTooltip:Show()
            end)
            addButton:SetScript("OnLeave", function(hovered)
                if GameTooltip:IsOwned(hovered) then GameTooltip:Hide() end
            end)
            addButton:Show()
        end

        local first, segmentCount = 1, 0
        while first <= #slots do
            local slot = slots[first]
            local last = first
            local _, _, _, firstX, firstY = group.buttons[first]:GetPoint(1)
            while last < #slots and slots[last + 1].entry == slot.entry do
                local _, _, _, nextX, nextY = group.buttons[last + 1]:GetPoint(1)
                if (horizontal and nextY ~= firstY) or (not horizontal and nextX ~= firstX) then break end
                last = last + 1
            end
            do
                segmentCount = segmentCount + 1
                local source = group.sourceGroups[segmentCount]
                if not source then
                    source = CreateFrame("Frame", nil, group.canvas, "BackdropTemplate")
                    GUI:StyleControl(source)
                    source:EnableMouse(false)
                    source.titleBackground = source:CreateTexture(nil, "BACKGROUND")
                    source.titleBackground:SetPoint("TOPLEFT", 1, -1)
                    source.titleBackground:SetPoint("TOPRIGHT", -1, -1)
                    source.titleBackground:SetHeight(16)
                    -- 独立鼠标区域只覆盖顶部类型行，不拦截图标原有提示和拖拽。
                    source.typeHover = CreateFrame("Frame", nil, source)
                    source.typeHover:SetPoint("TOPLEFT", 1, -1)
                    source.typeHover:SetPoint("TOPRIGHT", -1, -1)
                    source.typeHover:SetHeight(16)
                    source.typeHover:EnableMouse(true)
                    source.categoryLabel = GUI:CreateText(source.typeHover, "", 10)
                    source.categoryLabel:SetPoint("LEFT", 2, 0)
                    source.categoryLabel:SetPoint("RIGHT", -2, 0)
                    source.categoryLabel:SetHeight(12)
                    source.categoryLabel:SetWordWrap(false)
                    source.categoryLabel:SetJustifyH("CENTER")
                    group.sourceGroups[segmentCount] = source
                end
                local _, _, _, lastX, lastY = group.buttons[last]:GetPoint(1)
                source.entry = slot.entry
                -- 记录分段首结果序号，使标题边框随对应图标一起让位。
                source.firstResult = slot.resultIndex or 1
                source:ClearAllPoints()
                source:SetPoint("TOPLEFT", group.canvas, "TOPLEFT", math_min(firstX, lastX) - 2, math.max(firstY, lastY) + TOP_PAD)
                source:SetSize(math.abs(lastX - firstX) + w + 4, math.abs(lastY - firstY) + h + TOP_PAD + BOTTOM_PAD - 2)
                source:SetFrameLevel(group.canvas:GetFrameLevel() + 1)
                local title = E:GetDisplayName(slot.entry)
                -- 物品元素按实际子类型区分技能、装备等，其他元素复用本地化类型名。
                local attr = slot.entry.extraAttr or {}
                local kind = GetElementTypeLabel(slot.entry)
                if slot.entry.type == const.ELEMENT_TYPE.ITEM then
                    kind = const.ItemTypeOptions[attr.type] or L["Item"]
                elseif slot.entry.type == const.ELEMENT_TYPE.BUILTIN and attr.builtinId then
                    kind = L["Built-in"]
                end
                source.categoryLabel:SetText(kind)
                -- 悬停类型行显示来源名称与当前结果详情；刷新时替换闭包，避免复用旧配置。
                -- 类型文案与预览图标共用选择入口，修复只有悬停而不能打开设置的问题。
                source.typeHover:SetScript("OnMouseUp", function(_, mouse)
                    if mouse == "LeftButton" and not self.sortSource then self:SelectPreviewElement(slot.entry) end
                end)
                source.typeHover:SetScript("OnEnter", function(hovered)
                    if self.sortSource then return end
                    HighlightSource(slot.entry, true)
                    GameTooltip:SetOwner(hovered, "ANCHOR_RIGHT")
                    local result = slot.result
                    local btnModule = addon:GetModule("Btn")
                    local hasBuiltinTooltip = btnModule.SetShowGameTooltip({
                        Button = hovered,
                        CbResult = result or {},
                        CbInfo = {p = slot.entry, r = slot.results or (result and {result}) or {}},
                    })
                    if not hasBuiltinTooltip then
                        if not result or not result.item then GameTooltip:SetText(title) end
                        btnModule:AddTooltipSeparator()
                    end
                    if slot.entry.type ~= const.ELEMENT_TYPE.BUILTIN then
                        GameTooltip:AddLine(kind .. ": " .. title, 0.4, 0.8, 1, true)
                    end
                    if slot.entry.type ~= const.ELEMENT_TYPE.BUILTIN then
                        if attr.builtinId then GameTooltip:AddLine("ID: " .. attr.builtinId, 1, 1, 1)
                        elseif attr.id then GameTooltip:AddLine("ID: " .. tostring(attr.id), 1, 1, 1) end
                    end
                    GameTooltip:Show()
                end)
                source.typeHover:SetScript("OnLeave", function(hovered)
                    HighlightSource(slot.entry, false)
                    if GameTooltip:IsOwned(hovered) then GameTooltip:Hide() end
                end)
                source.typeHover:SetScript("OnHide", function(hidden)
                    if GameTooltip:IsOwned(hidden) then GameTooltip:Hide() end
                end)
                source:Show()
                for index = first, last do
                    group.buttons[index]:SetFrameLevel(source:GetFrameLevel() + 1)
                    -- 子控件层级不会随父级变化，需手动抬高启用开关以免被图标遮挡。
                    local enableSwitch = group.buttons[index].enableSwitch
                    if enableSwitch then enableSwitch:SetFrameLevel(source:GetFrameLevel() + 4) end
                    group.buttons[index].sourceGroup = source
                end
                HighlightSource(slot.entry, false)
            end
            first = last + 1
        end
        -- 透明末尾槽位保留拖入与点击游标物品的快捷方式。
        if not group.addAction then
            group.addAction = CreateFrame("Button", nil, group.canvas)
            group.addAction:EnableMouse(false)
        end
        group.addAction:SetSize(w, h)
        PositionSlot(group.addAction, #slots + 3)
        -- 空白画布和末尾槽位可接收外部拖入，已有图标只负责插入，不替换原配置。
        local function ReceiveDrop() self:ReceiveCursorContent(bar) end
        -- 点击预览空白返回整栏设置；已有游标内容优先沿用添加逻辑。
        local function SelectBar(_, mouse)
            if mouse == "LeftButton" and not self.sortSource then
                if not self:ReceiveCursorContent(bar) then self:SelectPreviewElement(bar) end
            end
        end
        -- 预览卡片沿用展示方式卡片的固定背景与点击选择，不添加额外悬停提示。
        for _, region in ipairs({group, group.canvas, self.previewScroll.content, self.previewScroll}) do
            region:SetScript("OnMouseUp", SelectBar)
        end
        group:EnableMouse(true)
        group:SetScript("OnReceiveDrag", ReceiveDrop)
        group.canvas:EnableMouse(true)
        group.canvas:SetScript("OnReceiveDrag", ReceiveDrop)
        self.previewScroll.content:EnableMouse(true)
        self.previewScroll.content:SetScript("OnReceiveDrag", ReceiveDrop)
        self.previewScroll:EnableMouse(true)
        self.previewScroll:SetScript("OnReceiveDrag", ReceiveDrop)
        group.addAction:SetScript("OnReceiveDrag", ReceiveDrop)
        group.addAction:SetScript("OnClick", SelectBar)
        -- 外部游标复用排序的固定槽位和指数缓动，松手前仅移动预览而不写配置。
        local positions, snapshots = {}, {}
        for index, button in ipairs(group.buttons) do
            if index <= #slots then
                local point, relative, relativePoint, x, y = button:GetPoint(1)
                positions[index] = {x=x, y=y}
                snapshots[#snapshots+1] = {frame=button, index=index, point=point, relative=relative,
                    relativePoint=relativePoint, x=x, y=y, liveX=x, liveY=y}
            end
        end
        local _, _, _, addX, addY = group.addAction:GetPoint(1)
        positions[#slots+1] = {x=addX, y=addY}
        for _, source in ipairs(group.sourceGroups) do
            if source:IsShown() then
                local index
                for i, slot in ipairs(slots) do
                    if slot.entry == source.entry and (slot.resultIndex or 1) == source.firstResult then index=i; break end
                end
                if index then
                    local point, relative, relativePoint, x, y = source:GetPoint(1)
                    snapshots[#snapshots+1] = {frame=source, index=index, point=point, relative=relative,
                        relativePoint=relativePoint, x=x, y=y, liveX=x, liveY=y}
                end
            end
        end
        local active = false
        local function RestoreExternalDrop()
            if not active then return end
            active = false
            for _, snapshot in ipairs(snapshots) do
                snapshot.frame:ClearAllPoints()
                snapshot.frame:SetPoint(snapshot.point, snapshot.relative, snapshot.relativePoint, snapshot.x, snapshot.y)
                snapshot.liveX, snapshot.liveY = snapshot.x, snapshot.y
            end
            group.addAction:Show()
            if self.externalDropPreview and self.externalDropPreview.bar == bar then self.externalDropPreview=nil end
        end
        group:SetScript("OnHide", RestoreExternalDrop)
        group:SetScript("OnUpdate", function(_, elapsed)
            local _, cursorID = GetDraggedContent()
            if not cursorID or self.sortSource or InCombatLockdown() or not self.previewScroll:IsMouseOver() then
                RestoreExternalDrop()
                return
            end
            active = true
            group.addAction:Hide()
            local x, y = GetCursorPosition()
            local scale = group.canvas:GetEffectiveScale()
            x = x/scale-group.canvas:GetLeft()
            y = y/scale-group.canvas:GetTop()
            local nearest, distance = #slots+1, nil
            -- 只在配置边界插入，不能把新物品插到同一脚本结果的中间。
            for index, position in ipairs(positions) do
                if index == #slots+1 or index == 1 or slots[index].entry ~= slots[index-1].entry then
                    local d = (x-position.x-w/2)^2+(y-position.y+h/2)^2
                    if not distance or d < distance then nearest=index; distance=d end
                end
            end
            self.externalDropPreview = {bar=bar, beforeEntry=slots[nearest] and slots[nearest].entry}
            local blend = 1-math.exp(-18*elapsed)
            for _, snapshot in ipairs(snapshots) do
                local origin = positions[snapshot.index]
                local target = positions[snapshot.index >= nearest and snapshot.index+1 or snapshot.index]
                local tx, ty = snapshot.x+target.x-origin.x, snapshot.y+target.y-origin.y
                snapshot.liveX = snapshot.liveX+(tx-snapshot.liveX)*blend
                snapshot.liveY = snapshot.liveY+(ty-snapshot.liveY)*blend
                snapshot.frame:ClearAllPoints()
                snapshot.frame:SetPoint(snapshot.point, snapshot.relative, snapshot.relativePoint, snapshot.liveX, snapshot.liveY)
            end
        end)
        group.addAction:Show()
        group:SetHeight(24+ch)
        -- 按整个预览卡片的中心线定位，而不是按标题下方的滚动区居中，避免视觉上偏下。
        local viewportHeight = math_max(1, self.previewScroll:GetHeight())
        local panelTop, panelBottom = self.previewPanel:GetTop(), self.previewPanel:GetBottom()
        local scrollTop = self.previewScroll:GetTop()
        local targetCenter = viewportHeight / 2
        if panelTop and panelBottom and scrollTop then
            targetCenter = scrollTop - (panelTop + panelBottom) / 2
        end
        local verticalInset = math_max(4, targetCenter - group:GetHeight() / 2)
        group:ClearAllPoints()
        group:SetPoint("TOPLEFT", self.previewScroll.content, "TOPLEFT", 8, -verticalInset)
        y = -(verticalInset + group:GetHeight())
    end
    local viewportHeight = math_max(1, self.previewScroll:GetHeight())
    local contentHeight = math_max(viewportHeight, -y + 4)
    self.previewScroll.content:SetHeight(contentHeight)
    -- 按预览内容在原紧凑高度范围内调整，不再提供展开状态。
    local previewHeight = math_min(PREVIEW_MAX_HEIGHT, math_max(PREVIEW_MIN_HEIGHT, contentHeight + 24))
    if self.previewPanel:GetHeight() ~= previewHeight then
        self.previewPanel:SetHeight(previewHeight)
        if self.LayoutRightPanel then self.LayoutRightPanel() end
    end
    self.previewScroll:Refresh()
end

function CF:SelectNode(nodeInfo)
    local oldType = self.selectedNode and self.selectedNode.eleConfig.type
    self.selectedNode = nodeInfo
    self.isImportView = false
    RefreshBarListSelection(self)
    self:RefreshHeader()

    self:BuildTabs(nodeInfo.eleConfig)

    -- Build tabs if element type changed or first selection
    if not oldType or oldType ~= nodeInfo.eleConfig.type then
        -- Select first tab
        local tabs = GetTabsForElement(nodeInfo.eleConfig)
        if tabs and tabs[1] then
            self:SelectTab(tabs[1].key)
        end
    else
        -- Same type, refresh current tab content
        self:SelectTab(self.selectedTabKey)
    end
end

-------------------------------------------------------------------------------
-- Right Panel (Tabs + Content)
-------------------------------------------------------------------------------

-- 搭建标题、页签、滚动内容和底部操作组成的主内容外壳。
function CF:CreateRightPanel(parent)
    local right = CreateFrame("Frame", nil, parent)
    right:SetPoint("TOPLEFT", parent, "TOPLEFT", LEFT_WIDTH, -(TITLE_BAR_HEIGHT + 1))
    right:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -1, 1)

    local header = CreateFrame("Frame", nil, right)
    header:SetPoint("TOPLEFT", right, "TOPLEFT", 0, 0)
    header:SetPoint("TOPRIGHT", right, "TOPRIGHT", 0, 0)
    header:SetHeight(HEADER_HEIGHT)
    GUI:CreateSurface(header, GUI.Colors.header)
    -- 标题区使用统一纯色表面，不再叠加横幅背景。
    -- 中文注释：标题栏不单独捕获拖拽，统一交给主窗口处理，避免子框体启动父窗口移动时产生坐标偏移。
    header:EnableMouse(false)

    local headerTitle = GUI:CreateText(header, L["Settings"], GUI.Fonts.size_title)
    headerTitle:SetPoint("LEFT", header, "LEFT", 28, 0)
    headerTitle:SetPoint("RIGHT", header, "RIGHT", -220, 0)
    headerTitle:SetJustifyH("LEFT")
    headerTitle:SetWordWrap(false)
    headerTitle:SetTextColor(unpack(GUI.Colors.text))
    self.headerTitle = headerTitle

    local closeBtn = GUI:CreateCloseButton(header, function() parent:Hide() end, true)
    closeBtn:SetSize(24, 24)
    closeBtn:SetPoint("TOPRIGHT", header, "TOPRIGHT", -16, -14)
    self.headerCloseButton = closeBtn
    closeBtn:Hide()

    local tabBar = CreateFrame("Frame", nil, right)
    tabBar:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, 0)
    tabBar:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", 0, 0)
    tabBar:SetHeight(TAB_HEIGHT)
    -- 设置页签保留独立背景，与下方设置内容保持原有层次。
    GUI:CreateSurface(tabBar, GUI.Colors.header)
    -- 选项卡容器必须保存给 BuildTabs 和导入页使用，移除装饰线不能移除该引用。
    self.tabBar = tabBar
    -- 当前编辑对象与设置页签同行，以较大字号明确设置所属对象。
    self.settingsSelectionName = GUI:CreateText(tabBar, "", GUI.Fonts.size_header)
    self.settingsSelectionName:SetPoint("LEFT", tabBar, "LEFT", 16, 0)
    self.settingsSelectionName:SetJustifyH("LEFT")
    self.settingsSelectionName:SetWordWrap(false)
    -- 移除底部操作栏，窗口保留右上角关闭与 Esc，正文直接延伸至底部。

    -- 预览固定于正文上方，裁切独立画布，不使用安全动作按钮。
    local preview = CreateFrame("Frame", nil, right)
    preview:SetHeight(PREVIEW_MIN_HEIGHT)
    preview:SetClipsChildren(true)
    preview:Hide()
    -- 外层容器保持透明，仅为左侧可点击预览画布提供背景。
    -- 复用已有表单内容，但弹窗一次只展示玩家点击的单一添加类型。
    local addPanel = GUI:CreateChoicePanel(preview, PREVIEW_ADD_WIDTH, nil,
        {inlineTitle=true, trailingSpace=24, choiceMinWidth=140, choiceHorizontalInset=20})
    -- 添加表单作为预览内浮层，只有点击列表末尾的添加卡片时才展开。
    addPanel:SetPoint("TOPLEFT", preview, "TOPLEFT", 12, -8)
    addPanel:SetPoint("BOTTOMRIGHT", preview, "BOTTOMRIGHT", -12, 8)
    addPanel:SetFrameStrata("DIALOG")
    addPanel:SetFrameLevel(preview:GetFrameLevel() + 30)
    GUI:CreateSurface(addPanel, GUI.Colors.header)
    -- 移除旧版四类型页签，标题与正文由当前添加按钮决定。
    addPanel.tabs.frame:Hide()
    addPanel.title:SetFont(GUI.Fonts.normal, GUI.Fonts.size_header, "")
    for _, page in pairs(addPanel.pages) do
        page:ClearAllPoints()
        page:SetPoint("TOPLEFT", addPanel, "TOPLEFT", 10, -38)
        page:SetPoint("BOTTOMRIGHT", addPanel, "BOTTOMRIGHT", -10, 8)
    end
    self.previewAddPanel = addPanel
    self:CreatePreviewAddForms(addPanel)
    local addPanelClose = GUI:CreateCloseButton(addPanel, function() addPanel:Hide() end, true)
    addPanelClose:SetSize(20, 20)
    addPanelClose:SetPoint("TOPRIGHT", -2, -2)
    addPanel.addPanelClose = addPanelClose
    addPanel:Hide()
    local previewScroll = GUI:CreateScrollFrame(preview)
    previewScroll:SetPoint("TOPLEFT", 8, -30)
    previewScroll:SetPoint("BOTTOMRIGHT", preview, "BOTTOMRIGHT", -8, 4)
    -- 复用按钮栏展示方式的卡片外观，仅包围左侧预览窗口。
    local previewCard = CreateFrame("Frame", nil, preview, "BackdropTemplate")
    previewCard:SetPoint("TOPLEFT", preview, "TOPLEFT", 8, -4)
    previewCard:SetPoint("BOTTOMRIGHT", previewScroll, "BOTTOMRIGHT", 0, 0)
    previewCard:SetFrameLevel(previewScroll:GetFrameLevel())
    previewScroll:SetFrameLevel(previewCard:GetFrameLevel() + 1)
    GUI:StyleControl(previewCard)
    -- 固定预览标题放在卡片内部，不注册点击行为。
    local previewTitle = GUI:CreateText(previewCard, L["Preview"], GUI.Fonts.size_header)
    previewTitle:SetPoint("TOPLEFT", 8, -5)
    self.previewCard = previewCard
    self.previewPanel, self.previewScroll = preview, previewScroll
    self.previewButtons = {}
    local contentScroll = GUI:CreateScrollFrame(right)
    local function layoutContent()
        contentScroll:ClearAllPoints()
        preview:ClearAllPoints()
        -- 有预览时移除独立标题区；导入页仍保留原有标题和关闭入口。
        local headerHeight = preview:IsShown() and 0 or HEADER_HEIGHT
        header:SetShown(not preview:IsShown())
        -- 关闭图标悬浮于右上角，不再挤占整列预览和表单宽度。
        closeBtn:Hide()
        -- 预览导航取代标题区，直接贴近窗口顶部。
        -- 方框自身还有 8 点内边距，总左边距与下方展示方式卡片的 PADDING + 4 一致。
        preview:SetPoint("TOPLEFT", right, "TOPLEFT", PADDING + 4 - 8, -(headerHeight + 4))
        preview:SetPoint("TOPRIGHT", right, "TOPRIGHT", -12, -(headerHeight + 4))
        tabBar:ClearAllPoints()
        local navigationAnchor = preview:IsShown() and preview or header
        -- 选项卡仍铺满右侧宽度，不继承预览区域的左右缩进。
        tabBar:SetPoint("TOPLEFT", right, "TOPLEFT", 0, -(headerHeight + (preview:IsShown() and (preview:GetHeight() + 4) or 0)))
        tabBar:SetPoint("TOPRIGHT", right, "TOPRIGHT", 0, -(headerHeight + (preview:IsShown() and (preview:GetHeight() + 4) or 0)))
        contentScroll:SetPoint("TOPLEFT", tabBar:IsShown() and tabBar or navigationAnchor, "BOTTOMLEFT", 0, -2)
        contentScroll:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", -10, 10)
    end
    tabBar:Hide()
    layoutContent()

    local contentChild = contentScroll.content

    local placeholder = GUI:CreateText(right, L["Select a preview group or button to edit its settings."], GUI.Fonts.size_header)
    placeholder:SetPoint("CENTER", contentScroll, "CENTER", 0, 0)
    placeholder:SetTextColor(unpack(GUI.Colors.disabled))
    placeholder:SetWidth(560)
    placeholder:SetJustifyH("CENTER")
    placeholder:SetWordWrap(true)

    self.rightPanel = right
    self.contentScroll = contentScroll
    self.contentChild = contentChild
    self.placeholder = placeholder
    self.LayoutRightPanel = layoutContent
end

function CF:BuildTabs(eleOrType)
    -- Clear old tab buttons
    if self._tabGroup then
        self._tabGroup.frame:Hide()
        self._tabGroup = nil
    end
    for _, btn in ipairs(self.tabButtons) do
        btn:Hide()
    end
    wipe(self.tabButtons)

    local eleConfig = nil
    if type(eleOrType) == "table" then
        eleConfig = eleOrType
    elseif self.selectedNode and self.selectedNode.eleConfig then
        eleConfig = self.selectedNode.eleConfig
    end
    local tabs = GetTabsForElement(eleConfig)
    if not tabs or #tabs == 0 then
        self.tabBar:Hide()
        if self.LayoutRightPanel then self.LayoutRightPanel() end
        return
    end

    -- 添加菜单打开的是独立创建页，不在可见页签中；重建布局时不能将它重置为设置页。
    local isCreateView = self.selectedTabKey == "create" and eleConfig.type == const.ELEMENT_TYPE.BAR
    if not isCreateView and not HasTab(tabs, self.selectedTabKey) then
        self.selectedTabKey = tabs[1].key
    end

    self.tabBar:Show()
    local barW = self.tabBar:GetWidth()
    if barW < 10 then barW = FRAME_WIDTH - LEFT_WIDTH - 2 end

    self.settingsSelectionName:SetText(E:GetDisplayName(eleConfig))
    local nameWidth = math_min(self.settingsSelectionName:GetStringWidth(), barW * 0.35)
    self.settingsSelectionName:SetWidth(nameWidth)
    local tabOffset = nameWidth + 32
    local tg = GUI:CreateTabGroup(self.tabBar, tabs, {
        width = barW - tabOffset,
        height = TAB_HEIGHT,
        selected = self.selectedTabKey,
        onClick = function(key) CF:SelectTab(key) end,
    })
    tg.frame:SetPoint("LEFT", self.tabBar, "LEFT", tabOffset, 0)
    self._tabGroup = tg
    self.tabButtons = tg.buttons
    if self.LayoutRightPanel then self.LayoutRightPanel() end
end

function CF:SelectTab(tabKey)
    self.selectedTabKey = tabKey
    self:RefreshPreview()

    -- Update tab button visuals
    if self._tabGroup then
        self._tabGroup.Select(tabKey)
    end

    -- Hide placeholder
    if self.placeholder then self.placeholder:Hide() end

    -- Clear content
    self:ClearContent()

    -- Render content for selected tab
    if self.selectedNode then
        self:RenderTab(tabKey, self.selectedNode.eleConfig, self.selectedNode.topEleConfig)
    end
end

-- 按配置对象重新定位节点，避免排序、复制或复用预览框体后跳转到旧索引。
function CF:SelectPreviewElement(config)
    local bars = addon.db and addon.db.profile and addon.db.profile.elements or {}
    for barIndex, bar in ipairs(bars) do
        local target
        if bar == config then
            target = { eleConfig = bar, topEleConfig = bar, barIndex = barIndex }
        else
            for childIndex, child in ipairs(bar.elements or {}) do
                if child == config then
                    target = { eleConfig = child, topEleConfig = bar, barIndex = barIndex, childIndex = childIndex }
                    break
                end
            end
        end
        if target then
            self.expandedBars[barIndex] = true
            -- 中文注释：按钮栏已无内容页，选中按钮栏时默认进入外观；子元素仍进入内容页。
            self.selectedTabKey = target.eleConfig.type == const.ELEMENT_TYPE.BAR and "appearance" or "settings"
            self:SelectNode(target)
            self:BuildTree()
            return
        end
    end
end

-- 从配置绘制静态示意；点击仅导航，不运行回调、宏、脚本或冷却 API。
function CF:RefreshPreview()
    if not self.previewPanel then return end
    local visible = self.selectedNode and not self.isImportView
    self.previewPanel:SetShown(visible and true or false)
    if self.LayoutRightPanel then self.LayoutRightPanel() end
    if visible then
        -- 卡片边框与当前选择同步，不依赖点击入口来源。
        local node = self.selectedNode
        local bar = node.topEleConfig or node.eleConfig
        -- 与展示方式卡片一致：整栏选中高亮边框，子按钮选中恢复普通边框。
        GUI:StyleControl(self.previewCard)
        self.previewCard:SetBackdropBorderColor(unpack(node.eleConfig == bar and GUI.Colors.border_highlight or GUI.Colors.border))
        self:RenderPreviewGroup()
        self:UpdatePreviewAddPanel(self.selectedNode.topEleConfig or self.selectedNode.eleConfig)
    end
end

function CF:ClearContent()
    if not self.contentChild then return end
    -- Hide all child frames
    for _, child in ipairs({self.contentChild:GetChildren()}) do
        child:Hide()
    end
    -- Hide all regions (font strings, textures)
    for _, region in ipairs({self.contentChild:GetRegions()}) do
        region:Hide()
    end
    self.contentChild:SetHeight(1)
    if self.contentScroll and self.contentScroll.ScrollToTop then
        self.contentScroll:ScrollToTop()
    end
end

-------------------------------------------------------------------------------
-- Tab Content Rendering
-------------------------------------------------------------------------------

-- Helper: layout widgets vertically, returns next yOffset
local settingsRowIndex = 0

-- 为每组设置项绘制克制的交替底色和分隔线。
local function CreateSettingsRow(parent, xOff, yOff, width, height)
    settingsRowIndex = settingsRowIndex + 1
    local bg = parent:CreateTexture(nil, "BACKGROUND", nil, -5)
    bg:SetTexture("Interface\\Buttons\\WHITE8x8")
    -- 背景左侧与展示方式卡片对齐，右侧延伸至内容区边缘，与上方添加输入框保持一致。
    local backgroundX = math_max(xOff, PADDING + 4)
    bg:SetPoint("TOPLEFT", parent, "TOPLEFT", backgroundX, yOff + 4)
    bg:SetSize(math_max(1, parent:GetWidth() - backgroundX), height + 8)
    bg:SetColorTexture(unpack(settingsRowIndex % 2 == 0 and GUI.Colors.rowEven or GUI.Colors.rowOdd))


end

local function LayoutWidget(widget, parent, yOff, xOff)
    xOff = xOff or PADDING + 10
    local rowX = xOff - 10
    local rowWidth = parent:GetWidth() - rowX - 18
    -- 单项行占用完整内容宽度；是否双列由调用处显式选择 LayoutRow，避免窗口尺寸改变布局语义。
    if widget.LayoutAsRow then widget:LayoutAsRow(rowWidth - 16) end
    local height = math_max(32, widget:GetHeight())
    -- 设置项恢复原有交替底色。
    CreateSettingsRow(parent, rowX, yOff, rowWidth, height)
    widget:SetPoint("TOPLEFT", parent, "TOPLEFT", rowX + 8, yOff)
    return yOff - height - 12
end

-- Helper: layout multiple widgets on the same row, returns next yOffset
local function LayoutRow(widgets, parent, yOff, xOff, gap, options)
    xOff = xOff or PADDING + 10
    gap = gap or 16
    local rowX = xOff - 10
    local rowWidth = parent:GetWidth() - rowX - 18
    -- 与单控件行保持左右各 8 的留白，避免组合行超出设置底纹。
    local targetWidth = (rowWidth - 16 - gap * (#widgets - 1)) / #widgets
    local maxH = 0
    local curX = rowX + 8
    local widths = {}
    -- 规则组合行让首个带标签控件伸展，后续控件保留固定宽度，整组贴齐单控件行右边缘。
    if options and options.rightGroup then
        local fixedWidth = 0
        for i = 2, #widgets do
            fixedWidth = fixedWidth + widgets[i]:GetWidth()
        end
        targetWidth = rowWidth - 16 - 12 - fixedWidth - gap * (#widgets - 1)
    end
    for _, w in ipairs(widgets) do
        if w.LayoutAsRow then
            w:LayoutAsRow(targetWidth)
            widths[#widths + 1] = targetWidth
        else
            widths[#widths + 1] = w:GetWidth()
        end
        maxH = math_max(maxH, w:GetHeight())
    end
    for i, w in ipairs(widgets) do
        -- 先计算整行高度再居中定位，修复开关和下拉框高度不同造成的上下错位。
        w:ClearAllPoints()
        w:SetPoint("TOPLEFT", parent, "TOPLEFT", curX, yOff - (maxH - w:GetHeight()) / 2)
        curX = curX + widths[i] + gap
    end
    CreateSettingsRow(parent, rowX, yOff, rowWidth, maxH)
    return yOff - maxH - 12
end

-- Helper: create a section divider
local function SectionDivider(parent, label, yOff, width)
    -- 章节仅保留文字标题，以间距建立层级，不再绘制长线和菱形装饰。
    local d = GUI:CreateText(parent, label, GUI.Fonts.size_header)
    d:SetPoint("TOPLEFT", parent, "TOPLEFT", PADDING + 4, yOff - 2)
    return yOff - 36
end

-- 通用继承行：左侧为设置名，右侧为“跟随按钮栏 | 自定义”分段控件；跟随时在分段控件左侧显示继承到的结果。
---@param opts {label:string, isInherit:boolean, summary:string|nil, help:string|nil, onChange:fun(isInherit:boolean)}
local function CreateInheritRow(parent, opts)
    local row = CreateFrame("Frame", nil, parent)
    row:SetHeight(34)
    local label = GUI:CreateText(row, opts.label, GUI.Fonts.size_normal)
    label:SetTextColor(unpack(GUI.Colors.text))
    label:SetPoint("LEFT", 12, 0)
    if opts.help then
        row.helpBtn = GUI:CreateHelpButton(row, label, opts.help)
    end

    local choices = {
        {inherit = true, text = L["Follow Button Bar"]},
        {inherit = false, text = L["Custom"]},
    }
    local segments = {}
    for index, choice in ipairs(choices) do
        local segment = CreateFrame("Button", nil, row, "BackdropTemplate")
        segment:SetSize(96, 24)
        local selected = choice.inherit == opts.isInherit
        GUI:StyleControl(segment, selected and GUI.Colors.accent or GUI.Colors.button)
        local text = GUI:CreateText(segment, choice.text, GUI.Fonts.size_normal)
        text:SetPoint("CENTER")
        text:SetTextColor(unpack(selected and GUI.Colors.text_highlight or GUI.Colors.text))
        segment:SetScript("OnClick", function()
            if choice.inherit ~= opts.isInherit then opts.onChange(choice.inherit) end
        end)
        segments[index] = segment
    end
    segments[2]:SetPoint("RIGHT", row, "RIGHT", -12, 0)
    segments[1]:SetPoint("RIGHT", segments[2], "LEFT", 0, 0)

    if opts.isInherit and opts.summary then
        local summary = GUI:CreateText(row, opts.summary, GUI.Fonts.size_normal)
        summary:SetTextColor(unpack(GUI.Colors.disabled))
        summary:SetPoint("RIGHT", segments[1], "LEFT", -12, 0)
        summary:SetJustifyH("RIGHT")
        summary:SetWordWrap(false)
    end

    row.LayoutAsRow = function(_, width) row:SetSize(width, 34) end
    return row
end

-- 通用下拉设置行：左侧设置名（可带帮助），右侧单个下拉框；locked 时置灰并通过 tooltip 说明原因。
---@param opts {label:string, help:string|nil, options:table, get:fun():any, set:fun(value:any), lockedReason:string|nil}
local function CreateSelectRow(parent, opts)
    local dropdown = GUI:CreateDropdown(parent, {
        width = 160,
        options = opts.options,
        get = opts.get,
        set = opts.set,
    })
    local row = GUI:VGroup(parent, opts.label, dropdown, opts.lockedReason or opts.help, {controlWidth = 160, controlAlign = "RIGHT"})
    if opts.lockedReason and row.dropdown then
        local button = row.dropdown
        button:Disable()
        for _, region in ipairs({button:GetRegions()}) do
            if region.SetTextColor then region:SetTextColor(unpack(GUI.Colors.disabled)) end
        end
        button:SetScript("OnEnter", function(btn)
            GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
            GameTooltip:ClearLines()
            GameTooltip:AddLine(opts.lockedReason, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        button:SetScript("OnLeave", function(btn)
            if GameTooltip:IsOwned(btn) then GameTooltip:Hide() end
        end)
    end
    return row
end

-- Helper: create a form row with label + widget
local function FormRow(parent, label, widgetFunc, yOff, contentWidth)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(contentWidth or 600, 28)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", PADDING, yOff)

    local lbl = GUI:CreateText(row, label, GUI.Fonts.size_normal)
    lbl:SetPoint("LEFT", 0, 0)
    lbl:SetWidth(130)
    lbl:SetJustifyH("RIGHT")
    lbl:SetTextColor(unpack(GUI.Colors.text))

    local widget = widgetFunc(row)
    widget:SetPoint("LEFT", lbl, "RIGHT", 10, 0)

    return row, yOff - 34
end

function CF:RenderTab(tabKey, eleConfig, topEleConfig)
    local parent = self.contentChild
    -- 限制阅读宽度，避免大窗口下标签与控件相距过远。
    local contentW = math_min(900, self.contentScroll:GetWidth() - 30)
    parent:SetWidth(contentW)
    settingsRowIndex = 0

    if tabKey == "settings" then
        self:RenderElementSettings(parent, eleConfig, topEleConfig, contentW)
    elseif tabKey == "builtin" then
        self:RenderBuiltinSettings(parent, eleConfig, topEleConfig)
    elseif tabKey == "display" then
        -- 显示规则页只处理加载和状态规则，不再混入外观控件。
        self:RenderDisplay(parent, eleConfig, topEleConfig, contentW)
    elseif tabKey == "appearance" then
        -- 外观由可复用子面板顺序组合，统一管理各区块高度。
        local height = 0
        local function AppendPanel(render)
            local panel = CreateFrame("Frame", nil, parent)
            panel:SetWidth(contentW)
            -- 相邻面板各自带上下留白，叠放时抵消，避免两组设置行之间出现多余空隙。
            local top = height > 0 and (height - 2 * PADDING) or 0
            panel:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -top)
            render(panel)
            height = top + panel:GetHeight()
        end
        if eleConfig.type == const.ELEMENT_TYPE.BAR then
            AppendPanel(function(panel) self:RenderBarAppearance(panel, eleConfig, contentW) end)
        else
            AppendPanel(function(panel) self:RenderChildAppearance(panel, eleConfig, topEleConfig, contentW) end)
        end
        -- 按钮栏的文字默认值属于子按钮设置，移至“按钮设置”页。
        if eleConfig.type ~= const.ELEMENT_TYPE.BAR then
            AppendPanel(function(panel) self:RenderText(panel, eleConfig, topEleConfig, contentW) end)
        end
        parent:SetHeight(height)
    elseif tabKey == "buttons" then
        local height = 0
        local function AppendPanel(render)
            local panel = CreateFrame("Frame", nil, parent)
            panel:SetWidth(contentW)
            panel:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -height)
            render(panel)
            height = height + panel:GetHeight()
        end
        AppendPanel(function(panel) self:RenderBarButtonDefaults(panel, eleConfig, contentW) end)
        AppendPanel(function(panel) self:RenderText(panel, eleConfig, topEleConfig, contentW) end)
        parent:SetHeight(height)
    elseif tabKey == "position" then
        self:RenderBarPosition(parent, eleConfig, contentW)
    elseif tabKey == "text" then
        self:RenderText(parent, eleConfig, topEleConfig, contentW)
    elseif tabKey == "create" then
        self:RenderCreate(parent, eleConfig, contentW)
    elseif tabKey == "bindkey" then
        self:RenderBindkey(parent, eleConfig, contentW)
    elseif tabKey == "event" then
        self:RenderEvent(parent, eleConfig, contentW)
    else
        self:RenderPlaceholder(parent, tabKey)
    end

    -- Refresh scroll after content is rendered
    if self.contentScroll and self.contentScroll.Refresh then
        self.contentScroll:Refresh()
    end
end

-- 根据内置定义统一生成实例专属设置，并刷新对应按钮栏。
function CF:RenderBuiltinSettings(parent, eleConfig, topEleConfig)
    local attr = eleConfig.extraAttr
    local definition = attr and const.BuiltinDefinitionsById[attr.builtinId]
    local yOff = -PADDING
    for _, setting in ipairs(definition.settings) do
        local function GetValue()
            local value = attr.settings and attr.settings[setting.key]
            if value == nil then return setting.default end
            if setting.type == "select" then
                -- 已保存的技能不可用时展示自动回退项，不覆盖用户配置。
                local options = type(setting.options) == "function" and setting.options() or setting.options
                for _, option in ipairs(options) do
                    if option.value == value then return value end
                end
                return setting.default
            end
            return value
        end
        local function SetValue(value)
            attr.settings = attr.settings or {}
            attr.settings[setting.key] = value
            HbFrame:ReloadEframeUI(topEleConfig or eleConfig)
        end
        local widget
        if setting.type == "boolean" then
            widget = GUI:CreateSwitch(parent, {
                label = L[setting.label], help = setting.help and L[setting.help],
                get = GetValue, set = SetValue,
            })
        elseif setting.type == "select" then
            -- 内置选择项复用通用下拉行，选项由对应内置定义提供。
            widget = CreateSelectRow(parent, {
                label = L[setting.label], help = setting.help and L[setting.help],
                options = setting.options, get = GetValue, set = SetValue,
            })
        else
            error("Unsupported built-in setting type: " .. tostring(setting.type))
        end
        yOff = LayoutWidget(widget, parent, yOff)
    end
    parent:SetHeight(math_abs(yOff) + PADDING)
end

-------------------------------------------------------------------------------
-- Builtin Appearance
-------------------------------------------------------------------------------

-- 子按钮和按钮栏复用同一方向选择组件。
local function CreateFlyoutDirection(parent, eleConfig, root, isRoot)
    local directionOptions = {
        {value = "AUTO", text = L["Automatic"]},
        {value = const.BUILTIN_FLYOUT_DIRECTION.UP, text = L["Up"]},
        {value = const.BUILTIN_FLYOUT_DIRECTION.DOWN, text = L["Down"]},
        {value = const.BUILTIN_FLYOUT_DIRECTION.LEFT, text = L["Left"]},
        {value = const.BUILTIN_FLYOUT_DIRECTION.RIGHT, text = L["Right"]},
    }
    local directionDD = GUI:CreateDropdown(parent, {
        width = 160,
        options = directionOptions,
        get = function()
            if isRoot then return eleConfig.childFlyoutDirection or "AUTO" end
            return eleConfig.builtinFlyout and eleConfig.builtinFlyout.direction or "AUTO"
        end,
        set = function(value)
            if isRoot then
                eleConfig.childFlyoutDirection = value ~= "AUTO" and value or nil
            else
                eleConfig.builtinFlyout = eleConfig.builtinFlyout or {}
                eleConfig.builtinFlyout.direction = value
            end
            HbFrame:ReloadEframeUI(root or eleConfig)
        end,
    })
    return GUI:VGroup(parent, isRoot and L["Flyout Direction"] or L["Direction"], directionDD, nil, {
        controlWidth = 160,
        controlAlign = "RIGHT",
    })
end

-- 子按钮按设置项分别继承按钮栏，切换时不清除自定义值。
function CF:RenderChildAppearance(parent, eleConfig, topEleConfig, contentW)
    local yOff = -PADDING
    local function Refresh()
        HbFrame:ReloadEframeUI(topEleConfig)
        self:SelectTab(self.selectedTabKey)
    end
    if eleConfig.type == const.ELEMENT_TYPE.BUILTIN then
        local settings = eleConfig.builtinFlyout
        local followsBar = not settings or settings.inherit == true or settings.direction == nil
        local directionNames = {
            UP = L["Up"], DOWN = L["Down"], LEFT = L["Left"], RIGHT = L["Right"],
        }
        yOff = LayoutWidget(CreateInheritRow(parent, {
            label = L["Flyout Direction"],
            isInherit = followsBar,
            summary = directionNames[topEleConfig.childFlyoutDirection] or L["Automatic"],
            onChange = function(inherit)
                eleConfig.builtinFlyout = eleConfig.builtinFlyout or {}
                eleConfig.builtinFlyout.inherit = inherit or nil
                if not inherit and eleConfig.builtinFlyout.direction == nil then
                    eleConfig.builtinFlyout.direction = topEleConfig.childFlyoutDirection or "AUTO"
                end
                Refresh()
            end,
        }), parent, yOff)
        if not followsBar then
            yOff = LayoutWidget(CreateFlyoutDirection(parent, eleConfig, topEleConfig, false), parent, yOff)
        end
    end
    local followsQuality = eleConfig.qualityBorderInherit == true or eleConfig.qualityBorderOverride == nil
    yOff = LayoutWidget(CreateInheritRow(parent, {
        label = L["Quality Border"],
        isInherit = followsQuality,
        summary = topEleConfig.isShowQualityBorder and L["Yes"] or L["No"],
        onChange = function(inherit)
            eleConfig.qualityBorderInherit = inherit or nil
            if not inherit and eleConfig.qualityBorderOverride == nil then
                eleConfig.qualityBorderOverride = topEleConfig.isShowQualityBorder == true
            end
            Refresh()
        end,
    }), parent, yOff)
    if not followsQuality then
        local quality = GUI:CreateSwitch(parent, {
            label = L["Show Item Quality Color"],
            get = function() return eleConfig.qualityBorderOverride == true end,
            set = function(v)
                eleConfig.qualityBorderOverride = v
                HbFrame:ReloadEframeUI(topEleConfig)
            end,
        })
        yOff = LayoutWidget(quality, parent, yOff)
    end
    parent:SetHeight(math_abs(yOff) + PADDING)
end
-------------------------------------------------------------------------------
-- Bar Appearance
-------------------------------------------------------------------------------

-- 按钮栏外观独立承载尺寸、排列、边框和位置设置。
function CF:RenderBarAppearance(parent, eleConfig, contentW)
    local yOff = -PADDING
    yOff = SectionDivider(parent, L["Bar Display Mode"], yOff, contentW)
    local modes = addon:GetModule("DisplayModePreview"):Create(parent, eleConfig.displayMode, function(value)
        -- 展示方式切换后重建标签页以刷新卡片选中状态。
        eleConfig.displayMode = value
        HbFrame:ReloadEframeUI(eleConfig)
        CF:BuildTabs(eleConfig)
        CF:SelectTab("appearance")
    end)
    modes:SetPoint("TOPLEFT", parent, "TOPLEFT", PADDING + 4, yOff)
    yOff = yOff - modes:GetHeight() - 12

    -- Growth direction
    local growthOpts = {}
    for k, v in pairs(const.GrowthOptions) do
        tinsert(growthOpts, { value = k, text = v })
    end
    local growthDD = GUI:CreateDropdown(parent, {
        width = 160,
        options = growthOpts,
        get = function() return eleConfig.elesGrowth end,
        set = function(v)
            eleConfig.elesGrowth = v
            HbFrame:ReloadEframeUI(eleConfig)
        end,
    })
    growthDD = GUI:VGroup(parent, L["Direction of elements growth"], growthDD, nil, {
        controlWidth = 160,
        controlAlign = "RIGHT",
    })
    -- 生长方向适合独占一行，短下拉框在该行内保持右对齐。
    yOff = LayoutWidget(growthDD, parent, yOff, PADDING + 10)

    -- Icon size (same row)
    local iconWSlider = GUI:CreateSlider(parent, {
        label = L["Icon Width"],
        min = 24, max = 128, step = 1,
        get = function() return eleConfig.iconWidth or addon.G.iconWidth or 32 end,
        set = function(v)
            eleConfig.iconWidth = v
            HbFrame:ReloadEframeUI(eleConfig)
        end,
    })

    local iconHSlider = GUI:CreateSlider(parent, {
        label = L["Icon Height"],
        min = 24, max = 128, step = 1,
        get = function() return eleConfig.iconHeight or addon.G.iconHeight or 32 end,
        set = function(v)
            eleConfig.iconHeight = v
            HbFrame:ReloadEframeUI(eleConfig)
        end,
    })
    yOff = LayoutRow({iconWSlider, iconHSlider}, parent, yOff, PADDING + 10)

    parent:SetHeight(math_abs(yOff) + PADDING)
end

-- 按钮栏下的子按钮默认设置独立成页，与按钮栏自身外观区分。
function CF:RenderBarButtonDefaults(parent, eleConfig, contentW)
    local yOff = -PADDING
    yOff = LayoutWidget(CreateFlyoutDirection(parent, eleConfig, eleConfig, true), parent, yOff)
    local qualitySwitch = GUI:CreateSwitch(parent, {
        label = L["Show Item Quality Color"],
        get = function() return eleConfig.isShowQualityBorder end,
        set = function(v)
            eleConfig.isShowQualityBorder = v
            HbFrame:ReloadEframeUI(eleConfig)
        end,
    })
    yOff = LayoutWidget(qualitySwitch, parent, yOff)
    parent:SetHeight(math_abs(yOff) + PADDING)
end

-------------------------------------------------------------------------------
-- Bar Position
-------------------------------------------------------------------------------

-- 按钮栏位置页集中处理依附框体、锚点和偏移，修改后立即刷新玩家看到的位置。
function CF:RenderBarPosition(parent, eleConfig, contentW)
    local yOff = -PADDING

    -- Attach frame (input + preset dropdown on same row)
    local afInput = GUI:CreateInput(parent, {
        get = function() return eleConfig.attachFrame or "UIParent" end,
        set = function(v)
            eleConfig.attachFrame = (v ~= "" and v) or "UIParent"
            -- 依附框体修改时立即更新挂载目标与窗口锚点。
            HbFrame:UpdateEframeWindow(eleConfig)
        end,
    })
    afInput = GUI:VGroup(parent, L["AttachFrame"], afInput)

    local afOpts = {}
    for k, v in pairs(const.AttachFrameOptions) do
        tinsert(afOpts, { value = k, text = v })
    end
    local afDD = GUI:CreateDropdown(parent, {
        options = afOpts,
        get = function() return eleConfig.attachFrame end,
        set = function(v)
            eleConfig.attachFrame = v
            afInput:SetValue(v)
            -- 依附框体预设切换时立即更新挂载目标与窗口锚点。
            HbFrame:UpdateEframeWindow(eleConfig)
        end,
    })
    afDD = GUI:VGroup(parent, L["Preset"], afDD)
    yOff = LayoutRow({afInput, afDD}, parent, yOff, PADDING + 10)

    -- Anchor pos (same row)
    local apOpts = {}
    for k, v in pairs(const.AnchorPosOptions) do
        tinsert(apOpts, { value = k, text = v })
    end
    local anchorDD = GUI:CreateDropdown(parent, {
        options = apOpts,
        get = function() return eleConfig.anchorPos end,
        set = function(v)
            eleConfig.anchorPos = v
            -- 元素锚点修改时直接刷新窗口定位，避免等待整 UI 重载。
            HbFrame:UpdateEframeWindow(eleConfig)
        end,
    })
    anchorDD = GUI:VGroup(parent, L["Element Anchor Position"], anchorDD)

    local afapDD = GUI:CreateDropdown(parent, {
        options = apOpts,
        get = function() return eleConfig.attachFrameAnchorPos end,
        set = function(v)
            eleConfig.attachFrameAnchorPos = v
            -- 依附框体锚点修改时直接刷新窗口定位，确保立即生效。
            HbFrame:UpdateEframeWindow(eleConfig)
        end,
    })
    afapDD = GUI:VGroup(parent, L["AttachFrame Anchor Position"], afapDD)
    yOff = LayoutRow({anchorDD, afapDD}, parent, yOff, PADDING + 10)

    -- X / Y offset (same row)
    local screenW = math_floor(GetScreenWidth())
    local screenH = math_floor(GetScreenHeight())
    local posXSlider = GUI:CreateSlider(parent, {
        label = L["Relative X-Offset"],
        min = -screenW, max = screenW, step = 1,
        get = function() return eleConfig.posX or 0 end,
        set = function(v)
            eleConfig.posX = v
            -- 位置拖动时只更新窗口锚点，确保 slider 拖动过程立即可见。
            HbFrame:UpdateEframeWindow(eleConfig)
        end,
    })

    local posYSlider = GUI:CreateSlider(parent, {
        label = L["Relative Y-Offset"],
        min = -screenH, max = screenH, step = 1,
        get = function() return eleConfig.posY or 0 end,
        set = function(v)
            eleConfig.posY = v
            -- 位置拖动时只更新窗口锚点，确保 slider 拖动过程立即可见。
            HbFrame:UpdateEframeWindow(eleConfig)
        end,
    })
    yOff = LayoutRow({posXSlider, posYSlider}, parent, yOff, PADDING + 10)

    parent:SetHeight(math_abs(yOff) + PADDING)
end

-------------------------------------------------------------------------------
-- Element Settings Tab (ITEM / ITEM_GROUP / SCRIPT / MACRO)
-------------------------------------------------------------------------------



function CF:RenderElementSettings(parent, eleConfig, topEleConfig, contentW)
    EnsureModules()
    local yOff = -PADDING
    local nodeInfo = self.selectedNode

    if eleConfig.type == const.ELEMENT_TYPE.ITEM then
        -- ============== ITEM: NO title, NO icon. Only itemType + itemVal =============

        -- Item Type
        local itOpts = {}
        for k, v in pairs(const.ItemTypeOptions) do
            tinsert(itOpts, { value = k, text = v })
        end

        -- Edit state management (mirrors GetEditItemState from Config.lua)
        if not CF._editItemStates then CF._editItemStates = setmetatable({}, { __mode = "k" }) end
        local state = CF._editItemStates[eleConfig]
        if not state then
            local view = BuildItemDisplayView(eleConfig.extraAttr)
            state = {
                itemType = eleConfig.extraAttr and eleConfig.extraAttr.type or const.ITEM_TYPE.ITEM,
                itemVal = view.text,
            }
            CF._editItemStates[eleConfig] = state
        end

        local itemTypeDD = GUI:CreateDropdown(parent, {
            options = itOpts,
            get = function() return state.itemType end,
            set = function(v) state.itemType = v end,
        })
        itemTypeDD = GUI:VGroup(parent, L["Item Type"], itemTypeDD)

        -- Item value (shows icon+name+quality markup as display text, same row as itemType)
        local itemValInput = GUI:CreateInput(parent, {
            get = function() return state.itemVal or "" end,
            set = function(v)
                state.itemVal = v
                -- Async verify item
                local itemType = state.itemType or const.ITEM_TYPE.ITEM
                local r = Config.VerifyItemAttr(itemType, v)
                if r:is_ok() then
                    local newAttr = r:unwrap()
                    eleConfig.extraAttr = U.Table.DeepCopyDict(newAttr)
                    local view = BuildItemDisplayView(eleConfig.extraAttr)
                    state.itemVal = view.text
                    HbFrame:ReloadEframeUI(topEleConfig)
                    self:BuildTree()
                    self:SelectTab(self.selectedTabKey)
                else
                    -- Retry async for ITEM/EQUIPMENT/TOY
                    if itemType == const.ITEM_TYPE.ITEM or itemType == const.ITEM_TYPE.EQUIPMENT or itemType == const.ITEM_TYPE.TOY then
                        local attempts = 0
                        local function retryVerify()
                            attempts = attempts + 1
                            local r2 = Config.VerifyItemAttr(itemType, v)
                            if r2:is_ok() then
                                local newAttr2 = r2:unwrap()
                                eleConfig.extraAttr = U.Table.DeepCopyDict(newAttr2)
                                local view2 = BuildItemDisplayView(eleConfig.extraAttr)
                                state.itemVal = view2.text
                                HbFrame:ReloadEframeUI(topEleConfig)
                                self:BuildTree()
                                self:SelectTab(self.selectedTabKey)
                            elseif attempts < 8 then
                                C_Timer.After(0.2, retryVerify)
                            else
                                Config.ShowErrorDialog(L["Invalid item input, please check and re-enter."])
                            end
                        end
                        C_Timer.After(0.2, retryVerify)
                    else
                        Config.ShowErrorDialog(r:unwrap_err())
                    end
                end
            end,
        })
        -- 物品编辑框接受背包物品和技能书技能，自动切换类型并提交修改。
        itemValInput.editbox:SetScript("OnReceiveDrag", function()
            self:ReceiveCursorContent(topEleConfig, nil, eleConfig)
        end)
        itemValInput = GUI:VGroup(parent, L["Item name or item id"], itemValInput)
        yOff = LayoutRow({itemTypeDD, itemValInput}, parent, yOff, PADDING + 10)

    elseif eleConfig.type == const.ELEMENT_TYPE.ITEM_GROUP then
        -- ============== ITEM_GROUP: title, icon, mode, child item management =============
        yOff = SectionDivider(parent, L["Basic"], yOff, contentW - 20)

        -- Title + Icon (same row)
        local titleInput = GUI:CreateInput(parent, {
            get = function() return eleConfig.title or "" end,
            set = function(v) eleConfig.title = v; self:BuildTree() end,
        })
        titleInput = GUI:VGroup(parent, L["Title"], titleInput)

        local iconInput = GUI:CreateIconInput(parent, {
            defaultIcon = DEFAULT_ICON,
            ---@diagnostic disable-next-line: return-type-mismatch
            get = function() return (eleConfig.icon) end,
            set = function(v)
                eleConfig.icon = v
                self:BuildTree()
            end,
        })
        iconInput = GUI:VGroup(parent, L["Element Icon ID or Path"], iconInput)
        yOff = LayoutRow({titleInput, iconInput}, parent, yOff, PADDING + 10)

        -- Mode
        local modeOpts = {}
        for k, v in pairs(const.ItemsGroupModeOptions) do
            tinsert(modeOpts, { value = k, text = v })
        end
        local modeDD = GUI:CreateDropdown(parent, {
            width = 250,
            options = modeOpts,
            get = function() return eleConfig.extraAttr and eleConfig.extraAttr.mode end,
            set = function(v)
                if eleConfig.extraAttr then
                    eleConfig.extraAttr.mode = v
                    HbFrame:ReloadEframeUI(topEleConfig)
                end
            end,
        })
        modeDD = GUI:VGroup(parent, L["Mode"], modeDD)
        yOff = LayoutWidget(modeDD, parent, yOff, PADDING + 10)

        -- Add child item section
        yOff = SectionDivider(parent, L["Item"], yOff, contentW - 20)

        -- Item type for adding
        if not CF._igAddState then CF._igAddState = {} end
        if not CF._igAddState[eleConfig] then CF._igAddState[eleConfig] = { itemType = const.ITEM_TYPE.ITEM } end
        local addState = CF._igAddState[eleConfig]

        local itOpts = {}
        for k, v in pairs(const.ItemTypeOptions) do
            tinsert(itOpts, { value = k, text = v })
        end
        local addTypeDD = GUI:CreateDropdown(parent, {
            options = itOpts,
            get = function() return addState.itemType end,
            set = function(v) addState.itemType = v end,
        })
        addTypeDD = GUI:VGroup(parent, L["Item Type"], addTypeDD)
        yOff = LayoutWidget(addTypeDD, parent, yOff, PADDING + 10)

        -- Item value input (adding child item)
        local addValInput = GUI:CreateInput(parent, {
            get = function() return addState.itemVal or "" end,
            set = function(v)
                addState.itemVal = v
                local itemType = addState.itemType or const.ITEM_TYPE.ITEM
                local r = Config.VerifyItemAttr(itemType, v)
                if r:is_ok() then
                    local newElement = E:New(
                        nil,
                        const.ELEMENT_TYPE.ITEM)
                    local item = E:ToItem(newElement)
                    item.extraAttr = U.Table.DeepCopyDict(r:unwrap())
                    tinsert(eleConfig.elements, item)
                    HbFrame:ReloadEframeUI(topEleConfig)
                    if eleConfig.extraAttr then
                        eleConfig.extraAttr.configSelectedItemIndex = #eleConfig.elements
                    end
                    addState.itemVal = nil
                    self:SelectTab(self.selectedTabKey)
                else
                    -- Retry async
                    if itemType == const.ITEM_TYPE.ITEM or itemType == const.ITEM_TYPE.EQUIPMENT or itemType == const.ITEM_TYPE.TOY then
                        local attempts = 0
                        local function retryVerify()
                            attempts = attempts + 1
                            local r2 = Config.VerifyItemAttr(itemType, v)
                            if r2:is_ok() then
                                local newElement = E:New(
                                    nil,
                                    const.ELEMENT_TYPE.ITEM)
                                local item = E:ToItem(newElement)
                                item.extraAttr = U.Table.DeepCopyDict(r2:unwrap())
                                tinsert(eleConfig.elements, item)
                                HbFrame:ReloadEframeUI(topEleConfig)
                                if eleConfig.extraAttr then
                                    eleConfig.extraAttr.configSelectedItemIndex = #eleConfig.elements
                                end
                                addState.itemVal = nil
                                self:SelectTab(self.selectedTabKey)
                            elseif attempts < 8 then
                                C_Timer.After(0.2, retryVerify)
                            else
                                Config.ShowErrorDialog(L["Invalid item input, please check and re-enter."])
                            end
                        end
                        C_Timer.After(0.2, retryVerify)
                    else
                        Config.ShowErrorDialog(r:unwrap_err())
                    end
                end
            end,
        })
        addValInput = GUI:VGroup(parent, L["Item name or item id"], addValInput)
        yOff = LayoutWidget(addValInput, parent, yOff, PADDING + 10)
        if eleConfig.elements and #eleConfig.elements > 0 then
            local childOpts = {}
            for ci, child in ipairs(eleConfig.elements) do
                local childItem = E:ToItem(child)
                local view = BuildItemDisplayView(childItem.extraAttr)
                tinsert(childOpts, { value = ci, text = view.text ~= "" and view.text or (L["Item"] .. " " .. ci) })
            end
            if not eleConfig.extraAttr then eleConfig.extraAttr = {} end
            if not eleConfig.extraAttr.configSelectedItemIndex then
                eleConfig.extraAttr.configSelectedItemIndex = 1
            end

            local selectDD = GUI:CreateDropdown(parent, {
                width = 250,
                options = childOpts,
                get = function() return eleConfig.extraAttr.configSelectedItemIndex end,
                set = function(v) eleConfig.extraAttr.configSelectedItemIndex = v end,
            })
            selectDD = GUI:VGroup(parent, L["Select Item"], selectDD)
            yOff = LayoutWidget(selectDD, parent, yOff, PADDING + 10)

            -- Child item actions (delete, moveUp, moveDown)
            local cBtnW = 90
            local cGap = 8
            local delChildBtn = GUI:CreateButton(parent, L["Delete"], cBtnW, 26)
            delChildBtn:SetPoint("TOPLEFT", parent, "TOPLEFT", PADDING + 10, yOff)
            delChildBtn:SetScript("OnClick", function()
                local idx = eleConfig.extraAttr.configSelectedItemIndex
                if idx and eleConfig.elements[idx] then
                    table.remove(eleConfig.elements, idx)
                    if idx > #eleConfig.elements then
                        eleConfig.extraAttr.configSelectedItemIndex = math_max(1, #eleConfig.elements)
                    end
                    HbFrame:ReloadEframeUI(topEleConfig)
                    self:SelectTab(self.selectedTabKey)
                end
            end)

            local childUpBtn = GUI:CreateButton(parent, L["Move Up"], cBtnW, 26)
            childUpBtn:SetPoint("LEFT", delChildBtn, "RIGHT", cGap, 0)
            if eleConfig.extraAttr.configSelectedItemIndex <= 1 then childUpBtn:Disable() end
            childUpBtn:SetScript("OnClick", function()
                local idx = eleConfig.extraAttr.configSelectedItemIndex
                if idx > 1 then
                    eleConfig.elements[idx], eleConfig.elements[idx - 1] = eleConfig.elements[idx - 1], eleConfig.elements[idx]
                    eleConfig.extraAttr.configSelectedItemIndex = idx - 1
                    HbFrame:ReloadEframeUI(topEleConfig)
                    self:SelectTab(self.selectedTabKey)
                end
            end)

            local childDownBtn = GUI:CreateButton(parent, L["Move Down"], cBtnW, 26)
            childDownBtn:SetPoint("LEFT", childUpBtn, "RIGHT", cGap, 0)
            if eleConfig.extraAttr.configSelectedItemIndex >= #eleConfig.elements then childDownBtn:Disable() end
            childDownBtn:SetScript("OnClick", function()
                local idx = eleConfig.extraAttr.configSelectedItemIndex
                if idx < #eleConfig.elements then
                    eleConfig.elements[idx], eleConfig.elements[idx + 1] = eleConfig.elements[idx + 1], eleConfig.elements[idx]
                    eleConfig.extraAttr.configSelectedItemIndex = idx + 1
                    HbFrame:ReloadEframeUI(topEleConfig)
                    self:SelectTab(self.selectedTabKey)
                end
            end)
            yOff = yOff - 36
        end

    elseif eleConfig.type == const.ELEMENT_TYPE.MACRO then
        -- ============== MACRO: title, icon, multiline macro content =============

        -- Title + Icon (same row)
        local titleInput = GUI:CreateInput(parent, {
            get = function() return eleConfig.title or "" end,
            set = function(v) eleConfig.title = v; self:BuildTree() end,
        })
        titleInput = GUI:VGroup(parent, L["Title"], titleInput)

        local iconInput = GUI:CreateIconInput(parent, {
            defaultIcon = DEFAULT_ICON,
            ---@diagnostic disable-next-line: return-type-mismatch
            get = function() return (eleConfig.icon) end,
            set = function(v)
                eleConfig.icon = v
                self:BuildTree()
            end,
        })
        iconInput = GUI:VGroup(parent, L["Element Icon ID or Path"], iconInput)
        yOff = LayoutRow({titleInput, iconInput}, parent, yOff, PADDING + 10)

        local macro = E:ToMacro(eleConfig)
        local macroInput = GUI:CreateMultiLineInput(parent, {
            label = L["Macro"], width = contentW - 40, height = 200,
            get = function() return macro.extraAttr and macro.extraAttr.macro or "" end,
            validate = function(val)
                if Macro and Macro.Ast then
                    local macroAstR = Macro:Ast(val)
                    if macroAstR:is_err() then
                        Config.ShowErrorDialog(macroAstR:unwrap_err())
                        return false
                    end
                    addon.G.tmpMacroAst = macroAstR:unwrap()
                end
                return true
            end,
            set = function(v)
                if macro.extraAttr then
                    macro.extraAttr.macro = v
                    if Macro and addon.G.tmpMacroAst then
                        macro.extraAttr.ast = U.Table.DeepCopy(addon.G.tmpMacroAst)
                        local events = Macro:GetEventsFromAst(macro.extraAttr.ast)
                        if events then
                            eleConfig.listenEvents = events
                        end
                    end
                end
                HbFrame:ReloadEframeUI(topEleConfig)
            end,
        })
        yOff = LayoutWidget(macroInput, parent, yOff, PADDING + 10)

    end

    parent:SetHeight(math_abs(yOff) + PADDING)
end

-------------------------------------------------------------------------------
-- Display Tab
-------------------------------------------------------------------------------

function CF:RenderDisplay(parent, eleConfig, topEleConfig, contentW)
    local yOff = -PADDING
    local isRoot = eleConfig.type == const.ELEMENT_TYPE.BAR

    -- 按钮栏的启用开关在左侧列表，子按钮的启用开关在预览按钮上，规则页不再重复提供。

    -- 战斗加载条件：不限制/仅战斗外/仅战斗中三选一（存档值 nil/false/true）。
    -- 按钮栏已设置时，子按钮自身设置无效，下拉框置灰并提示原因。
    local combatOptions = {
        {value = "none", text = L["No Limit"]},
        {value = false, text = L["Load when out of combat"]},
        {value = true, text = L["Load when in combat"]},
    }
    local barLocked = not isRoot and topEleConfig.loadCond and topEleConfig.loadCond.CombatCond ~= nil
    yOff = LayoutWidget(CreateSelectRow(parent, {
        label = L["Combat Load Condition"],
        options = combatOptions,
        lockedReason = barLocked and L["Button Combat Condition Locked"] or nil,
        get = function()
            local value = not barLocked and eleConfig.loadCond and eleConfig.loadCond.CombatCond
            if barLocked or value == nil or not eleConfig.loadCond then return "none" end
            return value
        end,
        set = function(value)
            eleConfig.loadCond = eleConfig.loadCond or {}
            if value == "none" then
                eleConfig.loadCond.CombatCond = nil
            else
                eleConfig.loadCond.CombatCond = value
            end
            HbFrame:ReloadEframeUI(topEleConfig or eleConfig)
        end,
    }), parent, yOff, PADDING + 10)
    -- 职业限制：运行时按数组（职业ID列表）判断；子按钮“跟随按钮栏”即不设置自身职业限制（按钮栏的限制本就对整栏生效）。
    local function ClassListHas(list, classId)
        for i, id in ipairs(list) do
            if id == classId then return i end
        end
    end
    local function ClassSummary()
        local list = topEleConfig and topEleConfig.loadCond and topEleConfig.loadCond.ClassCond
        if not list then return L["All Classes"] end
        local names = {}
        for _, id in ipairs(list) do
            if const.ClassOptions[id] then tinsert(names, const.ClassOptions[id]) end
        end
        return #names > 0 and table.concat(names, "、") or L["All Classes"]
    end
    local hasClassCond = eleConfig.loadCond and eleConfig.loadCond.ClassCond ~= nil
    if isRoot then
        yOff = LayoutWidget(CreateSelectRow(parent, {
            label = L["Class Settings"],
            options = {
                {value = "all", text = L["All Classes"]},
                {value = "custom", text = L["Specified Classes"]},
            },
            get = function() return hasClassCond and "custom" or "all" end,
            set = function(value)
                eleConfig.loadCond = eleConfig.loadCond or {}
                eleConfig.loadCond.ClassCond = value == "custom" and (eleConfig.loadCond.ClassCond or {}) or nil
                self:SelectTab(self.selectedTabKey)
            end,
        }), parent, yOff, PADDING + 10)
    else
        yOff = LayoutWidget(CreateInheritRow(parent, {
            label = L["Class Settings"],
            isInherit = not hasClassCond,
            summary = ClassSummary(),
            onChange = function(inherit)
                eleConfig.loadCond = eleConfig.loadCond or {}
                eleConfig.loadCond.ClassCond = (not inherit) and (eleConfig.loadCond.ClassCond or {}) or nil
                self:SelectTab(self.selectedTabKey)
            end,
        }), parent, yOff)
    end

    if hasClassCond then
        for classId, className in pairs(const.ClassOptions) do
            local cSwitch = GUI:CreateSwitch(parent, {
                label = className,
                get = function()
                    return ClassListHas(eleConfig.loadCond.ClassCond, classId) ~= nil
                end,
                set = function(v)
                    local list = eleConfig.loadCond.ClassCond
                    local index = ClassListHas(list, classId)
                    if v and not index then
                        tinsert(list, classId)
                    elseif not v and index then
                        table.remove(list, index)
                    end
                end,
            })
            yOff = LayoutWidget(cSwitch, parent, yOff, PADDING + 20)
        end
    end
    -- 每条规则可独立继承或自定义为不处理，旧值在切回继承时保留。
    local ruleOptions = {
        {value = "none", text = L["No Action"]},
        {value = "hide", text = L["Hide Button"]},
        {value = "gray", text = L["Desaturate Icon"]},
    }
    for _, entry in ipairs({
        {key = "unlearned", label = "Not Owned", help = "Not Owned Rule Help"},
        {key = "unusable", label = "Not Usable", help = "Not Usable Rule Help"},
    }) do
        local key = entry.key
        local followsBar = not isRoot and ((eleConfig.displayRuleInherit and eleConfig.displayRuleInherit[key] == true)
            or not eleConfig.displayRule or eleConfig.displayRule[key] == nil)
        if not isRoot then
            local rootValue = topEleConfig.displayRule and topEleConfig.displayRule[key] or "none"
            local valueLabel = L["No Action"]
            for _, option in ipairs(ruleOptions) do
                if option.value == rootValue then valueLabel = option.text end
            end
            yOff = LayoutWidget(CreateInheritRow(parent, {
                label = L[entry.label],
                help = L[entry.help],
                isInherit = followsBar,
                summary = valueLabel,
                onChange = function(inherit)
                    eleConfig.displayRuleInherit = eleConfig.displayRuleInherit or {}
                    eleConfig.displayRuleInherit[key] = inherit or nil
                    if not inherit then
                        eleConfig.displayRule = eleConfig.displayRule or {}
                        if eleConfig.displayRule[key] == nil then eleConfig.displayRule[key] = rootValue end
                    end
                    HbFrame:ReloadEframeUI(topEleConfig)
                    self:SelectTab("display")
                end,
            }), parent, yOff)
        end
        if isRoot or not followsBar then
            local rule = GUI:CreateDropdown(parent, {
                width = 160,
                options = ruleOptions,
                get = function() return eleConfig.displayRule and eleConfig.displayRule[key] or "none" end,
                set = function(value)
                    eleConfig.displayRule = eleConfig.displayRule or {}
                    if isRoot and value == "none" then
                        eleConfig.displayRule[key] = nil
                    else
                        eleConfig.displayRule[key] = value
                    end
                    HbFrame:ReloadEframeUI(topEleConfig or eleConfig)
                end,
            })
            rule = GUI:VGroup(parent, isRoot and L[entry.label] or L["Action"], rule,
                isRoot and L[entry.help] or nil, {controlWidth = 160, controlAlign = "RIGHT"})
            yOff = LayoutWidget(rule, parent, yOff)
        end
    end
    parent:SetHeight(math_abs(yOff) + PADDING)
end

-------------------------------------------------------------------------------
-- Text Tab
-------------------------------------------------------------------------------

function CF:RenderText(parent, eleConfig, topEleConfig, contentW)
    EnsureModules()
    local Text = addon:GetModule("Text")
    local yOff = -PADDING
    local isRoot = eleConfig.type == const.ELEMENT_TYPE.BAR
    local updateId = topEleConfig or eleConfig

    -- 快捷键文字和数量/充能文字各自独立继承；数量组同时控制数量开关与位置。
    local function CountShown(config)
        for _, text in ipairs(config.texts or {}) do
            if text.text == "%s" then return true end
        end
        return false
    end
    local function AddInheritance(key, label)
        if isRoot then
            yOff = SectionDivider(parent, label, yOff, contentW)
            return false
        end
        local settings = topEleConfig.overlayText and topEleConfig.overlayText[key] or {}
        local anchor = settings.anchor or (key == "keybind" and "TOPRIGHT" or "BOTTOMRIGHT")
        local position = (const.AnchorPosOptions and const.AnchorPosOptions[anchor]) or anchor
        local shown = key == "keybind" and settings.show ~= false or key == "count" and CountShown(topEleConfig)
        local summary = shown and (L["Shown"] .. " · " .. position) or L["Hidden"]
        yOff = LayoutWidget(CreateInheritRow(parent, {
            label = label,
            isInherit = E:UseRootTextSettings(eleConfig, key),
            summary = summary,
            onChange = function(inherit)
                eleConfig.textInherit = eleConfig.textInherit or {}
                eleConfig.textInherit[key] = inherit
                if key == "count" then eleConfig.textInherit.texts = inherit end
                HbFrame:ReloadEframeUI(updateId)
                self:SelectTab(self.selectedTabKey)
            end,
        }), parent, yOff)
        return E:UseRootTextSettings(eleConfig, key)
    end

    -- 位置下拉与偏移滑条在两类文字间复用，默认值与按钮实际渲染保持一致。
    local anchors = {}
    for _, point in ipairs({"TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "CENTER", "RIGHT", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT"}) do
        anchors[#anchors + 1] = {value=point, text=(const.AnchorPosOptions and const.AnchorPosOptions[point]) or point}
    end
    local function GetSettings(key)
        return eleConfig.overlayText and eleConfig.overlayText[key] or {}
    end
    local function SetSetting(key, field, value)
        eleConfig.overlayText = eleConfig.overlayText or {}
        eleConfig.overlayText[key] = eleConfig.overlayText[key] or {}
        eleConfig.overlayText[key][field] = value
        HbFrame:ReloadEframeUI(updateId)
    end
    local function AddPosition(key, label, defaultAnchor)
        local anchor = GUI:CreateDropdown(parent, {width=140, options=anchors,
            get=function() return GetSettings(key).anchor or defaultAnchor end,
            set=function(v) SetSetting(key, "anchor", v) end})
        anchor = GUI:VGroup(parent, L[label], anchor, nil, {controlWidth = 140, controlAlign = "RIGHT"})
        yOff = LayoutWidget(anchor, parent, yOff, PADDING + 10)
    end

    -- 快捷键文字：显示开关（默认开启）加位置。
    if not AddInheritance("keybind", L["Shortcut Text Settings"]) then
        local showSwitch = GUI:CreateSwitch(parent, {
            label = L["Show Shortcut Text"],
            get = function() return GetSettings("keybind").show ~= false end,
            set = function(v) SetSetting("keybind", "show", v) end,
        })
        yOff = LayoutWidget(showSwitch, parent, yOff, PADDING + 10)
        AddPosition("keybind", "Shortcut Text Position", "TOPRIGHT")
    end

    -- 数量/充能文字：显示开关加位置。
    if not AddInheritance("count", L["Count / Charges Text Settings"]) then
        local function hasTextExpr()
            for _, t in ipairs(eleConfig.texts or {}) do
                if t.text == "%s" then return true end
            end
            return false
        end
        local countSwitch = GUI:CreateSwitch(parent, {
            label = L["Show Count / Charges Text"],
            get = hasTextExpr,
            set = function()
                eleConfig.texts = eleConfig.texts or {}
                for i, t in ipairs(eleConfig.texts) do
                    if t.text == "%s" then
                        table.remove(eleConfig.texts, i)
                        HbFrame:ReloadEframeUI(updateId)
                        self:SelectTab(self.selectedTabKey)
                        return
                    end
                end
                tinsert(eleConfig.texts, Text:New("%s"))
                HbFrame:ReloadEframeUI(updateId)
                self:SelectTab(self.selectedTabKey)
            end,
        })
        yOff = LayoutWidget(countSwitch, parent, yOff, PADDING + 10)
        AddPosition("count", "Count / Charges Position", "BOTTOMRIGHT")
    end

    parent:SetHeight(math_abs(yOff) + PADDING)
end
-------------------------------------------------------------------------------
-- Create Tab (add child elements to BAR) — sub-tab based
-------------------------------------------------------------------------------

CF._createSubTab = "item"
CF._createState = {}

-- 技能和物品共用校验、异步重试与创建流程，调用方负责判断表单是否仍有效。
function CF:SubmitNewItem(bar, sub, value, isCurrent, showError, finish)
    EnsureModules()
    local state = self._createState[sub] or {}
    self._createState[sub] = state
    state.itemVal = value
    state.request = (state.request or 0) + 1
    local request = state.request
    local itemType = sub == "spell" and const.ITEM_TYPE.SPELL or const.ITEM_TYPE.ITEM
    if sub == "spell" then value = tostring(value):match("spell:(%d+)") or value end
    local attempts = 0
    local function Verify()
        if state.request ~= request or not isCurrent() then return end
        local result = Config.VerifyItemAttr(itemType, value)
        if result:is_ok() then
            local item = E:ToItem(E:New(nil, const.ELEMENT_TYPE.ITEM))
            item.extraAttr = U.Table.DeepCopyDict(result:unwrap())
            item.icon = item.extraAttr.icon
            tinsert(bar.elements, item)
            HbFrame:ReloadEframeUI(bar)
            state.itemVal = nil
            finish(item)
        elseif itemType == const.ITEM_TYPE.ITEM then
            attempts = attempts + 1
            if attempts <= 8 then
                C_Timer.After(0.2, Verify)
            else
                showError(L["Invalid item input, please check and re-enter."])
            end
        else
            showError(result:unwrap_err())
        end
    end
    showError(nil)
    Verify()
end

-- 校验宏并返回解析结果，供创建表单共用。
function CF:ValidateNewMacro(title, content)
    EnsureModules()
    if not title or strtrim(title) == "" then
        return false, L["Enter a button title before applying content."]
    end
    if Macro and Macro.Ast then
        local result = Macro:Ast(content)
        if result:is_err() then return false, result:unwrap_err() end
        return true, result:unwrap()
    end
    return true, nil
end

-- 使用已校验的宏内容和解析结果创建按钮。
function CF:CreateNewMacro(bar, title, content, ast)
    local element = E:ToMacro(E:New(Config.GetNewElementTitle(title, bar.elements), const.ELEMENT_TYPE.MACRO))
    element.extraAttr.macro = content
    if ast then
        element.extraAttr.ast = U.Table.DeepCopy(ast)
        local events = Macro:GetEventsFromAst(element.extraAttr.ast)
        if events then element.listenEvents = events end
    end
    tinsert(bar.elements, element)
    HbFrame:ReloadEframeUI(bar)
    return element
end

-- 为四个常驻页签创建可复用表单，切换按钮栏时独立保存未提交内容。
function CF:CreatePreviewAddForms(panel)
    local drafts = setmetatable({}, {__mode="k"})
    panel.inputs, panel.errors, panel.formScrolls = {}, {}, {}

    -- 错误文本可换行并滚动，避免窄窗口或较长的宏错误被截断。
    local function FormContent(key, height)
        local scroll = GUI:CreateScrollFrame(panel.pages[key])
        scroll:SetPoint("TOPLEFT", 0, 0)
        scroll:SetPoint("BOTTOMRIGHT", 0, 0)
        scroll.content:SetHeight(height)
        panel.formScrolls[key] = {scroll=scroll, height=height}
        return scroll.content
    end
    local function Draft()
        local bar = panel.bar
        if not bar then return nil end
        if not drafts[bar] then drafts[bar] = {} end
        return drafts[bar]
    end
    local function ErrorText(key, message)
        local text = panel.errors[key]
        text:SetText(message or "")
        local form = panel.formScrolls[key]
        form.scroll.content:SetHeight(form.height + (message and text:GetStringHeight() or 0))
        form.scroll:Refresh()
    end
    local function Track(input, field)
        input.editbox:HookScript("OnTextChanged", function(editbox)
            if panel.settingValues then return end
            local draft = Draft()
            if draft then draft[field] = editbox:GetText() end
            if field == "item" or field == "spell" then
                local state = CF._createState[field]
                if state then state.request = (state.request or 0) + 1 end
            end
            local errorKey = field == "macroTitle" and "macro" or field
            if panel.errors[errorKey] then ErrorText(errorKey, nil) end
        end)
    end
    for _, key in ipairs({"item", "spell"}) do
        local page = FormContent(key, 60)
        local label = GUI:CreateText(page, key == "spell" and L["Spell name or spell id"] or L["Item name or item id"], GUI.Fonts.size_normal)
        label:SetPoint("TOPLEFT", 0, -4)
        local input
        input = GUI:CreateInput(page, {width=PREVIEW_ADD_WIDTH - 8, set=function(value)
            local bar = panel.bar
            CF:SubmitNewItem(bar, key, value, function()
                return panel.bar == bar and panel.selectedTab == key and CF.previewPanel:IsVisible()
                    and not InCombatLockdown()
            end, function(message) ErrorText(key, message) end, function(element)
                input:SetValue("")
                -- 物品或技能创建成功后关闭弹窗；校验失败时仍保留输入内容。
                panel:Hide()
                CF:SelectPreviewElement(element)
            end)
        end})
        input:SetPoint("TOPLEFT", 0, -24)
        input.editbox:SetScript("OnReceiveDrag", function(editbox)
            local kind, id, _, spellID = GetCursorInfo()
            local value = key == "spell" and kind == "spell" and spellID or key == "item" and kind == "item" and id
            if value then editbox:SetText(tostring(value)); editbox:SetFocus(); ClearCursor() end
        end)
        panel.inputs[key] = input
        Track(input, key)
        local errorText = GUI:CreateDescription(page, "", PREVIEW_ADD_WIDTH - 8)
        errorText:SetPoint("TOPLEFT", 0, -56)
        errorText:SetTextColor(1, 0.48, 0.34, 1)
        panel.errors[key] = errorText
    end

    local macroPage = FormContent("macro", 168)
    local titleLabel = GUI:CreateText(macroPage, L["Title"], GUI.Fonts.size_normal)
    titleLabel:SetPoint("TOPLEFT", 0, -2)
    local title = GUI:CreateInput(macroPage, {width=PREVIEW_ADD_WIDTH - 8})
    title:SetPoint("TOPLEFT", 0, -20)
    panel.inputs.macroTitle = title
    Track(title, "macroTitle")
    local ast
    local macro
    macro = GUI:CreateMultiLineInput(macroPage, {
        label=L["Macro"], width=PREVIEW_ADD_WIDTH - 8, height=110, confirmOnly=true,
        validate=function(value)
            if value == "" then ErrorText("macro", L["Enter macro content."]); return false end
            local valid, result = CF:ValidateNewMacro(title:GetValue(), value)
            if not valid then ErrorText("macro", result); return false end
            ast = result
            ErrorText("macro", nil)
            return true
        end,
        set=function(value)
            local element = CF:CreateNewMacro(panel.bar, title:GetValue(), value, ast)
            title:SetValue("")
            macro:SetValue("")
            -- 宏创建成功后关闭弹窗并显示新按钮预览。
            panel:Hide()
            CF:SelectPreviewElement(element)
        end,
    })
    macro:SetPoint("TOPLEFT", 0, -50)
    panel.inputs.macro = macro
    Track(macro, "macro")
    local macroError = GUI:CreateDescription(macroPage, "", PREVIEW_ADD_WIDTH - 8)
    macroError:SetPoint("TOPLEFT", 0, -164)
    macroError:SetTextColor(1, 0.48, 0.34, 1)
    panel.errors.macro = macroError

    -- 表单随新增面板变宽，复用原控件以保留草稿和输入焦点。
    panel:HookScript("OnSizeChanged", function(self, width)
        for key, input in pairs(self.inputs) do
            input:SetWidth(width - 20)
            if key == "macro" then
                local box = input.editbox:GetParent():GetParent()
                box:SetWidth(width - 20)
                input.editbox:SetWidth(width - 38)
            else
                input.editbox:SetWidth(width - 20)
            end
        end
        for _, text in pairs(self.errors) do text:SetWidth(width - 20) end
        for _, form in pairs(self.formScrolls) do form.scroll:Refresh() end
    end)

    function panel:SetBar(bar)
        for _, key in ipairs({"item", "spell"}) do
            local state = CF._createState[key]
            if state then state.request = (state.request or 0) + 1 end
        end
        self.bar = bar
        local draft = Draft()
        self.settingValues = true
        for key, input in pairs(self.inputs) do input:SetValue(draft[key] or "") end
        self.settingValues = false
        for key in pairs(self.errors) do ErrorText(key, nil) end
    end
end

function CF:RenderCreate(parent, eleConfig, contentW)
    EnsureModules()
    local yOff = -PADDING

    -- 创建错误在表单内显示，保留输入；异步回调只更新仍在编辑的创建页。
    local feedback = GUI:CreateDescription(parent, "", contentW - 48)
    feedback:SetTextColor(1, 0.48, 0.34, 1)
    local function ShowCreateError(message)
        if self.selectedTabKey ~= "create" or not self.selectedNode or self.selectedNode.eleConfig ~= eleConfig then return end
        feedback:SetText(message or "")
        parent:SetHeight(math_abs(yOff) + PADDING + feedback:GetStringHeight() + 12)
        if self.contentScroll.Refresh then self.contentScroll:Refresh() end
    end
    -- 创建完成后按对象定位新节点，并同步展开树、预览和内容表单。
    local function FinishCreate(element)
        self:SelectPreviewElement(element)
    end

    -- 类型由标题区添加菜单直接决定，不再要求玩家切换创建页和物品类型。
    local sub = CF._createSubTab or "item"
    local labels = { spell = L["Spell"], item = L["Item"], macro = L["Macro"], builtin = L["Built-in"] }
    yOff = SectionDivider(parent, L["Add Button"] .. " · " .. (labels[sub] or L["ItemGroup"]), yOff, contentW - 20)

    if sub == "item" or sub == "spell" then
        if not CF._createState[sub] then CF._createState[sub] = {} end
        local s = CF._createState[sub]
        s.itemType = sub == "spell" and const.ITEM_TYPE.SPELL or const.ITEM_TYPE.ITEM

        local valInput = GUI:CreateInput(parent, {
            get = function() return s.itemVal or "" end,
            set = function(v)
                self:SubmitNewItem(eleConfig, sub, v, function()
                    return self.selectedTabKey == "create" and self.selectedNode and self.selectedNode.eleConfig == eleConfig
                end, ShowCreateError, FinishCreate)
            end,
        })
        -- 只为创建输入启用拖入，不改变其他文本框的输入含义。
        valInput.editbox:SetScript("OnReceiveDrag", function(editbox)
            local kind, id, _, spellID = GetCursorInfo()
            local value = sub == "spell" and kind == "spell" and spellID or sub == "item" and kind == "item" and id
            if value then
                editbox:SetText(tostring(value))
                editbox:SetFocus()
                ClearCursor()
            end
        end)
        local editbox = valInput.editbox
        valInput = GUI:VGroup(parent, sub == "spell" and L["Spell name or spell id"] or L["Item name or item id"], valInput)
        yOff = LayoutWidget(valInput, parent, yOff, PADDING + 10)
        -- 仅从预览添加入口进入时聚焦，普通刷新不抢占玩家焦点。
        local focus = self._focusCreateInput
        if focus and focus.bar == eleConfig and focus.sub == sub then
            self._focusCreateInput = nil
            editbox:SetFocus()
        end

    elseif sub == "itemgroup" then
        -- === Create ItemGroup ===
        if not CF._createState.itemgroup then
            CF._createState.itemgroup = { mode = const.ITEMS_GROUP_MODE.RANDOM }
        end
        local s = CF._createState.itemgroup

        local modeOpts = {}
        for k, v in pairs(const.ItemsGroupModeOptions) do
            tinsert(modeOpts, { value = k, text = v })
        end
        local modeDD = GUI:CreateDropdown(parent, {
            options = modeOpts,
            get = function() return s.mode end,
            set = function(v) s.mode = v end,
        })
        modeDD = GUI:VGroup(parent, L["Mode"], modeDD)

        local titleInput = GUI:CreateInput(parent, {
            get = function() return s.title or "" end,
            set = function(v)
                if v and v ~= "" then
                    local newIG = E:NewItemGroup(Config.GetNewElementTitle(v, eleConfig.elements))
                    newIG.extraAttr.mode = s.mode or const.ITEMS_GROUP_MODE.RANDOM
                    tinsert(eleConfig.elements, newIG)
                    HbFrame:ReloadEframeUI(eleConfig)
                    s.title = nil
                    FinishCreate(newIG)
                end
            end,
        })
        titleInput = GUI:VGroup(parent, L["Title"], titleInput)
        yOff = LayoutRow({modeDD, titleInput}, parent, yOff, PADDING + 10)

    elseif sub == "macro" then
        -- === Create Macro ===
        if not CF._createState.macro then CF._createState.macro = {} end
        local s = CF._createState.macro

        local titleInput = GUI:CreateInput(parent, {
            width = 250,
            get = function() return s.title or "" end,
            set = function(v) s.title = v end,
        })
        titleInput = GUI:VGroup(parent, L["Title"], titleInput)
        yOff = LayoutWidget(titleInput, parent, yOff, PADDING + 10)

        local macroAst
        local contentInput = GUI:CreateMultiLineInput(parent, {
            label = L["Macro"], width = contentW - 40, height = 200,
            get = function() return s.content or "" end,
            validate = function(val)
                s.content = val
                local valid, result = self:ValidateNewMacro(s.title, val)
                if not valid then ShowCreateError(result); return false end
                macroAst = result
                return true
            end,
            set = function(val)
                s.content = val
                if s.title and s.title ~= "" and val and val ~= "" then
                    local newMacro = self:CreateNewMacro(eleConfig, s.title, val, macroAst)
                    s.title = nil
                    s.content = nil
                    FinishCreate(newMacro)
                end
            end,
        })
        yOff = LayoutWidget(contentInput, parent, yOff, PADDING + 10)

    elseif sub == "builtin" then
        -- 分类按钮复用创建完成流程，保存稳定标识而非复制脚本。
        -- 创建页与快捷菜单共用支持列表，避免服务器判断出现差异。
        for _, entry in ipairs(const:GetSupportedBuiltinDefinitions()) do
            local builtinId, title = entry.id, L[entry.label]
            local button = GUI:CreateButton(parent, title, 220, 30)
            button:SetScript("OnClick", function()
                local element = E:New(nil, const.ELEMENT_TYPE.BUILTIN)
                element.extraAttr = {builtinId = builtinId}
                tinsert(eleConfig.elements, element)
                HbFrame:ReloadEframeUI(eleConfig)
                FinishCreate(element)
            end)
            yOff = LayoutWidget(button, parent, yOff, PADDING + 10)
        end
    end

    feedback:SetPoint("TOPLEFT", parent, "TOPLEFT", PADDING + 10, yOff)
    parent:SetHeight(math_abs(yOff) + PADDING)
end

-------------------------------------------------------------------------------
-- Bindkey Tab
-------------------------------------------------------------------------------

function CF:RenderBindkey(parent, eleConfig, contentW)
    EnsureModules()
    local yOff = -PADDING
    local updateId = self.selectedNode and self.selectedNode.topEleConfig or eleConfig

    -- Keybinding button (click to start listening, press key to bind)
    local keyWidget = GUI:CreateKeybinding(parent, {
        width = 200,
        height = 26,
        emptyText = L["Bindkey"],
        specialFrameName = "HappyButtonConfigFrame",
        get = function()
            return eleConfig.bindKey and eleConfig.bindKey.key or nil
        end,
        set = function(bindStr)
            if bindStr == nil or bindStr == "" then
                eleConfig.bindKey = nil
            else
                if not eleConfig.bindKey then
                    eleConfig.bindKey = { key = bindStr, characters = {}, classes = {} }
                else
                    eleConfig.bindKey.key = bindStr
                end
            end
            HbFrame:ReloadEframeUI(updateId)
            CF:SelectTab(CF.selectedTabKey)
        end,
    })
    -- 绑定和取消作为一组紧凑控件，复用行布局的右对齐参数。
    local keyBtn = GUI:VGroup(parent, L["Bindkey"], keyWidget, L["Bindkey Help Content"], {
        controlWidth = 278, controlAlign = "RIGHT",
    })

    yOff = LayoutWidget(keyBtn, parent, yOff, PADDING + 10)

    -- Show additional options only when a key is bound
    if eleConfig.bindKey then
        -- Bind for account
        local isAccount = eleConfig.bindKey.characters == nil and eleConfig.bindKey.classes == nil
        local accountSwitch = GUI:CreateSwitch(parent, {
            label = L["Bind For Account"],
            get = function() return isAccount end,
            set = function(v)
                if v then
                    eleConfig.bindKey.characters = nil
                    eleConfig.bindKey.classes = nil
                else
                    eleConfig.bindKey.characters = {}
                    eleConfig.bindKey.classes = {}
                end
                HbFrame:ReloadEframeUI(updateId)
                self:SelectTab(self.selectedTabKey)
            end,
        })
        yOff = LayoutWidget(accountSwitch, parent, yOff, PADDING + 10)

        -- Per-character and per-class (only when not account-wide)
        if not isAccount then
            local charSwitch = GUI:CreateSwitch(parent, {
                label = L["Bind For Current Character"],
                get = function()
                    return eleConfig.bindKey.characters and eleConfig.bindKey.characters[UnitGUID("player")]
                end,
                set = function(v)
                    if not eleConfig.bindKey.characters then eleConfig.bindKey.characters = {} end
                    if v then
                        eleConfig.bindKey.characters[UnitGUID("player")] = true
                    else
                        eleConfig.bindKey.characters[UnitGUID("player")] = nil
                    end
                    HbFrame:ReloadEframeUI(updateId)
                end,
            })
            yOff = LayoutWidget(charSwitch, parent, yOff, PADDING + 10)

            local _, classId = UnitClassBase("player")
            local classSwitch = GUI:CreateSwitch(parent, {
                label = L["Bind For Current Class"],
                get = function()
                    return eleConfig.bindKey.classes and eleConfig.bindKey.classes[classId]
                end,
                set = function(v)
                    if not eleConfig.bindKey.classes then eleConfig.bindKey.classes = {} end
                    if v then
                        eleConfig.bindKey.classes[classId] = true
                    else
                        eleConfig.bindKey.classes[classId] = nil
                    end
                    HbFrame:ReloadEframeUI(updateId)
                end,
            })
            yOff = LayoutWidget(classSwitch, parent, yOff, PADDING + 10)
        end

        -- Combat load condition (switch + dropdown same row)
        local combatSwitch = GUI:CreateSwitch(parent, {
            label = L["Combat Load Condition"],
            get = function() return eleConfig.bindKey.combat ~= nil end,
            set = function(v)
                if v then
                    eleConfig.bindKey.combat = true
                else
                    eleConfig.bindKey.combat = nil
                end
                self:SelectTab(self.selectedTabKey)
            end,
        })

        if eleConfig.bindKey.combat ~= nil then
            local combatOpts = {}
            for k, v in pairs(const.LoadCondCombatOptions) do
                tinsert(combatOpts, { value = k, text = v })
            end
            local combatDD = GUI:CreateDropdown(parent, {
                label = "",
                options = combatOpts,
                get = function() return eleConfig.bindKey.combat end,
                set = function(v) eleConfig.bindKey.combat = v end,
            })
            yOff = LayoutRow({combatSwitch, combatDD}, parent, yOff, PADDING + 10, nil, {rightGroup = true})
        else
            yOff = LayoutWidget(combatSwitch, parent, yOff, PADDING + 10)
        end

        -- AttachFrame load condition (switch + dropdown same row)
        local afSwitch = GUI:CreateSwitch(parent, {
            label = L["AttachFrame Load Condition"],
            get = function() return eleConfig.bindKey.attachFrame ~= nil end,
            set = function(v)
                if v then
                    eleConfig.bindKey.attachFrame = true
                else
                    eleConfig.bindKey.attachFrame = nil
                end
                self:SelectTab(self.selectedTabKey)
            end,
        })

        if eleConfig.bindKey.attachFrame ~= nil then
            local afOpts = {}
            for k, v in pairs(const.LoadCondAttachFrameOptions) do
                tinsert(afOpts, { value = k, text = v })
            end
            local afDD = GUI:CreateDropdown(parent, {
                label = "",
                options = afOpts,
                get = function() return eleConfig.bindKey.attachFrame end,
                set = function(v) eleConfig.bindKey.attachFrame = v end,
            })
            yOff = LayoutRow({afSwitch, afDD}, parent, yOff, PADDING + 10)
        else
            yOff = LayoutWidget(afSwitch, parent, yOff, PADDING + 10)
        end

    end

    parent:SetHeight(math_abs(yOff) + PADDING)
end

-------------------------------------------------------------------------------
-- Event Tab (Script elements)
-------------------------------------------------------------------------------

function CF:RenderEvent(parent, eleConfig, contentW)
    local yOff = -PADDING
    local updateId = self.selectedNode and self.selectedNode.topEleConfig or eleConfig

    -- Enable event listening toggle
    local enableSwitch = GUI:CreateSwitch(parent, {
        label = L["Enable Event Listening"],
        get = function() return eleConfig.listenEvents ~= nil end,
        set = function(v)
            if v then
                eleConfig.listenEvents = eleConfig.listenEvents or {}
            else
                eleConfig.listenEvents = nil
            end
            HbFrame:ReloadEframeUI(updateId)
            self:SelectTab(self.selectedTabKey)
        end,
    })
    yOff = LayoutWidget(enableSwitch, parent, yOff, PADDING + 10)

    -- Event multiselect (only when enabled)
    if eleConfig.listenEvents ~= nil then
        for eventKey, _ in pairs(const.BUILDIN_EVENTS) do
            local evSwitch = GUI:CreateSwitch(parent, {
                label = eventKey,
                get = function() return eleConfig.listenEvents[eventKey] == true end,
                set = function(v)
                    if v then
                        eleConfig.listenEvents[eventKey] = true
                    else
                        eleConfig.listenEvents[eventKey] = nil
                    end
                    HbFrame:ReloadEframeUI(updateId)
                end,
            })
            yOff = LayoutWidget(evSwitch, parent, yOff, PADDING + 20)
        end
    end

    parent:SetHeight(math_abs(yOff) + PADDING)
end

-------------------------------------------------------------------------------
-- Import UI (shown when no node is selected)
-------------------------------------------------------------------------------

function CF:RenderImport(parent, contentW)
    EnsureModules()
    local yOff = -PADDING

    -- Import multiline editbox (no auto-submit on focus lost)
    local importBox = GUI:CreateMultiLineInput(parent, {
        label = L["Configuration string"],
        width = contentW - 40,
        height = 180,
        get = function() return addon.G.tmpImportElementConfigString or "" end,
        set = function() end, -- noop: submit via button
        validate = function() return true end,
    })
    importBox:SetPoint("TOPLEFT", parent, "TOPLEFT", PADDING + 10, yOff)
    yOff = yOff - 200

    -- Import confirm button
    local importBtn = GUI:CreateButton(parent, L["Import"], 120, 28)
    importBtn:SetPoint("TOPLEFT", parent, "TOPLEFT", PADDING + 10, yOff)
    importBtn:SetScript("OnClick", function()
        local val = importBox:GetValue()
        addon.G.tmpImportElementConfigString = val
        self:DoImport(val)
    end)
    yOff = yOff - 36

    parent:SetHeight(math_abs(yOff) + PADDING)
end

function CF:DoImport(val)
    EnsureModules()
    local errorMsg = L["Import failed: Invalid configuration string."]
    if val == nil or val == "" then
        U.Print.PrintErrorText(errorMsg)
        return
    end
    local AceSerializer = LibStub("AceSerializer-3.0")
    local LibDeflate = LibStub("LibDeflate")
    if not AceSerializer or not LibDeflate or not Config then return end

    local decodedData = LibDeflate:DecodeForPrint(val)
    if decodedData == nil then U.Print.PrintErrorText(errorMsg); return end

    local decompressedData = LibDeflate:DecompressDeflate(decodedData)
    if decompressedData == nil then U.Print.PrintErrorText(errorMsg); return end

    local success, eleConfig = AceSerializer:Deserialize(decompressedData)
    if not success then U.Print.PrintErrorText(errorMsg); return end
    if type(eleConfig) ~= "table" then U.Print.PrintErrorText(errorMsg); return end
    -- 名称由内容ID解析，导入不再要求保存title。

    local rightType = false
    for _, v in pairs(const.ELEMENT_TYPE) do
        if v == eleConfig.type then rightType = true; break end
    end
    if not rightType then U.Print.PrintErrorText(errorMsg); return end
    if eleConfig.extraAttr == nil then U.Print.PrintErrorText(errorMsg); return end

    -- Always strip keybinds on import
    addon.G.tmpImportKeybind = false
    -- 导入保留原有标题，不再按重名规则迁移或添加后缀；配置身份由ID判断。
    Config.HandleConfig(eleConfig)
    eleConfig = Config.NormalizeAsRootBar(eleConfig, addon.db.profile.elements)

    if Config.IsIdDuplicated(eleConfig.id, addon.db.profile.elements) then
        -- Show confirm dialog for overwrite
        local dialog = StaticPopup_Show("HAPPYBUTTON_CONFIRM_IMPORT_OVERWRITE")
        if dialog then
            dialog.data = {
                onAccept = function()
                    for i, ele in ipairs(addon.db.profile.elements) do
                        if ele.id == eleConfig.id then
                            addon.db.profile.elements[i] = eleConfig
                            HbFrame:ReloadEframeUI(eleConfig)
                            CF:Refresh()
                            U.Print.PrintSuccessText(L["Import successful."])
                            return
                        end
                    end
                end,
                onCancel = function()
                    eleConfig.id = U.String.GenerateID()
                    tinsert(addon.db.profile.elements, eleConfig)
                    HbFrame:AddEframe(eleConfig)
                    CF:Refresh()
                    U.Print.PrintSuccessText(L["Import successful."])
                end,
            }
        end
        return
    end


    tinsert(addon.db.profile.elements, eleConfig)
    HbFrame:AddEframe(eleConfig)
    self:Refresh()
    U.Print.PrintSuccessText(L["Import successful."])
end

-------------------------------------------------------------------------------
-- Placeholder for unimplemented tabs
-------------------------------------------------------------------------------

function CF:RenderPlaceholder(parent, tabKey)
    local text = GUI:CreateText(parent, "Tab: " .. tostring(tabKey), GUI.Fonts.size_header)
    text:SetPoint("CENTER", parent, "TOP", 0, -60)
    text:SetTextColor(unpack(GUI.Colors.disabled))
    parent:SetHeight(120)
end

-------------------------------------------------------------------------------
-- Actions
-------------------------------------------------------------------------------

function CF:OnAddBar()
    local E = addon:GetModule("Element")
    if E and E.New then
        local newBar = E:New(L["Button Bar"], const.ELEMENT_TYPE.BAR)
        tinsert(addon.db.profile.elements, newBar)
        HbFrame:AddEframe(newBar)
        local barIdx = #addon.db.profile.elements
        self.expandedBars[barIdx] = true
        self:SelectNode({
            eleConfig = newBar,
            topEleConfig = newBar,
            barIndex = barIdx,
            childIndex = nil,
        })
        self:Refresh()
    end
end

function CF:OnDeleteBar(eleConfig)
    if not eleConfig then return end
    local elements = addon.db.profile.elements
    for i, ele in ipairs(elements) do
        if ele.id == eleConfig.id then
            HbFrame:DeleteEframe(eleConfig)
            table.remove(elements, i)
            self.selectedNode = nil
            self:Refresh()
            return
        end
    end
end

-- 删除后保持当前动作条上下文，只有选中项被删除时才回退到邻居或所属动作条。
function CF:OnDeleteElement(eleConfig, topEleConfig)
    if not eleConfig or not topEleConfig or not topEleConfig.elements then return end
    for i, ele in ipairs(topEleConfig.elements) do
        if ele.id == eleConfig.id then
            local selected = self.selectedNode and self.selectedNode.eleConfig
            local tab = self.selectedTabKey
            local scrolls = {}
            for _, scroll in ipairs({self.previewScroll, self.contentScroll, self.treeScroll}) do
                if scroll.scrollBar then scrolls[#scrolls+1] = {bar=scroll.scrollBar, value=scroll.scrollBar:GetValue()} end
            end
            table.remove(topEleConfig.elements, i)
            HbFrame:ReloadEframeUI(topEleConfig)
            if not selected or selected == ele then
                selected = topEleConfig.elements[i] or topEleConfig.elements[i-1] or topEleConfig
            end
            -- 按对象重新定位选中节点，修正删除后变化的childIndex，避免后续操作命中错误元素。
            for barIndex, bar in ipairs(addon.db.profile.elements) do
                local node
                if selected == bar then node = {eleConfig=bar, topEleConfig=bar, barIndex=barIndex}
                else
                    for childIndex, child in ipairs(bar.elements or {}) do
                        if child == selected then node = {eleConfig=child, topEleConfig=bar, barIndex=barIndex, childIndex=childIndex}; break end
                    end
                end
                if node then
                    self.selectedNode = node
                    self.selectedTabKey = tab
                    self:BuildTabs(node.eleConfig)
                    self:RefreshHeader()
                    self:Refresh()
                    -- 内容缩短时滚动条自行限制到有效范围，不强制滚回顶部。
                    for _, saved in ipairs(scrolls) do saved.bar:SetValue(saved.value) end
                    return
                end
            end
            return
        end
    end
end

function CF:OnMoveUp(nodeInfo)
    local elements = addon.db.profile.elements
    if not elements then return end
    if nodeInfo.childIndex then
        -- Move child element up within bar
        local list = nodeInfo.topEleConfig.elements
        local idx = nodeInfo.childIndex
        if idx <= 1 then return end
        list[idx], list[idx - 1] = list[idx - 1], list[idx]
        nodeInfo.childIndex = idx - 1
        HbFrame:ReloadEframeUI(nodeInfo.topEleConfig)
    else
        -- Move bar up
        local idx = nodeInfo.barIndex
        if idx <= 1 then return end
        elements[idx], elements[idx - 1] = elements[idx - 1], elements[idx]
        nodeInfo.barIndex = idx - 1
        HbFrame:ReloadAllEframeUI()
    end
    self.selectedNode = nodeInfo
    self:Refresh()
end

function CF:OnMoveDown(nodeInfo)
    local elements = addon.db.profile.elements
    if not elements then return end
    if nodeInfo.childIndex then
        local list = nodeInfo.topEleConfig.elements
        local idx = nodeInfo.childIndex
        if idx >= #list then return end
        list[idx], list[idx + 1] = list[idx + 1], list[idx]
        nodeInfo.childIndex = idx + 1
        HbFrame:ReloadEframeUI(nodeInfo.topEleConfig)
    else
        local idx = nodeInfo.barIndex
        if idx >= #elements then return end
        elements[idx], elements[idx + 1] = elements[idx + 1], elements[idx]
        nodeInfo.barIndex = idx + 1
        HbFrame:ReloadAllEframeUI()
    end
    self.selectedNode = nodeInfo
    self:Refresh()
end

function CF:OnCopy(nodeInfo)
    local U = addon:GetModule("Utils")
    local E = addon:GetModule("Element")
    if not U or not E then return end
    local copy = U.Table.DeepCopy(nodeInfo.eleConfig)
    -- Assign new ID to the copy and all sub-elements
    copy.id = U.String.GenerateID()
    -- 物品和技能副本同样由ID决定名称，不生成标题后缀。
    copy.title = copy.type ~= const.ELEMENT_TYPE.ITEM and copy.title and (copy.title .. " " .. L["Copy"]) or nil
    if copy.elements then
        for _, child in ipairs(copy.elements) do
            child.id = U.String.GenerateID()
        end
    end
    if nodeInfo.childIndex then
        -- Copy child element within bar
        local list = nodeInfo.topEleConfig.elements
        tinsert(list, nodeInfo.childIndex + 1, copy)
        HbFrame:ReloadEframeUI(nodeInfo.topEleConfig)
    else
        -- Copy bar
        local elements = addon.db.profile.elements
        tinsert(elements, nodeInfo.barIndex + 1, copy)
        HbFrame:AddEframe(copy)
    end
    self:Refresh()
end

function CF:OnExport(nodeInfo)
    local AceSerializer = LibStub("AceSerializer-3.0")
    local LibDeflate = LibStub("LibDeflate")
    local Cfg = addon.G.Config
    if not AceSerializer or not LibDeflate or not Cfg then return end
    -- 导出副本移除可由ID还原的名称缓存，不修改正在运行的配置。
    local exportConfig = U.Table.DeepCopyDict(nodeInfo.eleConfig)
    local function StripNames(config)
        -- 物品与技能的标题和名称均可由ID还原，导出时不携带冗余标题。
        if config.type == const.ELEMENT_TYPE.ITEM then
            config.title = nil
            if config.extraAttr then config.extraAttr.name = nil end
        end
        for _, child in ipairs(config.elements or {}) do StripNames(child) end
    end
    StripNames(exportConfig)
    local serialized = AceSerializer:Serialize(exportConfig)
    local compressed = LibDeflate:CompressDeflate(serialized)
    local encoded = LibDeflate:EncodeForPrint(compressed)
    Cfg.ShowExportDialog(encoded)
end

---@param nodeInfo table 当前物品所在的节点信息
---@param targetBar ElementConfig 目标 bar 配置
function CF:OnMoveTo(nodeInfo, targetBar)
    if not nodeInfo or not nodeInfo.eleConfig or not nodeInfo.topEleConfig or not targetBar then
        return
    end
    
    local sourceBar = nodeInfo.topEleConfig
    if sourceBar.id == targetBar.id then
        return
    end
    
    if not sourceBar.elements or not targetBar.elements then
        return
    end
    
    -- 从源 bar 中查找并移除该元素
    local elementToMove = nil
    for i, ele in ipairs(sourceBar.elements) do
        if ele.id == nodeInfo.eleConfig.id then
            elementToMove = table.remove(sourceBar.elements, i)
            break
        end
    end
    
    if not elementToMove then
        return
    end
    
    -- 添加到目标 bar
    table.insert(targetBar.elements, elementToMove)
    
    -- 重新加载两个 bar 的 UI
    HbFrame:ReloadEframeUI(sourceBar)
    HbFrame:ReloadEframeUI(targetBar)
    
    -- 清除选中并刷新界面
    self.selectedNode = nil
    self:Refresh()
end

-- 中文注释：双击左侧按钮栏图标打开统一图标选择器，修改后立即刷新按钮栏。
function CF:EditBarIcon(bar)
    GUI:OpenIconPicker(function(selection)
        if not selection or not selection.icon then return end
        bar.icon = selection.icon
        HbFrame:ReloadEframeUI(bar)
        self:BuildTree()
    end, {icon = bar.icon or DEFAULT_ICON})
end

function CF:ShowContextMenu(anchor, nodeInfo)
    local isBar = nodeInfo.childIndex == nil
    local elements = addon.db.profile.elements

    -- 顺序由拖拽修改，菜单不再提供上移下移。
    local menuItems = {}

    if not isBar then
        table.insert(menuItems, {
            text = L["Copy"],
            func = function()
                self:OnCopy(nodeInfo)
            end,
        })
    end

    if not isBar and elements and #elements > 1 then
        local moveChildren = {}
        for barIdx, bar in ipairs(elements) do
            if bar.id ~= nodeInfo.topEleConfig.id then
                local barName = bar.title or ("Bar " .. barIdx)
                table.insert(moveChildren, {
                    text = barName,
                    func = function()
                        self:OnMoveTo(nodeInfo, bar)
                    end,
                })
            end
        end
        if #moveChildren > 0 then
            table.insert(menuItems, {
                text = L["Move"],
                children = moveChildren,
            })
        end
    end

    if isBar then
        table.insert(menuItems, {
            text = L["Export"],
            func = function()
                self:OnExport(nodeInfo)
            end,
        })
    end

    -- 动作条与子图标均提供删除入口，按节点类型使用各自的确认弹窗。
    table.insert(menuItems, {
        text = L["Delete"],
        func = function()
            if isBar then
                local dialog = StaticPopup_Show("HAPPYBUTTON_CONFIRM_DELETE_BAR")
                if dialog then
                    dialog.data = { onAccept = function() self:OnDeleteBar(nodeInfo.eleConfig) end }
                end
            else
                local dialog = StaticPopup_Show("HAPPYBUTTON_CONFIRM_DELETE_ELEMENT")
                if dialog then
                    dialog.data = { onAccept = function() self:OnDeleteElement(nodeInfo.eleConfig, nodeInfo.topEleConfig) end }
                end
            end
        end,
    })

    -- 右键菜单改为 GUI 自绘多级菜单，支持 hover 展开子菜单。
    GUI:OpenCascadingMenu(anchor, menuItems, { width = 180, itemHeight = 24 })
end

-------------------------------------------------------------------------------
-- Public API
-------------------------------------------------------------------------------

function CF:Refresh()
    if not self.frame or not self.frame:IsShown() then return end
    self:BuildTree()
    if self.selectedNode then
        self:SelectTab(self.selectedTabKey)
    else
        self:ClearContent()
        if self.placeholder then self.placeholder:Hide() end
        for _, btn in ipairs(self.tabButtons) do btn:Hide() end
        -- Show hint when nothing selected
        local hint = GUI:CreateText(self.contentChild, L["Select a preview group or button to edit its settings."], GUI.Fonts.size_normal)
        hint:SetPoint("TOPLEFT", self.contentChild, "TOPLEFT", PADDING + 10, -PADDING)
        hint:SetWidth((self.rightPanel:GetWidth() or 400) - 60)
        hint:SetTextColor(unpack(GUI.Colors.disabled))
        hint:SetJustifyH("CENTER")
        hint:SetWordWrap(true)
        self.contentChild:SetHeight(60)
    end
end

function CF:ShowImportView()
    self.selectedNode = nil
    self.selectedTabKey = nil
    self.isImportView = true
    RefreshBarListSelection(self)
    self:RefreshPreview()
    self:RefreshHeader()
    -- Deselect tree nodes
    if self.treeButtons then
        for _, tb in ipairs(self.treeButtons) do
            tb.isSelected = false
            if tb.selBg then tb.selBg:Hide() end
        end
    end
    self:ClearContent()
    if self.placeholder then self.placeholder:Hide() end
    for _, btn in ipairs(self.tabButtons) do btn:Hide() end
    if self.tabBar then self.tabBar:Hide() end
    if self.LayoutRightPanel then self.LayoutRightPanel() end
    self:RenderImport(self.contentChild, (self.rightPanel:GetWidth() or 400) - 20)
end

-- 离开战斗后，如果之前有待打开的设置界面（战斗中输入 /hb 或界面被战斗关闭），则自动打开。
local combatWatcher = CreateFrame("Frame")
combatWatcher:RegisterEvent("PLAYER_REGEN_ENABLED")
combatWatcher:SetScript("OnEvent", function()
    if CF.openAfterCombat then
        CF.openAfterCombat = false
        CF:Toggle()
    end
end)

function CF:Toggle()
    if InCombatLockdown() then
        local U = addon:GetModule("Utils")
        if U and U.Print and U.Print.PrintInfoText then
            U.Print.PrintInfoText(L["Config Opens After Combat"])
        end
        self.openAfterCombat = true
        return
    end
    self.openAfterCombat = false

    if not self.frame then
        self:CreateMainFrame()
    end

    if self.frame:IsShown() then
        self.frame:Hide()
    else
        self.frame:Show()
        -- 仅在打开窗口且尚无选择时选中第一栏，保留已有选择及窗口内的导入页。
        if not self.selectedNode then
            local bars = addon.db and addon.db.profile and addon.db.profile.elements
            local first = bars and bars[1]
            if first then
                self:SelectNode({ eleConfig = first, topEleConfig = first, barIndex = 1 })
            end
        end
        self:Refresh()
    end
end

function CF:Show()
    self:Toggle()
end

function CF:Hide()
    if self.frame then self.frame:Hide() end
end
