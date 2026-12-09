local addonName, _ = ... ---@type string, table
local addon = LibStub('AceAddon-3.0'):GetAddon(addonName)
local L = LibStub("AceLocale-3.0"):GetLocale("HappyButton")

---@class Utils: AceModule
local U = addon:GetModule('Utils')

---@class GUI: AceModule
local GUI = addon:NewModule("GUI")

-- Cache
local ipairs, unpack, type, tinsert, wipe = ipairs, unpack, type, table.insert, wipe
local CreateFrame = CreateFrame
local UIParent = UIParent
local GetPhysicalScreenSize = GetPhysicalScreenSize
local C_Timer = C_Timer
local math_floor = math.floor
local math_max = math.max
local math_min = math.min
local math_abs = math.abs
local string_gsub = string.gsub
local string_trim = strtrim

-- Skin detection: flat style when ElvUI or NDui is loaded
local _IsAddOnLoaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
GUI.isSkinEnabled = _IsAddOnLoaded("ElvUI") or _IsAddOnLoaded("NDui") or _IsAddOnLoaded("EllesmereUI")

-------------------------------------------------------------------------------
-- Skin Provider: lazy-resolved references to ElvUI / NDui skinning APIs
-- Call GUI:GetSkinProvider() to get a table: { SetBD, ReskinClose, Reskin, ... }
-- Returns nil if no skin addon is available.
-------------------------------------------------------------------------------
local skinProvider -- cached

function GUI:GetSkinProvider()
    if skinProvider ~= nil then return skinProvider end

    -- NDui: _G.NDui[1] is the B (base) module
    -- NDui B methods are mixin-style: self = target frame (e.g. function B:Reskin() → self is button)
    -- So direct references work: pcall(sp.Reskin, btn) → B.Reskin(btn) → self=btn ✓
    local NDui = _G.NDui
    if NDui then
        local B = NDui[1]
        if B then
            skinProvider = {
                name = "NDui",
                SetBD            = B.SetBD,
                StripTextures    = B.StripTextures,
                ReskinClose      = B.ReskinClose,
                Reskin           = B.Reskin,
                ReskinCheck      = B.ReskinCheck,
                ReskinEditBox    = B.ReskinEditBox,
                ReskinScroll     = B.ReskinTrimScroll or B.ReskinScroll,
                ReskinDropDown   = B.ReskinDropDown,
                CreateBDFrame    = B.CreateBDFrame,
            }
            return skinProvider
        end
    end

    -- ElvUI: unpack(_G.ElvUI) → E, E:GetModule("Skins") → S
    if _G.ElvUI then
        local ok, E = pcall(unpack, _G.ElvUI)
        if ok and E then
            local S = E:GetModule("Skins", true)
            if S then
                skinProvider = {
                    name = "ElvUI",
                    E = E,
                    S = S,
                    -- ElvUI methods are called with : (self) on S or on frame
                    SetBD = function(frame)
                        if frame.SetTemplate then
                            frame:SetTemplate("Transparent")
                        end
                    end,
                    StripTextures = function(frame)
                        if frame.StripTextures then frame:StripTextures() end
                    end,
                    ReskinClose = function(btn, parent, xOff, yOff)
                        if S.HandleCloseButton then
                            pcall(S.HandleCloseButton, S, btn)
                        end
                    end,
                    Reskin = function(btn)
                        if S.HandleButton then
                            pcall(S.HandleButton, S, btn)
                        end
                    end,
                    ReskinEditBox = function(editBox)
                        if S.HandleEditBox then
                            pcall(S.HandleEditBox, S, editBox)
                        end
                    end,
                    ReskinScroll = function(scrollBar)
                        if S.HandleScrollBar then
                            pcall(S.HandleScrollBar, S, scrollBar)
                        end
                    end,
                    ReskinDropDown = function(dropdown)
                        if S.HandleDropDownBox then
                            pcall(S.HandleDropDownBox, S, dropdown)
                        end
                    end,
                    CreateBDFrame = function(frame)
                        if frame.CreateBackdrop then
                            frame:CreateBackdrop("Transparent")
                        end
                    end,
                }
                return skinProvider
            end
        end
    end

    -- EllesmereUI: 独立 UI 套件，使用 fallback 风格（去除原生纹理 + 纯色边框）
    if _G.EllesmereUI then
        skinProvider = {
            name = "EllesmereUI",
            SetBD = function(frame)
                if frame.SetBackdrop then
                    frame:SetBackdrop({
                        bgFile = "Interface\\Buttons\\WHITE8x8",
                        edgeFile = "Interface\\Buttons\\WHITE8x8",
                        edgeSize = 1,
                    })
                    frame:SetBackdropColor(0.1, 0.1, 0.1, 0.9)
                    frame:SetBackdropBorderColor(0.3, 0.3, 0.3, 1)
                end
            end,
            StripTextures = function(frame)
                for i = 1, frame:GetNumRegions() do
                    local region = select(i, frame:GetRegions())
                    if region and region.IsObjectType and region:IsObjectType("Texture") then
                        region:SetTexture(nil)
                    end
                end
            end,
            ReskinClose = function(btn)
                if btn then
                    btn:SetNormalTexture([[Interface\Buttons\UI-Panel-MinimizeButton-Up]])
                    btn:SetPushedTexture([[Interface\Buttons\UI-Panel-MinimizeButton-Down]])
                    btn:SetHighlightTexture([[Interface\Buttons\UI-Panel-MinimizeButton-Highlight]])
                end
            end,
            Reskin = function(btn)
                if btn then
                    btn:SetNormalTexture("")
                    btn:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
                    btn:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.3)
                    btn:SetPushedTexture("Interface\\Buttons\\WHITE8x8")
                    btn:GetPushedTexture():SetVertexColor(1, 1, 1, 0.3)
                end
            end,
            ReskinEditBox = function(editBox)
                if editBox and editBox.SetBackdrop then
                    editBox:SetBackdrop({
                        bgFile = "Interface\\Buttons\\WHITE8x8",
                        edgeFile = "Interface\\Buttons\\WHITE8x8",
                        edgeSize = 1,
                    })
                    editBox:SetBackdropColor(0.05, 0.05, 0.05, 0.9)
                    editBox:SetBackdropBorderColor(0.3, 0.3, 0.3, 1)
                end
            end,
            ReskinScroll = function(scrollBar) end,
            ReskinDropDown = function(dropdown) end,
            CreateBDFrame = function(frame)
                if frame and frame.SetBackdrop then
                    frame:SetBackdrop({
                        bgFile = "Interface\\Buttons\\WHITE8x8",
                        edgeFile = "Interface\\Buttons\\WHITE8x8",
                        edgeSize = 1,
                    })
                    frame:SetBackdropColor(0.1, 0.1, 0.1, 0.85)
                    frame:SetBackdropBorderColor(0.3, 0.3, 0.3, 1)
                end
            end,
        }
        return skinProvider
    end

    skinProvider = false -- mark as resolved (no provider)
    return nil
end

-------------------------------------------------------------------------------
-- Pixel Scaling
-------------------------------------------------------------------------------
GUI.PixelObjects = {}
GUI.ControlBorders = setmetatable({}, { __mode = "k" })

function GUI:UpdatePixelScale()
    local _, height = GetPhysicalScreenSize()
    local scale = UIParent:GetEffectiveScale()
    if height and height > 0 then
        GUI.mult = 768 / height / scale
    else
        GUI.mult = 1
    end
    for _, obj in ipairs(GUI.PixelObjects) do
        if obj.UpdatePixelScale then
            obj:UpdatePixelScale()
        end
    end
    for frame in pairs(GUI.ControlBorders) do
        if frame.UpdateHappyButtonBorderScale then frame:UpdateHappyButtonBorderScale() end
    end
end

GUI:UpdatePixelScale()

local pixelFrame = CreateFrame("Frame")
pixelFrame:RegisterEvent("UI_SCALE_CHANGED")
pixelFrame:RegisterEvent("DISPLAY_SIZE_CHANGED")
pixelFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
pixelFrame:SetScript("OnEvent", function()
    C_Timer.After(0.1, function() GUI:UpdatePixelScale() end)
end)

-------------------------------------------------------------------------------
-- Colors & Fonts
-------------------------------------------------------------------------------
-- 统一扁平主题，纯色深灰表面配合低对比边框，仅交互状态使用蓝色强调。
GUI.Colors = {
    bg = {0.085, 0.095, 0.11, 1},
    nav = {0.07, 0.08, 0.095, 1},
    header = {0.10, 0.115, 0.135, 1},
    border = {0.23, 0.26, 0.30, 1},
    border_highlight = {0.35, 0.65, 0.90, 1},
    shadow = {0, 0, 0, 0.22},
    text = {0.85, 0.88, 0.92, 1},
    text_highlight = {0.97, 0.98, 1, 1},
    button = {0.13, 0.15, 0.18, 1},
    button_hover = {0.18, 0.21, 0.25, 1},
    button_active = {0.16, 0.24, 0.32, 1},
    popup = {0.105, 0.12, 0.145, 1},
    disabled = {0.48, 0.53, 0.60, 1},
    enabled = {0.35, 0.65, 0.90, 1},
    accent = {0.35, 0.65, 0.90, 1},
    selected = {0.20, 0.40, 0.60, 0.25},
    selected_strong = {0.20, 0.40, 0.60, 0.40},
    rowOdd = {0.11, 0.125, 0.15, 0.45},
    rowEven = {0.11, 0.125, 0.15, 0.45},
}

GUI.Fonts = {
    normal = STANDARD_TEXT_FONT,
    header = STANDARD_TEXT_FONT,
    size_normal = 13,
    size_header = 15,
    size_title  = 18,
}

GUI.Colors_Hex = {}
for k, v in pairs(GUI.Colors) do
    GUI.Colors_Hex[k] = CreateColor(unpack(v)):GenerateHexColor()
end

GUI.StyledControls = setmetatable({}, { __mode = "k" })
local WHITE_TEXTURE = "Interface\\Buttons\\WHITE8x8"
local CONTROL_BACKDROP = {
    bgFile = WHITE_TEXTURE,
}

-- 注册控件的强调色刷新回调，使主题刷新能同步更新已创建控件。
local function TrackStyledControl(frame, refresh)
    frame.RefreshHappyButtonStyle = refresh
    GUI.StyledControls[frame] = true
end

-- 注册外部控件的样式刷新回调，供图标选择器等界面复用。
function GUI:RegisterStyledControl(frame, refresh)
    TrackStyledControl(frame, refresh)
end

-- 统一刷新扁平主题，导航与控件共用强调色。
function GUI:RefreshTheme()

    for key, value in pairs(GUI.Colors) do
        GUI.Colors_Hex[key] = CreateColor(unpack(value)):GenerateHexColor()
    end

    for frame in pairs(GUI.StyledControls) do
        if frame.RefreshHappyButtonStyle then
            frame:RefreshHappyButtonStyle()
        end
    end

    local configFrame = addon:GetModule("ConfigFrame", true)
    if configFrame and configFrame.RefreshAccent then
        configFrame:RefreshAccent()
    end
    if self.RefreshAccent then self:RefreshAccent() end
end

-------------------------------------------------------------------------------
-- Basic Creators
-------------------------------------------------------------------------------

-- 复用客户端细石纹营造材质感，以小尺寸平铺替代大幅风景，避免背景细节穿过设置项。
function GUI:CreateSettingsIllustration(parent, options)
    options = options or {}
    -- 材质位于窗口底纹上方、所有设置子框体下方，不接收鼠标也不增加刷新事件。
    local art = parent:CreateTexture(nil, "ARTWORK", nil, -7)
    art:SetTexture("Interface\\FrameGeneral\\UI-Background-Rock", "REPEAT", "REPEAT")
    art:SetPoint("TOPLEFT", parent, "TOPLEFT", 1, -1)
    art:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -1, 1)
    art:SetHorizTile(true)
    art:SetVertTile(true)
    art:SetVertexColor(0.70, 0.66, 0.57)
    art:SetAlpha(options.alpha or 0.30)

    -- 用固定像素密度平铺，窗口放大只增加纹理数量，不放大石纹颗粒。
    local function UpdateTiling()
        local width, height = parent:GetWidth(), parent:GetHeight()
        if width <= 0 or height <= 0 then return end
        art:SetTexCoord(0, width / 256, 0, height / 256)
    end
    parent:HookScript("OnSizeChanged", UpdateTiling)
    UpdateTiling()

    -- 轻微的上下明暗变化提供表面层次，保持正文区底色均匀稳定。
    local shade = parent:CreateTexture(nil, "ARTWORK", nil, -6)
    shade:SetAllPoints(art)
    shade:SetTexture(WHITE_TEXTURE)
    shade:SetGradient("VERTICAL", CreateColor(0, 0, 0, 0.16), CreateColor(0.30, 0.26, 0.19, 0.04))
    return art
end

-- 史诗外壳使用独立装饰色，不改变按钮、输入框等交互控件的现有样式。
local EPIC_METAL = {0.66, 0.49, 0.27}
local EPIC_LIGHT = {0.92, 0.75, 0.43}
local EPIC_RUNE = {0.24, 0.60, 0.70}

-- 创建古铜书角与双层包边；装饰框体不接收鼠标，边缘留空以避开操作区域。
function GUI:CreateEpicFrameTrim(parent)
    local trim = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    trim:SetPoint("TOPLEFT", parent, "TOPLEFT", -5, 5)
    trim:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 5, -5)
    trim:SetFrameLevel(parent:GetFrameLevel() + 40)
    trim:EnableMouse(false)
    -- 魔兽原生雕饰金边只用于窗口外壳，不替换设置控件或遮盖正文。
    trim:SetBackdrop({
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
        edgeSize = 24,
    })
    trim:SetBackdropBorderColor(0.78, 0.67, 0.47, 1)

    -- 外壳只保留一层原生金属边，不重复叠加书角、铆钉和直线。
    return trim
end

-- 标题使用局部暴风城横幅，让魔兽主题集中在标题区，设置正文不铺风景。
function GUI:CreateEpicHeaderArt(parent)
    local art = parent:CreateTexture(nil, "BACKGROUND", nil, -1)
    art:SetTexture("Interface\\AddOns\\HappyButton\\Media\\SettingsStormwind.tga")
    art:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -2, -2)
    art:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -2, 2)
    art:SetWidth(380)
    -- 裁取暴风城蓝顶城门，保留可辨识的蓝金色，避免整幅风景穿过表单。
    art:SetTexCoord(0.32, 1, 0.08, 0.40)
    art:SetVertexColor(0.85, 0.78, 0.66, 0.48)
    local veil = parent:CreateTexture(nil, "BACKGROUND", nil, 0)
    veil:SetAllPoints(art)
    veil:SetTexture(WHITE_TEXTURE)
    veil:SetGradient("HORIZONTAL", CreateColor(0.11, 0.105, 0.095, 1),
        CreateColor(0.11, 0.105, 0.095, 0.30))
    return art
end

-- 导航右侧绘制卷册书脊，装饰局限在分栏边缘，保证树节点区域清楚可读。
function GUI:CreateEpicSpine(parent)
    local spine = parent:CreateTexture(nil, "OVERLAY")
    spine:SetTexture(WHITE_TEXTURE)
    spine:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -1, -6)
    spine:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -1, 6)
    spine:SetWidth(3)
    spine:SetGradient("HORIZONTAL", CreateColor(0, 0, 0, 0.55),
        CreateColor(EPIC_METAL[1], EPIC_METAL[2], EPIC_METAL[3], 0.52))
    for _, y in ipairs({-76, -126}) do
        local clasp = parent:CreateTexture(nil, "OVERLAY")
        clasp:SetTexture(WHITE_TEXTURE)
        clasp:SetSize(8, 3)
        clasp:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -1, y)
        clasp:SetVertexColor(EPIC_LIGHT[1], EPIC_LIGHT[2], EPIC_LIGHT[3], 0.52)
    end
    return spine
end

function GUI:CreateText(parent, text, fontSize, justifyH)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    local size = fontSize or GUI.Fonts.size_normal
    if size >= GUI.Fonts.size_header then
        -- 设置标题取消粗描边，以清晰字形和轻阴影区分层级。
        fs:SetFont(GUI.Fonts.header, size)
        fs:SetShadowColor(0, 0, 0, 1)
        fs:SetShadowOffset(0, 0)
    else
        fs:SetFont(GUI.Fonts.normal, size)
        fs:SetShadowColor(0, 0, 0, 1)
        fs:SetShadowOffset(0, 0)
    end
    if justifyH then fs:SetJustifyH(justifyH) end
    if text then fs:SetText(text) end
    fs:SetTextColor(unpack(GUI.Colors.text))
    return fs
end

-- 统一创建问号悬浮说明，供设置行与开关复用；隐藏控件时同步关闭提示。
function GUI:CreateHelpButton(parent, label, help, options)
        local helpBtn = CreateFrame("Button", nil, parent, "BackdropTemplate")
        helpBtn:SetSize(16, 16)
        helpBtn:SetPoint("LEFT", label, "RIGHT", 4, 0)
        GUI:StyleControl(helpBtn)

        local helpText = helpBtn:CreateFontString(nil, "OVERLAY")
        helpText:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
        helpText:SetPoint("CENTER")
        helpText:SetText("?")
        helpText:SetTextColor(unpack(GUI.Colors.accent))

        local function refreshHelpStyle()
            local hovered = helpBtn:IsMouseOver()
            GUI:StyleControl(helpBtn, hovered and GUI.Colors.button_hover or GUI.Colors.button)
            helpBtn:SetBackdropBorderColor(unpack(hovered and GUI.Colors.border_highlight or GUI.Colors.border))
            helpText:SetTextColor(unpack(hovered and GUI.Colors.text_highlight or GUI.Colors.accent))
        end
        TrackStyledControl(helpBtn, refreshHelpStyle)

        helpBtn:SetScript("OnEnter", function(self)
            refreshHelpStyle()
            if options and options.click then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:ClearLines()
            GameTooltip:AddLine(help, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        helpBtn:SetScript("OnLeave", function(self)
            refreshHelpStyle()
            if GameTooltip:IsOwned(self) then
                GameTooltip:Hide()
            end
        end)
        -- 可选点击模式只在点击问号时显示说明，不改变其他组件的悬浮提示行为。
        if options and options.click then
            helpBtn:SetScript("OnClick", function(self)
                if GameTooltip:IsOwned(self) and GameTooltip:IsShown() then GameTooltip:Hide(); return end
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:ClearLines()
                GameTooltip:AddLine(help, 1, 1, 1, true)
                GameTooltip:Show()
            end)
        end
        helpBtn:SetScript("OnHide", function(self)
            if GameTooltip:IsOwned(self) then
                GameTooltip:Hide()
            end
        end)

    return helpBtn
end

-- VGroup: vertical label-on-top wrapper
-- Wraps an existing widget with a label above it.
-- Returns a container frame with .label, .widget, SetValue, GetValue proxied.
---@param help string | nil 可选帮助说明（鼠标悬停问号显示 tooltip）
---@param options table | nil 可选布局参数，controlWidth 限制控件宽度，controlAlign 控制左右对齐
function GUI:VGroup(parent, label, widget, help, options)
    local LABEL_H = 18
    local container = CreateFrame("Frame", nil, parent)

    local lbl = GUI:CreateText(container, label, GUI.Fonts.size_normal)
    lbl:SetPoint("TOPLEFT", 0, 0)
    lbl:SetTextColor(unpack(GUI.Colors.text))
    container.label = lbl

    if help and help ~= "" then
        container.helpBtn = GUI:CreateHelpButton(container, lbl, help)
    end

    widget:SetParent(container)
    widget:ClearAllPoints()
    widget:SetPoint("TOPLEFT", 0, -LABEL_H)

    local ww = widget:GetWidth()
    local wh = widget:GetHeight()
    container:SetSize(ww, LABEL_H + wh)

    -- Proxy common methods from inner widget
    container.widget = widget
    if widget.SetValue then container.SetValue = function(_, ...) widget:SetValue(...) end end
    if widget.GetValue then container.GetValue = function() return widget:GetValue() end end
    if widget.editbox then container.editbox = widget.editbox end
    if widget.dropdown then container.dropdown = widget.dropdown end

    -- 将标签和控件改为参考界面常用的左右对齐设置行。
    container.LayoutAsRow = function(_, rowWidth)
        local labelWidth = math_min(220, math_max(128, rowWidth * 0.34))
        -- 个别短选项使用紧凑宽度，避免下拉框被统一行布局无意义地拉满。
        local availableControlWidth = math_max(90, rowWidth - labelWidth - 30)
        local controlWidth = options and options.controlWidth
            and math_min(availableControlWidth, math_max(90, options.controlWidth))
            or availableControlWidth
        lbl:ClearAllPoints()
        lbl:SetPoint("LEFT", container, "LEFT", 12, 0)
        -- 帮助图标紧贴文字，标签列宽仍用于右侧控件布局。
        lbl:SetWidth(container.helpBtn and math_min(lbl:GetStringWidth(), labelWidth - 22) or labelWidth - 12)
        lbl:SetJustifyH("LEFT")
        lbl:SetWordWrap(false)

        if container.helpBtn then
            container.helpBtn:ClearAllPoints()
            container.helpBtn:SetPoint("LEFT", lbl, "RIGHT", 4, 0)
        end

        widget:ClearAllPoints()
        if options and options.controlAlign == "RIGHT" then
            -- 紧凑控件可贴齐表单右边界，保持整列视觉对齐。
            widget:SetPoint("RIGHT", container, "RIGHT", -12, 0)
        else
            widget:SetPoint("LEFT", container, "LEFT", labelWidth + 18, 0)
        end
        widget:SetWidth(controlWidth)

        if widget.inputWidget and widget.pickerButton then
            local inputWidth = math_max(72, controlWidth - widget.pickerButton:GetWidth() - 6)
            widget.inputWidget:SetWidth(inputWidth)
            if widget.editbox then widget.editbox:SetWidth(inputWidth) end
            widget.pickerButton:ClearAllPoints()
            widget.pickerButton:SetPoint("LEFT", widget.inputWidget, "RIGHT", 6, 0)
        elseif widget.editbox then
            widget.editbox:SetWidth(controlWidth)
        end
        if widget.dropdown then
            widget.dropdown:SetWidth(controlWidth - (widget.label and widget.label:GetWidth() or 0))
        end
        if widget.slider then widget.slider:SetWidth(controlWidth) end
        if widget.button and widget.cancelButton then
            local cancelGap = 8
            widget.button:SetWidth(math_max(70, controlWidth - widget.cancelButton:GetWidth() - cancelGap))
            widget.cancelButton:ClearAllPoints()
            widget.cancelButton:SetPoint("LEFT", widget.button, "RIGHT", cancelGap, 0)
        end

        local rowHeight = math_max(32, widget:GetHeight())
        container:SetSize(rowWidth, rowHeight)
    end
    return container
end

function GUI:CreateTexture(parent, texture, width, height, layer, isAtlas)
    local tex = parent:CreateTexture(nil, layer or "ARTWORK")
    if width and height then
        tex:SetSize(width, height)
    elseif width then
        tex:SetWidth(width)
    elseif height then
        tex:SetHeight(height)
    end
    if texture then
        if isAtlas then
            tex:SetAtlas(texture)
        else
            tex:SetTexture(texture)
        end
    end
    return tex
end

-------------------------------------------------------------------------------
-- Backdrop / Border / Shadow
-------------------------------------------------------------------------------

-- 按钮、输入框及菜单共用纯色背景与一像素边框，不叠加材质和倒角。
local function EnsureControlBorder(frame)
    if frame.HappyButtonBorderLines then return end
    local lines = {}
    for index = 1, 4 do
        lines[index] = frame:CreateTexture(nil, "BORDER", nil, 2)
        lines[index]:SetTexture(WHITE_TEXTURE)
    end
    frame.HappyButtonBorderLines = lines

    function frame:UpdateHappyButtonBorderScale()
        local pixel = GUI.mult or 1
        local top, bottom, left, right = unpack(self.HappyButtonBorderLines)
        top:ClearAllPoints(); top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(pixel)
        bottom:ClearAllPoints(); bottom:SetPoint("BOTTOMLEFT"); bottom:SetPoint("BOTTOMRIGHT"); bottom:SetHeight(pixel)
        left:ClearAllPoints(); left:SetPoint("TOPLEFT", 0, -pixel); left:SetPoint("BOTTOMLEFT", 0, pixel); left:SetWidth(pixel)
        right:ClearAllPoints(); right:SetPoint("TOPRIGHT", 0, -pixel); right:SetPoint("BOTTOMRIGHT", 0, pixel); right:SetWidth(pixel)
    end

    local setBackdropBorderColor = frame.SetBackdropBorderColor
    frame.SetBackdropBorderColor = function(self, red, green, blue, alpha)
        setBackdropBorderColor(self, red, green, blue, alpha)
        for _, line in ipairs(self.HappyButtonBorderLines) do
            line:SetVertexColor(red, green, blue, alpha or 1)
        end
    end
    GUI.ControlBorders[frame] = true
    frame:UpdateHappyButtonBorderScale()
end

function GUI:StyleControl(frame, background)
    EnsureControlBorder(frame)
    frame:SetBackdrop(CONTROL_BACKDROP)
    frame:SetBackdropColor(unpack(background or GUI.Colors.button))
    frame:SetBackdropBorderColor(unpack(GUI.Colors.border))
end

-- 为设置面板的分区表面创建可统一换色的纯色底纹。
function GUI:CreateSurface(frame, color, layer, subLevel)
    local texture = frame:CreateTexture(nil, layer or "BACKGROUND", nil, subLevel or -2)
    texture:SetTexture(WHITE_TEXTURE)
    texture:SetAllPoints(frame)
    texture:SetVertexColor(unpack(color or GUI.Colors.bg))
    return texture
end

function GUI:CreateBackdrop(frame, shadow)
    if not frame.backdrop then
        frame.backdrop = CreateFrame("Frame", nil, frame, "BackdropTemplate")
        frame.backdrop:SetAllPoints()
        frame.backdrop:SetFrameLevel(math_max(0, frame:GetFrameLevel() - 1))
    end

    if GUI.isSkinEnabled then
        frame.backdrop:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
        frame.backdrop:SetBackdropColor(unpack(GUI.Colors.bg))
        GUI:CreateBorder(frame.backdrop, unpack(GUI.Colors.border))
    else
        frame.backdrop:SetBackdrop({
            bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 16,
            insets = { left = 4, right = 4, top = 4, bottom = 4 },
        })
        frame.backdrop:SetBackdropColor(0.1, 0.1, 0.1, 0.9)
        frame.backdrop:SetBackdropBorderColor(0.6, 0.6, 0.6, 1)
    end

    if shadow ~= false and GUI.isSkinEnabled then
        GUI:CreateShadow(frame)
    end
end

function GUI:CreateNativeBackdrop(frame)
    local bg = CreateFrame("Frame", nil, frame, "NineSlicePanelTemplate")
    bg:SetAllPoints()
    bg:SetFrameLevel(math_max(0, frame:GetFrameLevel() - 5))
    NineSliceUtil.ApplyLayoutByName(bg, "ButtonFrameTemplateNoPortrait")

    local tex = bg:CreateTexture(nil, "BACKGROUND", nil, -7)
    tex:SetTexture("Interface\\FrameGeneral\\UI-Background-Rock")
    tex:SetPoint("TOPLEFT", bg, "TOPLEFT", 6, -2)
    tex:SetPoint("BOTTOMRIGHT", bg, "BOTTOMRIGHT", -2, 2)
    tex:SetHorizTile(true)
    tex:SetVertTile(true)

    frame.nativeBg = bg
end

function GUI:StyleFrame(frame, shadow)
    frame:SetBackdrop(CONTROL_BACKDROP)
    frame:SetBackdropColor(unpack(GUI.Colors.bg))
    frame:SetBackdropBorderColor(unpack(GUI.Colors.border))
    if shadow ~= false then GUI:CreateShadow(frame) end
end

function GUI:CreateShadow(frame)
    if frame.shadow then return end
    local s = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    s:SetPoint("TOPLEFT", -3, 3)
    s:SetPoint("BOTTOMRIGHT", 3, -3)
    s:SetFrameLevel(math_max(0, frame:GetFrameLevel() - 2))
    s:SetBackdrop({
        bgFile = nil,
        edgeFile = WHITE_TEXTURE,
        edgeSize = 6,
    })
    s:SetBackdropBorderColor(unpack(GUI.Colors.shadow))
    frame.shadow = s
end

function GUI:CreateBorder(f, r, g, b, a)
    if f.borders then return end
    f.borders = {}

    local top = f:CreateTexture(nil, "OVERLAY")
    top:SetTexture("Interface\\Buttons\\WHITE8x8")
    top:SetPoint("TOPLEFT", 0, 0)
    top:SetPoint("TOPRIGHT", 0, 0)

    local bottom = f:CreateTexture(nil, "OVERLAY")
    bottom:SetTexture("Interface\\Buttons\\WHITE8x8")
    bottom:SetPoint("BOTTOMLEFT", 0, 0)
    bottom:SetPoint("BOTTOMRIGHT", 0, 0)

    local left = f:CreateTexture(nil, "OVERLAY")
    left:SetTexture("Interface\\Buttons\\WHITE8x8")
    left:SetPoint("TOPLEFT", 0, 0)
    left:SetPoint("BOTTOMLEFT", 0, 0)

    local right = f:CreateTexture(nil, "OVERLAY")
    right:SetTexture("Interface\\Buttons\\WHITE8x8")
    right:SetPoint("TOPRIGHT", 0, 0)
    right:SetPoint("BOTTOMRIGHT", 0, 0)

    f.borders = {top, bottom, left, right}

    function f:UpdatePixelScale()
        local m = GUI.mult or 1
        top:SetHeight(m)
        bottom:SetHeight(m)
        left:SetWidth(m)
        right:SetWidth(m)
    end

    tinsert(GUI.PixelObjects, f)
    f:UpdatePixelScale()
    GUI:SetBorderColor(f, r or 0, g or 0, b or 0, a or 1)
end

function GUI:SetBorderColor(f, r, g, b, a)
    if not f.borders then return end
    for _, tex in ipairs(f.borders) do
        tex:SetColorTexture(r, g, b, a)
    end
end

-------------------------------------------------------------------------------
-- Button
-------------------------------------------------------------------------------

-- 使用自绘按钮表面，避免原生模板九切片覆盖统一主题。
-- 树形展开标记复用黑铁古铜组件表面，用暖金加减号表达展开状态，不拦截父节点点击。
function GUI:CreateTreeExpander(parent)
    local marker = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    marker:SetSize(14, 14)
    marker:EnableMouse(false)
    GUI:StyleControl(marker)
    local horizontal = marker:CreateTexture(nil, "OVERLAY")
    horizontal:SetColorTexture(unpack(GUI.Colors.accent))
    horizontal:SetSize(7, 1)
    horizontal:SetPoint("CENTER")
    local vertical = marker:CreateTexture(nil, "OVERLAY")
    vertical:SetColorTexture(unpack(GUI.Colors.accent))
    vertical:SetSize(1, 7)
    vertical:SetPoint("CENTER")
    -- 节点池复用时显式重置加减号，防止沿用上一节点的展开状态。
    function marker:SetExpanded(expanded)
        vertical:SetShown(not expanded)
    end
    GUI:RegisterStyledControl(marker, function()
        GUI:StyleControl(marker)
        horizontal:SetColorTexture(unpack(GUI.Colors.accent))
        vertical:SetColorTexture(unpack(GUI.Colors.accent))
    end)
    return marker
end

function GUI:CreateButton(parent, text, width, height)
    width  = width  or 100
    height = height or 24

    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn:SetSize(width, height)
    GUI:StyleControl(btn)

    local label = GUI:CreateText(btn, text or "", GUI.Fonts.size_normal)
    label:SetPoint("LEFT", btn, "LEFT", 8, 0)
    label:SetPoint("RIGHT", btn, "RIGHT", -8, 0)
    label:SetJustifyH("CENTER")
    label:SetWordWrap(false)
    btn.text = label
    btn.SetText = function(_, value) label:SetText(value or "") end
    btn.GetText = function() return label:GetText() end
    btn.GetFontString = function() return label end

    local function refresh()
        local enabled = btn:IsEnabled()
        local active = btn.isHovered or btn.isPressed
        local background = not enabled and GUI.Colors.bg
            or btn.isPressed and GUI.Colors.button_active
            or btn.isHovered and GUI.Colors.button_hover
            or GUI.Colors.button
        GUI:StyleControl(btn, background)
        -- 选中状态独立于悬停，鼠标离开和主题刷新后仍保留边框。
        btn:SetBackdropBorderColor(unpack(enabled and (active or btn.isSelected) and GUI.Colors.border_highlight or GUI.Colors.border))
        label:SetTextColor(unpack(not enabled and GUI.Colors.disabled or active and GUI.Colors.accent or GUI.Colors.text))
    end

    function btn:SetSelected(selected)
        self.isSelected = selected
        refresh()
    end

    TrackStyledControl(btn, refresh)
    refresh()
    btn:HookScript("OnEnter", function(self)
        self.isHovered = true
        refresh()
    end)
    btn:HookScript("OnLeave", function(self)
        self.isHovered = false
        self.isPressed = false
        refresh()
    end)
    btn:HookScript("OnMouseDown", function(self, button)
        if button == "LeftButton" then
            self.isPressed = true
            refresh()
        end
    end)
    btn:HookScript("OnMouseUp", function(self)
        self.isPressed = false
        refresh()
    end)
    btn:HookScript("OnEnable", refresh)
    btn:HookScript("OnDisable", refresh)

    return btn
end

-------------------------------------------------------------------------------
-- TabGroup
-- Creates a horizontal tab bar. Returns { frame, buttons, Select(key) }
-- tabs: array of { key, label }
-- item: { width, height, selected, onClick(key) }
-------------------------------------------------------------------------------
-- 页签按文字宽度排列，仅用文字和下划线表示选中状态。
function GUI:CreateTabGroup(parent, tabs, item)
    local maxBarW = item and item.width or 400
    local barH = item and item.height or 26
    local selected = item and item.selected
    local onClick = item and item.onClick

    local bar = CreateFrame("Frame", nil, parent)
    local buttons = {}
    local selectedKey
    local tabWidths = {}
    local totalWidth = 0
    local measureText = GUI:CreateText(bar, "", GUI.Fonts.size_normal)
    for i, td in ipairs(tabs) do
        measureText:SetText(td.label)
        local textWidth = measureText:GetStringWidth()
        local tabWidth = math_max(72, textWidth + 36)
        tabWidths[i] = tabWidth
        totalWidth = totalWidth + tabWidth
    end
    measureText:SetText("")
    measureText:Hide()
    local scale = totalWidth > maxBarW and maxBarW / totalWidth or 1
    local barW = totalWidth * scale
    bar:SetSize(barW, barH)

    local xOffset = 0
    for i, td in ipairs(tabs) do
        local tabW = tabWidths[i] * scale
        local btn = CreateFrame("Button", nil, bar)
        btn:SetSize(tabW, barH)
        btn:SetPoint("LEFT", bar, "LEFT", xOffset, 0)
        xOffset = xOffset + tabW

        local fs = GUI:CreateText(btn, td.label, GUI.Fonts.size_normal)
        fs:SetPoint("CENTER")
        btn.text = fs

        local activeLine = btn:CreateTexture(nil, "ARTWORK")
        activeLine:SetHeight(2)
        activeLine:SetPoint("BOTTOMLEFT", 8, 0)
        activeLine:SetPoint("BOTTOMRIGHT", -8, 0)
        activeLine:SetColorTexture(unpack(GUI.Colors.accent))
        activeLine:Hide()
        btn.activeLine = activeLine

        btn.tabKey = td.key
        btn:SetScript("OnClick", function()
            if onClick then onClick(td.key) end
        end)

        buttons[i] = btn
    end

    local function Select(key)
        selectedKey = key
        for _, btn in ipairs(buttons) do
            if btn.tabKey == key then
                btn.activeLine:Show()
                btn.text:SetTextColor(unpack(GUI.Colors.text_highlight))
            else
                btn.activeLine:Hide()
                btn.text:SetTextColor(unpack(GUI.Colors.text))
            end
        end
    end

    if selected then Select(selected) end

    local result = {
        frame = bar,
        buttons = buttons,
        -- 根据可用宽度重新分配页签，供同行标题布局复用。
        SetWidth = function(value)
            local factor = math_min(1, math_max(1, value) / totalWidth)
            bar:SetWidth(totalWidth * factor)
            local offset = 0
            for index, button in ipairs(buttons) do
                button:ClearAllPoints()
                button:SetPoint("LEFT", bar, "LEFT", offset, 0)
                button:SetWidth(tabWidths[index] * factor)
                offset = offset + tabWidths[index] * factor
            end
        end,
        Select = Select,
        RefreshAccent = function()
            local accent = GUI.Colors.accent
            for _, btn in ipairs(buttons) do
                btn.activeLine:SetColorTexture(unpack(accent))
            end
            if selectedKey then Select(selectedKey) end
        end,
    }
    return result
end

-- 紧凑图标按钮用线条绘制叉号，不依赖字体字形和通用文字按钮的内边距。
function GUI:CreateRemoveButton(parent, onClick)
    local button = GUI:CreateButton(parent, "", 24, 24)
    for _, direction in ipairs({1,-1}) do
        local line = button:CreateLine(nil,"OVERLAY")
        line:SetThickness(1.5)
        line:SetStartPoint("CENTER",-4,-4*direction)
        line:SetEndPoint("CENTER",4,4*direction)
        line:SetColorTexture(unpack(GUI.Colors.text))
    end
    button:HookScript("OnEnter",function(action)
        GameTooltip:SetOwner(action,"ANCHOR_RIGHT")
        GameTooltip:SetText(L["Delete"])
        GameTooltip:Show()
    end)
    local function HideHelp(action)
        if GameTooltip:IsOwned(action) then GameTooltip:Hide() end
    end
    button:HookScript("OnLeave",HideHelp)
    button:HookScript("OnHide",HideHelp)
    if onClick then button:SetScript("OnClick",onClick) end
    return button
end

function GUI:CreateCloseButton(parent, onClick, iconOnly)
    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn:SetSize(24, 24)
    -- 可选纯图标模式不绘制背景与边框，仅通过图标颜色反馈悬停。
    if not iconOnly then GUI:StyleControl(btn, GUI.Colors.header) end
    local icon = btn:CreateFontString(nil, "OVERLAY")
    icon:SetFont(GUI.Fonts.normal, 17, "OUTLINE")
    icon:SetPoint("CENTER", 0, 1)
    icon:SetText("×")
    icon:SetTextColor(unpack(GUI.Colors.text))
    btn.icon = icon
    TrackStyledControl(btn, function()
        if not iconOnly then GUI:StyleControl(btn, GUI.Colors.header) end
        icon:SetTextColor(unpack(GUI.Colors.text))
    end)
    btn:HookScript("OnEnter", function(self)
        if not iconOnly then
            self:SetBackdropColor(unpack(GUI.Colors.button_hover))
            self:SetBackdropBorderColor(unpack(GUI.Colors.border_highlight))
        end
        icon:SetTextColor(unpack(GUI.Colors.accent))
    end)
    btn:HookScript("OnLeave", function()
        if not iconOnly then GUI:StyleControl(btn, GUI.Colors.header) end
        icon:SetTextColor(unpack(GUI.Colors.text))
    end)
    if onClick then btn:SetScript("OnClick", onClick) end
    return btn
end

-------------------------------------------------------------------------------
-- ScrollFrame (custom implementation with Slider-based scrollbar)
-------------------------------------------------------------------------------

-- Create a scrollable container.
-- Returns a table: { frame, content, scrollBar, scrollTrack, Refresh }
-- - frame: the outer container (anchor this)
-- - content: parent your widgets to this; set its height when content changes
-- - ScrollToTop(): reset scroll position
-- - Refresh(): recalculate scrollbar after content height changes
function GUI:CreateScrollFrame(parent)
    local SCROLL_TRACK_W = 6
    local SCROLL_STEP = 40

    -- Outer container
    local frame = CreateFrame("Frame", nil, parent)
    frame:EnableMouseWheel(true)

    -- Clip child: everything inside is clipped to the frame bounds
    local clipChild = CreateFrame("Frame", nil, frame)
    clipChild:SetClipsChildren(true)
    clipChild:SetPoint("TOPLEFT", 0, 0)
    clipChild:SetPoint("BOTTOMRIGHT", 0, 0)

    -- Content (caller parents widgets to this, sets height)
    local content = CreateFrame("Frame", nil, clipChild)
    content:SetPoint("TOPLEFT", 0, 0)
    content:SetWidth(frame:GetWidth())

    -- Scroll track (right side)
    local scrollTrack = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    scrollTrack:SetWidth(SCROLL_TRACK_W)
    scrollTrack:SetPoint("TOPRIGHT", 0, 0)
    scrollTrack:SetPoint("BOTTOMRIGHT", 0, 0)
    GUI:StyleControl(scrollTrack, GUI.Colors.popup)
    scrollTrack:Hide()

    -- Slider (scrollbar)
    local scrollBar = CreateFrame("Slider", nil, scrollTrack)
    scrollBar:SetAllPoints()
    scrollBar:SetOrientation("VERTICAL")
    scrollBar:SetMinMaxValues(0, 1)
    scrollBar:SetValueStep(1)
    if scrollBar.SetObeyStepOnDrag then scrollBar:SetObeyStepOnDrag(true) end
    scrollBar:SetValue(0)

    -- Thumb texture
    local thumb = scrollBar:CreateTexture(nil, "OVERLAY")
    thumb:SetTexture(WHITE_TEXTURE)
    thumb:SetVertexColor(unpack(GUI.Colors.accent))
    thumb:SetWidth(SCROLL_TRACK_W)
    thumb:SetHeight(40)
    scrollBar:SetThumbTexture(thumb)
    TrackStyledControl(scrollBar, function()
        thumb:SetVertexColor(unpack(GUI.Colors.accent))
        GUI:StyleControl(scrollTrack, GUI.Colors.popup)
    end)

    -- State
    local scrollOffset = 0

    local function GetMaxScroll()
        local contentH = content:GetHeight() or 0
        local frameH = frame:GetHeight() or 0
        return math_max(0, contentH - frameH)
    end

    local function ClampOffset()
        scrollOffset = math_max(0, math_min(scrollOffset, GetMaxScroll()))
    end

    local function UpdateContentPos()
        content:ClearAllPoints()
        content:SetPoint("TOPLEFT", 0, scrollOffset)
    end

    local function UpdateScrollBar()
        local maxScroll = GetMaxScroll()
        if maxScroll <= 0 then
            scrollTrack:Hide()
            return
        end
        scrollTrack:Show()
        scrollBar:SetMinMaxValues(0, maxScroll)
        scrollBar:SetValue(scrollOffset)

        -- Dynamic thumb size
        local frameH = frame:GetHeight() or 1
        local contentH = content:GetHeight() or 1
        if contentH > 0 and frameH > 0 then
            local thumbH = math_max(20, (frameH / contentH) * frameH)
            thumb:SetHeight(thumbH)
        end
    end

    scrollBar:SetScript("OnValueChanged", function(_, value)
        scrollOffset = math_floor(value + 0.5)
        ClampOffset()
        UpdateContentPos()
    end)

    frame:SetScript("OnMouseWheel", function(_, delta)
        scrollOffset = scrollOffset - delta * SCROLL_STEP
        ClampOffset()
        UpdateScrollBar()
        UpdateContentPos()
    end)

    -- Public methods on frame
    frame.content = content
    frame.scrollBar = scrollBar
    frame.scrollTrack = scrollTrack

    function frame:ScrollToTop()
        scrollOffset = 0
        UpdateScrollBar()
        UpdateContentPos()
    end

    function frame:Refresh()
        -- Update content width
        local fw = frame:GetWidth()
        local needsScroll = GetMaxScroll() > 0
        content:SetWidth(needsScroll and (fw - SCROLL_TRACK_W - 2) or fw)
        ClampOffset()
        UpdateScrollBar()
        UpdateContentPos()
    end

    -- Update on size change
    frame:SetScript("OnSizeChanged", function()
        local fw = frame:GetWidth()
        local needsScroll = GetMaxScroll() > 0
        content:SetWidth(needsScroll and (fw - SCROLL_TRACK_W - 2) or fw)
        ClampOffset()
        UpdateScrollBar()
        UpdateContentPos()
    end)

    return frame
end

-------------------------------------------------------------------------------
-- Divider
-------------------------------------------------------------------------------

-- 创建随宽度换行的配置说明组件，返回文字区域供布局按实际高度排布。
function GUI:CreateDescription(parent, text, width)
    local description = GUI:CreateText(parent, text, GUI.Fonts.size_normal)
    description:SetWidth(width)
    description:SetJustifyH("LEFT")
    description:SetWordWrap(true)
    description:SetTextColor(unpack(GUI.Colors.disabled))
    description:SetSpacing(4)
    return description
end

function GUI:CreateDivider(parent, width, height, label, alignLeft, options)
    local container = CreateFrame("Frame", nil, parent)
    container:SetSize(width or 300, height or 20)
    local text
    local lines = {}

    if alignLeft then
        if label then
            text = GUI:CreateText(container, label, GUI.Fonts.size_normal)
            text:SetPoint("LEFT", 0, 0)
        end
        local line = container:CreateTexture(nil, "ARTWORK")
        line:SetHeight(1)
        if text then
            line:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -2)
            line:SetPoint("RIGHT", container, "RIGHT", 0, 0)
        else
            line:SetPoint("LEFT", 0, 0); line:SetPoint("RIGHT", 0, 0)
        end
        lines[#lines + 1] = line
    else
        if label then
            text = GUI:CreateText(container, label, GUI.Fonts.size_normal)
            text:SetPoint("CENTER", 0, 0)
        end

        local ll = container:CreateTexture(nil, "ARTWORK")
        ll:SetHeight(1)
        ll:SetPoint("LEFT", 0, 0)
        if text then
            ll:SetPoint("RIGHT", text, "LEFT", -8, 0)
        else
            ll:SetPoint("RIGHT", container, "CENTER", -2, 0)
        end

        local rl = container:CreateTexture(nil, "ARTWORK")
        rl:SetHeight(1)
        if text then
            rl:SetPoint("LEFT", text, "RIGHT", 8, 0)
        else
            rl:SetPoint("LEFT", container, "CENTER", 2, 0)
        end
        rl:SetPoint("RIGHT", 0, 0)
        lines[#lines + 1] = ll
        lines[#lines + 1] = rl
    end

    -- 配置章节可选古铜菱形纹饰，其他分隔线仍沿用原有控件风格。
    if options and options.epic and text and not alignLeft then
        for _, side in ipairs({"LEFT", "RIGHT"}) do
            local gem = container:CreateTexture(nil, "ARTWORK")
            gem:SetTexture(WHITE_TEXTURE)
            gem:SetSize(4, 4)
            gem:SetPoint("CENTER", text, side, side == "LEFT" and -12 or 12, 0)
            gem:SetRotation(math.pi / 4)
            gem:SetVertexColor(EPIC_LIGHT[1], EPIC_LIGHT[2], EPIC_LIGHT[3], 0.65)
        end
        lines[1]:SetPoint("RIGHT", text, "LEFT", -20, 0)
        lines[2]:SetPoint("LEFT", text, "RIGHT", 20, 0)
    end

    local function refresh()
        if text then text:SetTextColor(unpack(GUI.Colors.text_highlight)) end
        for _, line in ipairs(lines) do
            if options and options.epic then
                line:SetColorTexture(EPIC_METAL[1], EPIC_METAL[2], EPIC_METAL[3], 0.36)
            else
                line:SetColorTexture(unpack(GUI.Colors.border))
            end
        end
    end
    TrackStyledControl(container, refresh)
    refresh()
    return container
end

-------------------------------------------------------------------------------
-- Keybinding
-------------------------------------------------------------------------------

local _keyCaptureFrame = nil

local function EnsureKeyCaptureFrame()
    if _keyCaptureFrame then
        return _keyCaptureFrame
    end
    local capture = CreateFrame("Frame", nil, UIParent)
    capture:SetAllPoints(UIParent)
    capture:SetFrameStrata("FULLSCREEN_DIALOG")
    capture:EnableMouse(false)
    capture:EnableKeyboard(false)
    capture:Hide()
    _keyCaptureFrame = capture

    return _keyCaptureFrame
end

function GUI:CreateKeybinding(parent, item)
    GUI:TrackPreviewChanges(item)
    local width = item.width or 200
    local height = item.height or 26
    local emptyText = item.emptyText or "Bindkey"
    local cancelWidth = 70
    local gap = 8

    local container = CreateFrame("Frame", nil, parent)
    container:SetWidth(width + gap + cancelWidth)
    container:SetHeight(height)

    local btn = GUI:CreateButton(container, emptyText, width, height)
    btn:SetPoint("LEFT", container, "LEFT", 0, 0)

    local cancelText = (L and L["Cancel"]) or CANCEL or "Cancel"
    local cancelBtn = GUI:CreateButton(container, cancelText, cancelWidth, height)
    cancelBtn:SetPoint("LEFT", btn, "RIGHT", gap, 0)
    cancelBtn:Hide()
    local isCapturing = false

    local function getCurrentBinding()
        return item.get and item.get() or nil
    end

    local function refreshCancelButton()
        local key = getCurrentBinding()
        if isCapturing or (key and key ~= "") then
            cancelBtn:Show()
        else
            cancelBtn:Hide()
        end
        -- 取消按钮隐藏时让绑定按钮贴齐右边缘，不保留不可见按钮的空位。
        btn:ClearAllPoints()
        btn:SetPoint("RIGHT", container, "RIGHT", cancelBtn:IsShown() and -(gap + cancelWidth) or 0, 0)
        btn:SetWidth(math_max(1, container:GetWidth() - (cancelBtn:IsShown() and (gap + cancelWidth) or 0)))
    end
    container:SetScript("OnSizeChanged", refreshCancelButton)

    local function refreshText()
        local key = getCurrentBinding()
        if key and key ~= "" then
            btn:SetText(key)
        else
            btn:SetText(emptyText)
        end
        refreshCancelButton()
    end

    local function stopCapture()
        local capture = _keyCaptureFrame
        if not capture then
            return
        end
        capture:SetScript("OnKeyDown", nil)
        capture:SetScript("OnMouseDown", nil)
        capture:EnableKeyboard(false)
        capture:EnableMouse(false)
        if capture.SetPropagateKeyboardInput then
            capture:SetPropagateKeyboardInput(true)
        end
        capture:Hide()
        isCapturing = false
        refreshCancelButton()
        if item.onCaptureEnd then
            item.onCaptureEnd(btn)
        end
    end

    local function cancelBinding()
        if item.set then item.set(nil) end
        stopCapture()
        refreshText()
    end

    btn:SetScript("OnClick", function()
        local capture = EnsureKeyCaptureFrame()

        isCapturing = true
        btn:SetText("|cffff8800...|r")
        refreshCancelButton()
        if item.onCaptureStart then
            item.onCaptureStart(btn)
        end

        capture:Show()
        capture:EnableMouse(true)
        capture:EnableKeyboard(true)
        if capture.SetPropagateKeyboardInput then
            capture:SetPropagateKeyboardInput(false)
        end

        capture:SetScript("OnMouseDown", function()
            stopCapture()
            refreshText()
        end)

        capture:SetScript("OnKeyDown", function(_, key)
            if key == "LSHIFT" or key == "RSHIFT" or key == "LCTRL" or key == "RCTRL" or key == "LALT" or key == "RALT" then
                return
            end

            local bindStr = ""
            if IsShiftKeyDown() then bindStr = "SHIFT-" end
            if IsControlKeyDown() then bindStr = bindStr .. "CTRL-" end
            if IsAltKeyDown() then bindStr = bindStr .. "ALT-" end
            bindStr = bindStr .. key

            -- 先清除脚本防止重复触发，再延迟一帧后停止捕获
            -- 避免在 OnKeyDown 回调内重新开启 propagation 导致按键被游戏执行
            capture:SetScript("OnKeyDown", nil)
            if item.set then item.set(bindStr) end
            C_Timer.After(0, function()
                stopCapture()
                refreshText()
            end)
        end)
    end)

    cancelBtn:SetScript("OnClick", function()
        cancelBinding()
    end)

    container.RefreshBindingText = refreshText
    container.button = btn
    container.cancelButton = cancelBtn
    btn.RefreshBindingText = refreshText
    refreshText()
    return container
end

-------------------------------------------------------------------------------
-- Switch
-------------------------------------------------------------------------------

-- 配置写回后通知独立预览刷新，仅在用户提交设置时运行，不增加轮询。
function GUI:TrackPreviewChanges(item)
    if not item or not item.set or item.hbPreviewTracked then return end
    item.hbPreviewTracked = true
    local setter = item.set
    item.set = function(...)
        setter(...)
        local config = addon:GetModule("ConfigFrame", true)
        if config and config.RefreshPreview then config:RefreshPreview() end
    end
end

function GUI:CreateSwitch(parent, item)
    GUI:TrackPreviewChanges(item)
    local container = CreateFrame("Frame", nil, parent)
    container:SetHeight(32)

    -- 开关复用扁平主题，蓝色轨道与滑块位置共同区分开启和关闭。
    local cb = CreateFrame("CheckButton", nil, container, "BackdropTemplate")
    cb:SetSize(40, 22)
    GUI:StyleControl(cb)
    cb:SetPoint("LEFT", 0, 0)

    local track = cb:CreateTexture(nil, "BACKGROUND")
    track:SetTexture(WHITE_TEXTURE)
    track:SetSize(36, 16)
    track:SetPoint("CENTER")
    cb.track = track

    local thumb = cb:CreateTexture(nil, "OVERLAY")
    thumb:SetTexture(WHITE_TEXTURE)
    thumb:SetSize(12, 12)
    cb.thumb = thumb

    local lbl
    if item.label then
        lbl = GUI:CreateText(container, item.label, GUI.Fonts.size_normal)
        lbl:SetPoint("LEFT", cb, "RIGHT", 8, 0)
        lbl:SetTextColor(unpack(GUI.Colors.text))
        container.label = lbl
        container:SetWidth(48 + (lbl.GetStringWidth and lbl:GetStringWidth() or 120))
    else
        container:SetWidth(40)
    end

    -- 规则帮助作为开关组件参数，避免配置页重复拼装提示控件。
    if item.help and container.label then
        container.helpBtn = GUI:CreateHelpButton(container, container.label, item.help)
    end

    local offValue = item.offValue ~= nil and item.offValue or false
    local onValue  = item.onValue  ~= nil and item.onValue  or true

    local function GetCurrentValue()
        if item.get then return item.get() end
        return cb:GetChecked() and onValue or offValue
    end

    local initial = GetCurrentValue()
    cb:SetChecked(initial == onValue)

    local function refresh()
        local checked, enabled = cb:GetChecked(), cb:IsEnabled()
        -- 所有状态只读取主题色，避免旧金色滑块与蓝色轨道混用。
        GUI:StyleControl(cb, GUI.Colors.button)
        cb:SetBackdropBorderColor(unpack(enabled and cb.isHovered and GUI.Colors.border_highlight or GUI.Colors.border))
        track:SetColorTexture(unpack(not enabled and GUI.Colors.bg or checked and GUI.Colors.accent or GUI.Colors.border))
        thumb:SetVertexColor(unpack(not enabled and GUI.Colors.disabled or checked and GUI.Colors.text_highlight or GUI.Colors.text))
        thumb:ClearAllPoints()
        thumb:SetPoint(checked and "RIGHT" or "LEFT", track, checked and "RIGHT" or "LEFT", checked and -2 or 2, 0)
        if container.label then
            container.label:SetTextColor(unpack(not enabled and GUI.Colors.disabled or cb.isHovered and GUI.Colors.text_highlight or GUI.Colors.text))
        end
    end
    TrackStyledControl(cb, refresh)
    refresh()

    container.LayoutAsRow = function(_, width)
        container:SetSize(width, 34)
        cb:ClearAllPoints()
        cb:SetPoint("RIGHT", container, "RIGHT", -12, 0)
        if container.label then
            container.label:ClearAllPoints()
            container.label:SetPoint("LEFT", container, "LEFT", 12, 0)
            if container.helpBtn then
                container.label:SetWidth(math_min(container.label:GetStringWidth(), math_max(24, width - 100)))
                container.helpBtn:ClearAllPoints()
                container.helpBtn:SetPoint("LEFT", container.label, "RIGHT", 4, 0)
            else
                container.label:SetPoint("RIGHT", cb, "LEFT", -12, 0)
            end
            container.label:SetJustifyH("LEFT")
            container.label:SetWordWrap(false)
        end
    end

    cb:SetScript("OnClick", function(self)
        local checked = self:GetChecked()
        local nv = checked and onValue or offValue
        refresh()
        if item.set then item.set(nv) end
        if item.onChange then item.onChange(self, nv) end
    end)

    -- 鼠标与启用状态变化都走统一刷新，保证重绘和主题刷新结果一致。
    cb:HookScript("OnEnter", function() cb.isHovered = true; refresh() end)
    cb:HookScript("OnLeave", function() cb.isHovered = false; refresh() end)
    cb:HookScript("OnEnable", refresh)
    cb:HookScript("OnDisable", function() cb.isHovered = false; refresh() end)

    container.switch = cb
    container.SetValue = function(_, v)
        cb:SetChecked(v == onValue)
        refresh()
    end
    container.GetValue = function() return GetCurrentValue() end
    return container
end

-------------------------------------------------------------------------------
-- Input
-------------------------------------------------------------------------------

function GUI:CreateInput(parent, item)
    GUI:TrackPreviewChanges(item)
    local width  = item.width  or 180
    local height = item.height or 26

    local container = CreateFrame("Frame", nil, parent)
    container:SetHeight(height)

    local editX = 0
    if item.label then
        local lbl = GUI:CreateText(container, item.label, GUI.Fonts.size_normal)
        lbl:SetPoint("LEFT", 0, 0)
        lbl:SetTextColor(unpack(GUI.Colors.text))
        container.label = lbl
        local lw = item.labelWidth or (lbl:GetStringWidth() + 8)
        lbl:SetWidth(lw)
        editX = lw
        container:SetWidth(lw + width)
    else
        container:SetWidth(width)
    end

    local eb = CreateFrame("EditBox", nil, container, "BackdropTemplate")
    eb:SetSize(width, height)
    eb:SetPoint("LEFT", editX, 0)
    eb:SetAutoFocus(false)
    eb:SetFont(GUI.Fonts.normal, GUI.Fonts.size_normal, "")
    eb:SetTextInsets(8, 8, 0, 0)
    eb:SetTextColor(unpack(GUI.Colors.text))

    GUI:StyleControl(eb)
    local function refreshInputStyle()
        local focused = eb:HasFocus()
        GUI:StyleControl(eb, focused and GUI.Colors.button_hover or GUI.Colors.button)
        eb:SetBackdropBorderColor(unpack(focused and GUI.Colors.border_highlight or GUI.Colors.border))
    end
    TrackStyledControl(eb, refreshInputStyle)

    -- Parent to container (not eb) so EditBox doesn't eat mouse events
    local confirmBtn = GUI:CreateButton(container, OKAY, 50, height - 4)
    confirmBtn:SetPoint("RIGHT", eb, "RIGHT", -2, 0)
    confirmBtn:SetFrameStrata("TOOLTIP")
    confirmBtn:EnableMouse(true)
    confirmBtn:RegisterForClicks("AnyDown", "AnyUp")
    confirmBtn:Hide()

    local confirmed = false

    local function doConfirm()
        confirmed = true
        local text = eb:GetText()
        eb:ClearFocus()
        if item.set then item.set(text) end
        if item.onChange then item.onChange(eb, text) end
    end

    -- Use OnMouseDown instead of OnClick: OnMouseDown fires BEFORE
    -- the editbox loses focus, so `confirmed` is set before OnEditFocusLost runs.
    -- OnClick fires AFTER focus loss, by which time the button is already hidden.
    confirmBtn:SetScript("OnMouseDown", function(self, button)
        if button == "LeftButton" then doConfirm() end
    end)

    eb:SetScript("OnEditFocusGained", function(self)
        confirmed = false
        refreshInputStyle()
        self:SetTextInsets(8, 58, 0, 0)
        confirmBtn:Show()
    end)
    eb:SetScript("OnEditFocusLost", function(self)
        refreshInputStyle()
        self:SetTextInsets(8, 8, 0, 0)
        -- Delay hide so that button's OnMouseDown/OnClick can fire first
        C_Timer.After(0.05, function()
            confirmBtn:Hide()
        end)
    end)
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    eb:SetScript("OnEnterPressed", doConfirm)

    if item.get then eb:SetText(item.get() or "") end

    container.editbox = eb
    container.SetValue = function(_, v) eb:SetText(v or "") end
    container.GetValue = function() return eb:GetText() end
    return container
end

-------------------------------------------------------------------------------
-- Icon Input
-------------------------------------------------------------------------------

local function BuildIconInputDisplayValue(iconValue, defaultIcon)
    local raw = iconValue and tostring(iconValue) or ""
    local icon = "|T" .. tostring(iconValue or defaultIcon or 134400) .. ":16|t"
    if raw ~= "" then
        return raw, icon .. " " .. raw
    end
    return raw, icon
end

---@param parent Frame
---@param item table
---@return Frame
function GUI:CreateIconInput(parent, item)
    GUI:TrackPreviewChanges(item)
    local pickerWidth = 30
    local pickerGap = 6
    local requestedWidth = item.width or 180
    local inputWidth = math_max(80, requestedWidth - pickerWidth - pickerGap)

    local state = {
        raw = "",
        text = "",
    }

    local function normalizeRawValue(value)
        local raw = value
        if raw ~= nil then
            raw = tostring(raw)
            raw = string_gsub(raw, "^|T.-|t%s*", "")
            raw = string_trim(raw)
            if raw == "" then
                raw = nil
            end
        end
        local num = tonumber(raw)
        return num or raw, raw or ""
    end

    local function syncDisplay(iconValue)
        state.raw, state.text = BuildIconInputDisplayValue(iconValue, item.defaultIcon)
    end

    local container = CreateFrame("Frame", nil, parent)
    container:SetHeight(item.height or 26)

    local widget
    widget = GUI:CreateInput(container, {
        label = item.label,
        labelWidth = item.labelWidth,
        width = inputWidth,
        height = item.height,
        get = function()
            local value = item.get and item.get() or nil
            syncDisplay(value)
            return state.text
        end,
        set = function(v)
            local raw = v or ""
            if raw == state.text then
                raw = state.raw or ""
            end

            local normalized, cleanRaw = normalizeRawValue(raw)
            syncDisplay(normalized)

            if item.set then item.set(normalized, cleanRaw) end
            if item.onChangeValue then item.onChangeValue(normalized, cleanRaw) end

            if widget and widget.SetValue then
                widget:SetValue(state.text)
            end
        end,
    })

    widget:SetParent(container)
    widget:ClearAllPoints()
    widget:SetPoint("LEFT", 0, 0)

    local pickerBtn = GUI:CreateButton(container, "...", pickerWidth, item.height or 26)
    pickerBtn:SetPoint("LEFT", widget, "RIGHT", pickerGap, 0)
    pickerBtn:SetScript("OnClick", function()
        -- 使用 HappyButton 自有图标选择器，手动输入仍保留对贴图路径的支持。
        local currentValue = item.get and item.get() or nil

        GUI:OpenIconPicker(function(sel)
            if not sel or not sel.icon then return end
            syncDisplay(sel.icon)
            if item.set then item.set(sel.icon, tostring(sel.icon)) end
            if item.onChangeValue then item.onChangeValue(sel.icon, tostring(sel.icon)) end
            if widget and widget.SetValue then
                widget:SetValue(state.text)
            end
        end, {
            icon = currentValue or item.defaultIcon,
        })
    end)
    pickerBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:ClearLines()
        GameTooltip:AddLine(L["Open Icon Picker"], 1, 1, 1)
        GameTooltip:AddLine(L["Open Icon Picker::Desc"], 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    pickerBtn:SetScript("OnLeave", function(self)
        if GameTooltip:IsOwned(self) then
            GameTooltip:Hide()
        end
    end)
    pickerBtn:SetScript("OnHide", function(self)
        if GameTooltip:IsOwned(self) then
            GameTooltip:Hide()
        end
    end)
    container:SetWidth(widget:GetWidth() + pickerGap + pickerWidth)
    container.editbox = widget.editbox
    container.pickerButton = pickerBtn
    container.inputWidget = widget

    container.GetRawValue = function()
        return state.raw
    end

    container.SetValue = function(_, v)
        syncDisplay(v)
        widget:SetValue(state.text)
    end

    container.GetValue = function()
        return state.raw
    end

    return container
end

-------------------------------------------------------------------------------
-- MultiLine Input (ScrollFrame + EditBox)
-------------------------------------------------------------------------------

--- Create a multiline text input with optional label above
---@param parent Frame
---@param item { label:string|nil, width:number|nil, height:number|nil, get:fun():string|nil, set:fun(v:string)|nil, validate:fun(v:string):boolean|string|nil, confirmOnly:boolean|nil }
---@return Frame container
function GUI:CreateMultiLineInput(parent, item)
    GUI:TrackPreviewChanges(item)
    local width  = item.width  or 400
    local height = item.height or 180 -- ~10 lines

    local container = CreateFrame("Frame", nil, parent)
    container:SetSize(width, height)

    local labelH = 0
    if item.label then
        local lbl = GUI:CreateText(container, item.label, GUI.Fonts.size_normal)
        lbl:SetPoint("TOPLEFT", 0, 0)
        lbl:SetTextColor(unpack(GUI.Colors.text))
        container.label = lbl
        labelH = 18
    end

    -- Backdrop frame for the border
    local box = CreateFrame("Frame", nil, container, "BackdropTemplate")
    box:SetPoint("TOPLEFT", 0, -labelH)
    box:SetSize(width, height - labelH)

    GUI:StyleControl(box)

    -- Use Blizzard InputScrollFrameTemplate: handles click-anywhere-to-focus,
    -- auto-scroll on cursor move, and proper content height management.
    local sf = CreateFrame("ScrollFrame", nil, box, "InputScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", 4, -4)
    sf:SetPoint("BOTTOMRIGHT", -4, 4)

    -- Strip template's built-in border/background textures (we use our own backdrop)
    for _, region in pairs({sf:GetRegions()}) do
        if region:IsObjectType("Texture") then
            region:SetAlpha(0)
        end
    end

    -- Hide character count
    if sf.CharCount then sf.CharCount:Hide() end

    local eb = sf.EditBox
    eb:SetAutoFocus(false)
    eb:SetFont(GUI.Fonts.normal, GUI.Fonts.size_normal, "")
    eb:SetTextColor(unpack(GUI.Colors.text))
    eb:SetWidth(width - 18)
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    local function refreshMultiLineStyle()
        local focused = eb:HasFocus()
        GUI:StyleControl(box, focused and GUI.Colors.button_hover or GUI.Colors.button)
        box:SetBackdropBorderColor(unpack(focused and GUI.Colors.border_highlight or GUI.Colors.border))
    end
    TrackStyledControl(box, refreshMultiLineStyle)

    -- Confirm button (inside box, bottom-right, shown on focus)
    local confirmBtn = GUI:CreateButton(box, OKAY, 60, 20)
    confirmBtn:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -4, 4)
    if not item.confirmOnly then confirmBtn:Hide() end

    local function doConfirm()
        if item.confirmOnly then
            local text = eb:GetText()
            if item.validate and item.validate(text) ~= true then return end
            eb:ClearFocus()
            if item.set then item.set(text) end
        else
            eb:ClearFocus()
        end
    end

    if item.confirmOnly then
        -- 鼠标按下时提交，避免输入框先失焦而丢失确认操作。
        confirmBtn:SetScript("OnMouseDown", function(_, button)
            if button == "LeftButton" then doConfirm() end
        end)
    else
        confirmBtn:SetScript("OnClick", doConfirm)
    end

    eb:HookScript("OnEditFocusGained", function()
        refreshMultiLineStyle()
        confirmBtn:Show()
    end)
    eb:HookScript("OnEditFocusLost", function(self)
        refreshMultiLineStyle()
        if item.confirmOnly then return end
        confirmBtn:Hide()
        local text = self:GetText()
        if item.validate then
            local ok = item.validate(text)
            if ok ~= true then return end
        end
        if item.set then item.set(text) end
    end)

    if item.get then eb:SetText(item.get() or "") end

    container.editbox = eb
    container.SetValue = function(_, v) eb:SetText(v or "") end
    container.GetValue = function() return eb:GetText() end
    return container
end

-------------------------------------------------------------------------------
-- Slider
-------------------------------------------------------------------------------

function GUI:CreateSlider(parent, item)
    GUI:TrackPreviewChanges(item)
    local width  = item.width or 180
    local sliderH = 16
    local totalH  = 56

    local container = CreateFrame("Frame", nil, parent)
    container:SetSize(width, totalH)

    local lbl
    if item.label then
        lbl = GUI:CreateText(container, item.label, GUI.Fonts.size_normal)
        lbl:SetPoint("TOPLEFT", 0, 0)
        lbl:SetTextColor(unpack(GUI.Colors.text))
        container.label = lbl
    end

    local slider = CreateFrame("Slider", nil, container, "BackdropTemplate")
    slider:SetSize(width, sliderH)
    slider:SetPoint("BOTTOMLEFT", 0, 20)
    slider:SetOrientation("HORIZONTAL")
    slider:SetMinMaxValues(item.min or 0, item.max or 100)
    slider:SetValueStep(item.step or 1)
    slider:SetObeyStepOnDrag(true)

    local track = slider:CreateTexture(nil, "BACKGROUND")
    track:SetTexture(WHITE_TEXTURE)
    track:SetHeight(3)
    track:SetPoint("LEFT", slider, "LEFT", 0, 0)
    track:SetPoint("RIGHT", slider, "RIGHT", 0, 0)
    track:SetVertexColor(unpack(GUI.Colors.border))
    local fill = slider:CreateTexture(nil, "ARTWORK")
    fill:SetTexture(WHITE_TEXTURE)
    fill:SetHeight(3)
    fill:SetPoint("LEFT", track, "LEFT", 0, 0)
    fill:SetVertexColor(unpack(GUI.Colors.accent))
    local thumb = slider:CreateTexture(nil, "OVERLAY")
    thumb:SetTexture(WHITE_TEXTURE)
    thumb:SetSize(12, 12)
    slider:SetThumbTexture(thumb)

    local function refreshTrack(value)
        local minValue, maxValue = slider:GetMinMaxValues()
        local range = maxValue - minValue
        local progress = range > 0 and math_max(0, math_min(1, (value - minValue) / range)) or 0
        if progress > 0 then
            fill:SetWidth(track:GetWidth() * progress)
            fill:Show()
        else
            fill:Hide()
        end
        fill:SetVertexColor(unpack(GUI.Colors.accent))
        thumb:SetVertexColor(unpack(GUI.Colors.accent))
    end
    TrackStyledControl(slider, function() refreshTrack(slider:GetValue()) end)
    slider:SetScript("OnSizeChanged", function()
        refreshTrack(slider:GetValue())
    end)

    -- 可直接输入数值的 EditBox（替代只读 valText）
    local ebW = 56
    local ebH = 16
    local eb = CreateFrame("EditBox", nil, container, "BackdropTemplate")
    GUI:StyleControl(eb)
    eb:SetSize(ebW, ebH)
    eb:SetPoint("TOP", slider, "BOTTOM", 0, -1)
    eb:SetAutoFocus(false)
    eb:SetMaxLetters(8)
    -- 允许输入负数（SetNumeric(true) 会吞掉负号，导致负值显示/输入异常）。
    eb:SetNumeric(false)
    eb:SetFont(GUI.Fonts.normal, GUI.Fonts.size_normal, "")
    eb:SetTextInsets(4, 4, 0, 0)
    eb:SetJustifyH("CENTER")
    eb:SetTextColor(unpack(GUI.Colors.text))

    eb:SetScript("OnEditFocusGained", function(self)
        GUI:StyleControl(self, GUI.Colors.button_hover)
        self:SetBackdropBorderColor(unpack(GUI.Colors.border_highlight))
    end)
    eb:SetScript("OnEditFocusLost", function(self)
        GUI:StyleControl(self, GUI.Colors.button)
        self:SetBackdropBorderColor(unpack(GUI.Colors.border))
        -- 失焦时应用输入的值
        local v = tonumber(self:GetText())
        if v then
            local minV, maxV = slider:GetMinMaxValues()
            local step = item.step or 1
            v = math_max(minV, math_min(maxV, math_floor(v / step + 0.5) * step))
            slider:SetValue(v)
        else
            self:SetText(tostring(math_floor(slider:GetValue() + 0.5)))
        end
    end)
    eb:SetScript("OnEscapePressed", function(self)
        self:SetText(tostring(math_floor(slider:GetValue() + 0.5)))
        self:ClearFocus()
    end)
    eb:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
    end)
    TrackStyledControl(eb, function()
        local focused = eb:HasFocus()
        GUI:StyleControl(eb, focused and GUI.Colors.button_hover or GUI.Colors.button)
        eb:SetBackdropBorderColor(unpack(focused and GUI.Colors.border_highlight or GUI.Colors.border))
    end)

    -- eb 顶部在 slider 底部偏移 -1，高度 ebH，故 eb 中心 y = -(1 + ebH/2)
    local ebCenterY = -(1 + ebH / 2)
    local minText = GUI:CreateText(container, tostring(item.min or 0), GUI.Fonts.size_normal - 3)
    minText:SetPoint("LEFT", slider, "BOTTOMLEFT", 0, ebCenterY)
    minText:SetTextColor(unpack(GUI.Colors.disabled))
    local maxText = GUI:CreateText(container, tostring(item.max or 100), GUI.Fonts.size_normal - 3)
    maxText:SetPoint("RIGHT", slider, "BOTTOMRIGHT", 0, ebCenterY)
    maxText:SetTextColor(unpack(GUI.Colors.disabled))

    -- 把滑块重排为参考界面中的标签、轨道和数值输入同一行。
    container.LayoutAsRow = function(_, rowWidth)
        local labelWidth = lbl and math_min(220, math_max(130, rowWidth * 0.32)) or 0
        local inputWidth = ebW
        local controlGap = lbl and 18 or 0
        container:SetSize(rowWidth, 42)

        if lbl then
            lbl:ClearAllPoints()
            lbl:SetPoint("LEFT", container, "LEFT", 12, 0)
            lbl:SetWidth(labelWidth - 12)
            lbl:SetJustifyH("LEFT")
            lbl:SetWordWrap(false)
        end

        eb:ClearAllPoints()
        eb:SetWidth(inputWidth)
        -- 数值框直接贴齐设置行统一的右边距，避免宽度公式导致右侧相差数个像素。
        eb:SetPoint("RIGHT", container, "RIGHT", -12, 0)
        slider:ClearAllPoints()
        slider:SetPoint("LEFT", container, "LEFT", labelWidth + controlGap, 0)
        slider:SetPoint("RIGHT", eb, "LEFT", -8, 0)
        minText:ClearAllPoints()
        minText:SetPoint("TOPLEFT", slider, "BOTTOMLEFT", 0, -2)
        maxText:ClearAllPoints()
        maxText:SetPoint("TOPRIGHT", slider, "BOTTOMRIGHT", 0, -2)
    end

    slider:SetScript("OnValueChanged", function(_, value)
        value = math_floor(value + 0.5)
        refreshTrack(value)
        eb:SetText(tostring(value))
        if item.set then item.set(value) end
        if item.onChange then item.onChange(slider, value) end
    end)

    if item.get then
        slider:SetValue(item.get() or item.min or 0)
    end

    container.slider = slider
    container.SetValue = function(_, v) slider:SetValue(v) end
    container.GetValue = function() return slider:GetValue() end
    return container
end

-------------------------------------------------------------------------------
-- Dropdown
-------------------------------------------------------------------------------

local CloseActiveDropdown

function GUI:OpenDropdown(anchor, options)
    local items = {}
    for _, opt in ipairs(options) do
        tinsert(items, {
            text = opt.text,
            disabled = opt.disabled,
            func = opt.func,
            -- 保留子菜单数据，让普通下拉入口也支持内置分类等多级选项。
            children = opt.children,
        })
    end
    self:OpenCascadingMenu(anchor, items)
end

local _activeCascadingMenu = nil
local _cascadingMenuOverlay = nil
local _menuMeasureText = nil

local function EnsureCascadingMenuOverlay()
    if _cascadingMenuOverlay then
        return _cascadingMenuOverlay
    end

    local overlay = CreateFrame("Button", nil, UIParent)
    overlay:SetAllPoints(UIParent)
    overlay:SetFrameStrata("FULLSCREEN_DIALOG")
    overlay:EnableMouse(true)
    overlay:RegisterForClicks("AnyDown")
    overlay:Hide()
    _cascadingMenuOverlay = overlay
    return overlay
end

local function HideMenuBranch(menu)
    if not menu then return end
    if menu.activeChild then
        HideMenuBranch(menu.activeChild)
        menu.activeChild = nil
    end
    menu:Hide()
end

local function CloseActiveCascadingMenu()
    if _activeCascadingMenu then
        HideMenuBranch(_activeCascadingMenu)
        _activeCascadingMenu = nil
    end
    if _cascadingMenuOverlay then
        _cascadingMenuOverlay:Hide()
    end
end

local function EnsureMenuMeasureText()
    if _menuMeasureText then
        return _menuMeasureText
    end

    local fs = UIParent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(GUI.Fonts.normal, GUI.Fonts.size_normal, "")
    _menuMeasureText = fs
    return fs
end

local function GetMenuWidth(items, minWidth)
    local width = minWidth or 160
    local fs = EnsureMenuMeasureText()

    for _, item in ipairs(items) do
        fs:SetText(item.text or "")
        local itemWidth = fs:GetStringWidth() + (item.children and 42 or 24)
        if itemWidth > width then
            width = itemWidth
        end
    end

    return width
end

local function CreateMenuFrame(width, height)
    local frame = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    frame:SetFrameStrata("FULLSCREEN_DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetSize(width, height)
    GUI:StyleControl(frame, GUI.Colors.popup)

    frame.buttons = {}
    TrackStyledControl(frame, function() GUI:StyleControl(frame, GUI.Colors.popup) end)
    return frame
end

local function SetMenuButtonEnabled(button, enabled)
    button.isDisabled = not enabled
    button:EnableMouse(enabled)
    if enabled then
        button.text:SetTextColor(unpack(GUI.Colors.text))
        if button.arrow then
            button.arrow:SetTextColor(0.7, 0.7, 0.7, 1)
        end
    else
        button.text:SetTextColor(unpack(GUI.Colors.disabled))
        if button.arrow then
            button.arrow:SetTextColor(unpack(GUI.Colors.disabled))
        end
    end
end

local function CreateMenuButton(menu, width, itemHeight)
    local button = CreateFrame("Button", nil, menu)
    button:SetSize(width - 4, itemHeight)
    button:RegisterForClicks("AnyUp")

    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetTexture(WHITE_TEXTURE)
    highlight:SetVertexColor(GUI.Colors.accent[1], GUI.Colors.accent[2], GUI.Colors.accent[3], 0.12)

    local text = button:CreateFontString(nil, "OVERLAY")
    text:SetFont(GUI.Fonts.normal, GUI.Fonts.size_normal, "")
    text:SetPoint("LEFT", 10, 0)
    text:SetPoint("RIGHT", -24, 0)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
    button.text = text

    local arrow = button:CreateFontString(nil, "OVERLAY")
    arrow:SetFont(GUI.Fonts.normal, GUI.Fonts.size_normal, "")
    arrow:SetPoint("RIGHT", -8, 0)
    arrow:SetJustifyH("RIGHT")
    arrow:SetText(">")
    arrow:Hide()
    button.arrow = arrow

    TrackStyledControl(button, function()
        highlight:SetVertexColor(GUI.Colors.accent[1], GUI.Colors.accent[2], GUI.Colors.accent[3], 0.12)
    end)

    return button
end

local function BuildMenuLevel(anchor, items, config, parentMenu, parentButton)
    local itemHeight = config.itemHeight or 24
    local width = GetMenuWidth(items, config.width)
    local height = #items * itemHeight + 4
    local menu = CreateMenuFrame(width, height)
    menu.parentMenu = parentMenu
    menu.parentButton = parentButton

    if parentButton then
        menu:SetPoint("TOPLEFT", parentButton, "TOPRIGHT", -2, 0)
    else
        menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
    end

    for index, item in ipairs(items) do
        local button = CreateMenuButton(menu, width, itemHeight)
        button:SetPoint("TOPLEFT", 2, -((index - 1) * itemHeight) - 2)
        button.menuItem = item
        button.text:SetText(item.text or "")

        if item.children and #item.children > 0 then
            button.arrow:Show()
        else
            button.arrow:Hide()
        end

        SetMenuButtonEnabled(button, not item.disabled)

        button:SetScript("OnEnter", function(self)
            if self.isDisabled then
                if menu.activeChild then
                    HideMenuBranch(menu.activeChild)
                    menu.activeChild = nil
                end
                return
            end

            if menu.activeChild and menu.activeChild.parentButton ~= self then
                HideMenuBranch(menu.activeChild)
                menu.activeChild = nil
            end

            if item.children and #item.children > 0 then
                if not menu.activeChild or menu.activeChild.parentButton ~= self then
                    menu.activeChild = BuildMenuLevel(anchor, item.children, config, menu, self)
                end
                menu.activeChild:Show()
            end
        end)

        button:SetScript("OnClick", function()
            if button.isDisabled then
                return
            end
            if item.children and #item.children > 0 then
                return
            end
            CloseActiveCascadingMenu()
            if item.func then
                item.func()
            end
        end)

        tinsert(menu.buttons, button)
    end

    menu:SetScript("OnHide", function(self)
        if self.activeChild then
            HideMenuBranch(self.activeChild)
            self.activeChild = nil
        end
    end)

    return menu
end

function GUI:OpenCascadingMenu(anchor, items, config)
    if not anchor or not items or #items == 0 then
        return
    end

    config = config or {}

    -- 统一关闭已有的自绘弹层，避免与下拉和旧菜单叠加。
    CloseActiveDropdown()
    CloseActiveCascadingMenu()

    local overlay = EnsureCascadingMenuOverlay()
    overlay:SetScript("OnClick", function()
        CloseActiveCascadingMenu()
    end)
    overlay:Show()

    _activeCascadingMenu = BuildMenuLevel(anchor, items, config)
    _activeCascadingMenu:Show()
    return _activeCascadingMenu
end

-------------------------------------------------------------------------------
-- Custom Dropdown (self-drawn, no UIDropDownMenuTemplate)
-------------------------------------------------------------------------------
local _activeDropdownList = nil  -- track currently open dropdown list

CloseActiveDropdown = function()
    if _activeDropdownList then
        _activeDropdownList:Hide()
        _activeDropdownList = nil
    end
end

-- 创建常驻页签面板，表单由调用方填充，内置选项保留独立滚动。
function GUI:CreateChoicePanel(parent, width, onSelect, layout)
    local panel = CreateFrame("Frame", nil, parent)
    panel:SetWidth(width)
    panel:EnableMouse(true)

    panel.title = GUI:CreateText(panel, "", GUI.Fonts.size_normal)
    panel.title:SetPoint("TOPLEFT", 0, -2)
    panel.title:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, -2)
    panel.title:SetJustifyH("LEFT")
    panel.title:SetWordWrap(false)
    -- 同行标题以较大字号区分页签，不再使用竖线分隔。
    if layout and layout.inlineTitle then
        panel.title:SetFont(GUI.Fonts.normal, GUI.Fonts.size_header, "")
        panel.title:SetTextColor(unpack(GUI.Colors.text))
    end

    local tabs = {
        {key="item", label=L["Item"]}, {key="spell", label=L["Spell"]},
        {key="macro", label=L["Macro"]}, {key="builtin", label=L["Built-in"]},
    }
    panel.tabs = GUI:CreateTabGroup(panel, tabs, {width=width, height=26, onClick=function(key)
        panel:SelectTab(key)
        if onSelect then onSelect(key) end
    end})
    panel.tabs.frame:SetPoint("TOPLEFT", 0, -20)
    panel.pages = {}
    for _, tab in ipairs(tabs) do
        local page = CreateFrame("Frame", nil, panel)
        page:SetPoint("TOPLEFT", 0, layout and layout.inlineTitle and -30 or -50)
        page:SetPoint("BOTTOMRIGHT", 0, 4)
        page:Hide()
        panel.pages[tab.key] = page
    end

    panel.scroll = GUI:CreateScrollFrame(panel.pages.builtin)
    panel.scroll:SetPoint("TOPLEFT", 0, 0)
    panel.scroll:SetPoint("BOTTOMRIGHT", 0, 0)
    panel.buttons = {}

    panel.empty = GUI:CreateText(panel.scroll.content, "", GUI.Fonts.size_normal)
    panel.empty:SetPoint("TOPLEFT", 4, -6)
    panel.empty:SetTextColor(unpack(GUI.Colors.disabled))

    -- 切换时仅显示对应页，不重建输入框或丢失未提交内容。
    function panel:SelectTab(key)
        self.selectedTab = key
        self.tabs.Select(key)
        for pageKey, page in pairs(self.pages) do page:SetShown(pageKey == key) end
    end

    -- 同行布局只在标题行预留关闭图标的位置，正文保持完整宽度。
    function panel:LayoutTitle()
        if not (layout and layout.inlineTitle) then return end
        local titleWidth = self.title:GetStringWidth()
        self.title:ClearAllPoints()
        -- 标题与页签共用垂直中心，大号加号不再受顶部字体高度影响。
        self.title:SetPoint("LEFT", self.tabs.frame, "LEFT", -(titleWidth + 18), 0)
        self.title:SetWidth(titleWidth)
        self.tabs.frame:ClearAllPoints()
        self.tabs.frame:SetPoint("TOPLEFT", titleWidth + 18, 0)
        self.tabs.SetWidth(width - titleWidth - 18 - (layout.trailingSpace or 0))
    end
    -- 调整面板宽度并复用列表控件，保留滚动和输入状态。
    function panel:SetPanelWidth(value)
        self:SetWidth(value)
        width = value
        if self.lastOptions then self:SetOptions(self.lastOptions, false) end
    end
    -- 刷新时复用列表控件；同一按钮栏内的内容刷新保留滚动位置。
    function panel:SetOptions(options, resetScroll)
        self.lastOptions = options
        self.title:SetText(options.title)
        self:LayoutTitle()
        self.empty:SetText(options.emptyText)
        local choices = options.choices
        -- 宽弹窗可按最小按钮宽度自动增加列数，普通调用仍保持原有双列布局。
        local usableWidth = width - (layout and layout.choiceHorizontalInset or 0)
        local columns = 2
        if layout and layout.choiceMinWidth then
            columns = math_max(1, math_floor((usableWidth + 6) / (layout.choiceMinWidth + 6)))
        end
        local choiceWidth = (usableWidth - (columns - 1) * 6) / columns
        for index, choice in ipairs(choices) do
            local button = self.buttons[index]
            if not button then
                button = GUI:CreateButton(self.scroll.content, "", choiceWidth, 26)
                button:SetScript("OnClick", function(clicked)
                    if clicked.choice and clicked.choice.func then clicked.choice.func() end
                end)
                button:SetScript("OnEnter", function(hovered)
                    GameTooltip:SetOwner(hovered, "ANCHOR_RIGHT")
                    GameTooltip:SetText(hovered.choice.text)
                    GameTooltip:Show()
                end)
                button:SetScript("OnLeave", function(hovered)
                    if GameTooltip:IsOwned(hovered) then GameTooltip:Hide() end
                end)
                button:SetScript("OnHide", function(hidden)
                    if GameTooltip:IsOwned(hidden) then GameTooltip:Hide() end
                end)
                self.buttons[index] = button
            end
            button:SetWidth(choiceWidth)
            button.choice = choice
            button:SetText(choice.text)
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", (index - 1) % columns * (choiceWidth + 6), -math_floor((index - 1) / columns) * 30)
            button:Show()
        end
        for index = #choices + 1, #self.buttons do self.buttons[index]:Hide() end
        self.empty:SetShown(#choices == 0)
        self.scroll.content:SetHeight(math_max(1, math.ceil(#choices / columns) * 30))
        if resetScroll then self.scroll:ScrollToTop() end
        self.scroll:Refresh()
    end

    panel:SelectTab("item")
    return panel
end

function GUI:CreateDropdown(parent, item)
    GUI:TrackPreviewChanges(item)
    local width = item.width or 180
    local btnH = item.height or 26

    local container = CreateFrame("Frame", nil, parent)
    container:SetHeight(btnH)

    local ddX = 0
    if item.label then
        local lbl = GUI:CreateText(container, item.label, GUI.Fonts.size_normal)
        lbl:SetPoint("LEFT", 0, 0)
        lbl:SetTextColor(unpack(GUI.Colors.text))
        container.label = lbl
        local lw = item.labelWidth or (lbl:GetStringWidth() + 8)
        lbl:SetWidth(lw)
        ddX = lw
        container:SetWidth(lw + width)
    else
        container:SetWidth(width)
    end

    local selectedValue
    if item.get then
        selectedValue = item.get()
    else
        selectedValue = item.default
    end

    -- Main button (acts as the dropdown toggle)
    local btn = CreateFrame("Button", nil, container, "BackdropTemplate")
    btn:SetSize(width, btnH)
    btn:SetPoint("LEFT", ddX, 0)

    GUI:StyleControl(btn)

    -- Selected text
    local text = btn:CreateFontString(nil, "OVERLAY")
    text:SetFont(GUI.Fonts.normal, GUI.Fonts.size_normal, "")
    text:SetPoint("LEFT", 8, 0)
    text:SetPoint("RIGHT", -20, 0)
    text:SetJustifyH("LEFT")
    text:SetTextColor(unpack(GUI.Colors.text))
    text:SetWordWrap(false)

    -- Arrow indicator
    local arrow = btn:CreateFontString(nil, "OVERLAY")
    arrow:SetFont(GUI.Fonts.normal, GUI.Fonts.size_normal, "")
    arrow:SetPoint("RIGHT", -6, 0)
    arrow:SetTextColor(unpack(GUI.Colors.disabled))
    arrow:SetText("▼")

    local function refreshButton()
        local active = btn.isDropdownOpen
        GUI:StyleControl(btn, active and GUI.Colors.button_hover or GUI.Colors.button)
        btn:SetBackdropBorderColor(unpack(active and GUI.Colors.border_highlight or GUI.Colors.border))
        arrow:SetTextColor(unpack(active and GUI.Colors.accent or GUI.Colors.disabled))
    end
    TrackStyledControl(btn, refreshButton)

    -- Hover highlight
    btn:SetScript("OnEnter", function(self)
        if not self:IsEnabled() then return end
        self:SetBackdropColor(unpack(GUI.Colors.button_hover))
        self:SetBackdropBorderColor(unpack(GUI.Colors.border_highlight))
        arrow:SetTextColor(unpack(GUI.Colors.accent))
    end)
    btn:SetScript("OnLeave", function(self)
        refreshButton()
    end)

    -- Helper: resolve display text for a value
    local function getDisplayText(v)
        local opts = item.options
        if type(opts) == "function" then opts = opts() end
        if opts then
            for _, o in ipairs(opts) do
                if o.value == v then return o.text end
            end
        end
        return ""
    end

    -- Set initial text
    text:SetText(getDisplayText(selectedValue))

    -- Dropdown list (created on first click, reused)
    local listFrame = nil
    local optItemH = 22

    local function BuildList()
        if listFrame then listFrame:Hide() end

        local opts = item.options
        if type(opts) == "function" then opts = opts() end
        if not opts or #opts == 0 then return end

        local listH = #opts * optItemH + 4
        if not listFrame then
            listFrame = CreateFrame("Frame", nil, btn, "BackdropTemplate")
            listFrame:SetFrameStrata("FULLSCREEN_DIALOG")
            listFrame:SetClampedToScreen(true)

            GUI:StyleControl(listFrame, GUI.Colors.popup)
            TrackStyledControl(listFrame, function() GUI:StyleControl(listFrame, GUI.Colors.popup) end)
        end

        -- Clear old option buttons
        if listFrame.optBtns then
            for _, ob in ipairs(listFrame.optBtns) do ob:Hide() end
            wipe(listFrame.optBtns)
        else
            listFrame.optBtns = {}
        end

        listFrame:SetSize(width, listH)
        listFrame:ClearAllPoints()
        listFrame:SetPoint("TOPLEFT", btn, "BOTTOMLEFT", 0, -2)

        for i, o in ipairs(opts) do
            local ob = CreateFrame("Button", nil, listFrame)
            ob:SetSize(width - 4, optItemH)
            ob:SetPoint("TOPLEFT", 2, -(i - 1) * optItemH - 2)

            local oText = ob:CreateFontString(nil, "OVERLAY")
            oText:SetFont(GUI.Fonts.normal, GUI.Fonts.size_normal, "")
            oText:SetPoint("LEFT", 8, 0)
            oText:SetPoint("RIGHT", -8, 0)
            oText:SetJustifyH("LEFT")
            oText:SetTextColor(unpack(GUI.Colors.text))
            oText:SetText(o.text)

            local isSelected = o.value == selectedValue
            local selectedBg = ob:CreateTexture(nil, "BACKGROUND")
            selectedBg:SetAllPoints()
            selectedBg:SetTexture(WHITE_TEXTURE)
            selectedBg:SetVertexColor(GUI.Colors.accent[1], GUI.Colors.accent[2], GUI.Colors.accent[3], isSelected and 0.14 or 0)
            if isSelected then
                oText:SetTextColor(unpack(GUI.Colors.accent))
            end

            local hl = ob:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints()
            hl:SetTexture(WHITE_TEXTURE)
            hl:SetVertexColor(GUI.Colors.accent[1], GUI.Colors.accent[2], GUI.Colors.accent[3], 0.09)

            TrackStyledControl(ob, function()
                selectedBg:SetVertexColor(GUI.Colors.accent[1], GUI.Colors.accent[2], GUI.Colors.accent[3], isSelected and 0.14 or 0)
                hl:SetVertexColor(GUI.Colors.accent[1], GUI.Colors.accent[2], GUI.Colors.accent[3], 0.09)
                oText:SetTextColor(unpack(isSelected and GUI.Colors.accent or GUI.Colors.text))
            end)

            ob:SetScript("OnClick", function()
                selectedValue = o.value
                text:SetText(o.text)
                listFrame:Hide()
                _activeDropdownList = nil
                if item.set then item.set(o.value) end
                if item.onChange then item.onChange(container, o.value) end
            end)
            tinsert(listFrame.optBtns, ob)
        end

        -- Close when clicking outside
        listFrame:SetScript("OnShow", function(self)
            CloseActiveDropdown()
            _activeDropdownList = self
            btn.isDropdownOpen = true
            refreshButton()
        end)
        listFrame:SetScript("OnHide", function(self)
            if _activeDropdownList == self then
                _activeDropdownList = nil
            end
            btn.isDropdownOpen = false
            refreshButton()
        end)

        listFrame:Show()
    end

    btn:SetScript("OnClick", function()
        if listFrame and listFrame:IsShown() then
            listFrame:Hide()
        else
            BuildList()
        end
    end)

    container.dropdown = btn
    container.SetValue = function(_, v)
        selectedValue = v
        text:SetText(getDisplayText(v))
    end
    container.GetValue = function() return selectedValue end
    return container
end
