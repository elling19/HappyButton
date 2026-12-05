local addonName, _ = ...


---@class HappyButton: AceAddon
local addon = LibStub('AceAddon-3.0'):GetAddon(addonName)

local L = LibStub("AceLocale-3.0"):GetLocale(addonName, false)

---@class Result: AceModule
local R = addon:GetModule("Result")

---@class CONST: AceModule
local const = addon:GetModule('CONST')

---@class Item: AceModule
local Item = addon:NewModule("Item")

---@class Api: AceModule
local Api = addon:GetModule("Api")

---@class Client: AceModule
local Client = addon:GetModule("Client")

-- 判断玩家是否拥有/学习某个物品
---@param itemID number
---@param itemType ItemType
---@return boolean
function Item:IsLearned(itemID, itemType)
    if itemID == nil then
        return false
    end
    if itemType == const.ITEM_TYPE.ITEM then
        local bagCount = Api.GetItemCount(itemID, false) -- 检查背包中是否拥有
        if bagCount > 0 then
            return true
        end
    elseif itemType == const.ITEM_TYPE.EQUIPMENT then
        local bagCount = Api.GetItemCount(itemID, false)
        local isEquipped = self:IsEquipped(itemID)
        return bagCount > 0 or isEquipped == true
    elseif itemType == const.ITEM_TYPE.TOY then
        if PlayerHasToy(itemID) then
            return true
        end
    elseif itemType == const.ITEM_TYPE.SPELL then
        if IsSpellKnownOrOverridesKnown(itemID, false) then
            return true
        end
    elseif itemType == const.ITEM_TYPE.MOUNT then
        local name, spellID, icon, isActive, isUsable, sourceType, isFavorite, isFactionSpecific, faction, shouldHideOnChar, isCollected, mountID, isSteadyFlight =
            C_MountJournal.GetMountInfoByID(itemID)
        if isCollected then
            return true
        end
    elseif itemType == const.ITEM_TYPE.PET then
        for petIndex = 1, C_PetJournal.GetNumPets() do
            local _, speciesID, owned, customName, level, favorite, isRevoked, speciesName, icon, petType, companionID, tooltip, description, isWild, canBattle, isTradeable, isUnique, obtainable =
                C_PetJournal.GetPetInfoByIndex(petIndex)
            if speciesID == itemID then
                return true
            end
        end
    end
    return false
end

-- 判断物品是否可用
---@param itemID number
---@param itemType ItemType
---@return boolean
function Item:IsUsable(itemID, itemType)
    if itemID == nil or itemType == nil then
        return false
    end
    if itemType == const.ITEM_TYPE.ITEM or itemType == const.ITEM_TYPE.EQUIPMENT then
        local usable, _ = Api.IsUsableItem(itemID) -- 检查是否可用
        if usable == true then
            return true
        end
    elseif itemType == const.ITEM_TYPE.TOY then
        if C_ToyBox.IsToyUsable(itemID) then
            return true
        end
    elseif itemType == const.ITEM_TYPE.SPELL then
        local isUsable, _ = Api.IsSpellUsable(itemID)
        if isUsable then
            return true
        end
    elseif itemType == const.ITEM_TYPE.MOUNT then
        -- 根据玩家职业、种族判断是否可用
        local name, spellID, icon, isActive, isUsable, sourceType, isFavorite, isFactionSpecific, faction, shouldHideOnChar, isCollected, mountID, isSteadyFlight
        = C_MountJournal.GetMountInfoByID(itemID)
        if not isUsable then
            return false
        end
        -- 室内无法使用坐骑
        if not IsOutdoors() then
            return false
        end
        local creatureDisplayInfoID, description, source, isSelfMount, mountTypeID, uiModelSceneID, animID, spellVisualKitID, disablePlayerMountPreview =
            C_MountJournal.GetMountInfoExtraByID(mountID)
        -- 判断当前位置是否可以使用坐骑
        -- 不是御龙术区域无法使用御龙术
        if Client:IsRetail() then
            if not IsAdvancedFlyableArea() and mountTypeID == const.MOUNT_TYPE_ID.DRAGON then
                return false
            end
        end
        return true
    elseif itemType == const.ITEM_TYPE.PET then
        return true
    end
    return false
end

-- 判断技能/物品是否超出范围（需要有目标）
-- 返回 true 表示超出范围，false 表示在范围内或无范围限制或无目标
---@param itemID number
---@param itemType ItemType
---@return boolean
function Item:IsOutOfRange(itemID, itemType)
    -- 没有目标则不触发超距效果
    if not UnitExists("target") then
        return false
    end
    if itemType == const.ITEM_TYPE.SPELL or itemType == const.ITEM_TYPE.TOY then
        -- C_Spell.IsSpellInRange 返回 true=在范围内，false=超出范围，nil=无范围限制
        local inRange = C_Spell.IsSpellInRange(itemID, "target")
        if inRange == false then
            return true
        end
    elseif itemType == const.ITEM_TYPE.ITEM or itemType == const.ITEM_TYPE.EQUIPMENT then
        -- C_Item.IsItemInRange 返回 true=在范围内，false=超出范围，nil=无范围限制
        local inRange = C_Item.IsItemInRange(itemID, "target")
        if inRange == false then
            return true
        end
    end
    return false
end

-- 确认物品是否已经冷却完毕
---@param cooldownInfo DurationObject | CooldownInfo | nil
---@return boolean
function Item:IsCooldown(cooldownInfo)
    if cooldownInfo == nil then
        return false
    end
    if cooldownInfo.HasSecretValues ~= nil then
        if cooldownInfo:HasSecretValues() then
            return false
        end
        return cooldownInfo:IsZero()
    end
    if cooldownInfo.enable == false or cooldownInfo.isEnabled == false then
        return true
    end
    if cooldownInfo.duration ~= 0 and cooldownInfo.duration > 1.5 then -- 需要判断是否是公共冷却
        return false
    end
    return true
end

-- 判断物品是否被装备
---@param itemId number
---@return boolean
function Item:IsEquipped(itemId)
    -- 检查物品是否已装备
    -- 检查所有装备槽: https://warcraft.wiki.gg/wiki/InventorySlotID
    local isEquipped = false
    for i = 1, 30 do
        local equippedItemID = GetInventoryItemID("player", i)
        if equippedItemID == itemId then
            isEquipped = true
            break
        end
    end
    return isEquipped
end

-- 创建ItemAttr
---@param identifier string | number
---@param itemType number | nil
---@return ItemAttr
function Item:CreateItemAttr(identifier, itemType)
    local item = {} ---@type ItemAttr
    item.type = itemType
    if tonumber(identifier) == nil then
        item.name = tostring(identifier)
    else
        item.id = tonumber(identifier)
    end
    return item
end

-- 补充itemAttr的信息
-- 可以分为两种情况
-- 1. 物品类型为Item，这种情况提供了类型和（名称或者ID）
-- 2. 物品类型为Macro，这种情况只提供了（名称或者ID）
---@param itemAttr ItemAttr
function Item:CompleteItemAttr(itemAttr)
    -- 如果名称和ID都有，则表示不需要补充
    if itemAttr.name ~= nil and itemAttr.id ~= nil then
        return
    end
    if itemAttr.type == const.ITEM_TYPE.SPELL then
        if Client:IsRetail() then
            local spellID = C_Spell.GetSpellIDForSpellIdentifier(itemAttr.name or itemAttr.id or 0)
            if spellID then
                itemAttr.id = spellID
                itemAttr.name = C_Spell.GetSpellName(itemAttr.id)
                itemAttr.icon = select(1, C_Spell.GetSpellTexture(itemAttr.id))
            end
        else
            local spellInfo = Api.GetSpellInfo(itemAttr.name or itemAttr.id or 0)
            if spellInfo then
                itemAttr.id = spellInfo.spellID
                itemAttr.name = spellInfo.name
                itemAttr.icon = spellInfo.iconID
            end
        end
        -- 说明：type(C_ToyBox.GetToyInfo(item.id))返回的是number，和文档定义的不一致，无法通过API获取玩具信息，因此只能使用物品的API来获取
    elseif itemAttr.type == const.ITEM_TYPE.ITEM or itemAttr.type == const.ITEM_TYPE.TOY or itemAttr.type == const.ITEM_TYPE.EQUIPMENT then
        local itemID, _, _, _, icon, _, _ = Api.GetItemInfoInstant(itemAttr.name or itemAttr.id or 0)
        if itemID then
            itemAttr.id = itemID
            itemAttr.icon = icon
            itemAttr.name = C_Item.GetItemNameByID(itemAttr.id)
        else
            local pendingItemID = tonumber(itemAttr.id) or tonumber(itemAttr.name or "")
            if pendingItemID and C_Item and C_Item.RequestLoadItemDataByID then
                C_Item.RequestLoadItemDataByID(pendingItemID)
                if _G.Item and _G.Item.CreateFromItemID then
                    local syncItem = _G.Item:CreateFromItemID(pendingItemID)
                    syncItem:ContinueOnItemLoad(function()
                        local itemID1, _, _, _, icon1, _, _ = Api.GetItemInfoInstant(pendingItemID)
                        if itemID1 then
                            itemAttr.id = itemID1
                            itemAttr.icon = icon1
                            itemAttr.name = C_Item.GetItemNameByID(itemAttr.id)
                        end
                    end)
                end
            end
        end
    elseif itemAttr.type == const.ITEM_TYPE.MOUNT then
        if itemAttr.id == nil then
            for mountDisplayIndex = 1, C_MountJournal.GetNumDisplayedMounts() do
                local name, spellID, icon, isActive, isUsable, sourceType,
                isFavorite, isFactionSpecific, faction, shouldHideOnChar,
                isCollected, mountID, isSteadyFlight =
                    C_MountJournal.GetDisplayedMountInfo(mountDisplayIndex)
                if name == itemAttr.name then
                    itemAttr.id = mountID
                    itemAttr.name = name
                    itemAttr.icon = icon
                    break
                end
            end
        end
        if itemAttr.name == nil then
            local name, spellID, icon, active, isUsable, sourceType, isFavorite,
            isFactionSpecific, faction, shouldHideOnChar, isCollected,
            mountID = C_MountJournal.GetMountInfoByID(itemAttr.id)
            if name then
                itemAttr.id = mountID
                itemAttr.name = name
                itemAttr.icon = icon
            end
        end
    elseif itemAttr.type == const.ITEM_TYPE.PET then
        if itemAttr.id == nil then
            local speciesId, petGUID = C_PetJournal.FindPetIDByName(itemAttr.name)
            if speciesId then itemAttr.id = speciesId end
        end
        if itemAttr.id ~= nil then
            local speciesName, speciesIcon, petType, companionID, tooltipSource,
            tooltipDescription, isWild, canBattle, isTradeable, isUnique,
            obtainable, creatureDisplayID = C_PetJournal.GetPetInfoBySpeciesID(itemAttr.id)
            if speciesName then
                itemAttr.name = speciesName
                itemAttr.icon = speciesIcon
            end
        end
        -- 如果没有提供类型，则依次判断技能、坐骑、物品
    elseif itemAttr.type == nil then
        -- 判断技能
        if Client:IsRetail() then
            local spellID = C_Spell.GetSpellIDForSpellIdentifier(itemAttr.name or itemAttr.id or 0)
            if spellID then
                itemAttr.id = spellID
                itemAttr.name = C_Spell.GetSpellName(itemAttr.id)
                itemAttr.icon = select(1, C_Spell.GetSpellTexture(itemAttr.id))
                itemAttr.type = const.ITEM_TYPE.SPELL
            end
        else
            local spellInfo = Api.GetSpellInfo(itemAttr.name or itemAttr.id or 0)
            if spellInfo then
                itemAttr.id = spellInfo.spellID
                itemAttr.name = spellInfo.name
                itemAttr.icon = spellInfo.iconID
                itemAttr.type = const.ITEM_TYPE.SPELL
            end
        end
        -- 判断坐骑
        if itemAttr.id == nil then
            for mountDisplayIndex = 1, C_MountJournal.GetNumDisplayedMounts() do
                local name, spellID, icon, isActive, isUsable, sourceType,
                isFavorite, isFactionSpecific, faction, shouldHideOnChar,
                isCollected, mountID, isSteadyFlight =
                    C_MountJournal.GetDisplayedMountInfo(mountDisplayIndex)
                if name == itemAttr.name then
                    itemAttr.id = mountID
                    itemAttr.name = name
                    itemAttr.icon = icon
                    itemAttr.type = const.ITEM_TYPE.MOUNT
                    break
                end
            end
        end
        if itemAttr.name == nil then
            local name, spellID, icon, active, isUsable, sourceType, isFavorite,
            isFactionSpecific, faction, shouldHideOnChar, isCollected,
            mountID = C_MountJournal.GetMountInfoByID(itemAttr.id)
            if name then
                itemAttr.id = mountID
                itemAttr.name = name
                itemAttr.icon = icon
                itemAttr.type = const.ITEM_TYPE.MOUNT
            end
        end
        -- 判断物品
        local itemID, _, _, _, icon, classID, _ = Api.GetItemInfoInstant(itemAttr.name or itemAttr.id or 0)
        if itemID then
            itemAttr.id = itemID
            itemAttr.icon = icon
            itemAttr.name = C_Item.GetItemNameByID(itemAttr.id)
            itemAttr.type = const.ITEM_TYPE.ITEM
            if classID == 2 or classID == 4 then
                itemAttr.type = const.ITEM_TYPE.EQUIPMENT
            else
                local toyItemID, _, _, _, _, _ = C_ToyBox.GetToyInfo(itemAttr.id)
                if toyItemID then
                    itemAttr.type = const.ITEM_TYPE.TOY
                end
            end
        else
            local pendingItemID = tonumber(itemAttr.id) or tonumber(itemAttr.name or "")
            if pendingItemID and C_Item and C_Item.RequestLoadItemDataByID then
                C_Item.RequestLoadItemDataByID(pendingItemID)
                if _G.Item and _G.Item.CreateFromItemID then
                    local syncItem = _G.Item:CreateFromItemID(pendingItemID)
                    syncItem:ContinueOnItemLoad(function()
                        local itemID1, _, _, _, icon1, classID1, _ = Api.GetItemInfoInstant(pendingItemID)
                        if itemID1 then
                            itemAttr.id = itemID1
                            itemAttr.icon = icon1
                            itemAttr.name = C_Item.GetItemNameByID(itemAttr.id)
                            itemAttr.type = const.ITEM_TYPE.ITEM
                            if classID1 == 2 or classID1 == 4 then
                                itemAttr.type = const.ITEM_TYPE.EQUIPMENT
                            else
                                local toyItemID, _, _, _, _, _ = C_ToyBox.GetToyInfo(itemAttr.id)
                                if toyItemID then
                                    itemAttr.type = const.ITEM_TYPE.TOY
                                end
                            end
                        end
                    end)
                end
            end
        end
    end
end

-- 获取物品冷却信息
---@param itemAttr ItemAttr
---@return DurationObject | CooldownInfo | nil
function Item:GetCooldown(itemAttr)
    if itemAttr.type == const.ITEM_TYPE.ITEM or itemAttr.type == const.ITEM_TYPE.EQUIPMENT then
        return Api.GetItemCooldown(itemAttr.id)
    elseif itemAttr.type == const.ITEM_TYPE.TOY then
        return Api.GetToyCooldown(itemAttr.id) or Api.GetItemCooldown(itemAttr.id)
    elseif itemAttr.type == const.ITEM_TYPE.SPELL then
        return Api.GetSpellCooldown(itemAttr.id)
    elseif itemAttr.type == const.ITEM_TYPE.PET then
        local _, petGUID = C_PetJournal.FindPetIDByName(itemAttr.name)
        if petGUID then
            local start, duration, isEnabled = C_PetJournal.GetPetCooldownByGUID(petGUID)
            local enabled = isEnabled == 1 or isEnabled == true
            return {
                startTime = start,
                duration = duration,
                enable = enabled,
                isEnabled = enabled,
                modRate = 1,
            }
        end
    end
    return nil
end

-- 中文注释：任务物品及背包中带任务标记的物品统一显示右上角叹号，技能不参与判定。
function Item:UpdateQuestOverlay(button, item)
    local isQuest = false
    if item and item.id and item.type ~= const.ITEM_TYPE.SPELL and item.type ~= const.ITEM_TYPE.MOUNT and item.type ~= const.ITEM_TYPE.PET then
        local _, _, _, _, _, classID = Api.GetItemInfoInstant(item.id)
        isQuest = classID == 12
        -- 中文注释：部分任务道具属于普通物品分类，需要读取背包槽位的任务标记补充识别。
        if not isQuest and C_Container.GetContainerItemQuestInfo then
            for bag = 0, NUM_BAG_SLOTS do
                for slot = 1, C_Container.GetContainerNumSlots(bag) do
                    if C_Container.GetContainerItemID(bag, slot) == item.id then
                        local info = C_Container.GetContainerItemQuestInfo(bag, slot)
                        if info and (info.isQuestItem or info.questID) then isQuest=true; break end
                    end
                end
                if isQuest then break end
            end
        end
    end
    if not button.hbQuestIcon and isQuest then
        button.hbQuestIcon = button:CreateTexture(nil, "OVERLAY", nil, 7)
        button.hbQuestIcon:SetTexture("Interface\\GossipFrame\\AvailableQuestIcon")
        button.hbQuestIcon:SetPoint("TOPRIGHT", button, "TOPRIGHT", -1, -1)
    end
    if button.hbQuestIcon then
        local size = math.max(10, math.min(16, button:GetWidth()*0.4, button:GetHeight()*0.4))
        button.hbQuestIcon:SetSize(size, size)
        button.hbQuestIcon:SetShown(isQuest)
    end
end
