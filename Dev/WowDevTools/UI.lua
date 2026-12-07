local _, WDT = ...

local UI = {}
WDT.modules.UI = UI
WDT.UI = UI

local function CreateLabel(parent, text, template)
    local label = parent:CreateFontString(nil, "ARTWORK", template or "GameFontNormal")
    label:SetText(text)
    return label
end

local function CreateButton(parent, text, width, onClick)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width or 110, 24)
    button:SetText(text)
    button:SetScript("OnClick", onClick)
    return button
end

-- 使用暴雪原生模板创建开发工具窗口，不依赖 AceGUI 或 HappyButton UI。
function UI:Initialize()
    local frame = CreateFrame("Frame", "WowDevToolsFrame", UIParent, "BasicFrameTemplateWithInset")
    frame:SetSize(620, 480)
    frame:SetPoint("CENTER")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:Hide()
    frame.TitleText:SetText("WowDevTools")
    self.frame = frame

    local title = CreateLabel(frame, "物品数据库扫描", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 20, -40)

    local maxLabel = CreateLabel(frame, "最大物品 ID")
    maxLabel:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -20)
    local maxInput = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    maxInput:SetSize(120, 24)
    maxInput:SetPoint("LEFT", maxLabel, "RIGHT", 14, 0)
    maxInput:SetAutoFocus(false)
    maxInput:SetNumeric(true)
    self.maxInput = maxInput

    local batchLabel = CreateLabel(frame, "每批 ID")
    batchLabel:SetPoint("LEFT", maxInput, "RIGHT", 24, 0)
    local batchInput = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    batchInput:SetSize(70, 24)
    batchInput:SetPoint("LEFT", batchLabel, "RIGHT", 10, 0)
    batchInput:SetAutoFocus(false)
    batchInput:SetNumeric(true)
    self.batchInput = batchInput

    local timeoutLabel = CreateLabel(frame, "超时秒数")
    timeoutLabel:SetPoint("LEFT", batchInput, "RIGHT", 24, 0)
    local timeoutInput = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    timeoutInput:SetSize(70, 24)
    timeoutInput:SetPoint("LEFT", timeoutLabel, "RIGHT", 10, 0)
    timeoutInput:SetAutoFocus(false)
    timeoutInput:SetNumeric(true)
    self.timeoutInput = timeoutInput

    local function ApplyScanSettings()
        local settings = WowDevToolsDB.settings.item
        settings.maxItemID = math.max(1, tonumber(maxInput:GetText()) or settings.maxItemID)
        settings.idsPerTick = math.max(1, tonumber(batchInput:GetText()) or settings.idsPerTick)
        settings.requestTimeout = math.max(1, tonumber(timeoutInput:GetText()) or settings.requestTimeout)
    end

    local start = CreateButton(frame, "开始/继续", 100, function()
        ApplyScanSettings()
        WDT.ItemScanner:Start(tonumber(maxInput:GetText()))
    end)
    start:SetPoint("TOPLEFT", maxLabel, "BOTTOMLEFT", 0, -18)
    local pause = CreateButton(frame, "暂停", 80, function() WDT.ItemScanner:Pause() end)
    pause:SetPoint("LEFT", start, "RIGHT", 8, 0)
    local rescan = CreateButton(frame, "清空并重扫", 110, function()
        ApplyScanSettings()
        WDT.ItemScanner:Rescan(tonumber(maxInput:GetText()))
    end)
    rescan:SetPoint("LEFT", pause, "RIGHT", 8, 0)
    local clear = CreateButton(frame, "仅清空", 80, function()
        StaticPopup_Show("WOWDEVTOOLS_CLEAR_ITEM_SCAN")
    end)
    clear:SetPoint("LEFT", rescan, "RIGHT", 8, 0)

    local status = CreateLabel(frame, "", "GameFontHighlight")
    status:SetPoint("TOPLEFT", start, "BOTTOMLEFT", 0, -18)
    status:SetJustifyH("LEFT")
    status:SetWidth(570)
    self.status = status

    local resultTitle = CreateLabel(frame, "扫描结果", "GameFontNormalLarge")
    resultTitle:SetPoint("TOPLEFT", status, "BOTTOMLEFT", 0, -24)
    local result = CreateLabel(frame, "", "GameFontHighlightSmall")
    result:SetPoint("TOPLEFT", resultTitle, "BOTTOMLEFT", 0, -12)
    result:SetWidth(570)
    result:SetJustifyH("LEFT")
    result:SetJustifyV("TOP")
    self.result = result

    local devTitle = CreateLabel(frame, "常用开发命令", "GameFontNormalLarge")
    devTitle:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 20, 72)
    local reload = CreateButton(frame, "Reload UI", 100, ReloadUI)
    reload:SetPoint("TOPLEFT", devTitle, "BOTTOMLEFT", 0, -10)
    local client = CreateButton(frame, "输出客户端信息", 130, function()
        local version, build, dateText, interface = GetBuildInfo()
        WDT:Print(string.format("版本 %s；Build %s；Interface %s；Locale %s；Realm %s。",
            version, build, interface, GetLocale(), GetRealmName() or ""))
    end)
    client:SetPoint("LEFT", reload, "RIGHT", 8, 0)

    StaticPopupDialogs.WOWDEVTOOLS_CLEAR_ITEM_SCAN = {
        text = "确定清空 WowDevTools 的物品扫描结果和断点吗？",
        button1 = YES,
        button2 = NO,
        OnAccept = function() WDT.ItemScanner:Reset() end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3,
    }

    frame:SetScript("OnShow", function() self:Refresh(true) end)
    self:Refresh(true)
end

function UI:Refresh(force)
    if not self.frame or not WowDevToolsDB then return end
    if not force and (not self.frame:IsShown() or (self.nextRefreshAt or 0) > GetTime()) then return end
    self.nextRefreshAt = GetTime() + 0.25
    local scan = WDT.ItemScanner:GetSnapshot()
    local settings = WowDevToolsDB.settings.item
    if not self.maxInput:HasFocus() then self.maxInput:SetText(tostring(settings.maxItemID)) end
    if not self.batchInput:HasFocus() then self.batchInput:SetText(tostring(settings.idsPerTick)) end
    if not self.timeoutInput:HasFocus() then self.timeoutInput:SetText(tostring(settings.requestTimeout)) end
    self.status:SetText(string.format("状态：%s    进度：%d / %d    等待异步数据：%d",
        scan.running and "扫描中" or "已停止", math.max(0, scan.cursor - 1), scan.maxItemID, scan.pending))
    local failures = scan.failureCounts
    self.result:SetText(string.format(
        "已保存消耗品：%d\n服务器拒绝：%d\n资料缺失：%d\n请求超时：%d\n\n保存位置：WowDevToolsDB.scandb.item\n执行 Reload UI 或正常退出后写入 WowDevTools.lua。",
        scan.consumables, failures.server_rejected, failures.missing_info, failures.timeout))
end

function UI:Toggle()
    if not self.frame then return end
    if self.frame:IsShown() then self.frame:Hide() else self.frame:Show(); self:Refresh(true) end
end
