-- Module: claims a keep for the player's guilds as soon as the claim dialog opens.
local TCT = TemaksCyrodiilTools

local NAME = TCT.name .. "_KeepClaim"
local TITLE = "Quick Keep Claim"

local POLL_MS = 50              -- how often the claim is checked while the dialog is open
local REASON_DELAY = 500        -- a reason must persist this long before it is shown
local RESPONSE_TIMEOUT = 2000
local RETRY_DELAY = 200
local MAX_CLAIMS = 10           -- claim requests per interaction
local NO_GUILD = 0
local MAX_PRIORITIES = 5        -- a player can be in five guilds

local DEFAULTS = {
    enabled = true,
    guild1 = NO_GUILD,          -- guild ids by priority
    guild2 = NO_GUILD,
    guild3 = NO_GUILD,
    guild4 = NO_GUILD,
    guild5 = NO_GUILD,
    keeps = true,
    outposts = false,
    resources = false,
}

local sv
local session                   -- state of the current claim interaction, nil when idle

local function Now()
    return GetGameTimeMilliseconds()
end

local function Announce(text, ...)
    local message = string.format(text, ...)
    d("|cE6B34D[" .. TITLE .. "]|r " .. message)
    ZO_Alert(UI_ALERT_CATEGORY_ALERT, nil, message)
end

local function KeepName(keepId)
    return zo_strformat("<<1>>", GetKeepName(keepId))
end

local function ReasonText(result, keepId)
    return zo_strformat(GetString("SI_CLAIMKEEPRESULTTYPE", result), GetKeepName(keepId))
end

-- Always returns a guild id the player is a member of, or NO_GUILD. Settings taken
-- over from the former standalone addon can hold guild names instead of ids.
local function GetPriorityGuild(priority)
    local value = sv["guild" .. priority]
    for i = 1, GetNumGuilds() do
        local guildId = GetGuildId(i)
        if value == guildId or value == GetGuildName(guildId) then return guildId end
    end
    return NO_GUILD
end

local function IsTypeEnabled(keepId)
    local keepType = GetKeepType(keepId)
    return (keepType == KEEPTYPE_KEEP and sv.keeps)
        or (keepType == KEEPTYPE_OUTPOST and sv.outposts)
        or (keepType == KEEPTYPE_RESOURCE and sv.resources)
end

-- ---------------------------------------------------------------------------
-- Claiming
-- ---------------------------------------------------------------------------

local function StopSession()
    EVENT_MANAGER:UnregisterForUpdate(NAME)
    session = nil
end

local function CloseDialog()
    -- Same call the game's own accept button makes after claiming.
    INTERACT_WINDOW:EndInteraction(GUILD_KEEP_CLAIM_INTERACTION)
end

-- Returns the guild that can claim right now, or nil plus the reason why not.
local function FindClaimingGuild(keepId)
    local reason
    for priority = 1, MAX_PRIORITIES do
        local guildId = GetPriorityGuild(priority)
        if guildId ~= NO_GUILD then
            local result = CheckGuildKeepClaim(guildId, keepId)
            if result == CLAIM_KEEP_RESULT_TYPE_SUCCESS then
                return guildId
            end
            reason = reason or result
            if result == CLAIM_KEEP_RESULT_TYPE_STILL_ON_COOLDOWN and not DoesGuildHaveClaimedKeep(guildId) then
                return nil, result  -- wait for this guild instead of moving on to the next one
            end
        end
    end
    return nil, reason
end

local function ShowReason(reason, keepId)
    if reason ~= session.reason then
        session.reason = reason
        session.reasonSince = Now()
        session.reasonShown = false
    end
    if session.reasonShown or Now() - session.reasonSince < REASON_DELAY then return end
    session.reasonShown = true
    if reason == CLAIM_KEEP_RESULT_TYPE_STILL_ON_COOLDOWN then
        Announce("%s can be claimed in %d seconds. Keep the dialog open.", KeepName(keepId),
            GetSecondsUntilKeepClaimAvailable(keepId, BGQUERY_LOCAL))
    else
        Announce("Cannot claim: %s", ReasonText(reason, keepId))
    end
end

local function OnClaimed()
    Announce("%s claimed for %s.", KeepName(session.keepId), GetGuildName(session.guildId))
    StopSession()
    CloseDialog()
end

local function Update()
    if session.sentAt then
        -- Waiting for the server's answer.
        if Now() - session.sentAt > RESPONSE_TIMEOUT then
            if GetGuildClaimedKeep(session.guildId) == session.keepId then
                OnClaimed()
            else
                Announce("No answer from the server, please check the keep.")
                StopSession()
            end
        end
        return
    end
    if session.ended then
        StopSession()
        return
    end
    if session.retryAt and Now() < session.retryAt then return end

    local keepId = GetGuildClaimInteractionKeepId()
    if keepId == 0 then return end
    if not IsTypeEnabled(keepId) then
        StopSession()  -- leave the normal dialog to the player
        return
    end

    local guildId, reason = FindClaimingGuild(keepId)
    if guildId then
        session.keepId = keepId
        session.guildId = guildId
        session.sentAt = Now()
        session.claims = session.claims + 1
        ClaimInteractionKeepForGuild(guildId)
    elseif reason then
        ShowReason(reason, keepId)
    else
        Announce("Choose a guild in the settings first: /tct")
        StopSession()
    end
end

-- An unexpected error must not repeat with every poll.
local function SafeUpdate()
    local ok, err = pcall(Update)
    if not ok then
        StopSession()
        error(err, 0)
    end
end

local function OnStartInteraction()
    if not sv.enabled then return end
    StopSession()
    session = { claims = 0 }
    EVENT_MANAGER:RegisterForUpdate(NAME, POLL_MS, SafeUpdate)
    SafeUpdate()  -- do not lose the first few milliseconds
end

local function OnEndInteraction()
    if session then session.ended = true end
end

local function OnClaimResponse(_, result, keepId)
    if not session or not session.sentAt or session.keepId ~= keepId then return end
    if result == CLAIM_KEEP_RESULT_TYPE_SUCCESS then
        OnClaimed()
    elseif (result == CLAIM_KEEP_RESULT_TYPE_STILL_ON_COOLDOWN
            or result == CLAIM_KEEP_RESULT_TYPE_DUPLICATE_CLAIM_IN_PROGRESS)
        and session.claims < MAX_CLAIMS and not session.ended then
        -- The server clock can be slightly behind the client's countdown.
        session.sentAt = nil
        session.retryAt = Now() + RETRY_DELAY
    else
        Announce("Claim failed: %s", ReasonText(result, keepId))
        StopSession()
    end
end

-- ---------------------------------------------------------------------------
-- Settings
-- ---------------------------------------------------------------------------

local NO_GUILD_LABEL = "-"
local labelToId = {}
local idToLabel = {}

-- The dropdowns work with plain labels only, the ids are translated here.
local function GetGuildChoices()
    local labels = { NO_GUILD_LABEL }
    labelToId = { [NO_GUILD_LABEL] = NO_GUILD }
    idToLabel = { [NO_GUILD] = NO_GUILD_LABEL }
    for i = 1, GetNumGuilds() do
        local guildId = GetGuildId(i)
        local label = GetGuildName(guildId)
        if not DoesPlayerHaveGuildPermission(guildId, GUILD_PERMISSION_CLAIM_AVA_RESOURCE) then
            label = label .. " (no claim permission)"
        end
        table.insert(labels, label)
        labelToId[label] = guildId
        idToLabel[guildId] = label
    end
    return labels
end

-- Guilds and permissions can change while playing.
local function RefreshGuildChoices()
    local labels = GetGuildChoices()
    for priority = 1, MAX_PRIORITIES do
        local control = _G[NAME .. "_Guild" .. priority]
        if control then
            control:UpdateChoices(labels)
            control:UpdateValue()
        end
    end
end

local function Checkbox(key, name, tooltip)
    return {
        type = "checkbox",
        name = name,
        tooltip = tooltip,
        getFunc = function() return sv[key] end,
        setFunc = function(value) sv[key] = value end,
        disabled = key ~= "enabled" and function() return not sv.enabled end or nil,
        default = DEFAULTS[key],
    }
end

local function GuildDropdown(priority)
    local key = "guild" .. priority
    return {
        type = "dropdown",
        name = "Guild priority " .. priority,
        tooltip = "The first guild in this list that can claim gets the keep. A guild that already owns a keep is skipped. Choose \"-\" for none.",
        choices = GetGuildChoices(),
        getFunc = function() return idToLabel[GetPriorityGuild(priority)] or NO_GUILD_LABEL end,
        setFunc = function(label) sv[key] = labelToId[label] or NO_GUILD end,
        disabled = function() return not sv.enabled end,
        default = NO_GUILD_LABEL,
        reference = NAME .. "_Guild" .. priority,
    }
end

local function GetSubmenu()
    local controls = {
        Checkbox("enabled", "Enabled", "Claims as soon as you interact with a claimable keep. Off: the normal dialog is used."),
        GuildDropdown(1),
        GuildDropdown(2),
        GuildDropdown(3),
        GuildDropdown(4),
        GuildDropdown(5),
        Checkbox("keeps", "Claim keeps", "Instantly claim keeps."),
        Checkbox("outposts", "Claim outposts", "Instantly claim outposts."),
        Checkbox("resources", "Claim resources", "Instantly claim farms, mines and lumbermills."),
    }
    return {
        type = "submenu",
        name = TITLE,
        tooltip = "Claims a keep for your guilds as soon as you interact with it.",
        controls = controls,
    }
end

local function Initialize()
    -- One set of settings per account and server, because guilds differ between servers.
    sv = ZO_SavedVars:NewAccountWide(TCT.savedVars, 1, "KeepClaim-" .. GetWorldName(), DEFAULTS)

    EVENT_MANAGER:RegisterForEvent(NAME, EVENT_START_KEEP_GUILD_CLAIM_INTERACTION, OnStartInteraction)
    EVENT_MANAGER:RegisterForEvent(NAME, EVENT_END_KEEP_GUILD_CLAIM_INTERACTION, OnEndInteraction)
    EVENT_MANAGER:RegisterForEvent(NAME, EVENT_GUILD_CLAIM_KEEP_RESPONSE, OnClaimResponse)

    SLASH_COMMANDS["/keepclaim"] = TCT.OpenSettings
end

TCT.RegisterModule({
    Initialize = Initialize,
    GetSubmenu = GetSubmenu,
    OnPanelOpened = RefreshGuildChoices,
})
