-- Module: sells everything marked as junk when a merchant window opens.
local TCT = TemaksCyrodiilTools

local NAME = TCT.name .. "_AutoSellJunk"
local TITLE = "Auto Sell Junk"
local REPORT_DELAY = 1500       -- time for the server to remove the sold items

local DEFAULTS = {
    enabled = false,            -- selling is opt-in
}

local sv

-- Stolen items can only be sold to a fence, so they do not count.
local function CountJunk()
    local count, value = 0, 0
    for slot = 0, GetBagSize(BAG_BACKPACK) - 1 do
        if IsItemJunk(BAG_BACKPACK, slot) and not IsItemStolen(BAG_BACKPACK, slot) then
            local stack = GetSlotStackSize(BAG_BACKPACK, slot)
            count = count + stack
            value = value + stack * GetItemSellValueWithBonuses(BAG_BACKPACK, slot)
        end
    end
    return count, value
end

local function OnOpenStore()
    local EXCLUDE_STOLEN = true
    if not sv.enabled or GetInteractionType() ~= INTERACTION_VENDOR
        or not HasAnyJunk(BAG_BACKPACK, EXCLUDE_STOLEN) then
        return
    end

    local countBefore, valueBefore = CountJunk()
    SellAllJunk()

    zo_callLater(function()
        local countAfter, valueAfter = CountJunk()
        local sold = countBefore - countAfter
        if sold > 0 then
            d(string.format("|cE6B34D[%s]|r Sold %d junk items for %d gold.", TITLE, sold, valueBefore - valueAfter))
        end
        if countAfter > 0 then
            d(string.format("|cE6B34D[%s]|r %d junk items could not be sold.", TITLE, countAfter))
        end
    end, REPORT_DELAY)
end

local function GetSubmenu()
    return {
        type = "submenu",
        name = TITLE,
        tooltip = "Sells everything marked as junk when you talk to a merchant.",
        controls = {
            {
                type = "checkbox",
                name = "Enabled",
                tooltip = "Sells ALL items marked as junk as soon as a merchant window opens, not only those marked by Cyrodiil Cleanup. Stolen items are not sold.",
                getFunc = function() return sv.enabled end,
                setFunc = function(value) sv.enabled = value end,
                default = DEFAULTS.enabled,
            },
        },
    }
end

local function Initialize()
    sv = ZO_SavedVars:NewAccountWide(TCT.savedVars, 1, "AutoSellJunk", DEFAULTS)
    EVENT_MANAGER:RegisterForEvent(NAME, EVENT_OPEN_STORE, OnOpenStore)
end

TCT.RegisterModule({ Initialize = Initialize, GetSubmenu = GetSubmenu })
