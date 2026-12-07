local _, WDT = ...

local Scanner = CreateFrame("Frame")
WDT.modules.ItemScanner = Scanner
WDT.ItemScanner = Scanner

local ticker
local pending = {}

local function GetDatabase()
    return WowDevToolsDB.scandb.item
end

local function GetSettings()
    return WowDevToolsDB.settings.item
end

-- 初始化物品扫描分库；每次登录强制停止，防止开发扫描自动运行。
function Scanner:Initialize()
    local database = GetDatabase()
    database.meta = database.meta or {}
    database.meta.flavor = "forever"
    database.meta.locale = GetLocale()
    database.meta.version, database.meta.build = GetBuildInfo()
    database.meta.interface = select(4, GetBuildInfo())
    database.items = database.items or {}
    database.failedItems = database.failedItems or {}
    database.scan = database.scan or {}
    database.scan.running = false
    database.scan.cursor = tonumber(database.scan.cursor) or 1
    database.scan.maxItemID = tonumber(database.scan.maxItemID) or GetSettings().maxItemID
    database.scan.scanned = tonumber(database.scan.scanned) or 0
    database.scan.consumables = tonumber(database.scan.consumables) or 0
    database.scan.pending = 0
    self:RebuildFailureCounts()
    self:RegisterEvent("ITEM_DATA_LOAD_RESULT")
    self:RegisterEvent("GET_ITEM_INFO_RECEIVED")
end

function Scanner:RebuildFailureCounts()
    local database = GetDatabase()
    database.scan.failureCounts = {server_rejected = 0, missing_info = 0, timeout = 0}
    for _, failure in pairs(database.failedItems) do
        if database.scan.failureCounts[failure.reason] ~= nil then
            database.scan.failureCounts[failure.reason] = database.scan.failureCounts[failure.reason] + 1
        end
    end
end

-- 保存稳定的错误代码，避免把超时误判为物品不存在。
function Scanner:MarkFailure(itemID, reason, source)
    local database = GetDatabase()
    local old = database.failedItems[itemID]
    if old and database.scan.failureCounts[old.reason] then
        database.scan.failureCounts[old.reason] = math.max(0, database.scan.failureCounts[old.reason] - 1)
    end
    database.failedItems[itemID] = {
        id = itemID,
        reason = reason,
        source = source,
        recordedAt = date("!%Y-%m-%dT%H:%M:%SZ"),
    }
    database.scan.failureCounts[reason] = database.scan.failureCounts[reason] + 1
end

function Scanner:ClearFailure(itemID)
    local database = GetDatabase()
    local old = database.failedItems[itemID]
    if not old then return end
    if database.scan.failureCounts[old.reason] then
        database.scan.failureCounts[old.reason] = math.max(0, database.scan.failureCounts[old.reason] - 1)
    end
    database.failedItems[itemID] = nil
end

-- 将暴雪 TooltipData 转换成 SavedVariables 可安全保存的纯 Lua 表。
function Scanner:ReadTooltip(itemID)
    if not C_TooltipInfo or not C_TooltipInfo.GetItemByID then return nil end
    local tooltip = C_TooltipInfo.GetItemByID(itemID)
    if not tooltip or not tooltip.lines then return nil end
    local lines = {}
    for _, line in ipairs(tooltip.lines) do
        if line.leftText or line.rightText then
            lines[#lines + 1] = {type = line.type, leftText = line.leftText, rightText = line.rightText}
        end
    end
    return lines
end

-- 保存一个完整消耗品记录；数字分类用于跨语言过滤，文本用于后续细分类。
function Scanner:StoreItem(itemID)
    local name, link, quality, itemLevel, minLevel, itemType, itemSubType, stackCount,
        equipLoc, icon, sellPrice, classID, subclassID, bindType, expansionID, setID,
        isCraftingReagent, description = C_Item.GetItemInfo(itemID)
    if not name then return false end
    if classID ~= Enum.ItemClass.Consumable then return true end

    local database = GetDatabase()
    if database.items[itemID] == nil then database.scan.consumables = database.scan.consumables + 1 end
    database.items[itemID] = {
        id = itemID, name = name, link = link, quality = quality, itemLevel = itemLevel,
        minLevel = minLevel, itemType = itemType, itemSubType = itemSubType,
        stackCount = stackCount, equipLoc = equipLoc, icon = icon, sellPrice = sellPrice,
        classID = classID, subclassID = subclassID, bindType = bindType,
        expansionID = expansionID, setID = setID, isCraftingReagent = isCraftingReagent,
        description = description, tooltip = self:ReadTooltip(itemID),
    }
    self:ClearFailure(itemID)
    return true
end

function Scanner:ScanItemID(itemID)
    local resolvedID, _, _, _, _, classID = C_Item.GetItemInfoInstant(itemID)
    if not resolvedID or classID ~= Enum.ItemClass.Consumable then return end
    if self:StoreItem(itemID) then return end
    if pending[itemID] then return end
    pending[itemID] = GetTime()
    GetDatabase().scan.pending = GetDatabase().scan.pending + 1
    C_Item.RequestLoadItemDataByID(itemID)
end

function Scanner:StopTicker()
    if ticker then ticker:Cancel(); ticker = nil end
end

function Scanner:ExpirePending()
    local now, timeout = GetTime(), GetSettings().requestTimeout
    for itemID, requestedAt in pairs(pending) do
        if now - requestedAt >= timeout then
            pending[itemID] = nil
            GetDatabase().scan.pending = math.max(0, GetDatabase().scan.pending - 1)
            self:MarkFailure(itemID, "timeout", "request_timeout")
        end
    end
end

function Scanner:CompleteIfReady()
    local scan = GetDatabase().scan
    if scan.cursor <= scan.maxItemID or next(pending) ~= nil then return false end
    scan.running = false
    scan.completed = true
    scan.completedAt = date("!%Y-%m-%dT%H:%M:%SZ")
    self:StopTicker()
    WDT:Print("物品扫描完成；执行 /reload 将结果写入 WowDevTools.lua。")
    if WDT.UI then WDT.UI:Refresh(true) end
    return true
end

function Scanner:ProcessBatch()
    local scan, settings = GetDatabase().scan, GetSettings()
    if not scan.running or InCombatLockdown() then return end
    local lastID = math.min(scan.maxItemID, scan.cursor + settings.idsPerTick - 1)
    for itemID = scan.cursor, lastID do self:ScanItemID(itemID) end
    scan.scanned = scan.scanned + math.max(0, lastID - scan.cursor + 1)
    scan.cursor = lastID + 1
    self:ExpirePending()
    self:CompleteIfReady()
    if WDT.UI then WDT.UI:Refresh() end
end

function Scanner:Start(maxItemID)
    if InCombatLockdown() then WDT:Print("战斗中不启动扫描。"); return end
    local scan, settings = GetDatabase().scan, GetSettings()
    if maxItemID then settings.maxItemID = math.max(1, math.floor(maxItemID)) end
    scan.maxItemID = settings.maxItemID
    scan.running = true
    scan.completed = false
    scan.startedAt = scan.startedAt or date("!%Y-%m-%dT%H:%M:%SZ")
    if not ticker then
        ticker = C_Timer.NewTicker(settings.tickInterval, function() self:ProcessBatch() end)
    end
    WDT:Print(string.format("开始扫描物品 ID %d-%d。", scan.cursor, scan.maxItemID))
    if WDT.UI then WDT.UI:Refresh(true) end
end

function Scanner:Pause()
    GetDatabase().scan.running = false
    self:StopTicker()
    if WDT.UI then WDT.UI:Refresh(true) end
end

function Scanner:Reset()
    self:StopTicker()
    wipe(pending)
    local database = GetDatabase()
    database.items, database.failedItems = {}, {}
    database.scan = {
        running = false, cursor = 1, maxItemID = GetSettings().maxItemID,
        scanned = 0, consumables = 0, pending = 0, completed = false,
        failureCounts = {server_rejected = 0, missing_info = 0, timeout = 0},
    }
    if WDT.UI then WDT.UI:Refresh(true) end
end

function Scanner:Rescan(maxItemID)
    self:Reset()
    self:Start(maxItemID)
end

function Scanner:GetSnapshot()
    return GetDatabase().scan
end

Scanner:SetScript("OnEvent", function(self, event, itemID, success)
    itemID = tonumber(itemID)
    if not itemID or not pending[itemID] then return end
    pending[itemID] = nil
    GetDatabase().scan.pending = math.max(0, GetDatabase().scan.pending - 1)
    if success == false then
        self:MarkFailure(itemID, "server_rejected", event)
    elseif not self:StoreItem(itemID) then
        self:MarkFailure(itemID, "missing_info", event)
    end
    self:CompleteIfReady()
end)
