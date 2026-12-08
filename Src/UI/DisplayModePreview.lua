local addonName, _ = ... ---@type string, table
local addon = LibStub('AceAddon-3.0'):GetAddon(addonName)
local L = LibStub("AceLocale-3.0"):GetLocale(addonName, false)

---@class GUI: AceModule
local GUI = addon:GetModule("GUI")
---@class CONST: AceModule
local const = addon:GetModule("CONST")

---@class DisplayModePreview: AceModule
local DMP = addon:NewModule("DisplayModePreview")

local CreateFrame, ipairs, unpack = CreateFrame, ipairs, unpack
local math_max = math.max

local MODE = const.BAR_VISIBILITY_MODE
local CARD_HEIGHT = 100

-- 使用内置物品对应的原生图标，避免首次打开时等待物品数据加载。
local ICONS = {
    "Interface\\Icons\\INV_Potion_49", -- 初级治疗药水（118）
    "Interface\\Icons\\INV_Misc_Food_24", -- 泰拉比姆香蕉（4537）
    "Interface\\Icons\\INV_Drink_07", -- 清凉的泉水（159）
}

-- 鼠标划入模式动画：指针移入中间显示图标，移出后隐藏图标。
local function AnimateHover(card, tiles, cursor, elapsed)
    local x
    if elapsed < 0.8 then
        x = -55 + 55 * elapsed / 0.8
    elseif elapsed < 2 then
        x = 0
    elseif elapsed < 2.8 then
        x = 55 * (elapsed - 2) / 0.8
    else
        x = 55
    end
    local alpha = (x >= -48 and x <= 48) and 1 or 0
    for _, tile in ipairs(tiles) do tile:SetAlpha(alpha) end
    cursor:ClearAllPoints()
    cursor:SetPoint("TOPLEFT", card, "CENTER", x, -5)
end

-- Flyout 模式动画：指针停在第一个图标上，第一次点击展开，第二次点击收起。
local function AnimateFlyout(tiles, cursor, clickFlash, elapsed)
    local open = elapsed >= 1 and elapsed < 3
    for i = 2, #tiles do tiles[i]:SetAlpha(open and 1 or 0) end
    local sinceClick = elapsed >= 3 and elapsed - 3 or (elapsed >= 1 and elapsed - 1 or nil)
    local flash = sinceClick and sinceClick < 0.25 and (1 - sinceClick / 0.25) or 0
    clickFlash:SetAlpha(flash)
    local size = flash > 0 and 21 or 24
    cursor:SetSize(size, size)
end

-- 创建单个展示方式卡片并绑定对应动画；普通显示只展示静态图标。
local function CreateCard(group, index, width, mode, selected, onSelect)
    local card = CreateFrame("Button", nil, group, "BackdropTemplate")
    card:SetSize(width, CARD_HEIGHT)
    card:SetPoint("TOPLEFT", group, "TOPLEFT", (index - 1) * (width + 8), 0)
    GUI:StyleControl(card)
    if selected then
        card:SetBackdropBorderColor(unpack(GUI.Colors.border_highlight))
    end

    local label = GUI:CreateText(card, mode.label, GUI.Fonts.size_normal)
    label:SetPoint("TOP", card, "TOP", 0, -9)
    label:SetWidth(width - 12)
    label:SetJustifyH("CENTER")

    local tiles = {}
    for i = 1, 3 do
        local tile = card:CreateTexture(nil, "ARTWORK")
        tile:SetSize(30, 30)
        tile:SetPoint("CENTER", card, "CENTER", (i - 2) * 33, -5)
        tile:SetTexture(ICONS[i])
        tile:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        if mode.value == MODE.HOVER or (mode.value == MODE.FLYOUT and i > 1) then
            tile:SetAlpha(0)
        end
        tiles[i] = tile
    end

    if mode.value ~= MODE.NORMAL then
        local clickFlash
        if mode.value == MODE.FLYOUT then
            -- 入口闪烁和指针缩小共同表示点击。
            clickFlash = card:CreateTexture(nil, "OVERLAY")
            clickFlash:SetAllPoints(tiles[1])
            clickFlash:SetColorTexture(1, 1, 1, 0.7)
            clickFlash:SetAlpha(0)
        end
        local cursor = card:CreateTexture(nil, "OVERLAY")
        cursor:SetSize(24, 24)
        cursor:SetTexture("Interface\\Cursor\\Point")
        cursor:SetPoint("TOPLEFT", card, "CENTER", mode.value == MODE.HOVER and -55 or -33, -5)
        local elapsed = 0
        card:SetScript("OnUpdate", function(_, dt)
            elapsed = (elapsed + dt) % 4
            if mode.value == MODE.HOVER then
                AnimateHover(card, tiles, cursor, elapsed)
            else
                AnimateFlyout(tiles, cursor, clickFlash, elapsed)
            end
        end)
    end

    card:SetScript("OnClick", function() onSelect(mode.value) end)
    return card
end

-- 创建三种按钮栏展示方式的动画示意；示意只使用普通纹理，不创建安全按钮。
---@param parent Frame 父容器
---@param currentMode string|nil 当前展示方式
---@param onSelect fun(value: string) 点击卡片后的回调
---@return Frame
function DMP:Create(parent, currentMode, onSelect)
    local group = CreateFrame("Frame", nil, parent)
    local width = math_max(100, (parent:GetWidth() - 52) / 3)
    group:SetSize(width * 3 + 16, CARD_HEIGHT + 4)
    local modes = {
        {value = MODE.NORMAL, label = L["Normal Display"]},
        {value = MODE.HOVER, label = L["Hover Display"]},
        {value = MODE.FLYOUT, label = L["Flyout Display"]},
    }
    for index, mode in ipairs(modes) do
        CreateCard(group, index, width, mode, (currentMode or MODE.NORMAL) == mode.value, onSelect)
    end
    return group
end
