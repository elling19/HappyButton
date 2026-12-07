local addonName, _ = ... ---@type string, table
local addon = LibStub('AceAddon-3.0'):GetAddon(addonName)

---@class Client: AceModule
local Client = addon:NewModule("Client")

Client.Version = select(4, GetBuildInfo())

-- 服务器类型
Client.FLAVOR = {
    RETAIL = "retail",
    FOREVER = "forever",
    CLASSIC = "classic",
    TBC = "tbc",
    WOTLK = "wotlk",
    CATA = "cata",
    MOP_CLASSIC = "mop-classic",
}

-- 优先读取各发行包写入的 TOC 元数据，开发环境缺失时再按 Interface 版本兜底。
function Client:GetFlavor()
    if self.Flavor then return self.Flavor end
    local flavor
    if C_AddOns and C_AddOns.GetAddOnMetadata then
        flavor = C_AddOns.GetAddOnMetadata(addonName, "X-HappyButton-Flavor")
    elseif GetAddOnMetadata then
        flavor = GetAddOnMetadata(addonName, "X-HappyButton-Flavor")
    end
    if flavor == nil or flavor == "" then
        if self:IsCamelot() then
            flavor = self.FLAVOR.FOREVER
        elseif self.Version >= 120000 then
            flavor = self.FLAVOR.RETAIL
        elseif self.Version >= 50000 and self.Version < 60000 then
            flavor = self.FLAVOR.MOP_CLASSIC
        elseif self.Version >= 40000 and self.Version < 50000 then
            flavor = self.FLAVOR.CATA
        elseif self.Version >= 30000 and self.Version < 40000 then
            flavor = self.FLAVOR.WOTLK
        elseif self.Version >= 20000 and self.Version < 30000 then
            flavor = self.FLAVOR.TBC
        elseif self.Version < 20000 then
            flavor = self.FLAVOR.CLASSIC
        end
    end
    self.Flavor = flavor
    return flavor
end

---@param supportedFlavors table<string, boolean> | nil
---@return boolean
function Client:IsFlavorSupported(supportedFlavors)
    return supportedFlavors == nil or supportedFlavors[self:GetFlavor()] == true
end

function Client:IsRetail()
    return Client.Version >= 120000
end

function Client:IsCamelot()
    -- 无限服运行在现代引擎上，优先使用官方项目常量识别 Camelot；版本区间仅兼容早期客户端。
    if WOW_PROJECT_CAMELOT ~= nil then
        return WOW_PROJECT_ID == WOW_PROJECT_CAMELOT
    end
    return Client.Version >= 16000 and Client.Version < 20000
end

function Client:IsSecret()
    return Client.Version >= 120000
end

function Client:IsWlk()
    return Client.Version > 30000 and Client.Version < 40000
end

function Client:IsEra()
    return Client.Version < 20000
end
