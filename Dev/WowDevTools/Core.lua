local addonName, WDT = ...

WDT.addonName = addonName
WDT.modules = WDT.modules or {}

-- 输出统一前缀的开发信息。
function WDT:Print(message)
    DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99WowDevTools|r " .. tostring(message))
end

-- 初始化独立数据库；扫描结果统一放在 scandb 下，并按扫描类型继续分层。
function WDT:InitializeDatabase()
    WowDevToolsDB = WowDevToolsDB or {}
    local database = WowDevToolsDB
    database.schemaVersion = 1
    database.settings = database.settings or {}
    database.settings.item = database.settings.item or {}
    database.settings.item.maxItemID = tonumber(database.settings.item.maxItemID) or 300000
    database.settings.item.idsPerTick = tonumber(database.settings.item.idsPerTick) or 100
    database.settings.item.tickInterval = tonumber(database.settings.item.tickInterval) or 0.02
    database.settings.item.requestTimeout = tonumber(database.settings.item.requestTimeout) or 15
    database.scandb = database.scandb or {}
    database.scandb.item = database.scandb.item or {}
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:SetScript("OnEvent", function(_, _, loadedAddonName)
    if loadedAddonName ~= addonName then return end
    WDT:InitializeDatabase()
    -- 固定初始化顺序：扫描器先准备数据库，界面随后读取扫描快照。
    if WDT.ItemScanner and WDT.ItemScanner.Initialize then WDT.ItemScanner:Initialize() end
    if WDT.UI and WDT.UI.Initialize then WDT.UI:Initialize() end
end)

SLASH_WOWDEVTOOLS1 = "/wdt"
SlashCmdList.WOWDEVTOOLS = function(input)
    local command = input:match("^%s*(.-)%s*$"):lower()
    if command == "reload" then
        ReloadUI()
    elseif WDT.UI then
        WDT.UI:Toggle()
    end
end
