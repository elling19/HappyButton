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
-- 中文注释：顶部只保留当前元素名称，压缩横幅以增加正文可用空间。
local HEADER_HEIGHT = 64
local TREE_NODE_H  = 32
local TAB_HEIGHT   = 44
local PADDING      = 14
local INDENT       = 22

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
        -- 中文注释：配置详情同样使用当前客户端名称，避免显示导入时的旧语言缓存。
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
        { key = "settings", label = L["Button Content"] },
        { key = "appearance", label = L["Appearance"] },
        { key = "display", label = L["Display Rules"] },
    },
    [const.ELEMENT_TYPE.ITEM] = {
        { key = "settings", label = L["Button Content"] },
        { key = "bindkey",  label = L["Bindkey Settings"] },
        { key = "appearance", label = L["Appearance"] },
        { key = "display", label = L["Display Rules"] },
    },
    [const.ELEMENT_TYPE.ITEM_GROUP] = {
        { key = "settings", label = L["Button Content"] },
        { key = "bindkey",  label = L["Bindkey Settings"] },
        { key = "appearance", label = L["Appearance"] },
        { key = "display", label = L["Display Rules"] },
    },
    [const.ELEMENT_TYPE.SCRIPT] = {
        { key = "settings", label = L["Button Content"] },
        { key = "appearance", label = L["Appearance"] },
        { key = "display", label = L["Display Rules"] },
        { key = "event",    label = L["Advanced Events"] },
    },
    [const.ELEMENT_TYPE.MACRO] = {
        { key = "settings", label = L["Button Content"] },
        { key = "bindkey",  label = L["Bindkey Settings"] },
        { key = "appearance", label = L["Appearance"] },
        { key = "display", label = L["Display Rules"] },
    },
}

local function GetTabsForElement(eleConfig)
    if not eleConfig then return nil end
    local baseTabs = TAB_DEFS[eleConfig.type]
    if not baseTabs then return nil end

    -- 中文注释：内置脚本的名称、图标及事件由程序维护，仅提供外观与展示规则页。
    if eleConfig.type == const.ELEMENT_TYPE.SCRIPT and eleConfig.extraAttr and eleConfig.extraAttr.builtinId then
        return {baseTabs[2], baseTabs[3]}
    end

    -- BAR 默认无绑定页，只有开启 flyout 时才开放绑定页。
    if eleConfig.type ~= const.ELEMENT_TYPE.BAR then
        return baseTabs
    end

    local tabs = {
        { key = "settings", label = L["Button Content"] },
        { key = "appearance", label = L["Appearance"] },
        { key = "display", label = L["Display Rules"] },
    }
    if eleConfig.flyout == true then
        table.insert(tabs, 2, { key = "bindkey", label = L["Bindkey Settings"] })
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

-- 中文注释：将元素类型转换成主面板标题可用的本地化名称。
local function GetElementTypeLabel(eleConfig)
    if not eleConfig then return "" end
    local labels = {
        [const.ELEMENT_TYPE.BAR] = L["Button Bar"],
        [const.ELEMENT_TYPE.ITEM] = L["Item"],
        [const.ELEMENT_TYPE.ITEM_GROUP] = L["ItemGroup"],
        [const.ELEMENT_TYPE.SCRIPT] = L["Script"],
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
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function() f:StartMoving() end)
    f:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)
    f:SetResizable(true)
    if f.SetResizeBounds then
        f:SetResizeBounds(820, 560, 1600, 1000)
    end
    f:Hide()
    tinsert(UISpecialFrames, "HappyButtonConfigFrame")

    -- 中文注释：设置窗口仅保留纯色底和细边框，取消石纹、金属包边与额外阴影。
    GUI:StyleFrame(f, false)

    local grip = CreateFrame("Button", nil, f)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -2, 2)
    -- 中文注释：右下角用两条细线提示缩放，避免使用立体风格的原生抓手。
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
    f:RegisterEvent("PLAYER_REGEN_DISABLED")
    f:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" then f:Hide() end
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
end

-- 中文注释：根据当前选中的元素或导入页更新主内容区标题。
function CF:RefreshHeader()
    -- 中文注释：首次打开或直接刷新时，先初始化延迟模块，避免名称解析访问空的Element模块。
    EnsureModules()
    if not self.headerTitle then return end
    -- 中文注释：只有选中按钮栏时显示直接添加入口，导入页和普通按钮不显示。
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

-- 中文注释：构建参考侧栏式导航，强调色自动跟随当前角色职业。
function CF:CreateLeftPanel(parent)
    local left = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    left:SetWidth(LEFT_WIDTH)
    left:SetPoint("TOPLEFT", parent, "TOPLEFT", 1, -1)
    left:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 1, 1)
    GUI:CreateSurface(left, GUI.Colors.nav)

    local sep = left:CreateTexture(nil, "OVERLAY")
    sep:SetWidth(GUI.mult or 1)
    sep:SetPoint("TOPRIGHT", 0, 0)
    sep:SetPoint("BOTTOMRIGHT", 0, 0)
    sep:SetColorTexture(unpack(GUI.Colors.border))

    local brandTitle = GUI:CreateText(left, "HappyButton", GUI.Fonts.size_title)
    brandTitle:SetPoint("TOPLEFT", left, "TOPLEFT", 22, -22)
    brandTitle:SetTextColor(unpack(GUI.Colors.text_highlight))
    local actionGap = 8
    local actionWidth = (LEFT_WIDTH - 36 - actionGap) / 2
    local addBtn = GUI:CreateButton(left, "+ " .. L["New Bar"], actionWidth, 30)
    addBtn:SetPoint("TOPLEFT", left, "TOPLEFT", 18, -74)
    addBtn:SetScript("OnClick", function() CF:OnAddBar() end)
    self.addBarBtn = addBtn

    local importBtn = GUI:CreateButton(left, L["Import"], actionWidth, 30)
    importBtn:SetPoint("LEFT", addBtn, "RIGHT", actionGap, 0)
    importBtn:SetScript("OnClick", function() CF:ShowImportView() end)
    self.importBtn = importBtn

    local treeTitle = GUI:CreateText(left, L["Button Bar List"], GUI.Fonts.size_normal)
    treeTitle:SetPoint("TOPLEFT", left, "TOPLEFT", 20, -118)
    treeTitle:SetTextColor(unpack(GUI.Colors.text_highlight))
    self.treeTitle = treeTitle

    local treeScroll = GUI:CreateScrollFrame(left)
    treeScroll:SetPoint("TOPLEFT", left, "TOPLEFT", 8, -138)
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
    -- 中文注释：展开标记统一使用共享古铜组件，替换原生红色加减按钮贴图。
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

-- 中文注释：拖拽只改变列表内的临时布局，松开才写入配置；离开列表立即撤销。
-- 中文注释：用屏幕坐标定位左侧可见目标栏，避免鼠标捕获和滚动裁切影响放置判断。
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

-- 中文注释：预览排序以配置为单位命中目标，同一脚本的所有结果和边框随鼠标整体移动。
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
        -- 中文注释：使用拖动开始时的固定命中位置，避免邻居让位动画导致目标反复跳变。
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
        -- 中文注释：按每个配置的结果数量计算完整占位，拖动脚本时邻居让出整组空间。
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
            -- 中文注释：连续图标自身就是唯一拖拽目标，不再依赖已移除的标题控件。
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
    -- 中文注释：跨栏拖拽时临时解除预览裁切，否则元素离开预览就不可见；结束时统一恢复。
    if root then self.previewPanel:SetClipsChildren(false) end
    -- 中文注释：源组件提升层级，在列表内部移动时覆盖正在让位的其他组件。
    if state.items[state.from] then state.items[state.from].frame:SetFrameLevel(state.items[state.from].level + 20) end
    if not self.sortUpdater then self.sortUpdater = CreateFrame("Frame",nil,self.frame) end
    GameTooltip:Hide()
    self.sortUpdater:Show()
    self.sortUpdater:SetScript("OnUpdate",function(_, elapsed)
        local region = root and self.previewPanel or self.treeScroll
        local x,y = GetCursorPosition()
        local rs = region:GetEffectiveScale()
        -- 中文注释：拖动时鼠标由源按钮捕获，用屏幕坐标检查列表边界，避免误判为离开列表。
        local inside = region:IsShown() and region:GetLeft() and x >= region:GetLeft()*rs and x <= region:GetRight()*rs
            and y >= region:GetBottom()*rs and y <= region:GetTop()*rs
        -- 中文注释：越过预览后仍更新真实组件坐标；目标栏高亮与面板间隙不能中断拖动视觉。
        local moving = state.items[state.from]
        if root and moving then
            local scale = moving.frame:GetEffectiveScale()
            moving.liveX = moving.x + (x-state.cursorX)/scale
            moving.liveY = moving.y + (y-state.cursorY)/scale
            moving.frame:ClearAllPoints()
            moving.frame:SetPoint(moving.point,moving.relative,moving.relativePoint,moving.liveX,moving.liveY)
        end
        -- 中文注释：预览可跨过面板间隙移入左侧动作条；仅窗口外立即取消，空白处放下不提交。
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
        -- 中文注释：使用拖动开始时的固定槽位判定，避免元素让位后鼠标命中抖动。
        for index, entry in ipairs(order) do
            local frame, originalSlot
            for originalIndex, original in ipairs(state.order) do
                if original == entry and state.items[originalIndex] then originalSlot=state.items[originalIndex]; frame=originalSlot.frame; break end
            end
            local slot=state.items[index]
            if frame and slot then
                local anchor = slot
                if entry == config then
                    -- 中文注释：直接移动真实预览组件而非生成鼠标卡片，标题和图标始终一起移动。
                    anchor = originalSlot
                    local scale = frame:GetEffectiveScale()
                    originalSlot.liveX = originalSlot.x + (root and (x-state.cursorX)/scale or 0)
                    originalSlot.liveY = originalSlot.y + (y-state.cursorY)/scale
                else
                    -- 中文注释：邻居以约 0.1 秒的过渡让位，避免瞬间跳到目标槽位而看不到排序过程。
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

-- 中文注释：恢复原槽位，成功放下后由刷新渲染新顺序，取消时则直接回到原列表。
function CF:StopSortVisual()
    if self.sortUpdater then self.sortUpdater:SetScript("OnUpdate",nil); self.sortUpdater:Hide() end
    local state=self.sortLayout
    self.sortLayout=nil
    if not state then return end
    if state.root and self.previewPanel then self.previewPanel:SetClipsChildren(true) end
    -- 中文注释：取消或提交前恢复整组组件，提交后由刷新按新顺序重新布局。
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

-- 中文注释：放下后对新的位置作短暂暖金高亮，帮助玩家确认排序已生效。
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
        -- 中文注释：松开时重新命中目标并核对配置仍存在，复用跨栏移动后选中已移动对象。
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
        local region = source.root and self.previewPanel or self.treeScroll
        -- 中文注释：放下与拖动使用一致的坐标边界，不受按钮鼠标捕获影响。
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
        -- 中文注释：按对象重新计算选中索引，防止排序后右键操作指向旧位置。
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
    -- 中文注释：复用控件只注册一次隐藏清理，避免刷新预览时重复累积钩子。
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

-- 中文注释：左侧仅显示按钮栏列表，不展示展开按钮或子节点。
function CF:BuildTree()
    self:RefreshHeader()
    if not self.treeChild then return end
    self.barListButtons = self.barListButtons or {}
    for _, button in ipairs(self.barListButtons) do button:Hide() end
    local bars = addon.db and addon.db.profile and addon.db.profile.elements or {}
    for index, bar in ipairs(bars) do
        local button = self.barListButtons[index]
        if not button then
            button = GUI:CreateButton(self.treeChild, "", LEFT_WIDTH - 28, TREE_NODE_H)
            button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            self.barListButtons[index] = button
        end
        button:Show()
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", self.treeChild, "TOPLEFT", 4, -(index-1)*(TREE_NODE_H+6)-4)
        button:SetText(bar.title or L["Button Bar"])
        button.text:SetJustifyH("LEFT")
        local node = {eleConfig=bar, topEleConfig=bar, barIndex=index}
        button:SetScript("OnClick", function(clicked, mouse)
            if mouse == "RightButton" then self:ShowContextMenu(clicked, node)
            else self.selectedTabKey="settings"; self:SelectNode(node); self:BuildTree() end
        end)
        self:BindSortDrag(button, bar, nil)
        local selected = self.selectedNode and self.selectedNode.topEleConfig == bar
        button:SetBackdropBorderColor(unpack(selected and GUI.Colors.border_highlight or GUI.Colors.border))
    end
    self.treeChild:SetHeight(#bars*(TREE_NODE_H+6)+8)
    if self.treeScroll.Refresh then self.treeScroll:Refresh() end
    self:RefreshPreview()
end

-- 中文注释：右侧展开当前按钮栏的完整预览；标题选择整栏，按钮选择子配置，右键复用管理菜单。
-- 中文注释：复用下拉组件的子菜单能力，选择分类后直接创建内置列表。
-- 中文注释：读取背包和技能书携带内容，技能游标第四项为技能ID，不能把技能书索引当ID。
local function GetDraggedContent()
    local kind, id, _, spellID = GetCursorInfo()
    if kind == "item" then return const.ITEM_TYPE.ITEM, id end
    if kind == "spell" and spellID then return const.ITEM_TYPE.SPELL, spellID end
end

-- 中文注释：共用拖入入口；有替换目标时更新物品元素，否则在预览目标前插入新元素。
function CF:ReceiveCursorContent(bar, beforeEntry, replaceEntry)
    if self.sortSource or InCombatLockdown() or not bar then return false end
    local itemType, id = GetDraggedContent()
    if not id then return false end
    -- 中文注释：提交时使用动画预留位置，避免让位后的图标改变鼠标命中对象。
    if not replaceEntry and self.externalDropPreview and self.externalDropPreview.bar == bar then
        beforeEntry = self.externalDropPreview.beforeEntry
    end
    EnsureModules()
    self.cursorDropRequest = (self.cursorDropRequest or 0) + 1
    local request, attempts = self.cursorDropRequest, 0
    -- 中文注释：先接收游标内容再异步加载，避免重复点击创建多个请求。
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
    for _, entry in ipairs({
        {id="foodDrink", label="Food and Drink"}, {id="bandage", label="Bandages"},
        {id="scroll", label="Scrolls"}, {id="potion", label="Potions"},
        -- 中文注释：保留全部药水入口兼容特殊效果，新增标准回血、回蓝与合剂分类。
        {id="healingPotion", label="Healing Potions"}, {id="manaPotion", label="Mana Potions"},
        {id="flask", label="Flasks"},
    }) do
        local builtinId, title = entry.id, L[entry.label]
        options[#options + 1] = {text = title, func = function()
            EnsureModules()
            local element = E:New(nil, const.ELEMENT_TYPE.SCRIPT)
            element.extraAttr = {builtinId = builtinId}
            tinsert(bar.elements, element)
            HbFrame:ReloadEframeUI(bar)
            self:SelectPreviewElement(element)
        end}
    end
    return options
end

-- 中文注释：预览末尾的添加入口明确绑定所属按钮栏，编辑子元素时也能向原栏添加。
function CF:OpenPreviewAddMenu(anchor, bar)
    local options = {}
    for _, entry in ipairs({{key="spell",label=L["Spell"]},{key="item",label=L["Item"]},{key="macro",label=L["Macro"]},{key="builtin",label=L["Built-in"]},{key="script",label=L["Script"]}}) do
        local key = entry.key
        if key == "builtin" then
            options[#options+1] = {text=entry.label, children=self:GetBuiltinAddOptions(bar)}
        else
            options[#options+1] = {text=entry.label,func=function()
                self:SelectPreviewElement(bar)
                self._createSubTab=key
                self:SelectTab("create")
            end}
        end
    end
    GUI:OpenDropdown(anchor,options)
end

-- 中文注释：只读取已执行的回调结果，不为预览额外运行脚本或宏；图标优先级与 Btn:SetIcon 保持一致。
function CF:GetPreviewResult(root, config)
    local runtime = HbFrame.EFrames and HbFrame.EFrames[root.id]
    if not runtime then return nil end
    local function Find(cb)
        if not cb then return nil end
        if cb.p and cb.p.id == config.id then
            -- 中文注释：优先取实际渲染按钮对应的结果，没有按钮时再读缓存结果。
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

-- 中文注释：以连续图标展示配置，超出区域时复用滚动组件，避免条目增多后整体缩小。
function CF:RenderPreviewGroup()
    -- 中文注释：首次打开或直接刷新时，先初始化延迟模块，避免名称解析访问空的Element模块。
    EnsureModules()
    self.previewGroups = self.previewGroups or {}
    for _, group in ipairs(self.previewGroups) do group:Hide() end
    local root = self.selectedNode.topEleConfig or self.selectedNode.eleConfig
    local bars = {root}
    local y = -4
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
        -- 中文注释：添加按钮占据最后一个预览槽位，空栏时只有该槽位并居中。
        -- 中文注释：把脚本缓存结果展开为独立槽位，保留原配置索引用于点击和右键编辑。
        local slots = {}
        for childIndex, entry in ipairs(entries) do
            local result, results = self:GetPreviewResult(bar, entry)
            if entry.type == const.ELEMENT_TYPE.SCRIPT and results and #results > 0 then
                for resultIndex, value in ipairs(results) do
                    slots[#slots + 1] = {entry=entry, childIndex=childIndex, result=value, results=results, resultIndex=resultIndex}
                end
            else
                -- 中文注释：尚无结果的脚本仍保留一个可编辑的占位图标。
                slots[#slots + 1] = {entry=entry, childIndex=childIndex, result=result, results=results}
            end
        end
        local count = #slots + 1
        -- 中文注释：所有预览元素只为单排类型预留高度，详细名称在悬停提示中显示。
        local cellW, cellH = w + 6, h + 24
        local columns = math_min(count, math_max(1, math_floor((available - 24) / cellW)))
        local rows = math.ceil(count / columns)
        if not horizontal then
            rows = math_min(count, math_max(1, math_floor(150 / cellH)))
            columns = math.ceil(count / rows)
            -- 中文注释：纵向动作条过长时增加可滚动行数，避免横向溢出。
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
        -- 中文注释：图标及末尾加号共用定位，保留左右、上下增长方向。
        local function PositionSlot(frame, index)
            local column = horizontal and index % columns or math_floor(index / rows)
            local row = horizontal and math_floor(index / columns) or index % rows
            if horizontal and reverse then column = columns - 1 - column end
            if not horizontal and reverse then row = rows - 1 - row end
            if horizontal and growth:sub(-3) == "TOP" then row = rows - 1 - row end
            if not horizontal and growth:sub(-4) == "LEFT" then column = columns - 1 - column end
            frame:ClearAllPoints()
            frame:SetPoint("TOPLEFT", group.canvas, "TOPLEFT", column * cellW, -row * cellH)
        end
        -- 中文注释：分组装饰复用独立组件，刷新时隐藏旧分组并清除按钮关联。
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
            -- 中文注释：优先使用配置标题，缺省才使用物品名或类型名称，宏/脚本/物品组均独立标识。
            local title = E:GetDisplayName(entry)
            -- 中文注释：实际返回图标优先于物品图标；宏和脚本无结果时显示问号，不拿配置标题代替内容。
            local icon = result and (result.icon or (result.item and result.item.icon))
            if not icon and entry.type == const.ELEMENT_TYPE.ITEM then icon = entry.extraAttr and entry.extraAttr.icon end
            button.icon:SetTexture(icon or DEFAULT_ICON)
            -- 中文注释：预览与实际按钮复用任务物品角标，未执行回调时读取配置物品信息。
            addon:GetModule("Item"):UpdateQuestOverlay(button, result and result.item or (entry.type == const.ELEMENT_TYPE.ITEM and entry.extraAttr or nil))
            -- 中文注释：预览读取已有回调数量并直接交给文字控件，不比较或计算运行时数值。
            for _, label in ipairs(button.labels) do label:Hide() end
            local textConfig = entry.isUseRootTexts == false and entry or bar
            local function PositionOverlay(label, kind, defaultAnchor, x, y)
                -- 中文注释：预览和实际按钮共用字体样式，默认偏移也保持一致。
                addon:GetModule("Btn"):ApplyOverlayFont(label)
                local settings = textConfig.overlayText and textConfig.overlayText[kind] or {}
                local point = settings.anchor or defaultAnchor
                label:ClearAllPoints()
                label:SetPoint(point, button, point, settings.x or x, settings.y or y)
                label:SetJustifyH(point:find("LEFT") and "LEFT" or point:find("RIGHT") and "RIGHT" or "CENTER")
            end
            local texts = textConfig.texts
            for textIndex, text in ipairs(texts or {}) do
                local label = button.labels[textIndex]
                if not label then label = GUI:CreateText(button, "", 12); button.labels[textIndex] = label end
                local name = result and (result.text or (result.item and result.item.name))
                    or (entry.extraAttr and entry.extraAttr.name) or ""
                if text.text == "%s" then
                    label:SetText(result and result.count)
                else
                    label:SetText((text.text or ""):gsub("%%n", function() return name end))
                end
                label:ClearAllPoints()
                if text.text == "%s" then PositionOverlay(label, "count", "BOTTOMRIGHT", -1, 4)
                elseif text.growth == "LEFT" then label:SetPoint("RIGHT", button, "LEFT", -3, 0)
                elseif text.growth == "RIGHT" then label:SetPoint("LEFT", button, "RIGHT", 3, 0)
                elseif text.growth == "TOP" then label:SetPoint("BOTTOM", button, "TOP", 0, 3)
                else label:SetPoint("TOP", button, "BOTTOM", 0, -3) end
                label:Show()
            end
            -- 中文注释：快捷键预览复用实际按钮的缩写规则，不创建绑定或执行动作。
            if not button.keybindLabel then button.keybindLabel = GUI:CreateText(button, "", 12) end
            button.keybindLabel:Hide()
            if entry.bindKey and entry.bindKey.key then
                local Btn = addon:GetModule("Btn")
                button.keybindLabel:SetText(Btn:GetBindKeyShort(entry.bindKey.key))
                local margin = math_max(2, math_min(8, math_min(w, h) * 0.06))
                PositionOverlay(button.keybindLabel, "keybind", "TOPRIGHT", -1, -3)
                button.keybindLabel:Show()
            end
            -- 中文注释：复用文字组件标识脚本来源；缓存按钮重用时必须清除旧标签。
            if not button.sourceLabel then button.sourceLabel = GUI:CreateText(button, "", 10) end
            button.sourceLabel:Hide()
            local isScript = entry.type == const.ELEMENT_TYPE.SCRIPT
            local sourceType = entry.extraAttr and entry.extraAttr.builtinId and L["Built-in"] or L["Script"]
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
                -- 中文注释：复用实际按钮的暴雪提示逻辑，不执行物品、技能或脚本动作。
                local item = result and result.item
                if item then
                    addon:GetModule("Btn").SetShowGameTooltip({Button=hovered, CbResult=result})
                else
                    GameTooltip:SetText(title)
                end
                if isScript then
                    GameTooltip:AddLine(sourceType .. ": " .. title, 0.4, 0.8, 1, true)
                    if results and #results > 0 then
                        GameTooltip:AddLine(string.format(L["Preview Script Result Count"], #results), 1, 1, 1, true)
                    else
                        GameTooltip:AddLine(L["Preview Script No Results"], 1, 0.85, 0.55, true)
                    end
                end
                GameTooltip:AddLine(L["Preview Navigation Help"], 1, 0.85, 0.55, true)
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
        -- 中文注释：同一来源按可见行或列分段包围，标题放在框内底部，跨行显示续接标记。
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
                    source.titleBackground:SetPoint("BOTTOMLEFT", 1, 1)
                    source.titleBackground:SetPoint("BOTTOMRIGHT", -1, 1)
                    source.titleBackground:SetHeight(16)
                    -- 中文注释：独立鼠标区域只覆盖底部类型行，不拦截图标原有提示和拖拽。
                    source.typeHover = CreateFrame("Frame", nil, source)
                    source.typeHover:SetPoint("BOTTOMLEFT", 1, 1)
                    source.typeHover:SetPoint("BOTTOMRIGHT", -1, 1)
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
                -- 中文注释：记录分段首结果序号，使标题边框随对应图标一起让位。
                source.firstResult = slot.resultIndex or 1
                source:ClearAllPoints()
                source:SetPoint("TOPLEFT", group.canvas, "TOPLEFT", math_min(firstX, lastX) - 2, math.max(firstY, lastY) + 2)
                source:SetSize(math.abs(lastX - firstX) + w + 4, math.abs(lastY - firstY) + h + 20)
                source:SetFrameLevel(group.canvas:GetFrameLevel() + 1)
                local title = E:GetDisplayName(slot.entry)
                -- 中文注释：物品元素按实际子类型区分技能、装备等，其他元素复用本地化类型名。
                local attr = slot.entry.extraAttr or {}
                local kind = GetElementTypeLabel(slot.entry)
                if slot.entry.type == const.ELEMENT_TYPE.ITEM then
                    kind = const.ItemTypeOptions[attr.type] or L["Item"]
                elseif slot.entry.type == const.ELEMENT_TYPE.SCRIPT and attr.builtinId then
                    kind = L["Built-in"]
                end
                source.categoryLabel:SetText(kind)
                -- 中文注释：悬停类型行显示来源名称与当前结果详情；刷新时替换闭包，避免复用旧配置。
                source.typeHover:SetScript("OnEnter", function(hovered)
                    if self.sortSource then return end
                    HighlightSource(slot.entry, true)
                    GameTooltip:SetOwner(hovered, "ANCHOR_RIGHT")
                    local result = slot.result
                    if result and result.item then
                        addon:GetModule("Btn").SetShowGameTooltip({Button=hovered, CbResult=result})
                        GameTooltip:AddLine(kind .. ": " .. title, 0.4, 0.8, 1, true)
                    else
                        GameTooltip:SetText(title)
                        GameTooltip:AddLine(kind, 0.4, 0.8, 1, true)
                    end
                    if attr.builtinId then GameTooltip:AddLine("ID: " .. attr.builtinId, 1, 1, 1)
                    elseif attr.id then GameTooltip:AddLine("ID: " .. tostring(attr.id), 1, 1, 1) end
                    if slot.entry.type == const.ELEMENT_TYPE.SCRIPT then
                        if slot.results and #slot.results > 0 then
                            GameTooltip:AddLine(string.format(L["Preview Script Result Count"], #slot.results), 1, 1, 1, true)
                        else
                            GameTooltip:AddLine(L["Preview Script No Results"], 1, 0.85, 0.55, true)
                        end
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
                    group.buttons[index].sourceGroup = source
                end
                HighlightSource(slot.entry, false)
            end
            first = last + 1
        end
        -- 中文注释：加号入口始终放在预览组最后，独立于排序目标，不参与拖拽。
        if not group.addAction then
            group.addAction = GUI:CreateButton(group.canvas, "+", w, h)
            group.addAction:SetScript("OnEnter", function(hovered)
                GameTooltip:SetOwner(hovered, "ANCHOR_RIGHT")
                GameTooltip:SetText(L["Add Button"])
                GameTooltip:Show()
            end)
            group.addAction:SetScript("OnLeave", function(hovered)
                if GameTooltip:IsOwned(hovered) then GameTooltip:Hide() end
            end)
            group.addAction:SetScript("OnHide", function(hidden)
                if GameTooltip:IsOwned(hidden) then GameTooltip:Hide() end
            end)
        end
        group.addAction:SetSize(w, h)
        PositionSlot(group.addAction, #slots)
        -- 中文注释：空白画布和加号都可接收外部拖入，已有图标只负责插入，不替换原配置。
        local function ReceiveDrop() self:ReceiveCursorContent(bar) end
        group:EnableMouse(true)
        group:SetScript("OnReceiveDrag", ReceiveDrop)
        group.canvas:EnableMouse(true)
        group.canvas:SetScript("OnReceiveDrag", ReceiveDrop)
        self.previewScroll.content:EnableMouse(true)
        self.previewScroll.content:SetScript("OnReceiveDrag", ReceiveDrop)
        self.previewPanel:EnableMouse(true)
        self.previewPanel:SetScript("OnReceiveDrag", ReceiveDrop)
        group.addAction:SetScript("OnReceiveDrag", ReceiveDrop)
        group.addAction:SetScript("OnClick",function(clicked)
            if self:ReceiveCursorContent(bar) then return end
            self:OpenPreviewAddMenu(clicked,bar)
        end)
        -- 中文注释：外部游标复用排序的固定槽位和指数缓动，松手前仅移动预览而不写配置。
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
            if not cursorID or self.sortSource or InCombatLockdown() or not self.previewPanel:IsMouseOver() then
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
            -- 中文注释：只在配置边界插入，不能把新物品插到同一脚本结果的中间。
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
        y = y-group:GetHeight()-12
    end
    self.previewScroll.content:SetHeight(-y)
    self.previewScroll:Refresh()
end

function CF:SelectNode(nodeInfo)
    local oldType = self.selectedNode and self.selectedNode.eleConfig.type
    self.selectedNode = nodeInfo
    self.isImportView = false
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

-- 中文注释：搭建标题、页签、滚动内容和底部操作组成的主内容外壳。
function CF:CreateRightPanel(parent)
    local right = CreateFrame("Frame", nil, parent)
    right:SetPoint("TOPLEFT", parent, "TOPLEFT", LEFT_WIDTH, -1)
    right:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -1, 1)

    local header = CreateFrame("Frame", nil, right)
    header:SetPoint("TOPLEFT", right, "TOPLEFT", 0, 0)
    header:SetPoint("TOPRIGHT", right, "TOPRIGHT", 0, 0)
    header:SetHeight(HEADER_HEIGHT)
    GUI:CreateSurface(header, GUI.Colors.header)
    -- 中文注释：标题区使用统一纯色表面，不再叠加横幅背景。
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() parent:StartMoving() end)
    header:SetScript("OnDragStop", function() parent:StopMovingOrSizing() end)

    local headerTitle = GUI:CreateText(header, L["Settings"], GUI.Fonts.size_title)
    headerTitle:SetPoint("LEFT", header, "LEFT", 28, 0)
    headerTitle:SetPoint("RIGHT", header, "RIGHT", -220, 0)
    headerTitle:SetJustifyH("LEFT")
    headerTitle:SetWordWrap(false)
    headerTitle:SetTextColor(unpack(GUI.Colors.text))
    self.headerTitle = headerTitle

    local closeBtn = GUI:CreateCloseButton(header, function() parent:Hide() end)
    closeBtn:SetSize(28, 28)
    closeBtn:SetPoint("TOPRIGHT", header, "TOPRIGHT", -16, -14)
    self.headerCloseButton = closeBtn

    local tabBar = CreateFrame("Frame", nil, right)
    tabBar:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, 0)
    tabBar:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", 0, 0)
    tabBar:SetHeight(TAB_HEIGHT)
    GUI:CreateSurface(tabBar, GUI.Colors.header)
    -- 中文注释：选项卡容器必须保存给 BuildTabs 和导入页使用，移除装饰线不能移除该引用。
    self.tabBar = tabBar
    -- 中文注释：移除底部操作栏，窗口保留右上角关闭与 Esc，正文直接延伸至底部。

    -- 中文注释：预览固定于正文上方，裁切独立画布，不使用安全动作按钮。
    local preview = CreateFrame("Frame", nil, right)
    preview:SetHeight(180)
    preview:SetClipsChildren(true)
    preview:Hide()
    GUI:CreateSurface(preview, GUI.Colors.rowOdd)
    local caption = GUI:CreateText(preview, L["Live Preview"], GUI.Fonts.size_normal)
    caption:Hide()
    -- 中文注释：预览复用通用滚动组件，保持图标尺寸并为帮助入口保留空间。
    local previewScroll = GUI:CreateScrollFrame(preview)
    previewScroll:SetPoint("TOPLEFT", 0, -4)
    previewScroll:SetPoint("BOTTOMRIGHT", -32, 4)
    self.previewPanel, self.previewScroll = preview, previewScroll
    self.previewButtons = {}
    -- 中文注释：说明改为点击问号查看，预览底部不再保留说明文字区。
    local previewHelp = GUI:CreateHelpButton(preview, preview, L["Preview Interaction Help"], {click=true})
    previewHelp:ClearAllPoints()
    previewHelp:SetPoint("TOPRIGHT",preview,"TOPRIGHT",-8,-8)
    previewHelp:SetSize(20,20)
    previewHelp:SetFrameLevel(preview:GetFrameLevel()+30)

    local contentScroll = GUI:CreateScrollFrame(right)
    local function layoutContent()
        contentScroll:ClearAllPoints()
        preview:ClearAllPoints()
        -- 中文注释：预览固定在标题下、选项卡上方，切换选项卡时保持预览位置不变。
        preview:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 12, -4)
        preview:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", -12, -4)
        tabBar:ClearAllPoints()
        local navigationAnchor = preview:IsShown() and preview or header
        -- 中文注释：选项卡仍铺满右侧宽度，不继承预览区域的左右缩进。
        tabBar:SetPoint("TOPLEFT", right, "TOPLEFT", 0, -(HEADER_HEIGHT + (preview:IsShown() and (preview:GetHeight() + 4) or 0)))
        tabBar:SetPoint("TOPRIGHT", right, "TOPRIGHT", 0, -(HEADER_HEIGHT + (preview:IsShown() and (preview:GetHeight() + 4) or 0)))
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

    -- 中文注释：添加菜单打开的是独立创建页，不在可见页签中；重建布局时不能将它重置为设置页。
    local isCreateView = self.selectedTabKey == "create" and eleConfig.type == const.ELEMENT_TYPE.BAR
    if not isCreateView and not HasTab(tabs, self.selectedTabKey) then
        self.selectedTabKey = tabs[1].key
    end

    self.tabBar:Show()
    local barW = self.tabBar:GetWidth()
    if barW < 10 then barW = FRAME_WIDTH - LEFT_WIDTH - 2 end

    local tg = GUI:CreateTabGroup(self.tabBar, tabs, {
        width = barW,
        height = TAB_HEIGHT,
        selected = self.selectedTabKey,
        onClick = function(key) CF:SelectTab(key) end,
    })
    tg.frame:SetPoint("LEFT", self.tabBar, "LEFT", 0, 0)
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

-- 中文注释：按配置对象重新定位节点，避免排序、复制或复用预览框体后跳转到旧索引。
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
            self.selectedTabKey = "settings"
            self:SelectNode(target)
            self:BuildTree()
            return
        end
    end
end

-- 中文注释：从配置绘制静态示意；点击仅导航，不运行回调、宏、脚本或冷却 API。
function CF:RefreshPreview()
    if not self.previewPanel then return end
    local visible = self.selectedNode and not self.isImportView
    self.previewPanel:SetShown(visible and true or false)
    if self.LayoutRightPanel then self.LayoutRightPanel() end
    if visible then self:RenderPreviewGroup() end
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

-- 中文注释：为每组设置项绘制克制的交替底色和分隔线。
local function CreateSettingsRow(parent, xOff, yOff, width, height)
    settingsRowIndex = settingsRowIndex + 1
    local bg = parent:CreateTexture(nil, "BACKGROUND", nil, -5)
    bg:SetTexture("Interface\\Buttons\\WHITE8x8")
    bg:SetPoint("TOPLEFT", parent, "TOPLEFT", xOff, yOff + 4)
    bg:SetSize(width, height + 8)
    bg:SetColorTexture(unpack(settingsRowIndex % 2 == 0 and GUI.Colors.rowEven or GUI.Colors.rowOdd))


end

local function LayoutWidget(widget, parent, yOff, xOff)
    xOff = xOff or PADDING + 10
    local rowX = xOff - 10
    local rowWidth = parent:GetWidth() - rowX - 18
    if widget.LayoutAsRow then widget:LayoutAsRow(rowWidth - 16) end
    local height = math_max(32, widget:GetHeight())
    CreateSettingsRow(parent, rowX, yOff, rowWidth, height)
    widget:SetPoint("TOPLEFT", parent, "TOPLEFT", rowX + 8, yOff)
    return yOff - height - 12
end

-- Helper: layout multiple widgets on the same row, returns next yOffset
local function LayoutRow(widgets, parent, yOff, xOff, gap, options)
    xOff = xOff or PADDING + 10
    gap = gap or 16
    -- 中文注释：窄窗口将普通多列设置转为单列；带开关的规则组合仍保留右侧动作组。
    if parent:GetWidth() < 700 and not (options and options.rightGroup) then
        for _, widget in ipairs(widgets) do
            widget:ClearAllPoints()
            yOff = LayoutWidget(widget, parent, yOff, xOff)
        end
        return yOff
    end
    local rowX = xOff - 10
    local rowWidth = parent:GetWidth() - rowX - 18
    -- 中文注释：与单控件行保持左右各 8 的留白，避免组合行超出设置底纹。
    local targetWidth = (rowWidth - 16 - gap * (#widgets - 1)) / #widgets
    local maxH = 0
    local curX = rowX + 8
    local widths = {}
    -- 中文注释：规则组合行让首个带标签控件伸展，后续控件保留固定宽度，整组贴齐单控件行右边缘。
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
        -- 中文注释：先计算整行高度再居中定位，修复开关和下拉框高度不同造成的上下错位。
        w:ClearAllPoints()
        w:SetPoint("TOPLEFT", parent, "TOPLEFT", curX, yOff - (maxH - w:GetHeight()) / 2)
        curX = curX + widths[i] + gap
    end
    CreateSettingsRow(parent, rowX, yOff, rowWidth, maxH)
    return yOff - maxH - 12
end

-- Helper: create a section divider
local function SectionDivider(parent, label, yOff, width)
    -- 中文注释：章节仅保留文字标题，以间距建立层级，不再绘制长线和菱形装饰。
    local d = GUI:CreateText(parent, label, GUI.Fonts.size_header)
    d:SetPoint("TOPLEFT", parent, "TOPLEFT", PADDING + 4, yOff - 2)
    return yOff - 36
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
    -- 中文注释：限制阅读宽度，避免大窗口下标签与控件相距过远。
    local contentW = math_min(900, self.contentScroll:GetWidth() - 30)
    parent:SetWidth(contentW)
    settingsRowIndex = 0

    if tabKey == "settings" then
        if eleConfig.type == const.ELEMENT_TYPE.BAR then
            self:RenderBarSettings(parent, eleConfig, contentW)
        else
            self:RenderElementSettings(parent, eleConfig, topEleConfig, contentW)
        end
    elseif tabKey == "display" then
        -- 中文注释：显示规则页只处理加载和状态规则，不再混入外观控件。
        self:RenderDisplay(parent, eleConfig, topEleConfig, contentW)
    elseif tabKey == "appearance" then
        -- 中文注释：外观由可复用子面板顺序组合，统一管理各区块高度。
        local height = 0
        local function AppendPanel(render)
            local panel = CreateFrame("Frame", nil, parent)
            panel:SetWidth(contentW)
            panel:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -height)
            render(panel)
            height = height + panel:GetHeight()
        end
        if eleConfig.type == const.ELEMENT_TYPE.BAR then
            AppendPanel(function(panel) self:RenderBarAppearance(panel, eleConfig, contentW) end)
        end
        AppendPanel(function(panel) self:RenderText(panel, eleConfig, topEleConfig, contentW) end)
        parent:SetHeight(height)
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

-------------------------------------------------------------------------------
-- Bar Settings Tab
-------------------------------------------------------------------------------

function CF:RenderBarSettings(parent, eleConfig, contentW)
    local yOff = -PADDING

    -- === Basic Section ===
    yOff = SectionDivider(parent, L["Basic"], yOff, contentW - 20)

    -- Title + Icon (same row)
    local titleInput = GUI:CreateInput(parent, {
        get = function() return eleConfig.title or "" end,
        set = function(v)
            eleConfig.title = v
            self:BuildTree()
        end,
    })
    titleInput = GUI:VGroup(parent, L["Title"], titleInput)

    local iconInput = GUI:CreateIconInput(parent, {
        defaultIcon = DEFAULT_ICON,
        ---@diagnostic disable-next-line: return-type-mismatch
        get = function() return (eleConfig.icon) end,
        set = function(v)
            eleConfig.icon = v
            self:BuildTree()
            HbFrame:ReloadEframeUI(eleConfig)
            self:SelectTab(self.selectedTabKey)
        end,
    })
    iconInput = GUI:VGroup(parent, L["Element Icon ID or Path"], iconInput)
    yOff = LayoutRow({titleInput, iconInput}, parent, yOff, PADDING + 10)

    -- Flyout mode
    local flyoutSwitch = GUI:CreateSwitch(parent, {
        label = L["Flyout"],
        get = function() return eleConfig.flyout == true end,
        set = function(v)
            eleConfig.flyout = v or nil
            HbFrame:ReloadEframeUI(eleConfig)
            self:BuildTabs(eleConfig)
            self:SelectTab(self.selectedTabKey)
        end,
    })
    yOff = LayoutWidget(flyoutSwitch, parent, yOff, PADDING + 10)
    parent:SetHeight(math_abs(yOff) + PADDING)
end

-- 中文注释：按钮栏外观独立承载尺寸、排列、边框和位置设置。
function CF:RenderBarAppearance(parent, eleConfig, contentW)
    local yOff = -PADDING
    local qualitySwitch = GUI:CreateSwitch(parent, {
        label = L["Show Item Quality Color"],
        get = function() return eleConfig.isShowQualityBorder end,
        set = function(v)
            eleConfig.isShowQualityBorder = v
            HbFrame:ReloadEframeUI(eleConfig)
        end,
    })
    yOff = LayoutWidget(qualitySwitch, parent, yOff, PADDING + 10)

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
    growthDD = GUI:VGroup(parent, L["Direction of elements growth"], growthDD)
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

    -- 中文注释：锚点与偏移属于高级设置，仅保存本次窗口的展开状态，不修改配置结构。
    local advanced = GUI:CreateButton(parent, (self.showAdvancedPosition and "− " or "+ ") .. L["Advanced Position Settings"], contentW - 48, 28)
    advanced:SetPoint("TOPLEFT", parent, "TOPLEFT", PADDING + 10, yOff)
    advanced:SetScript("OnClick", function()
        self.showAdvancedPosition = not self.showAdvancedPosition
        self:SelectTab(self.selectedTabKey)
    end)
    yOff = yOff - 42
    if not self.showAdvancedPosition then
        parent:SetHeight(math_abs(yOff) + PADDING)
        return
    end

    -- === Position Section ===
    yOff = SectionDivider(parent, L["Position"], yOff, contentW - 20)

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
        -- 中文注释：物品编辑框接受背包物品和技能书技能，自动切换类型并提交修改。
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

    elseif eleConfig.type == const.ELEMENT_TYPE.SCRIPT then
        -- ============== SCRIPT: title, icon, multiline script content =============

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

        local script = E:ToScript(eleConfig)
        -- 中文注释：内置列表只允许编辑通用属性，不暴露脚本内容。
        if not script.extraAttr.builtinId then
        local scriptInput = GUI:CreateMultiLineInput(parent, {
            label = L["Script"], width = contentW - 40, height = 200,
            get = function() return script.extraAttr and script.extraAttr.script or "" end,
            validate = function(val)
                local func, loadstringErr = loadstring(val)
                if not func then
                    Config.ShowErrorDialog(L["Illegal script."] .. " " .. tostring(loadstringErr))
                    return false
                end
                local status, pcallErr = pcall(func())
                if not status then
                    Config.ShowErrorDialog(L["Illegal script."] .. " " .. tostring(pcallErr))
                    return false
                end
                return true
            end,
            set = function(v)
                if script.extraAttr then script.extraAttr.script = v end
                HbFrame:ReloadEframeUI(topEleConfig)
            end,
        })
        yOff = LayoutWidget(scriptInput, parent, yOff, PADDING + 10)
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

    -- Load condition
    yOff = SectionDivider(parent, L["Load Rule"], yOff, contentW - 20)

    -- isLoad toggle
    local loadSwitch = GUI:CreateSwitch(parent, {
        label = L["Load"],
        get = function()
            if eleConfig.loadCond then return eleConfig.loadCond.LoadCond end
            return true
        end,
        set = function(v)
            if not eleConfig.loadCond then eleConfig.loadCond = {} end
            eleConfig.loadCond.LoadCond = v
            HbFrame:ReloadEframeUI(topEleConfig or eleConfig)
        end,
    })
    yOff = LayoutWidget(loadSwitch, parent, yOff, PADDING + 10)

    -- BAR-only: mouseEnter, combat condition
    if isRoot then
        local mouseSwitch = GUI:CreateSwitch(parent, {
            label = L["Whether to show the bar menu when the mouse enter."],
            get = function() return eleConfig.isDisplayMouseEnter end,
            set = function(v)
                eleConfig.isDisplayMouseEnter = v
                HbFrame:ReloadEframeUI(eleConfig)
            end,
        })
        yOff = LayoutWidget(mouseSwitch, parent, yOff, PADDING + 10)

        -- Combat condition toggle + select (same row)
        local combatSwitch = GUI:CreateSwitch(parent, {
            label = L["Combat Load Condition"],
            get = function() return eleConfig.loadCond and eleConfig.loadCond.CombatCond ~= nil end,
            set = function(v)
                if not eleConfig.loadCond then eleConfig.loadCond = {} end
                if v then
                    eleConfig.loadCond.CombatCond = eleConfig.loadCond.CombatCond or false
                else
                    eleConfig.loadCond.CombatCond = nil
                end
                self:SelectTab(self.selectedTabKey)
            end,
        })

        if eleConfig.loadCond and eleConfig.loadCond.CombatCond ~= nil then
            local combatOpts = {}
            for k, v in pairs(const.LoadCondCombatOptions) do
                tinsert(combatOpts, { value = k, text = v })
            end
            local combatDD = GUI:CreateDropdown(parent, {
                label = "",
                options = combatOpts,
                get = function() return eleConfig.loadCond.CombatCond end,
                set = function(v)
                    eleConfig.loadCond.CombatCond = v
                end,
            })
            yOff = LayoutRow({combatSwitch, combatDD}, parent, yOff, PADDING + 10)
        else
            yOff = LayoutWidget(combatSwitch, parent, yOff, PADDING + 10)
        end
    end

    -- Class filter (both root and child)
    local classSwitch = GUI:CreateSwitch(parent, {
        label = L["Enable Class Settings"],
        get = function() return eleConfig.loadCond and eleConfig.loadCond.ClassCond ~= nil end,
        set = function(v)
            if not eleConfig.loadCond then eleConfig.loadCond = {} end
            if v then
                if not eleConfig.loadCond.ClassCond then
                    eleConfig.loadCond.ClassCond = {}
                end
            else
                eleConfig.loadCond.ClassCond = nil
            end
            self:SelectTab(self.selectedTabKey)
        end,
    })
    yOff = LayoutWidget(classSwitch, parent, yOff, PADDING + 10)

    if eleConfig.loadCond and eleConfig.loadCond.ClassCond then
        for classId, className in pairs(const.ClassOptions) do
            local cSwitch = GUI:CreateSwitch(parent, {
                label = className,
                get = function()
                    return eleConfig.loadCond.ClassCond[classId] == true
                end,
                set = function(v)
                    eleConfig.loadCond.ClassCond[classId] = v or nil
                end,
            })
            yOff = LayoutWidget(cSwitch, parent, yOff, PADDING + 20)
        end
    end

    -- Display Rule
    yOff = SectionDivider(parent, L["Display Rule"], yOff, contentW - 20)

    -- 中文注释：规则说明改为标签旁问号悬浮提示，正文只保留设置项。
    local ruleOpts = {
        { value = "hide", text = L["Hide Button"] },
        { value = "gray", text = L["Desaturate Icon"] },
    }

    -- Unlearned (switch + dropdown same row)
    local unlearnedSwitch = GUI:CreateSwitch(parent, {
        label = L["Not Owned"],
        help = L["Not Owned Rule Help"],
        get = function() return eleConfig.displayRule and eleConfig.displayRule.unlearned ~= nil end,
        set = function(v)
            if not eleConfig.displayRule then eleConfig.displayRule = {} end
            if v then
                eleConfig.displayRule.unlearned = eleConfig.displayRule.unlearned or "hide"
            else
                eleConfig.displayRule.unlearned = nil
            end
            self:SelectTab(self.selectedTabKey)
        end,
    })

    if eleConfig.displayRule and eleConfig.displayRule.unlearned then
        local unlearnedDD = GUI:CreateDropdown(parent, {
            label = "", width = 160,
            options = ruleOpts,
            get = function() return eleConfig.displayRule.unlearned end,
            set = function(v) eleConfig.displayRule.unlearned = v end,
        })
        yOff = LayoutRow({unlearnedSwitch, unlearnedDD}, parent, yOff, PADDING + 10, nil, { rightGroup = true })
    else
        yOff = LayoutWidget(unlearnedSwitch, parent, yOff, PADDING + 10)
    end

    -- Unusable (switch + dropdown same row)
    local unusableSwitch = GUI:CreateSwitch(parent, {
        label = L["Not Usable"],
        help = L["Not Usable Rule Help"],
        get = function() return eleConfig.displayRule and eleConfig.displayRule.unusable ~= nil end,
        set = function(v)
            if not eleConfig.displayRule then eleConfig.displayRule = {} end
            if v then
                eleConfig.displayRule.unusable = eleConfig.displayRule.unusable or "gray"
            else
                eleConfig.displayRule.unusable = nil
            end
            self:SelectTab(self.selectedTabKey)
        end,
    })

    if eleConfig.displayRule and eleConfig.displayRule.unusable then
        local unusableDD = GUI:CreateDropdown(parent, {
            label = "", width = 160,
            options = ruleOpts,
            get = function() return eleConfig.displayRule.unusable end,
            set = function(v) eleConfig.displayRule.unusable = v end,
        })
        yOff = LayoutRow({unusableSwitch, unusableDD}, parent, yOff, PADDING + 10, nil, { rightGroup = true })
    else
        yOff = LayoutWidget(unusableSwitch, parent, yOff, PADDING + 10)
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

    -- Use root settings (for child elements)
    if not isRoot then
        local useRootSwitch = GUI:CreateSwitch(parent, {
            label = L["Use root element settings"],
            get = function() return eleConfig.isUseRootTexts end,
            set = function(v)
                eleConfig.isUseRootTexts = v
                self:SelectTab(self.selectedTabKey)
            end,
        })
        yOff = LayoutWidget(useRootSwitch, parent, yOff, PADDING + 10)

        if eleConfig.isUseRootTexts then
            parent:SetHeight(math_abs(yOff) + PADDING)
            return
        end
    end

    -- Helper: check if a text expr exists in texts array
    local function hasTextExpr(expr)
        if not eleConfig.texts then return false end
        for _, t in ipairs(eleConfig.texts) do
            if t.text == expr then return true end
        end
        return false
    end

    local function getTextGrowth(expr)
        if not eleConfig.texts then return nil end
        for _, t in ipairs(eleConfig.texts) do
            if t.text == expr then return t.growth end
        end
        return nil
    end

    -- Item Name toggle (%n) + growth direction (same row when enabled)
    local nameSwitch = GUI:CreateSwitch(parent, {
        label = L["Item Name"],
        get = function() return hasTextExpr("%n") end,
        set = function()
            if not eleConfig.texts then eleConfig.texts = {} end
            for i, t in ipairs(eleConfig.texts) do
                if t.text == "%n" then
                    table.remove(eleConfig.texts, i)
                    HbFrame:ReloadEframeUI(updateId)
                    self:SelectTab(self.selectedTabKey)
                    return
                end
            end
            tinsert(eleConfig.texts, Text:New("%n"))
            HbFrame:ReloadEframeUI(updateId)
            self:SelectTab(self.selectedTabKey)
        end,
    })

    if hasTextExpr("%n") then
        local tgOpts = {}
        for k, v in pairs(const.TextGrowthOptions) do
            tinsert(tgOpts, { value = k, text = v })
        end
        local nameGrowthDD = GUI:CreateDropdown(parent, {
            width = 140,
            options = tgOpts,
            get = function() return getTextGrowth("%n") end,
            set = function(v)
                if eleConfig.texts then
                    for _, t in ipairs(eleConfig.texts) do
                        if t.text == "%n" then
                            t.growth = v
                            HbFrame:ReloadEframeUI(updateId)
                            return
                        end
                    end
                end
            end,
        })
        nameGrowthDD = GUI:VGroup(parent, L["Text Growth"], nameGrowthDD)
        yOff = LayoutRow({nameSwitch, nameGrowthDD}, parent, yOff, PADDING + 10)
    else
        yOff = LayoutWidget(nameSwitch, parent, yOff, PADDING + 10)
    end

    -- Item Count toggle (%s)
    local countSwitch = GUI:CreateSwitch(parent, {
        label = L["Item Count"],
        get = function() return hasTextExpr("%s") end,
        set = function()
            if not eleConfig.texts then eleConfig.texts = {} end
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

    -- 中文注释：两类覆盖文字复用同一组位置控件，继承规则与现有文本设置一致。
    local anchors = {}
    for _, point in ipairs({"TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "CENTER", "RIGHT", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT"}) do
        anchors[#anchors + 1] = {value=point, text=(const.AnchorPosOptions and const.AnchorPosOptions[point]) or point}
    end
    for _, entry in ipairs({{key="keybind", label="Shortcut Text Position", anchor="TOPRIGHT"},
        {key="count", label="Count / Charges Position", anchor="BOTTOMRIGHT"}}) do
        local key, defaultAnchor = entry.key, entry.anchor
        local function GetSettings()
            return eleConfig.overlayText and eleConfig.overlayText[key] or {}
        end
        local function SetSetting(field, value)
            eleConfig.overlayText = eleConfig.overlayText or {}
            eleConfig.overlayText[key] = eleConfig.overlayText[key] or {}
            eleConfig.overlayText[key][field] = value
            HbFrame:ReloadEframeUI(updateId)
        end
        yOff = SectionDivider(parent, L[entry.label], yOff, contentW - 20)
        local anchor = GUI:CreateDropdown(parent, {width=140, options=anchors,
            get=function() return GetSettings().anchor or defaultAnchor end,
            set=function(v) SetSetting("anchor", v) end})
        yOff = LayoutWidget(anchor, parent, yOff, PADDING + 10)
        -- 中文注释：复用位置相对偏移的滑动加输入组件，默认值与按钮实际渲染保持一致。
        local offsetSliders = {}
        for _, axis in ipairs({"x", "y"}) do
            local field = axis
            local defaultValue = field == "x" and -1 or (key == "keybind" and -3 or 4)
            local currentValue = GetSettings()[field] or defaultValue
            offsetSliders[#offsetSliders + 1] = GUI:CreateSlider(parent, {
                label = L[field == "x" and "Horizontal Offset" or "Vertical Offset"],
                min = math_min(-100, currentValue), max = math_max(100, currentValue), step = 1,
                get = function() return GetSettings()[field] or defaultValue end,
                set = function(v) SetSetting(field, v) end,
            })
        end
        yOff = LayoutRow(offsetSliders, parent, yOff, PADDING + 10)
    end

    parent:SetHeight(math_abs(yOff) + PADDING)
end

-------------------------------------------------------------------------------
-- Create Tab (add child elements to BAR) — sub-tab based
-------------------------------------------------------------------------------

CF._createSubTab = "item"
CF._createState = {}

function CF:RenderCreate(parent, eleConfig, contentW)
    EnsureModules()
    local yOff = -PADDING

    -- 中文注释：创建错误在表单内显示，保留输入；异步回调只更新仍在编辑的创建页。
    local feedback = GUI:CreateDescription(parent, "", contentW - 48)
    feedback:SetTextColor(1, 0.48, 0.34, 1)
    local function ShowCreateError(message)
        if self.selectedTabKey ~= "create" or not self.selectedNode or self.selectedNode.eleConfig ~= eleConfig then return end
        feedback:SetText(message or "")
        parent:SetHeight(math_abs(yOff) + PADDING + feedback:GetStringHeight() + 12)
        if self.contentScroll.Refresh then self.contentScroll:Refresh() end
    end
    -- 中文注释：创建完成后按对象定位新节点，并同步展开树、预览和内容表单。
    local function FinishCreate(element)
        self:SelectPreviewElement(element)
    end

    -- 中文注释：类型由标题区添加菜单直接决定，不再要求玩家切换创建页和物品类型。
    local sub = CF._createSubTab or "item"
    local labels = { spell = L["Spell"], item = L["Item"], macro = L["Macro"], script = L["Script"], builtin = L["Built-in"] }
    yOff = SectionDivider(parent, L["Add Button"] .. " · " .. (labels[sub] or L["ItemGroup"]), yOff, contentW - 20)

    if sub == "item" or sub == "spell" then
        if not CF._createState[sub] then CF._createState[sub] = {} end
        local s = CF._createState[sub]
        s.itemType = sub == "spell" and const.ITEM_TYPE.SPELL or const.ITEM_TYPE.ITEM

        local valInput = GUI:CreateInput(parent, {
            get = function() return s.itemVal or "" end,
            set = function(v)
                s.itemVal = v
                ShowCreateError(nil)
                -- 中文注释：请求序号使后提交的输入取代旧重试，防止重复创建或使用过期输入。
                s.request = (s.request or 0) + 1
                local request = s.request
                -- Auto-create on input (matching original Config.lua behavior)
                if sub == "spell" then v = tostring(v):match("spell:(%d+)") or v end
                local itemType = s.itemType or const.ITEM_TYPE.ITEM
                local r = Config.VerifyItemAttr(itemType, v)
                if r:is_ok() then
                    local newElement = E:New(
                        nil,
                        const.ELEMENT_TYPE.ITEM)
                    local item = E:ToItem(newElement)
                    item.extraAttr = U.Table.DeepCopyDict(r:unwrap())
                    item.icon = item.extraAttr.icon
                    tinsert(eleConfig.elements, item)
                    HbFrame:ReloadEframeUI(eleConfig)
                    s.itemVal = nil
                    FinishCreate(item)
                else
                    -- Async retry for ITEM/EQUIPMENT/TOY
                    if itemType == const.ITEM_TYPE.ITEM or itemType == const.ITEM_TYPE.EQUIPMENT or itemType == const.ITEM_TYPE.TOY then
                        local attempts = 0
                        local function retryVerify()
                            if s.request ~= request or self.selectedTabKey ~= "create" or not self.selectedNode or self.selectedNode.eleConfig ~= eleConfig then return end
                            attempts = attempts + 1
                            local r2 = Config.VerifyItemAttr(itemType, v)
                            if r2:is_ok() then
                                local newElement = E:New(
                                    nil,
                                    const.ELEMENT_TYPE.ITEM)
                                local item = E:ToItem(newElement)
                                item.extraAttr = U.Table.DeepCopyDict(r2:unwrap())
                                item.icon = item.extraAttr.icon
                                tinsert(eleConfig.elements, item)
                                HbFrame:ReloadEframeUI(eleConfig)
                                s.itemVal = nil
                                FinishCreate(item)
                            elseif attempts < 8 then
                                C_Timer.After(0.2, retryVerify)
                            else
                                ShowCreateError(L["Invalid item input, please check and re-enter."])
                            end
                        end
                        C_Timer.After(0.2, retryVerify)
                    else
                        ShowCreateError(r:unwrap_err())
                    end
                end
            end,
        })
        -- 中文注释：只为创建输入启用拖入，不改变其他文本框的输入含义。
        valInput.editbox:SetScript("OnReceiveDrag", function(editbox)
            local kind, id, _, spellID = GetCursorInfo()
            local value = sub == "spell" and kind == "spell" and spellID or sub == "item" and kind == "item" and id
            if value then
                editbox:SetText(tostring(value))
                editbox:SetFocus()
                ClearCursor()
            end
        end)
        valInput = GUI:VGroup(parent, sub == "spell" and L["Spell name or spell id"] or L["Item name or item id"], valInput)
        yOff = LayoutWidget(valInput, parent, yOff, PADDING + 10)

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

        local contentInput = GUI:CreateMultiLineInput(parent, {
            label = L["Macro"], width = contentW - 40, height = 200,
            get = function() return s.content or "" end,
            validate = function(val)
                s.content = val
                if not s.title or strtrim(s.title) == "" then
                    ShowCreateError(L["Enter a button title before applying content."])
                    return false
                end
                if Macro and Macro.Ast then
                    local macroAstR = Macro:Ast(val)
                    if macroAstR:is_err() then
                        ShowCreateError(macroAstR:unwrap_err())
                        return false
                    end
                    addon.G.tmpMacroAst = macroAstR:unwrap()
                end
                return true
            end,
            set = function(val)
                s.content = val
                if s.title and s.title ~= "" and val and val ~= "" then
                    local newMacro = E:New(
                        Config.GetNewElementTitle(s.title, eleConfig.elements),
                        const.ELEMENT_TYPE.MACRO)
                    newMacro = E:ToMacro(newMacro)
                    newMacro.extraAttr.macro = val
                    if addon.G.tmpMacroAst then
                        newMacro.extraAttr.ast = U.Table.DeepCopy(addon.G.tmpMacroAst)
                        local events = Macro:GetEventsFromAst(newMacro.extraAttr.ast)
                        if events then
                            newMacro.listenEvents = events
                        end
                    end
                    tinsert(eleConfig.elements, newMacro)
                    HbFrame:ReloadEframeUI(eleConfig)
                    s.title = nil
                    s.content = nil
                    FinishCreate(newMacro)
                end
            end,
        })
        yOff = LayoutWidget(contentInput, parent, yOff, PADDING + 10)

    elseif sub == "builtin" then
        -- 中文注释：分类按钮复用创建完成流程，保存稳定标识而非复制脚本。
        for _, entry in ipairs({
            {id="foodDrink", label="Food and Drink"}, {id="bandage", label="Bandages"},
            {id="scroll", label="Scrolls"}, {id="potion", label="Potions"},
        -- 中文注释：保留全部药水入口兼容特殊效果，新增标准回血、回蓝与合剂分类。
        {id="healingPotion", label="Healing Potions"}, {id="manaPotion", label="Mana Potions"},
        {id="flask", label="Flasks"},
        }) do
            local builtinId, title = entry.id, L[entry.label]
            local button = GUI:CreateButton(parent, title, 220, 30)
            button:SetScript("OnClick", function()
                local element = E:New(nil, const.ELEMENT_TYPE.SCRIPT)
                element.extraAttr = {builtinId = builtinId}
                tinsert(eleConfig.elements, element)
                HbFrame:ReloadEframeUI(eleConfig)
                FinishCreate(element)
            end)
            yOff = LayoutWidget(button, parent, yOff, PADDING + 10)
        end
    elseif sub == "script" then
        -- === Create Script ===
        if not CF._createState.script then CF._createState.script = {} end
        local s = CF._createState.script

        local titleInput = GUI:CreateInput(parent, {
            width = 250,
            get = function() return s.title or "" end,
            set = function(v) s.title = v end,
        })
        titleInput = GUI:VGroup(parent, L["Title"], titleInput)
        yOff = LayoutWidget(titleInput, parent, yOff, PADDING + 10)

        local contentInput = GUI:CreateMultiLineInput(parent, {
            label = L["Script"], width = contentW - 40, height = 200,
            get = function() return s.content or "" end,
            validate = function(val)
                s.content = val
                if not s.title or strtrim(s.title) == "" then
                    ShowCreateError(L["Enter a button title before applying content."])
                    return false
                end
                local func, err = loadstring(val)
                if not func then
                    ShowCreateError(L["Illegal script."] .. " " .. tostring(err))
                    return false
                end
                return true
            end,
            set = function(val)
                s.content = val
                if s.title and s.title ~= "" and val and val ~= "" then
                    local newScript = E:New(
                        Config.GetNewElementTitle(s.title, eleConfig.elements),
                        const.ELEMENT_TYPE.SCRIPT)
                    newScript = E:ToScript(newScript)
                    newScript.extraAttr.script = val
                    tinsert(eleConfig.elements, newScript)
                    HbFrame:ReloadEframeUI(eleConfig)
                    s.title = nil
                    s.content = nil
                    FinishCreate(newScript)
                end
            end,
        })
        yOff = LayoutWidget(contentInput, parent, yOff, PADDING + 10)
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
    local keyBtn = GUI:VGroup(parent, L["Bindkey"], keyWidget, L["Bindkey Help Content"])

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
            yOff = LayoutRow({combatSwitch, combatDD}, parent, yOff, PADDING + 10)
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
    -- 中文注释：名称由内容ID解析，导入不再要求保存title。

    local rightType = false
    for _, v in pairs(const.ELEMENT_TYPE) do
        if v == eleConfig.type then rightType = true; break end
    end
    if not rightType then U.Print.PrintErrorText(errorMsg); return end
    if eleConfig.extraAttr == nil then U.Print.PrintErrorText(errorMsg); return end

    -- Always strip keybinds on import
    addon.G.tmpImportKeybind = false
    -- 中文注释：导入保留原有标题，不再按重名规则迁移或添加后缀；配置身份由ID判断。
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

-- 中文注释：删除后保持当前动作条上下文，只有选中项被删除时才回退到邻居或所属动作条。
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
            -- 中文注释：按对象重新定位选中节点，修正删除后变化的childIndex，避免后续操作命中错误元素。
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
                    -- 中文注释：内容缩短时滚动条自行限制到有效范围，不强制滚回顶部。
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
    -- 中文注释：物品和技能副本同样由ID决定名称，不生成标题后缀。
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
    -- 中文注释：导出副本移除可由ID还原的名称缓存，不修改正在运行的配置。
    local exportConfig = U.Table.DeepCopyDict(nodeInfo.eleConfig)
    local function StripNames(config)
        -- 中文注释：物品与技能的标题和名称均可由ID还原，导出时不携带冗余标题。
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

function CF:ShowContextMenu(anchor, nodeInfo)
    local isBar = nodeInfo.childIndex == nil
    local elements = addon.db.profile.elements

    -- 中文注释：顺序由拖拽修改，菜单不再提供上移下移。
    local menuItems = {}

    if isBar then
        local createItems = {}
        for _, entry in ipairs({{key="spell",label=L["Spell"]},{key="item",label=L["Item"]},{key="macro",label=L["Macro"]},{key="builtin",label=L["Built-in"]},{key="script",label=L["Script"]}}) do
            local key = entry.key
            if key == "builtin" then
                createItems[#createItems+1] = {text=entry.label, children=self:GetBuiltinAddOptions(nodeInfo.eleConfig)}
            else
                createItems[#createItems+1] = {text=entry.label, func=function()
                    self:SelectNode(nodeInfo)
                    self._createSubTab = key
                    self:SelectTab("create")
                end}
            end
        end
        table.insert(menuItems, 1, {text=L["Add Button"], children=createItems})
    end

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

    -- 中文注释：动作条与子图标均提供删除入口，按节点类型使用各自的确认弹窗。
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

function CF:Toggle()
    if InCombatLockdown() then
        local U = addon:GetModule("Utils")
        if U and U.Print and U.Print.PrintInfoText then
            U.Print.PrintInfoText(L["You cannot use this in combat."])
        end
        return
    end

    if not self.frame then
        self:CreateMainFrame()
    end

    if self.frame:IsShown() then
        self.frame:Hide()
    else
        self.frame:Show()
        self:Refresh()
    end
end

function CF:Show()
    self:Toggle()
end

function CF:Hide()
    if self.frame then self.frame:Hide() end
end
