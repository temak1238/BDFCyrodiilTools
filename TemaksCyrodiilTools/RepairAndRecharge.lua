-- Module: repairs gear at merchants and recharges weapons with soul gems.
local TCT = TemaksCyrodiilTools

local NAME = TCT.name .. "_RepairAndRecharge"
local TITLE = "Repair and Recharge"
local RETRY_DELAY = 1500        -- second repair attempt, after Auto Sell Junk has earned gold
local PENDING_MS = 3000         -- wait for the server before charging the same weapon again
local WEAPON_SLOTS = { EQUIP_SLOT_MAIN_HAND, EQUIP_SLOT_OFF_HAND, EQUIP_SLOT_BACKUP_MAIN, EQUIP_SLOT_BACKUP_OFF }

local DEFAULTS = {
    enabled = false,            -- spends gold and soul gems, so it is opt-in
    repair = true,
    recharge = true,
    rechargeInCombat = false,   -- ZOS does not want addons to automate parts of combat
    rechargePercent = 10,
    useCrownGems = false,
}

local sv
local chargedAt = {}            -- time of the last charge request per weapon slot
local toldNoGems = false

local function Print(text, ...)
    d("|cE6B34D[" .. TITLE .. "]|r " .. string.format(text, ...))
end

-- ---------------------------------------------------------------------------
-- Repair
-- ---------------------------------------------------------------------------

local function TryRepair(isRetry)
    if GetInteractionType() ~= INTERACTION_VENDOR or not CanStoreRepair() then return end
    local cost = GetRepairAllCost()
    if cost <= 0 then return end
    if cost <= GetCurrencyAmount(CURT_MONEY, CURRENCY_LOCATION_CHARACTER) then
        RepairAll()
        Print("Repaired everything for %d gold.", cost)
    elseif isRetry then
        Print("Not enough gold to repair, %d needed.", cost)
    else
        zo_callLater(function() TryRepair(true) end, RETRY_DELAY)
    end
end

local function OnOpenStore()
    if sv.enabled and sv.repair then TryRepair(false) end
end

-- ---------------------------------------------------------------------------
-- Recharge
-- ---------------------------------------------------------------------------

local function FindSoulGem(weaponSlot)
    local crownGem
    for slot = 0, GetBagSize(BAG_BACKPACK) - 1 do
        if IsItemSoulGem(SOUL_GEM_TYPE_FILLED, BAG_BACKPACK, slot)
            and GetAmountSoulGemWouldChargeItem(BAG_WORN, weaponSlot, BAG_BACKPACK, slot) > 0 then
            if not IsItemFromCrownStore(BAG_BACKPACK, slot) and not IsItemFromCrownCrate(BAG_BACKPACK, slot) then
                return slot
            end
            crownGem = crownGem or slot
        end
    end
    return sv.useCrownGems and crownGem or nil
end

local function CheckWeapons()
    if not sv.enabled or not sv.recharge or IsUnitDeadOrReincarnating("player") then return end
    if IsUnitInCombat("player") and not sv.rechargeInCombat then return end  -- checked again when combat ends
    local now = GetGameTimeMilliseconds()
    for _, weaponSlot in ipairs(WEAPON_SLOTS) do
        local pending = chargedAt[weaponSlot] and now - chargedAt[weaponSlot] < PENDING_MS
        if not pending and IsItemChargeable(BAG_WORN, weaponSlot) then
            local charges, maxCharges = GetChargeInfoForItem(BAG_WORN, weaponSlot)
            if maxCharges > 0 and charges < maxCharges and charges / maxCharges * 100 <= sv.rechargePercent then
                local gemSlot = FindSoulGem(weaponSlot)
                if gemSlot then
                    chargedAt[weaponSlot] = now
                    toldNoGems = false
                    ChargeItemWithSoulGem(BAG_WORN, weaponSlot, BAG_BACKPACK, gemSlot)
                    Print("Recharged %s.", GetItemLink(BAG_WORN, weaponSlot, LINK_STYLE_BRACKETS))
                elseif not toldNoGems then
                    toldNoGems = true
                    Print("No filled soul gem left to recharge your weapon.")
                end
            end
        end
    end
end

-- ---------------------------------------------------------------------------
-- Settings
-- ---------------------------------------------------------------------------

local function Checkbox(key, name, tooltip)
    return {
        type = "checkbox",
        name = name,
        tooltip = tooltip,
        getFunc = function() return sv[key] end,
        setFunc = function(value)
            sv[key] = value
            CheckWeapons()
        end,
        disabled = key ~= "enabled" and function()
            return not sv.enabled or ((key == "useCrownGems" or key == "rechargeInCombat") and not sv.recharge)
        end or nil,
        default = DEFAULTS[key],
    }
end

local function GetSubmenu()
    return {
        type = "submenu",
        name = TITLE,
        tooltip = "Repairs your gear at merchants and recharges your weapons with soul gems.",
        controls = {
            Checkbox("enabled", "Enabled", "Turns " .. TITLE .. " on or off."),
            Checkbox("repair", "Repair at merchants", "Repairs everything you wear and carry for gold as soon as a merchant window opens."),
            Checkbox("recharge", "Recharge weapons", "Uses a filled soul gem when the enchantment of an equipped weapon runs low."),
            Checkbox("rechargeInCombat", "Also recharge in combat", "Off: weapons are recharged as soon as combat ends."),
            {
                type = "slider",
                name = "Recharge at or below (%)",
                tooltip = "Remaining charge at which a weapon is recharged.",
                min = 0,
                max = 50,
                step = 1,
                getFunc = function() return sv.rechargePercent end,
                setFunc = function(value) sv.rechargePercent = value end,
                disabled = function() return not sv.enabled or not sv.recharge end,
                default = DEFAULTS.rechargePercent,
            },
            Checkbox("useCrownGems", "Use crown soul gems", "Also uses crown soul gems when no normal ones are left."),
        },
    }
end

local function Initialize()
    sv = ZO_SavedVars:NewAccountWide(TCT.savedVars, 1, "RepairAndRecharge", DEFAULTS)
    EVENT_MANAGER:RegisterForEvent(NAME, EVENT_OPEN_STORE, OnOpenStore)
    EVENT_MANAGER:RegisterForEvent(NAME, EVENT_INVENTORY_SINGLE_SLOT_UPDATE, CheckWeapons)
    EVENT_MANAGER:AddFilterForEvent(NAME, EVENT_INVENTORY_SINGLE_SLOT_UPDATE,
        REGISTER_FILTER_BAG_ID, BAG_WORN,
        REGISTER_FILTER_INVENTORY_UPDATE_REASON, INVENTORY_UPDATE_REASON_ITEM_CHARGE)
    EVENT_MANAGER:RegisterForEvent(NAME, EVENT_ACTIVE_WEAPON_PAIR_CHANGED, CheckWeapons)
    EVENT_MANAGER:RegisterForEvent(NAME, EVENT_PLAYER_COMBAT_STATE, CheckWeapons)
    EVENT_MANAGER:RegisterForEvent(NAME, EVENT_PLAYER_ACTIVATED, CheckWeapons)
end

TCT.RegisterModule({ Initialize = Initialize, GetSubmenu = GetSubmenu })
