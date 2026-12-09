local modules = {
    CONST = {
        ELEMENT_TYPE = { ITEM = 1, BAR = 4 },
        GROWTH = { RIGHTBOTTOM = 1 },
        ATTACH_FRAME = { UIParent = 1 },
        ANCHOR_POS = { CENTER = 1 },
    },
    Utils = { String = { GenerateID = function() return "test-id" end } },
    Item = {},
    Trigger = {},
}
local addon = {}
function addon:GetModule(name) return assert(modules[name], name) end
function addon:NewModule(name)
    modules[name] = {}
    return modules[name]
end
function LibStub()
    return { GetAddon = function() return addon end }
end

assert(loadfile("Src\\Element\\Element.lua"))("HappyButton", addon)

local E = modules.Element
local newBar = E:New("New bar", modules.CONST.ELEMENT_TYPE.BAR)
assert(newBar.displayRule.unlearned == "gray", "new button bars should gray out unowned items")
assert(newBar.displayRule.unusable == "gray", "new button bars should gray out unusable items")

local newItem = E:New(nil, modules.CONST.ELEMENT_TYPE.ITEM)
assert(next(newItem.displayRule) == nil, "non-bar elements should retain empty display rules")
