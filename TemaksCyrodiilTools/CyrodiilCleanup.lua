-- Module: empties Cyrodiil reward mails, opens the containers, marks gear and known scripts as junk.
local TCT = TemaksCyrodiilTools

local NAME = TCT.name .. "_Cleanup"
local TICK_MS = 300          -- one server request per tick at most
local MIN_FREE_SLOTS = 4     -- a container can hold gear + geode + script + spare
local MAIL_TIMEOUT = 5000
local OPEN_TIMEOUT = 6000
local BLOCKED_TIMEOUT = 60000
local MAX_TRIES = 3
local ACTION_NAME = "Cyrodiil Cleanup"
local REWARD_NAME = "rewards for the worthy"
local CAMPAIGN_SUBJECTS = {  -- monthly end-of-campaign mails
    ["for the covenant!"] = true,
    ["for the dominion!"] = true,
    ["for the pact!"] = true,
}
local CACHE_NAMES = {        -- container inside the campaign mails
    ["champions cache"] = true,
    ["champion's cache"] = true,
}
local VETERANCY_REWARD_NAME = "veterancy rewards for the worthy"
local CRAFTING_POUCH_NAME = "veterancy crafting pouch"
local PARCEL_PATTERN = "^waxed .+ parcel$"  -- crafting parcels found inside other containers
local SLOTS_NEEDED = {       -- default is 1
    cache = 5,               -- five set pieces
    parcel = 5,              -- contents unknown, stay on the safe side
    veterancy = 5,
}
local RUCKSACK_NAMES = {     -- Cyrodiil quest rewards
    ["battlemaster's rucksack"] = true,
    ["bounty hunter's rucksack"] = true,
    ["gladiator's rucksack"] = true,
    ["warmaster's rucksack"] = true,
}

local DEFAULTS = {
    enabled = true,
    freeSlots = MIN_FREE_SLOTS,
    campaignMails = true,
    openRucksacks = true,
    markJunk = true,
    junkKnownScripts = false,
    keepUncollected = false,
    keepByPrice = true,
    keepPrice = 5000,
    containerIds = {},
    extraNames = {},
    log = {},
}

local sv
local run                    -- state of the current run, nil when idle
local mailboxOpen = false
local checkedMails = {}      -- mails already read this session that hold no reward container

-- The action keeps its former id, otherwise existing key bindings would be lost.
ZO_CreateStringId("SI_BINDING_NAME_WORTHYMAILOPENER_RUN", ACTION_NAME .. " (start/stop)")

local function Print(text, ...)
    d("|cE6B34D[" .. ACTION_NAME .. "]|r " .. string.format(text, ...))
end

local function Now()
    return GetGameTimeMilliseconds()
end

-- Chat is hidden behind the mail window, so important messages also go on screen.
local function Announce(text, ...)
    Print(text, ...)
    ZO_Alert(UI_ALERT_CATEGORY_ALERT, nil, string.format(text, ...))
end

-- Log of the last run, stored in the saved variables for troubleshooting.
local function Log(text, ...)
    if #sv.log < 300 then
        table.insert(sv.log, Now() .. " " .. string.format(text, ...))
    end
end

local function IsMailOpen()
    return mailboxOpen or MAIL_INTERACTION_FRAGMENT:IsShowing()
end

-- ---------------------------------------------------------------------------
-- Item checks
-- ---------------------------------------------------------------------------

-- Returns "reward", "veterancy", "rucksack", "parcel", "cache" or nil. Known item ids are remembered, which
-- makes the check independent of the client language later on.
local function GetContainerKind(itemLink)
    if itemLink == "" then return nil end
    local itemId = GetItemLinkItemId(itemLink)
    local known = sv.containerIds[itemId]
    if known then return known == true and "reward" or known end

    -- Names can carry grammar markers such as "^p".
    local name = zo_strlower((GetItemLinkName(itemLink):gsub("%^.*$", "")))
    local kind
    if name == REWARD_NAME or sv.extraNames[name] then
        kind = "reward"
    elseif name == VETERANCY_REWARD_NAME then
        kind = "veterancy"
    elseif RUCKSACK_NAMES[name] then
        kind = "rucksack"
    elseif CACHE_NAMES[name] then
        kind = "cache"
    elseif name == CRAFTING_POUCH_NAME or name:find(PARCEL_PATTERN) then
        kind = "parcel"
    end
    if kind then sv.containerIds[itemId] = kind end
    return kind
end

local function IsRewardContainer(itemLink)
    local kind = GetContainerKind(itemLink)
    return kind == "reward" or kind == "veterancy"
end

local function ShouldOpen(itemLink)
    local kind = GetContainerKind(itemLink)
    return kind == "reward" or kind == "veterancy" or ((kind == "rucksack" or kind == "parcel") and sv.openRucksacks)
        or (kind == "cache" and sv.campaignMails)
end

-- Bag slots needed to empty a container.
local function SlotsNeeded(itemLink)
    return SLOTS_NEEDED[GetContainerKind(itemLink) or ""] or 1
end

-- Lower bound of the "TTC Suggested" range, nil without TTC or without price data.
local function GetSuggestedPrice(itemLink)
    if not TamrielTradeCentrePrice then return nil end
    local ok, info = pcall(TamrielTradeCentrePrice.GetPriceInfo, TamrielTradeCentrePrice, itemLink)
    return ok and info and info.SuggestedPrice or nil
end

-- Jewelry is ITEMTYPE_ARMOR as well. Geodes, recall stones etc. never match.
local function IsGear(itemLink)
    local itemType = GetItemLinkItemType(itemLink)
    return itemType == ITEMTYPE_ARMOR or itemType == ITEMTYPE_WEAPON
end

-- Scribing scripts are learned per character, so this only looks at the current one.
local function IsKnownScript(itemLink)
    return GetItemLinkItemType(itemLink) == ITEMTYPE_CRAFTED_ABILITY_SCRIPT
        and IsCraftedAbilityScriptUnlocked(GetItemLinkItemUseReferenceId(itemLink))
end

local function ShouldJunk(itemLink)
    return (sv.markJunk and IsGear(itemLink)) or (sv.junkKnownScripts and IsKnownScript(itemLink))
end

local function IsUncollected(itemLink)
    return IsItemLinkSetCollectionPiece(itemLink)
        and not IsItemSetCollectionPieceUnlocked(GetItemLinkItemId(itemLink))
end

-- ---------------------------------------------------------------------------
-- Run control
-- ---------------------------------------------------------------------------

local function SetState(state)
    if run.state ~= state then Log("-> %s", state) end
    run.state = state
    run.since = Now()
end

local function Elapsed()
    return Now() - run.since
end

local function Finish(reason)
    if not run then return end
    EVENT_MANAGER:UnregisterForUpdate(NAME)
    if run.openedMailbox and IsMailOpen() then CloseMailbox() end
    local r = run
    run = nil

    Log("end: %s", reason or "ok")
    if reason then Announce("%s", reason) end
    if r.containersOnly then
        Announce("%d containers opened, %d items marked as junk.", r.opened, r.junked)
    else
        Announce("%d mails emptied and deleted, %d containers opened, %d items marked as junk.",
            r.mails, r.opened, r.junked)
    end
    if r.valuable > 0 then
        Announce("%d valuable items kept (TTC %d gold or more, see chat).", r.valuable, sv.keepPrice)
    end
    if r.uncollected > 0 then
        if sv.keepUncollected then
            Print("%d items are missing from your set collection and were not marked.", r.uncollected)
        else
            Print("%d of the items marked as junk are missing from your set collection. Selling them to a merchant adds them once they can no longer be bought back.", r.uncollected)
        end
    end
end

-- ---------------------------------------------------------------------------
-- Phase 1: mailbox
-- ---------------------------------------------------------------------------

local function IsCampaignSubject(subject)
    return CAMPAIGN_SUBJECTS[zo_strlower(subject)] == true
end

local function IsRewardSubject(subject)
    return zo_plainstrfind(zo_strlower(subject), REWARD_NAME)
        or (sv.campaignMails and IsCampaignSubject(subject))
end

-- Remembers the container of a campaign mail, whatever it is called. Geodes stay closed.
local function LearnCampaignContainer(mailId)
    local _, _, subject = GetMailItemInfo(mailId)
    if not IsCampaignSubject(subject) then return end
    for i = 1, (GetMailAttachmentInfo(mailId)) do
        local link = GetAttachedItemLink(mailId, i, LINK_STYLE_DEFAULT)
        local name = zo_strlower(GetItemLinkName(link))
        local itemType = GetItemLinkItemType(link)
        Log("campaign item %s type=%s", name, tostring(itemType))
        if itemType == ITEMTYPE_CONTAINER and not zo_plainstrfind(name, "geode")
            and not GetContainerKind(link) then
            sv.containerIds[GetItemLinkItemId(link)] = "cache"
        end
    end
end

local function CollectMails()
    run.queue = {}
    local others = {}
    local mailId = GetNextMailId(nil)
    while mailId do
        local _, _, subject, _, _, fromSystem, fromCS, returned, numAttachments, money, codAmount, _, _, category = GetMailItemInfo(mailId)
        local isSystem = (fromSystem or category == MAIL_CATEGORY_SYSTEM_MAIL) and category ~= MAIL_CATEGORY_PLAYER_MAIL
        Log("mail subject=%s system=%s category=%s items=%s gold=%s", subject, tostring(fromSystem),
            tostring(category), tostring(numAttachments), tostring(money))
        if isSystem and not fromCS and not returned and codAmount == 0 then
            if IsRewardSubject(subject) then
                table.insert(run.queue, mailId)
            elseif numAttachments > 0 and not checkedMails[zo_getSafeId64Key(mailId)] then
                table.insert(others, mailId)
            end
        end
        mailId = GetNextMailId(mailId)
    end
    -- Other client languages: the subject is unknown, so look at the attachments instead.
    if #run.queue == 0 and GetCVar("language.2") ~= "en" then run.queue = others end
    Log("queue=%d", #run.queue)
end

local function MailHasReward(mailId)
    local _, _, subject = GetMailItemInfo(mailId)
    if IsRewardSubject(subject) then return true end
    for i = 1, (GetMailAttachmentInfo(mailId)) do
        if IsRewardContainer(GetAttachedItemLink(mailId, i, LINK_STYLE_DEFAULT)) then
            return true
        end
    end
    return false
end

local function StartOpening()
    if run.openedMailbox and IsMailOpen() then CloseMailbox() end
    run.openedMailbox = false
    SCENE_MANAGER:ShowBaseScene()  -- leaves the mail window, containers need the HUD
    run.tries = 0
    SetState("next_container")
end

local function CountSlotsNeeded()
    local count = 0
    for slot = 0, GetBagSize(BAG_BACKPACK) - 1 do
        local link = GetItemLink(BAG_BACKPACK, slot, LINK_STYLE_DEFAULT)
        if ShouldOpen(link) then
            count = count + SlotsNeeded(link)
        end
    end
    return count
end

local states = {}

function states.wait_mailbox()
    if IsMailOpen() then
        if Elapsed() < 600 then return end  -- let the headers arrive
        CollectMails()
        SetState("next_mail")
    elseif Elapsed() > MAIL_TIMEOUT then
        Announce("The mailbox cannot be opened right now, continuing with your inventory.")
        StartOpening()
    end
end

function states.next_mail()
    run.mailId = #run.queue > 0 and table.remove(run.queue, 1) or nil
    if not run.mailId then
        StartOpening()
        return
    end
    run.tries = 0
    run.lastRequest = nil
    SetState("read_mail")
end

function states.read_mail()
    local mailId = run.mailId
    if not IsReadMailInfoReady(mailId) then
        if Elapsed() > MAIL_TIMEOUT then
            run.skipped = run.skipped + 1
            SetState("next_mail")
        elseif not run.lastRequest or Now() - run.lastRequest > 1000 then
            run.lastRequest = Now()
            local result = RequestReadMail(mailId)
            Log("RequestReadMail=%s", tostring(result))
        end
        return
    end
    run.lastRequest = nil

    if not MailHasReward(mailId) then
        checkedMails[zo_getSafeId64Key(mailId)] = true
        SetState("next_mail")
        return
    end

    local numAttachments, money = GetMailAttachmentInfo(mailId)
    Log("ready items=%d gold=%d first=%s", numAttachments, money,
        numAttachments > 0 and GetItemLinkName(GetAttachedItemLink(mailId, 1, LINK_STYLE_DEFAULT)) or "-")
    if numAttachments == 0 and money == 0 then
        SetState("take_mail")  -- already empty, only needs deleting
        return
    end
    LearnCampaignContainer(mailId)
    -- Containers need extra slots when opened, so leave room for that.
    local needed = numAttachments
    for i = 1, numAttachments do
        needed = needed + SlotsNeeded(GetAttachedItemLink(mailId, i, LINK_STYLE_DEFAULT))
    end
    if GetNumBagFreeSlots(BAG_BACKPACK) - needed < sv.freeSlots + CountSlotsNeeded() then
        run.bagFull = true
        StartOpening()
        return
    end
    TakeMailAttachments(mailId, false)
    SetState("take_mail")
end

function states.take_mail()
    local numAttachments, money = GetMailAttachmentInfo(run.mailId)
    if numAttachments == 0 and money == 0 then
        -- Only ever delete a mail that is verifiably empty.
        run.removed = false
        DeleteMail(run.mailId)
        SetState("delete_mail")
    elseif Elapsed() > MAIL_TIMEOUT then
        run.skipped = run.skipped + 1
        SetState("next_mail")
    end
end

function states.delete_mail()
    if run.removed then
        run.mails = run.mails + 1
        SetState("next_mail")
    elseif Elapsed() > MAIL_TIMEOUT then
        run.skipped = run.skipped + 1
        SetState("next_mail")
    end
end

-- ---------------------------------------------------------------------------
-- Phase 2: containers
-- ---------------------------------------------------------------------------

local function FindContainer()
    for slot = 0, GetBagSize(BAG_BACKPACK) - 1 do
        if ShouldOpen(GetItemLink(BAG_BACKPACK, slot, LINK_STYLE_DEFAULT))
            and not IsItemPlayerLocked(BAG_BACKPACK, slot) then
            return slot
        end
    end
end

local function IsBlocked()
    return IsUnitInCombat("player") or IsUnitDeadOrReincarnating("player")
        or IsUnitSwimming("player") or IsLooting()
        or not SCENE_MANAGER:IsShowingBaseScene()
end

function states.next_container()
    local slot = FindContainer()
    if not slot then
        SetState("settle")
        return
    end
    local needed = SlotsNeeded(GetItemLink(BAG_BACKPACK, slot, LINK_STYLE_DEFAULT))
    if GetNumBagFreeSlots(BAG_BACKPACK) < math.max(sv.freeSlots, needed) then
        run.bagFull = true
        SetState("settle")
        return
    end
    if IsBlocked() then
        if Elapsed() > BLOCKED_TIMEOUT then
            Finish("Cancelled: containers cannot be opened right now (combat, swimming or an open menu).")
        elseif Elapsed() > 2000 and not run.toldBlocked then
            run.toldBlocked = true
            Announce("Waiting for combat, swimming or open menus to end ...")
        end
        return
    end
    if GetItemCooldownInfo(BAG_BACKPACK, slot) > 0 then return end

    run.toldBlocked = false
    run.lootSeen = false
    run.lootFailed = false
    SetState("open_container")
    if IsProtectedFunction("UseItem") then
        CallSecureProtected("UseItem", BAG_BACKPACK, slot)
    else
        UseItem(BAG_BACKPACK, slot)
    end
end

function states.open_container()
    if run.lootSeen and not IsLooting() then
        run.opened = run.opened + 1
        run.tries = 0
        SetState("next_container")
    elseif run.lootFailed or Elapsed() > OPEN_TIMEOUT then
        if IsLooting() then EndLooting() end
        run.tries = run.tries + 1
        if run.lootFailed or run.tries >= MAX_TRIES then
            Finish("Cancelled: a container could not be opened or emptied.")
        else
            SetState("next_container")
        end
    end
end

-- The last inventory updates can arrive after the loot window has closed.
function states.settle()
    if Elapsed() < 1000 or (next(run.expected) and Elapsed() < 2000) then return end
    if not run.bagFull and FindContainer() then
        SetState("next_container")  -- the last container held another one
        return
    end
    local reason
    if run.bagFull then
        reason = string.format("Reserve of %d free slots reached. Make some room and press the key again.", sv.freeSlots)
    elseif run.skipped > 0 then
        reason = string.format("%d mails were skipped because the server did not respond.", run.skipped)
    end
    Finish(reason)
end

-- ---------------------------------------------------------------------------
-- Events
-- ---------------------------------------------------------------------------

local function OnLootUpdated()
    if not run or run.state ~= "open_container" or run.lootSeen then return end
    local _, targetType = GetLootTargetInfo()
    if targetType ~= INTERACT_TARGET_TYPE_ITEM then return end

    run.lootSeen = true
    -- Remember which items come from our container, so nothing else gets junked.
    for i = 1, GetNumLootItems() do
        local lootId, _, _, _, _, _, _, _, lootType = GetLootItemInfo(i)
        if lootType == LOOT_TYPE_ITEM then
            local link = GetLootItemLink(lootId, LINK_STYLE_DEFAULT)
            if ShouldJunk(link) then
                local itemId = GetItemLinkItemId(link)
                run.expected[itemId] = (run.expected[itemId] or 0) + 1
            end
        end
    end
    LootAll()
end

local function OnLootFailed()
    if run and run.state == "open_container" then run.lootFailed = true end
end

-- Event filters limit this to new items in the backpack.
local function OnSlotUpdate(_, bagId, slot)
    if not run then return end
    local link = GetItemLink(bagId, slot, LINK_STYLE_DEFAULT)
    if link == "" then return end
    local itemId = GetItemLinkItemId(link)
    local count = run.expected[itemId]
    if not count then return end
    run.expected[itemId] = count > 1 and count - 1 or nil

    if not ShouldJunk(link) then return end
    local price = sv.keepByPrice and GetSuggestedPrice(link)
    if price and price >= sv.keepPrice then
        run.valuable = run.valuable + 1
        Print("Kept: %s (TTC Suggested %d)", GetItemLink(bagId, slot, LINK_STYLE_BRACKETS), math.floor(price))
        return
    end
    local uncollected = IsUncollected(link)
    if uncollected then run.uncollected = run.uncollected + 1 end
    if uncollected and sv.keepUncollected then return end
    if CanItemBeMarkedAsJunk(bagId, slot) and not IsItemPlayerLocked(bagId, slot) then
        SetItemIsJunk(bagId, slot, true)
        run.junked = run.junked + 1
    end
end

-- ---------------------------------------------------------------------------
-- Public
-- ---------------------------------------------------------------------------

local function Tick()
    local wasInMailbox = run.state == "next_mail" or run.state == "read_mail"
        or run.state == "take_mail" or run.state == "delete_mail"
    if wasInMailbox and not IsMailOpen() then
        -- User closed the mail window: carry on with what is already in the bag.
        StartOpening()
        return
    end
    states[run.state]()
end

local function Toggle()
    if run then
        Finish("Stopped.")
        return
    end
    if not sv.enabled then
        Announce("%s is turned off in the settings: /tct", ACTION_NAME)
        return
    end
    if IsUnitInCombat("player") or IsUnitDeadOrReincarnating("player") then
        Announce("Not possible in combat or while dead.")
        return
    end
    run = { mails = 0, opened = 0, junked = 0, uncollected = 0, valuable = 0, skipped = 0, tries = 0, expected = {} }
    sv.log = {}
    Log("start flag=%s open=%s free=%d reserve=%d", tostring(mailboxOpen), tostring(IsMailOpen()),
        GetNumBagFreeSlots(BAG_BACKPACK), sv.freeSlots)
    if SCENE_MANAGER:IsShowing("inventory") then
        -- Started from the inventory: leave the mailbox alone, only open containers.
        run.containersOnly = true
        if not FindContainer() then
            Finish("No Cyrodiil containers in your inventory.")
            return
        end
        Announce("Opening Cyrodiil containers ... (press again to stop)")
        StartOpening()
    else
        SetState("wait_mailbox")
        if not IsMailOpen() then
            run.openedMailbox = true
            RequestOpenMailbox()
        end
        Announce("Looking for Cyrodiil reward mails ... (press again to stop)")
    end
    EVENT_MANAGER:RegisterForUpdate(NAME, TICK_MS, Tick)
end

TCT.ToggleCleanup = Toggle  -- used by Bindings.xml

local function OnSlash(args)
    local cmd, rest = zo_strtrim(args or ""):match("^(%S*)%s*(.-)$")
    cmd = zo_strlower(cmd)
    if cmd == "" then
        Toggle()
    elseif cmd == "menu" then
        TCT.OpenSettings()
    elseif cmd == "keep" then
        sv.keepUncollected = not sv.keepUncollected
        Print(sv.keepUncollected
            and "Items missing from your set collection will NOT be marked as junk."
            or "Items missing from your set collection will be marked as junk too.")
    elseif cmd == "name" and rest ~= "" then
        sv.extraNames[zo_strlower(rest)] = true
        checkedMails = {}
        Print("Container name added: %s", rest)
    else
        Print("/cleanup = start/stop, /cleanup menu = settings, /cleanup keep = toggle keeping uncollected set items, /cleanup name <container name> = recognize another container")
    end
end

local function AddKeybindButtons()
    local group = {
        alignment = KEYBIND_STRIP_ALIGN_LEFT,
        {
            name = ACTION_NAME,
            keybind = "WORTHYMAILOPENER_RUN",
            callback = Toggle,
            visible = function() return sv.enabled end,
        },
    }
    local function OnStateChange(_, newState)
        if newState == SCENE_SHOWING then
            KEYBIND_STRIP:AddKeybindButtonGroup(group)
        elseif newState == SCENE_HIDDEN then
            KEYBIND_STRIP:RemoveKeybindButtonGroup(group)
        end
    end
    MAIL_INBOX_SCENE:RegisterCallback("StateChange", OnStateChange)
    SCENE_MANAGER:GetScene("inventory"):RegisterCallback("StateChange", OnStateChange)
end

local function IsOff()
    return not sv.enabled
end

local function IsPriceOff()
    return IsOff() or not (sv.markJunk or sv.junkKnownScripts) or not TamrielTradeCentrePrice
end

local function GetSubmenu()
    local controls = {
        {
            type = "checkbox",
            name = "Enabled",
            tooltip = "Turns " .. ACTION_NAME .. " on or off.",
            getFunc = function() return sv.enabled end,
            setFunc = function(value)
                sv.enabled = value
                if not value then Finish("Stopped.") end  -- does nothing when idle
            end,
            default = DEFAULTS.enabled,
        },
        {
            type = "slider",
            name = "Free inventory slots",
            tooltip = "How many inventory slots to keep free. Below that, no more mails are emptied and no more containers are opened.",
            min = MIN_FREE_SLOTS,
            max = 100,
            step = 1,
            getFunc = function() return sv.freeSlots end,
            setFunc = function(value) sv.freeSlots = value end,
            disabled = IsOff,
            default = DEFAULTS.freeSlots,
        },
        {
            type = "checkbox",
            name = "Include end-of-campaign mails",
            tooltip = "Also empties and deletes the monthly \"For the Covenant!\" / \"For the Dominion!\" / \"For the Pact!\" mails and opens the container inside.",
            getFunc = function() return sv.campaignMails end,
            setFunc = function(value) sv.campaignMails = value end,
            disabled = IsOff,
            default = DEFAULTS.campaignMails,
        },
        {
            type = "checkbox",
            name = "Open Cyrodiil rucksacks and parcels",
            tooltip = "Also opens Battlemaster's, Bounty Hunter's, Gladiator's and Warmaster's Rucksacks, the \"Waxed ... Parcel\" containers and Veterancy Crafting Pouches.",
            getFunc = function() return sv.openRucksacks end,
            setFunc = function(value) sv.openRucksacks = value end,
            disabled = IsOff,
            default = DEFAULTS.openRucksacks,
        },
        {
            type = "checkbox",
            name = "Mark gear as junk",
            tooltip = "Marks the weapons, armor and jewelry from the opened containers as junk.",
            getFunc = function() return sv.markJunk end,
            setFunc = function(value) sv.markJunk = value end,
            disabled = IsOff,
            default = DEFAULTS.markJunk,
        },
        {
            type = "checkbox",
            name = "Mark known scripts as junk",
            tooltip = "Marks scribing scripts from the opened containers as junk if your current character already knows them. Scripts are learned per character, so leave this off if you want to pass them on to your other characters.",
            getFunc = function() return sv.junkKnownScripts end,
            setFunc = function(value) sv.junkKnownScripts = value end,
            disabled = IsOff,
            default = DEFAULTS.junkKnownScripts,
        },
        {
            type = "checkbox",
            name = "Keep valuable items (TTC)",
            tooltip = "Items at or above the TTC price set below are not marked as junk.",
            getFunc = function() return sv.keepByPrice end,
            setFunc = function(value) sv.keepByPrice = value end,
            disabled = IsPriceOff,
            default = DEFAULTS.keepByPrice,
        },
        {
            type = "slider",
            name = "Minimum TTC price to keep",
            tooltip = "Items at or above this TTC price are not marked as junk. The lower value of \"TTC Suggested\" is used. Items without a TTC price are not considered valuable.",
            min = 500,
            max = 100000,
            step = 500,
            getFunc = function() return sv.keepPrice end,
            setFunc = function(value) sv.keepPrice = value end,
            disabled = function() return IsPriceOff() or not sv.keepByPrice end,
            default = DEFAULTS.keepPrice,
        },
        {
            type = "checkbox",
            name = "Keep uncollected set items",
            tooltip = "Gear still missing from your set collection is not marked as junk.",
            getFunc = function() return sv.keepUncollected end,
            setFunc = function(value) sv.keepUncollected = value end,
            disabled = function() return IsOff() or not sv.markJunk end,
            default = DEFAULTS.keepUncollected,
        },
    }
    return {
        type = "submenu",
        name = ACTION_NAME,
        tooltip = "Empties Cyrodiil reward mails, opens the containers and marks the gear as junk.",
        controls = controls,
    }
end

local function Initialize()
    sv = ZO_SavedVars:NewAccountWide(TCT.savedVars, 1, "Cleanup", DEFAULTS)

    EVENT_MANAGER:RegisterForEvent(NAME, EVENT_MAIL_OPEN_MAILBOX, function()
        mailboxOpen = true
        if run and run.state == "wait_mailbox" then run.since = Now() end
    end)
    EVENT_MANAGER:RegisterForEvent(NAME, EVENT_MAIL_CLOSE_MAILBOX, function() mailboxOpen = false end)
    EVENT_MANAGER:RegisterForEvent(NAME, EVENT_MAIL_REMOVED, function(_, mailId)
        if run and run.mailId and AreId64sEqual(run.mailId, mailId) then run.removed = true end
    end)
    EVENT_MANAGER:RegisterForEvent(NAME, EVENT_LOOT_UPDATED, OnLootUpdated)
    EVENT_MANAGER:RegisterForEvent(NAME, EVENT_LOOT_ITEM_FAILED, OnLootFailed)
    EVENT_MANAGER:RegisterForEvent(NAME, EVENT_INVENTORY_SINGLE_SLOT_UPDATE, OnSlotUpdate)
    EVENT_MANAGER:AddFilterForEvent(NAME, EVENT_INVENTORY_SINGLE_SLOT_UPDATE,
        REGISTER_FILTER_BAG_ID, BAG_BACKPACK, REGISTER_FILTER_IS_NEW_ITEM, true)

    SLASH_COMMANDS["/cleanup"] = OnSlash
    AddKeybindButtons()
end

TCT.RegisterModule({ Initialize = Initialize, GetSubmenu = GetSubmenu })
