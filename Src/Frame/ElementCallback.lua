local addonName, _ = ... ---@type string, table
local addon = LibStub('AceAddon-3.0'):GetAddon(addonName)

---@class E: AceModule
local E = addon:GetModule("Element")

---@class Client: AceModule
local Client = addon:GetModule("Client")

---@class Item: AceModule
local Item = addon:GetModule("Item")

---@class ItemCache: AceModule
local ItemCache = addon:GetModule("ItemCache")

---@class Utils: AceModule
local U = addon:GetModule('Utils')

local L = LibStub("AceLocale-3.0"):GetLocale(addonName, false)

---@class CONST: AceModule
local const = addon:GetModule('CONST')

---@class Effect: AceModule
local Effect = addon:GetModule("Effect")

---@class Api: AceModule
local Api = addon:GetModule("Api")

---@class Macro: AceModule
local Macro = addon:GetModule("Macro")

---@class ElementCallback: AceModule
local ECB = addon:NewModule("ElementCallback")

---@class CbResult
---@field icon string | number | nil
---@field text string | nil
---@field borderColor RGBAColor | nil
---@field isLearned boolean | nil 是否学习或者拥有
---@field isUsable boolean | nil 是否可以使用
---@field isOutOfRange boolean | nil 物品、装备或玩具是否超出范围
---@field isCooldown boolean | nil 是否冷却中
---@field count number | nil 物品堆叠数量|技能充能次数
---@field item ItemAttr | nil
---@field itemCooldown CooldownInfo | DurationObject | nil
---@field foodAuraState string | nil
---@field foodAuraCooldown CooldownInfo | nil
---@field macro string | nil
---@field effects EffectConfig[] | nil
---@field displayRule DisplayRuleConfig | nil 当前命中物品的展示规则（用于覆盖父级规则）
---@field isHideBtn boolean | nil  是否隐藏按钮
---@field isBuiltinPlaceholder boolean | nil 内置列表无匹配内容时的占位结果
---@field isFoodBuffMissing boolean | nil 食物内置类型当前没有食物增益
---@field leftClickCallback function | nil
local CbResult = {}

local FOOD_BUFF_SPELL_ID = 19705 -- Well Fed 本地化名称
local FOOD_EATING_SPELL_ID = 1127 -- 无限服“进食”光环
local FOOD_BUFF_SPELL_IDS = {
    [1249521] = true, -- 无限服“进食充分”食物增益
    [18192] = true, -- 烤鱿鱼：敏捷增益
    [18194] = true, -- 夜鳞鱼汤：法力回复增益
    [22730] = true, -- Runn Tum Tuber Surprise：智力增益
    [25661] = true, -- Dirge's Chops：耐力增益
    [18125] = true, -- Blessed Sunfruit：力量增益
    [18141] = true, -- Blessed Sunfruit Juice：精神增益
}
local FOOD_BUILTIN_IDS = {
    experienceFood = true,
    buffFood = true,
}
local FOOD_BUFF_WARNING_SECONDS = 30
local foodAuraCache = { expiresAt = 0 }
local foodBuffTimer, foodBuffTimerExpiration

-- 在玩家光环事件到达后强制重读，避免短期缓存吞掉进食或增益状态切换。
function ECB:InvalidateFoodAuraCache()
    foodAuraCache.expiresAt = 0
    if foodBuffTimer then
        foodBuffTimer:Cancel()
        foodBuffTimer, foodBuffTimerExpiration = nil, nil
    end
end

-- 检查光环字段是否可安全读取，避免受限环境下比较秘密值。
local function IsReadableAuraValue(value)
    return not (issecretvalue and issecretvalue(value))
end

-- 按客户端本地化的 Well Fed 名称及进食光环 Spell ID 读取玩家当前食物状态。
local function ReadFoodAuraState()
    if InCombatLockdown() then
        return foodAuraCache.state, foodAuraCache.aura
    end
    local now = GetTime()
    if now < foodAuraCache.expiresAt then
        return foodAuraCache.state, foodAuraCache.aura
    end

    local spellInfo = Api.GetSpellInfo(FOOD_BUFF_SPELL_ID)
    local foodBuffName = spellInfo and spellInfo.name

    local eatingAura
    local hasUnreadableName = false
    for index = 1, 80 do
        local aura
        if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
            local success
            success, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", index, "HELPFUL")
            if not success then
                foodAuraCache.state, foodAuraCache.aura = nil, nil
                foodAuraCache.expiresAt = now + 0.1
                return nil
            end
        elseif C_UnitAuras and C_UnitAuras.GetBuffDataByIndex then
            local success
            success, aura = pcall(C_UnitAuras.GetBuffDataByIndex, "player", index)
            if not success then
                foodAuraCache.state, foodAuraCache.aura = nil, nil
                foodAuraCache.expiresAt = now + 0.1
                return nil
            end
        elseif UnitBuff then
            local success, name, icon, _, _, duration, expirationTime, _, _, _, spellId =
                pcall(UnitBuff, "player", index)
            if not success then
                foodAuraCache.state, foodAuraCache.aura = nil, nil
                foodAuraCache.expiresAt = now + 0.1
                return nil
            end
            if not name then break end
            aura = {
                name = name,
                icon = icon,
                duration = duration,
                expirationTime = expirationTime,
                spellId = spellId,
            }
        else
            foodAuraCache.state, foodAuraCache.aura = nil, nil
            foodAuraCache.expiresAt = now + 0.1
            return nil
        end

        if not aura then break end
        if not IsReadableAuraValue(aura) then
            hasUnreadableName = true
            break
        end
        local name, spellId = aura.name, aura.spellId
        if not IsReadableAuraValue(name) or name == nil then
            hasUnreadableName = true
        elseif foodBuffName and name == foodBuffName then
            foodAuraCache.state, foodAuraCache.aura = "buff", aura
            foodAuraCache.expiresAt = now + 0.1
            return "buff", aura
        end
        if IsReadableAuraValue(spellId) and FOOD_BUFF_SPELL_IDS[spellId] then
            foodAuraCache.state, foodAuraCache.aura = "buff", aura
            foodAuraCache.expiresAt = now + 0.1
            return "buff", aura
        end
        if IsReadableAuraValue(spellId) and spellId == FOOD_EATING_SPELL_ID then
            eatingAura = aura
        end
    end

    local state, aura
    if hasUnreadableName then
        state = nil
    elseif eatingAura then
        state, aura = "eating", eatingAura
    else
        state = "missing"
    end
    foodAuraCache.state, foodAuraCache.aura = state, aura
    foodAuraCache.expiresAt = now + 0.1
    return state, aura
end

-- 将食物增益或进食剩余时间转换为按钮冷却层可显示的倒计时。
local function GetFoodAuraCooldown(aura)
    if not aura then return nil end
    local duration, expirationTime = aura.duration, aura.expirationTime
    local now = GetTime()
    if not IsReadableAuraValue(expirationTime) or type(expirationTime) ~= "number"
        or expirationTime <= now then
        return nil
    end
    if not IsReadableAuraValue(duration) or type(duration) ~= "number" or duration <= 0 then
        duration = expirationTime - now
        return {startTime = now, duration = duration, enable = true, isEnabled = true, modRate = 1}
    end
    return {
        startTime = expirationTime - duration,
        duration = duration,
        enable = true,
        isEnabled = true,
        modRate = 1,
    }
end

-- 增益剩余时间不少于 30 秒时隐藏，并在跨过阈值后主动刷新。
local function ShouldHideFoodBuff(aura)
    local expirationTime = aura.expirationTime
    if not IsReadableAuraValue(expirationTime) then return false end
    -- 无到期时间或到期时间为 0 表示永久光环。
    if expirationTime == nil or expirationTime == 0 then return true end
    if type(expirationTime) ~= "number" then return false end
    local remaining = expirationTime - GetTime()
    if remaining < FOOD_BUFF_WARNING_SECONDS then return false end
    if foodBuffTimerExpiration ~= expirationTime then
        if foodBuffTimer then foodBuffTimer:Cancel() end
        foodBuffTimerExpiration = expirationTime
        foodBuffTimer = C_Timer.NewTimer(remaining - FOOD_BUFF_WARNING_SECONDS + 0.01, function()
            foodBuffTimer, foodBuffTimerExpiration = nil, nil
            if not InCombatLockdown() then
                ECB:InvalidateFoodAuraCache()
                addon:GetModule("HbFrame"):UpdateAllEframes("UNIT_AURA", { "player" })
            end
        end)
    end
    return true
end


-- 随机选择callback
-- 函数永远只能返回包含一个CbResult的列表
---@param element ItemGroupConfig
---@param lastCbResults CbResult[] 上一次更新的结果
---@return CbResult[]
function ECB.CallbackOfRandomMode(element, lastCbResults)
    -- 如果上一次结果可用，则继续使用上一次的结果
    if lastCbResults and #lastCbResults then
        local r = lastCbResults[1]
        if r and r.item then
            if Item:IsLearned(r.item.id, r.item.type) and Item:IsUsable(r.item.id, r.item.type) and Item:IsCooldown(Item:GetCooldown(r.item)) then
                return lastCbResults
            end
        end
    end
    local usableItemList = {} ---@type ItemConfig[]
    local cooldownItemList = {} ---@type ItemConfig[]
    for _, ele in ipairs(element.elements) do
        local item = E:ToItem(ele)
        local isLearned = Item:IsLearned(item.extraAttr.id, item.extraAttr.type)
        local isUsable = Item:IsUsable(item.extraAttr.id, item.extraAttr.type)
        local isCooldown = Item:IsCooldown(Item:GetCooldown(item.extraAttr))
        if isLearned and isUsable then
            table.insert(usableItemList, item)
        end
        if isLearned and isUsable and isCooldown then
            table.insert(cooldownItemList, item)
        end
    end
    ---@type CbResult
    local cb
    -- 如果有冷却可用的item，随机选择一个
    if #cooldownItemList > 0 then
        local randomIndex = math.random(1, #cooldownItemList)
        local selectedItem = cooldownItemList[randomIndex]
        cb = ECB:CallbackByItemConfig(selectedItem)
    elseif #usableItemList > 0 then
        -- 没有没有冷却可用，则选择可用
        local randomIndex = math.random(1, #usableItemList)
        local selectedItem = usableItemList[randomIndex]
        cb = ECB:CallbackByItemConfig(selectedItem)
    elseif #element.elements > 0 then
        -- 没有可用的item时随机返回一个
        local randomIndex = math.random(1, #element.elements)
        local selectedItem = E:ToItem(element.elements[randomIndex])
        cb = ECB:CallbackByItemConfig(selectedItem)
    else
        cb = ECB:NilCallback()
    end
    return { cb, }
end

-- 顺序选择callback
-- 函数永远只能返回包含一个CbResult的列表
---@param element ItemGroupConfig
---@param lastCbResults CbResult[] 上一次更新的结果
---@return CbResult[]
function ECB.CallbackOfSeqMode(element, lastCbResults)
    if lastCbResults and #lastCbResults then
        local r = lastCbResults[1]
        if r and r.item then
            if Item:IsLearned(r.item.id, r.item.type) and Item:IsUsable(r.item.id, r.item.type) and Item:IsCooldown(Item:GetCooldown(r.item)) then
                return lastCbResults
            end
        end
    end
    ---@type CbResult
    local cb
    for _, ele in ipairs(element.elements) do
        local item = E:ToItem(ele)
        local isLearned = Item:IsLearned(item.extraAttr.id, item.extraAttr.type)
        local isUsable = Item:IsUsable(item.extraAttr.id, item.extraAttr.type)
        if isLearned and isUsable then
            local isCooldown = Item:IsCooldown(Item:GetCooldown(item.extraAttr))
            if isCooldown then
                cb = ECB:CallbackByItemConfig(item)
                break
            end
        end
    end
    if cb == nil then
        if #element.elements > 0 then
            local randomIndex = math.random(1, #element.elements)
            local selectedItem = E:ToItem(element.elements[randomIndex])
            cb = ECB:CallbackByItemConfig(selectedItem)
        else
            cb = ECB:NilCallback()
        end
    end
    return { cb, }
end

-- 宏callback
-- 函数永远只能返回包含一个CbResult的列表
---@param element MacroConfig
---@param lastCbResults CbResult[] 上一次更新的结果
---@return CbResult[]
function ECB.CallbackOfMacroMode(element, lastCbResults)
    ---@type CbResult
    local cb = {}
    local ast = element.extraAttr.ast
    if element.icon then
        cb.icon = element.icon
    end
    if ast == nil then
        return { cb, }
    end
    if ast.tooltip ~= nil then
        cb.item = ast.tooltip
    end
    if ast.commands ~= nil then
        local macroStrings = {} ---@type string[]
        for _, command in ipairs(ast.commands) do
            local macroCondString = nil ---@type nil | string
            local commandMet = false -- 用来判断每一条宏命令的条件语句是否满足条件，如果有一个条件满足，则整条语句可以执行
            if command.conds then
                if #command.conds == 0 then
                    commandMet = true
                else
                    for _, cond in ipairs(command.conds) do
                        local condString, condMet = Macro:CgCond(cond, true)
                        if condMet == true then
                            commandMet = true
                        end
                        if condString ~= nil then
                            if macroCondString == nil then
                                macroCondString = ""
                            end
                            macroCondString = macroCondString .. "[" .. condString .. "]"
                        end
                    end
                end
            else
                commandMet = true        -- 如果没有宏条件，则默认满足条件
            end
            local macroParamString = nil --- @type nil | string
            if command.param then
                macroParamString = Macro:CgParam(command)
            end
            local macroString = "/" .. command.cmd
            if macroCondString then
                macroString = macroString .. " " .. macroCondString
            end
            if macroParamString then
                macroString = macroString .. " " .. macroParamString
            end
            table.insert(macroStrings, macroString)
            if commandMet == true and command.cmd == "use" and cb.item == nil then
                if command.param.items and #command.param.items > 0 then
                    cb.item = command.param.items[1]
                end
                if command.param.slot then
                    local slotItemID = GetInventoryItemID("player", command.param.slot)
                    if slotItemID then
                        local itemID, _, _, _, icon, _, _ = Api.GetItemInfoInstant(slotItemID)
                        if itemID then
                            local itemAttr = {
                                id = itemID,
                                icon = icon,
                                name = C_Item.GetItemNameByID(itemID),
                                type =
                                    const.ITEM_TYPE.EQUIPMENT
                            } ---@type ItemAttr
                            cb.item = itemAttr
                        end
                    end
                end
            end
        end
        cb.macro = table.concat(macroStrings, "\n")
    end
    return { cb, }
end

-- 获取宏图标
---@param element ElementConfig
---@return ItemAttr | nil
function ECB.UpdateMacroItemInfo(element)
    local macro = E:ToMacro(element)
    local ast = macro.extraAttr.ast
    if ast == nil then
        return nil
    end
    if ast.tooltip ~= nil then
        return ast.tooltip
    end
    if ast.commands ~= nil then
        for _, command in ipairs(ast.commands) do
            if command.cmd == "use" then
                local commandMet = false -- 用来判断每一条宏命令的条件语句是否满足条件，如果有一个条件满足，则整条语句可以执行
                if command.conds then
                    for _, cond in ipairs(command.conds) do
                        local _, condMet = Macro:CgCond(cond, true)
                        if condMet == true then
                            commandMet = true
                        end
                    end
                else
                    commandMet = true -- 如果没有宏条件，则默认满足条件
                end
                if commandMet then
                    if command.param.items and #command.param.items > 0 then
                        return command.param.items[1]
                    end
                    if command.param.slot then
                        local slotItemID = GetInventoryItemID("player", command.param.slot)
                        if slotItemID then
                            local itemID, _, _, _, icon, _, _ = Api.GetItemInfoInstant(slotItemID)
                            if itemID then
                                local itemAttr = {
                                    id = itemID,
                                    icon = icon,
                                    name = C_Item.GetItemNameByID(itemID),
                                    type =
                                        const.ITEM_TYPE.EQUIPMENT
                                } ---@type ItemAttr
                                return itemAttr
                            end
                        end
                    end
                end
            end
        end
    end
    return nil
end

-- 单个展示模式callback
-- 函数永远只能返回包含一个CbResult的列表
---@param element ItemConfig
---@param lastCbResults CbResult[] 上一次更新的结果
---@return CbResult[]
function ECB.CallbackOfSingleMode(element, lastCbResults)
    if #lastCbResults == 0 then
        table.insert(lastCbResults, ECB:CallbackByItemConfig(element))
    end
    return lastCbResults
end

-- 内置类型无背包匹配物品时，默认使用该服务器数据表中的首选物品。
local function GetDefaultBuiltinItemID(definition, itemRanks)
    local flavorDefaults = definition.defaultItemByFlavor
    local defaultItemID = flavorDefaults and flavorDefaults[Client:GetFlavor()]
    if defaultItemID then return defaultItemID end

    local defaultSortID
    for itemID, sortID in pairs(itemRanks) do
        if defaultItemID == nil or const:CompareBuiltinResults(
            {isUsable = true, sortId = sortID, item = {id = itemID}},
            {isUsable = true, sortId = defaultSortID, item = {id = defaultItemID}}
        ) then
            defaultItemID, defaultSortID = itemID, sortID
        end
    end
    return defaultItemID
end

-- 内置列表模式
---@param element BuiltinConfig
---@param lastCbResults CbResult[]
---@return CbResult[]
function ECB.CallbackOfBuiltinMode(element, lastCbResults, event, eventArgs)
    -- 内置列表直接按物品分类扫描背包，不编译或执行用户脚本。
    local builtinId = element.extraAttr and element.extraAttr.builtinId
    if const:IsBuiltinSupported(builtinId) then
        local results, seen = {}, {}
        local definition = const.BuiltinDefinitionsById[builtinId]
        if definition.getResults then
            return definition.getResults(element, lastCbResults, event, eventArgs)
        end
        local foodState, foodAura
        if FOOD_BUILTIN_IDS[builtinId] then
            foodState, foodAura = ReadFoodAuraState()
            local settings = element.extraAttr.settings
            -- 进食、增益即将过期或状态不可读取时显示；战斗中保留现有按钮。
            if (not settings or settings.onlyShowWhenBuffMissing ~= false)
                and foodState == "buff" and not InCombatLockdown() and ShouldHideFoodBuff(foodAura) then
                return results
            end
        end
        local subclass = definition.subclassId
            or (definition.subclassKey and Enum.ItemConsumableSubclass[definition.subclassKey])
        local itemRanks = const:GetBuiltinItemRanks(definition)
        if (definition.subclassId or definition.subclassKey) and subclass == nil then return results end
        for bag = 0, NUM_BAG_SLOTS do
            for slot = 1, C_Container.GetContainerNumSlots(bag) do
                local id = C_Container.GetContainerItemID(bag, slot)
                if id and not seen[id] then
                    local name, _, _, _, _, _, _, _, _, icon, _, classID, subclassID = C_Item.GetItemInfo(id)
                    -- 中文注释：细分类按维护表识别，宽泛分类可用官方物品子分类兜底。
                    local sortId = itemRanks[id]
                    local inMaintainedList = sortId ~= nil
                    local matchesSubclass = classID == Enum.ItemClass.Consumable and subclassID == subclass
                    local matches = inMaintainedList or (definition.includeUnknown == true and matchesSubclass)
                    if matches and name then
                        seen[id] = true
                        local isUsable = true
                        if C_Item and C_Item.IsUsableItem then
                            isUsable = C_Item.IsUsableItem(id) == true
                        elseif IsUsableItem then
                            isUsable = IsUsableItem(id) == true
                        end
                        results[#results + 1] = {icon = icon, text = name, sortId = sortId,
                            isUsable = isUsable,
                            item = {id = id, type = const.ITEM_TYPE.ITEM, name = name, icon = icon}}
                    elseif not name then
                        -- 中文注释：请求未缓存信息，收到物品信息事件后重新生成列表。
                        C_Item.RequestLoadItemDataByID(id)
                    end
                end
            end
        end
        if FOOD_BUILTIN_IDS[builtinId] then
            local aura = foodAura
            for _, result in ipairs(results) do
                if result.item then
                    if foodState == "missing" then
                        result.foodAuraState = foodState
                        result.isFoodBuffMissing = true
                    elseif foodState == "eating" then
                        result.foodAuraState = foodState
                        local icon
                        if IsReadableAuraValue(aura.icon) then icon = aura.icon end
                        if icon == nil then
                            local spellInfo = Api.GetSpellInfo(FOOD_EATING_SPELL_ID)
                            icon = spellInfo and spellInfo.iconID
                        end
                        result.icon = icon
                        result.foodAuraCooldown = GetFoodAuraCooldown(aura)
                    elseif foodState == "buff" then
                        result.foodAuraState = foodState
                        result.foodAuraCooldown = GetFoodAuraCooldown(aura)
                    end
                end
            end
        end
        -- 中文注释：所有内置类型共用统一排序，优先展示当前角色可用的最高档物品。
        table.sort(results, function(a, b) return const:CompareBuiltinResults(a, b) end)
        if #results == 0 then
            local defaultItemID = GetDefaultBuiltinItemID(definition, itemRanks)
            local defaultItemName, defaultItemIcon
            if defaultItemID then
                local itemInfo = {C_Item.GetItemInfo(defaultItemID)}
                defaultItemName, defaultItemIcon = itemInfo[1], itemInfo[10]
                if not defaultItemName then
                    C_Item.RequestLoadItemDataByID(defaultItemID)
                end
                if not defaultItemIcon and C_Item.GetItemIconByID then
                    defaultItemIcon = C_Item.GetItemIconByID(defaultItemID)
                end
            end
            -- 中文注释：默认物品作为真实结果返回，使数量和未拥有状态沿用普通物品判断。
            local fallbackResult = {
                icon = defaultItemIcon or 134400,
                text = defaultItemName or definition.label,
                isBuiltinPlaceholder = true,
            }
            if defaultItemID then
                fallbackResult.item = {
                    id = defaultItemID,
                    type = const.ITEM_TYPE.ITEM,
                    name = defaultItemName or definition.label,
                    icon = defaultItemIcon,
                }
                fallbackResult.count = 0
            else
                fallbackResult.isLearned = false
                fallbackResult.isUsable = false
            end
            if builtinId == "experienceFood" and foodState == "missing" then
                fallbackResult.foodAuraState = foodState
                fallbackResult.isFoodBuffMissing = true
            end
            results[1] = fallbackResult
        end
        return results
    end
    -- 中文注释：未知内置标识不生成按钮，避免错误配置落入任意执行路径。
    return {}
end

---@param element ItemConfig
---@return CbResult
function ECB:CallbackByItemConfig(element)
    local item = E:ToItem(element)
    ---@type CbResult
    local cbResult = {
        icon = item.extraAttr.icon,
        -- 中文注释：运行时名称按当前客户端语言解析，不依赖配置中的名称缓存。
        text = addon:GetModule("Element"):GetDisplayName(item),
        item = item.extraAttr,
        displayRule = item.displayRule,
    }
    return cbResult
end

---@return CbResult
function ECB:NilCallback()
    ---@type CbResult
    return {
        icon = 134400,
        text = "",
        isLearned = false,
        isUsable = false,
        count = 0,
        item = nil,
        macro = nil,
        leftClickCallback = nil
    }
end

-- 更新自身触发器
---@param cbResult CbResult
---@param event EventString
---@param eventArgs any[]
function ECB:UpdateSelfTrigger(cbResult, event, eventArgs)
    if cbResult.item then
        -- 物品、装备
        if const.ITEM_TYPE.ITEM == cbResult.item.type or const.ITEM_TYPE.EQUIPMENT == cbResult.item.type then
            -- 统一先更新数量，避免在“未拥有”分支提前 return 时 count 仍为 nil。
            -- 这样 reload/打开设置/事件刷新看到的数量表现保持一致（无库存时稳定为 0）。
            cbResult.count = Api.GetItemCount(cbResult.item.id, false)
            -- 战斗中隐藏的按钮没有自身更新，脱战时须重查拥有和可用状态以恢复按钮。
            if cbResult.isLearned == nil or U.Table.IsInArray({ "PLAYER_ENTERING_WORLD", "BAG_UPDATE", "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_REGEN_ENABLED" }, event) then
                cbResult.isLearned = Item:IsLearned(cbResult.item.id, cbResult.item.type)
                -- 如果物品没有学会，则默认不会对可用性和冷却进行判断以减少API调用
                if cbResult.isLearned == false then
                    return
                end
            end
            if cbResult.isUsable == nil or U.Table.IsInArray({ "PLAYER_ENTERING_WORLD", "BAG_UPDATE", "BAG_UPDATE_DELAYED", "UNIT_SPELLCAST_SUCCEEDED", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_REGEN_ENABLED" }, event) then
                cbResult.isUsable = Item:IsUsable(cbResult.item.id, cbResult.item.type)
            end
            if cbResult.isOutOfRange == nil or U.Table.IsInArray({ "PLAYER_ENTERING_WORLD", "PLAYER_TARGET_CHANGED", }, event) then
                cbResult.isOutOfRange = Item:IsOutOfRange(cbResult.item.id, cbResult.item.type)
            end
            if cbResult.isCooldown == nil or U.Table.IsInArray({ "PLAYER_ENTERING_WORLD", "BAG_UPDATE", "BAG_UPDATE_DELAYED", "UNIT_SPELLCAST_SUCCEEDED", "PLAYER_EQUIPMENT_CHANGED", "MODIFIER_STATE_CHANGED", "SPELL_UPDATE_COOLDOWN"}, event) then
                cbResult.itemCooldown = Item:GetCooldown(cbResult.item)
                cbResult.isCooldown = Item:IsCooldown(cbResult.itemCooldown)
            end
        end
        -- 技能
        if const.ITEM_TYPE.SPELL == cbResult.item.type then
            -- 宏从物品切换为技能时清除旧的物品超距状态。
            cbResult.isOutOfRange = nil
            if cbResult.isLearned == nil or U.Table.IsInArray({ "PLAYER_ENTERING_WORLD", "SPELLS_CHANGED" }, event) then
                cbResult.isLearned = Item:IsLearned(cbResult.item.id, cbResult.item.type)
                if cbResult.isLearned == false then
                    return
                end
            end
            -- SPELL_UPDATE_USABLE 是统一的技能可用性事件，覆盖移动/引导/战斗/资源等所有变化场景
            if cbResult.isUsable == nil or U.Table.IsInArray({ "PLAYER_ENTERING_WORLD", "UNIT_SPELLCAST_SUCCEEDED", "SPELL_UPDATE_USABLE", "PLAYER_REGEN_ENABLED" }, event) then
                cbResult.isUsable = Item:IsUsable(cbResult.item.id, cbResult.item.type)
            end
            if cbResult.isCooldown == nil or U.Table.IsInArray({ "PLAYER_ENTERING_WORLD", "UNIT_SPELLCAST_SUCCEEDED", "MODIFIER_STATE_CHANGED", "HB_GCD_UPDATE", "SPELL_UPDATE_COOLDOWN" }, event) then
                local newCooldown = Item:GetCooldown(cbResult.item)
                cbResult.itemCooldown = newCooldown
                cbResult.isCooldown = Item:IsCooldown(cbResult.itemCooldown)
            end
            if cbResult.count == nil or U.Table.IsInArray({ "PLAYER_ENTERING_WORLD", "SPELL_UPDATE_CHARGES" }, event) then
                local chargeInfo = Api.GetSpellCharges(cbResult.item.id)
                if chargeInfo then
                    cbResult.count = chargeInfo.currentCharges
                end
            end
        end
        -- 玩具
        if const.ITEM_TYPE.TOY == cbResult.item.type then
            if cbResult.isLearned == nil or U.Table.IsInArray({ "PLAYER_ENTERING_WORLD", "NEW_TOY_ADDED", "TOYS_UPDATED" }, event) then
                cbResult.isLearned = Item:IsLearned(cbResult.item.id, cbResult.item.type)
                if cbResult.isLearned == false then
                    return
                end
            end
            if cbResult.isUsable == nil or U.Table.IsInArray({ "PLAYER_ENTERING_WORLD", "TOYS_UPDATED" }, event) then
                cbResult.isUsable = Item:IsUsable(cbResult.item.id, cbResult.item.type)
            end
            if cbResult.isOutOfRange == nil or U.Table.IsInArray({ "PLAYER_ENTERING_WORLD", "PLAYER_TARGET_CHANGED", }, event) then
                cbResult.isOutOfRange = Item:IsOutOfRange(cbResult.item.id, cbResult.item.type)
            end
            if cbResult.isCooldown == nil or U.Table.IsInArray({ "PLAYER_ENTERING_WORLD", "TOYS_UPDATED", "UNIT_SPELLCAST_SUCCEEDED", "MODIFIER_STATE_CHANGED", "SPELL_UPDATE_COOLDOWN"}, event) then
                local newCooldown = Item:GetCooldown(cbResult.item)
                cbResult.itemCooldown = newCooldown
                cbResult.isCooldown = Item:IsCooldown(cbResult.itemCooldown)
            end
            cbResult.count = nil
        end
        -- 坐骑
        if const.ITEM_TYPE.MOUNT == cbResult.item.type then
            if cbResult.isLearned == nil or U.Table.IsInArray({ "PLAYER_ENTERING_WORLD", "NEW_MOUNT_ADDED" }, event) then
                cbResult.isLearned = Item:IsLearned(cbResult.item.id, cbResult.item.type)
                if cbResult.isLearned == false then
                    return
                end
            end
            if cbResult.isUsable == nil or U.Table.IsInArray({ "PLAYER_ENTERING_WORLD", "MOUNT_JOURNAL_USABILITY_CHANGED" }, event) then
                cbResult.isUsable = Item:IsUsable(cbResult.item.id, cbResult.item.type)
            end
            cbResult.count = nil
        end
        -- 宠物
        if const.ITEM_TYPE.PET == cbResult.item.type then
            if cbResult.isLearned == nil or U.Table.IsInArray({ "PLAYER_ENTERING_WORLD", "NEW_PET_ADDED" }, event) then
                cbResult.isLearned = Item:IsLearned(cbResult.item.id, cbResult.item.type)
                if cbResult.isLearned == false then
                    return
                end
            end
            if cbResult.isUsable == nil or U.Table.IsInArray({ "PLAYER_ENTERING_WORLD", "PET_BAR_UPDATE_COOLDOWN" }, event) then
                cbResult.isUsable = Item:IsUsable(cbResult.item.id, cbResult.item.type)
            end
            if cbResult.isCooldown == nil or U.Table.IsInArray({ "PLAYER_ENTERING_WORLD", "UNIT_SPELLCAST_SUCCEEDED", "PET_BAR_UPDATE_COOLDOWN", "MODIFIER_STATE_CHANGED" }, event) then
                cbResult.itemCooldown = Item:GetCooldown(cbResult.item)
                cbResult.isCooldown = Item:IsCooldown(cbResult.itemCooldown)
            end
            cbResult.count = nil
        end
    end
    -- 更新物品边框,物品边框不会改变颜色，只需要第一次的时候更新
    if cbResult.item and cbResult.borderColor == nil then
        if cbResult.item.type == const.ITEM_TYPE.ITEM or cbResult.item.type == const.ITEM_TYPE.TOY or cbResult.item.type == const.ITEM_TYPE.EQUIPMENT then
            local itemName, itemLink, itemQuality, itemLevel, itemMinLevel, itemType, itemSubType, itemStackCount, itemEquipLoc, itemTexture, sellPrice, classID, subclassID, bindType, expansionID, setID, isCraftingReagent =
                Api.GetItemInfo(cbResult.item.id)
            if itemQuality then
                cbResult.borderColor = const.ItemQualityColor[itemQuality]
            end
        elseif cbResult.item.type == const.ITEM_TYPE.MOUNT then
            cbResult.borderColor = const.ItemQualityColor[Enum.ItemQuality.Epic]
        elseif cbResult.item.type == const.ITEM_TYPE.PET then
            cbResult.borderColor = const.ItemQualityColor[Enum.ItemQuality.Rare]
        end
    end
    if cbResult.borderColor == nil then
        cbResult.borderColor = const.DefaultItemColor
    end
end

-- 对cbResult进行触发器处理
---@param eleConfig ElementConfig
---@param cbResult CbResult
---@param rootConfig ElementConfig | nil
---@param event EventString | nil 当前事件，用于在进出战斗边界准确判断战斗状态
function ECB:UseTrigger(eleConfig, cbResult, rootConfig, event)
    local effects = {} ---@type EffectConfig[]
    if cbResult == nil then
        return effects
    end

    -- 子按钮战斗加载条件：仅当按钮栏自身未设置战斗条件时生效，按钮栏已设置则忽略按钮自身设置。
    -- 战斗中无法创建/移除安全按钮，因此用“不可见”表示不加载，而不是移除按钮。
    cbResult.isCombatHidden = nil
    local combatCond = eleConfig.loadCond and eleConfig.loadCond.CombatCond
    if combatCond ~= nil and rootConfig and rootConfig ~= eleConfig
        and rootConfig.type == const.ELEMENT_TYPE.BAR
        and not (rootConfig.loadCond and rootConfig.loadCond.CombatCond ~= nil) then
        local inCombat = event == "PLAYER_REGEN_DISABLED" or (event ~= "PLAYER_REGEN_ENABLED" and InCombatLockdown())
        cbResult.isCombatHidden = (inCombat ~= combatCond)
    end

    local rootRule = {}
    if rootConfig and rootConfig.type == const.ELEMENT_TYPE.BAR then
        rootRule = rootConfig.displayRule or {}
    end
    local parentRule = eleConfig.displayRule or {}
    local inherited = eleConfig.displayRuleInherit or {}
    local itemRule = cbResult.displayRule or {}
    -- 每条规则独立继承；none 显式覆盖上级并保留其他规则的判断。
    local function ResolveRule(key)
        if itemRule ~= parentRule and itemRule[key] ~= nil then return itemRule[key] end
        if not inherited[key] and parentRule[key] ~= nil then return parentRule[key] end
        return rootRule[key]
    end
    local unlearnedRule = ResolveRule("unlearned")
    local unusableRule = ResolveRule("unusable")

    local function AppendDisplayEffect(rule)
        if rule == "hide" then
            table.insert(effects, Effect:NewBtnHideEffect(true))
        elseif rule == "gray" then
            table.insert(effects, Effect:NewBtnDesaturateEffect(true))
        end
    end

    -- 规则优先级：未拥有优先于不可用
    if cbResult.isLearned == false and unlearnedRule ~= nil and unlearnedRule ~= "none" then
        AppendDisplayEffect(unlearnedRule)
    elseif cbResult.isUsable == false and unusableRule ~= nil and unusableRule ~= "none" then
        AppendDisplayEffect(unusableRule)
    end
    -- 超距加红色效果（默认行为，无需配置）
    if cbResult.isOutOfRange == true then
        table.insert(effects, Effect:NewBtnVertexColorEffect(true))
    else
        table.insert(effects, Effect:NewBtnVertexColorEffect(false))
    end
    if cbResult.isFoodBuffMissing then
        table.insert(effects, Effect:NewPixelGlowEffect(true))
    end
    cbResult.effects = effects
    return effects
end
