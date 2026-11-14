local addonName, _ = ... ---@type string, table
local addon = LibStub('AceAddon-3.0'):GetAddon(addonName)

---@class Client: AceModule
local Client = addon:NewModule("Client")

Client.Version = select(4, GetBuildInfo())

function Client:IsRetail()
    return Client.Version >= 120000
end

function Client:IsCamelot()
    -- Forever 的 Camelot 客户端使用 16000 到 19999 的 Interface 版本。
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
