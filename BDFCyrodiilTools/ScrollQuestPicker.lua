-- Module: discards Elder Scroll quests you do not want right after accepting them,
-- so that you can ask the Grand Warlord again.
local BDF = BDFCyrodiilTools

local NAME = BDF.name .. "_ScrollQuestPicker"
local TITLE = "Scroll Quest Picker"
local ACCEPT_WINDOW = 5000   -- time between accepting a quest and its arrival in the journal
local ABANDON_DELAY = 500    -- let the game finish adding the quest first
local RETRY_DELAY = 2000
local MAX_TRIES = 3
local QUEST_PREFIX = "the elder scroll of "
local NPC_PREFIX = "grand warlord "
local SCROLLS = { "Alma Ruma", "Altadoon", "Chim", "Ghartok", "Mnem", "Ni-Mohk" }

local DEFAULTS = {
    enabled = true,
    skipDialog = true,
    wanted = {},             -- scroll name -> true, nothing is discarded while this is empty
}

local sv
local acceptedAt             -- when a quest offered by an NPC was accepted last
local job                    -- { scroll = name } while a quest is being abandoned
local skipping               -- the quest option was selected by the addon
local autoAccepted           -- the quest was accepted by the addon, dialog may still be open

local function Announce(text, ...)
    local message = string.format(text, ...)
    d("|cE6B34D[" .. TITLE .. "]|r " .. message)
    ZO_Alert(UI_ALERT_CATEGORY_ALERT, nil, message)
end

-- Names can carry grammar markers such as "^n".
local function GetScroll(questName)
    local name = zo_strlower((questName:gsub("%^.*$", "")))
    for _, scroll in ipairs(SCROLLS) do
        if name == QUEST_PREFIX .. zo_strlower(scroll) then return scroll end
    end
end

local function HasSelection()
    for _, scroll in ipairs(SCROLLS) do
        if sv.wanted[scroll] then return true end
    end
    return false
end

-- Journal indices can change, so the quest is looked up again before every step.
local function FindQuest(scroll)
    for index = 1, MAX_JOURNAL_QUESTS do
        if IsValidQuestIndex(index) and GetScroll(GetJournalQuestName(index)) == scroll then
            return index
        end
    end
end

local function HasWantedQuest()
    for _, scroll in ipairs(SCROLLS) do
        if sv.wanted[scroll] and FindQuest(scroll) then return true end
    end
    return false
end

local function Discard(myJob, try)
    if job ~= myJob then return end  -- done, or replaced by a newer one
    local scroll = myJob.scroll
    local index = FindQuest(scroll)
    if not index or not sv.enabled or sv.wanted[scroll] then
        job = nil            -- abandoned by hand or the settings were changed
    elseif try > MAX_TRIES then
        job = nil
        Announce("The quest for the Elder Scroll of %s could not be discarded. Please abandon it in your journal.", scroll)
    else
        AbandonQuest(index)
        zo_callLater(function() Discard(myJob, try + 1) end, RETRY_DELAY)
    end
end

local function OnQuestRemoved(_, _, _, questName)
    if not job or GetScroll(questName) ~= job.scroll then return end
    Announce("Discarded: Elder Scroll of %s. You can ask for another quest now.", job.scroll)
    job = nil
end

-- Only quests that were just accepted from an NPC count. Shared quests and quests
-- that are already in the journal are never touched.
local function OnQuestAdded(_, _, questName)
    local accepted = acceptedAt and GetGameTimeMilliseconds() - acceptedAt <= ACCEPT_WINDOW
    if not accepted then return end
    acceptedAt = nil
    local scroll = GetScroll(questName)
    if not scroll or not sv.enabled or not HasSelection() then return end
    if sv.wanted[scroll] then
        Announce("You got the quest you wanted: Elder Scroll of %s!", scroll)
    else
        local newJob = { scroll = scroll }
        job = newJob
        zo_callLater(function() Discard(newJob, 1) end, ABANDON_DELAY)
    end
end

-- Talking to a Grand Warlord: select the quest option right away.
local function OnChatterBegin(_, optionCount)
    skipping = false
    if autoAccepted then     -- back at the greeting after our own accept
        autoAccepted = false
        EndInteraction(INTERACTION_CONVERSATION)
        return
    end
    if not sv.enabled or not sv.skipDialog or not HasSelection() or HasWantedQuest() then return end
    if zo_strlower(GetUnitName("interact")):sub(1, #NPC_PREFIX) ~= NPC_PREFIX then return end
    for i = 1, optionCount do
        local _, optionType = GetChatterOption(i)
        if optionType == CHATTER_START_NEW_QUEST_BESTOWAL then
            skipping = true
            SelectChatterOption(i)
            return
        end
    end
end

-- Other quests of the Grand Warlord are left to the player.
local function OnQuestOffered()
    if not skipping then return end
    skipping = false
    local dialogue = GetOfferedQuestInfo()
    if zo_plainstrfind(zo_strlower(dialogue), "elder scroll of ") then
        autoAccepted = true
        AcceptOfferedQuest()
    end
end

local function OnChatterEnd()
    skipping = false
    autoAccepted = false
end

local function GetSubmenu()
    local controls = {
        {
            type = "checkbox",
            name = "Enabled",
            tooltip = "Turns " .. TITLE .. " on or off.",
            getFunc = function() return sv.enabled end,
            setFunc = function(value) sv.enabled = value end,
            default = DEFAULTS.enabled,
        },
        {
            type = "checkbox",
            name = "Skip the dialog",
            tooltip = "Accepts the Elder Scroll quest as soon as you talk to the Grand Warlord. Only while at least one scroll is chosen below and you do not have a quest for it yet.",
            getFunc = function() return sv.skipDialog end,
            setFunc = function(value) sv.skipDialog = value end,
            disabled = function() return not sv.enabled end,
            default = DEFAULTS.skipDialog,
        },
        {
            type = "description",
            text = "Choose the Elder Scroll quests you want from your Grand Warlord. If you accept a different one, it is abandoned right away and you can ask again. Nothing is abandoned while no scroll is chosen.",
        },
    }
    for _, scroll in ipairs(SCROLLS) do
        table.insert(controls, {
            type = "checkbox",
            name = "Elder Scroll of " .. scroll,
            tooltip = "Keep the quest \"The Elder Scroll of " .. scroll .. "\".",
            getFunc = function() return sv.wanted[scroll] == true end,
            setFunc = function(value) sv.wanted[scroll] = value or nil end,
            disabled = function() return not sv.enabled end,
            default = false,
        })
    end
    return {
        type = "submenu",
        name = TITLE,
        tooltip = "Abandons unwanted Elder Scroll quests right after you accept them.",
        controls = controls,
    }
end

local function Initialize()
    sv = ZO_SavedVars:NewAccountWide(BDF.savedVars, 1, "ScrollQuestPicker", DEFAULTS)
    ZO_PreHook("AcceptOfferedQuest", function() acceptedAt = GetGameTimeMilliseconds() end)
    EVENT_MANAGER:RegisterForEvent(NAME, EVENT_QUEST_ADDED, OnQuestAdded)
    EVENT_MANAGER:RegisterForEvent(NAME, EVENT_QUEST_REMOVED, OnQuestRemoved)
    EVENT_MANAGER:RegisterForEvent(NAME, EVENT_CHATTER_BEGIN, OnChatterBegin)
    EVENT_MANAGER:RegisterForEvent(NAME, EVENT_CHATTER_END, OnChatterEnd)
    EVENT_MANAGER:RegisterForEvent(NAME, EVENT_QUEST_OFFERED, OnQuestOffered)
end

BDF.RegisterModule({ Initialize = Initialize, GetSubmenu = GetSubmenu })
