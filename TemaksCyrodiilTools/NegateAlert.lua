-- Module: shows whether the Negate the player is standing in is hostile or friendly.
-- The game does not let addons recolor the dome or locate Negates of other players,
-- so this reacts to the effects a Negate has on the player.
-- The ability ids were looked up in LuiData, part of LuiExtended (MIT License).
local TCT = TemaksCyrodiilTools

local NAME = TCT.name .. "_NegateAlert"
local TITLE = "Negate Alert"
local TICK_MS = 100
local HOLD_MS = 1000            -- damage and healing arrive in ticks, bridge the gaps
local MAX_EFFECT_MS = 13000     -- a Negate lasts 12 seconds, safety net for a missed end event
local SOUND_PAUSE_MS = 3000
local PREVIEW_MS = 3000

-- Effects on a target of a hostile Negate: silence, stun and the damage of Suppression Field.
local HOSTILE_IDS = {
    [29824] = true, [47147] = true,                                   -- Negate Magic
    [28343] = true, [47160] = true, [47159] = true, [80435] = true,   -- Suppression Field
    [47168] = true, [47167] = true,                                   -- Absorption Field
}
-- Healing of Absorption Field, the only variant that affects allies.
local FRIENDLY_IDS = { [80405] = true }
-- The ground effect itself, only reported to the caster.
local GROUND_IDS = { [27706] = true, [28341] = true, [28348] = true }
local EFFECT_NAMES = {
    ["negate magic"] = true,
    ["suppression field"] = true,
    ["absorption field"] = true,
}

local DEFAULTS = {
    enabled = true,
    friendly = true,
    border = true,
    borderSize = 140,           -- width of the fade in UI units
    borderStrength = 45,        -- opacity in percent at the edge of the screen
    text = true,
    sound = true,
    useGameColors = false,      -- take the colors from the gameplay settings of the game
    hostileColor = { 1, 0, 0 },
    friendlyColor = { 0, 1, 0 },
    seen = {},                  -- negate effects seen so far, for troubleshooting
}

local sv
local window, label
local edges = {}
local activeEffects = {}        -- effect slot -> time at which it is dropped at the latest
local hostileUntil, friendlyUntil = 0, 0
local shown                     -- "hostile", "friendly" or nil
local lastSound = -SOUND_PAUSE_MS
local running = false

local function Now()
    return GetGameTimeMilliseconds()
end

local function CleanName(name)
    return zo_strlower((name:gsub("%^.*$", "")))
end

local function Remember(kind, abilityId, name, detail, sourceType)
    local key = string.format("%s %s %s source=%s", kind, tostring(abilityId), tostring(detail), tostring(sourceType))
    local entry = sv.seen[key]
    if entry then
        entry.count = entry.count + 1
    else
        sv.seen[key] = { name = name, count = 1 }
    end
end

-- ---------------------------------------------------------------------------
-- Display
-- ---------------------------------------------------------------------------

-- outerA and outerB are the corners at the edge of the screen, the color fades
-- out towards innerA and innerB.
local function CreateEdge(pointA, pointB, isHorizontal, outerA, outerB, innerA, innerB)
    local edge = WINDOW_MANAGER:CreateControl(nil, window, CT_TEXTURE)
    edge:SetAnchor(pointA, window, pointA)
    edge:SetAnchor(pointB, window, pointB)
    table.insert(edges, {
        control = edge,
        isHorizontal = isHorizontal,
        outer = { outerA, outerB },
        inner = { innerA, innerB },
    })
end

local function PaintEdge(edge, color)
    local r, g, b = color[1], color[2], color[3]
    if edge.isHorizontal then
        edge.control:SetHeight(sv.borderSize)
    else
        edge.control:SetWidth(sv.borderSize)
    end
    for _, vertex in ipairs(edge.outer) do
        edge.control:SetVertexColors(vertex, r, g, b, sv.borderStrength / 100)
    end
    for _, vertex in ipairs(edge.inner) do
        edge.control:SetVertexColors(vertex, r, g, b, 0)
    end
    edge.control:SetHidden(not sv.border)
end

local function CreateWindow()
    window = WINDOW_MANAGER:CreateTopLevelWindow(NAME .. "_Window")
    window:SetAnchorFill(GuiRoot)
    window:SetMouseEnabled(false)
    window:SetDrawTier(DT_HIGH)
    window:SetHidden(true)
    local topLeft, topRight = VERTEX_POINTS_TOPLEFT, VERTEX_POINTS_TOPRIGHT
    local bottomLeft, bottomRight = VERTEX_POINTS_BOTTOMLEFT, VERTEX_POINTS_BOTTOMRIGHT
    CreateEdge(TOPLEFT, TOPRIGHT, true, topLeft, topRight, bottomLeft, bottomRight)
    CreateEdge(BOTTOMLEFT, BOTTOMRIGHT, true, bottomLeft, bottomRight, topLeft, topRight)
    CreateEdge(TOPLEFT, BOTTOMLEFT, false, topLeft, bottomLeft, topRight, bottomRight)
    CreateEdge(TOPRIGHT, BOTTOMRIGHT, false, topRight, bottomRight, topLeft, bottomLeft)

    label = WINDOW_MANAGER:CreateControl(nil, window, CT_LABEL)
    label:SetFont("ZoFontWinH1")
    label:SetScale(1.6)
    label:SetAnchor(TOP, window, TOP, 0, 180)
end

-- The game only applies its own colors while the custom colors for ground effects
-- are turned on. Otherwise returns nil.
local function GetGameColor(kind)
    if tonumber(GetSetting(SETTING_TYPE_COMBAT, COMBAT_SETTING_MONSTER_TELLS_ENABLED)) == 0
        or tonumber(GetSetting(SETTING_TYPE_COMBAT, COMBAT_SETTING_MONSTER_TELLS_COLOR_SWAP_ENABLED)) == 0 then
        return nil
    end
    local settingId = kind == "hostile" and COMBAT_SETTING_MONSTER_TELLS_ENEMY_COLOR
        or COMBAT_SETTING_MONSTER_TELLS_FRIENDLY_COLOR
    local r, g, b = ZO_ColorDef.HexToFloats(GetSetting(SETTING_TYPE_COMBAT, settingId))
    return r and { r, g, b } or nil
end

local function GetColor(kind)
    return sv.useGameColors and GetGameColor(kind)
        or (kind == "hostile" and sv.hostileColor or sv.friendlyColor)
end

local function Show(kind)
    if kind == shown then return end
    shown = kind
    if not kind then
        window:SetHidden(true)
        return
    end
    local color = GetColor(kind)
    for _, edge in ipairs(edges) do
        PaintEdge(edge, color)
    end
    label:SetText(kind == "hostile" and "ENEMY NEGATE" or "FRIENDLY NEGATE")
    label:SetColor(color[1], color[2], color[3], 1)
    label:SetHidden(not sv.text)
    window:SetHidden(false)

    if kind == "hostile" and sv.sound and Now() - lastSound >= SOUND_PAUSE_MS then
        lastSound = Now()
        PlaySound(SOUNDS.NEGATIVE_CLICK)
    end
end

local function Update()
    local now = Now()
    local hostile = now < hostileUntil
    for effectSlot, dropAt in pairs(activeEffects) do
        if now < dropAt then
            hostile = true
        else
            activeEffects[effectSlot] = nil
        end
    end
    -- A hostile Negate always wins, that is the one to get out of.
    local kind = hostile and "hostile" or (now < friendlyUntil and "friendly") or nil
    Show(kind)
    if not kind and running then
        running = false
        EVENT_MANAGER:UnregisterForUpdate(NAME)
    end
end

local function Refresh()
    if not running then
        running = true
        EVENT_MANAGER:RegisterForUpdate(NAME, TICK_MS, Update)
    end
    Update()
end

local function Reset()
    activeEffects = {}
    hostileUntil, friendlyUntil = 0, 0
    Update()
end

local function Preview(kind)
    Reset()
    if kind == "hostile" then
        hostileUntil = Now() + PREVIEW_MS
    else
        friendlyUntil = Now() + PREVIEW_MS
    end
    Refresh()
end

-- ---------------------------------------------------------------------------
-- Events
-- ---------------------------------------------------------------------------

local function OnEffectChanged(_, changeType, effectSlot, effectName, _, _, _, _, _, _, effectType, _, _, _, _, abilityId, sourceType)
    if not sv.enabled then return end
    if changeType == EFFECT_RESULT_FADED then
        if activeEffects[effectSlot] then
            activeEffects[effectSlot] = nil
            Refresh()
        end
        return
    end

    local isNamed = EFFECT_NAMES[CleanName(effectName)]
    if not isNamed and not HOSTILE_IDS[abilityId] then return end
    Remember("effect", abilityId, effectName, effectType, sourceType)

    -- The name check covers ids that are missing above, but only for debuffs.
    if HOSTILE_IDS[abilityId]
        or (isNamed and effectType == BUFF_EFFECT_TYPE_DEBUFF and not GROUND_IDS[abilityId]) then
        activeEffects[effectSlot] = Now() + MAX_EFFECT_MS
        Refresh()
    end
end

local function OnCombatEvent(_, result, _, abilityName, _, _, _, sourceType, _, _, _, _, _, _, _, _, abilityId)
    if not sv.enabled or result == ACTION_RESULT_EFFECT_FADED then
        return
    end
    Remember("combat", abilityId, abilityName, result, sourceType)
    if HOSTILE_IDS[abilityId] then
        hostileUntil = Now() + HOLD_MS
        Refresh()
    elseif FRIENDLY_IDS[abilityId] and sv.friendly then
        friendlyUntil = Now() + HOLD_MS
        Refresh()
    end
end

-- ---------------------------------------------------------------------------
-- Settings
-- ---------------------------------------------------------------------------

local function IsOff()
    return not sv.enabled
end

local function Checkbox(key, name, tooltip)
    return {
        type = "checkbox",
        name = name,
        tooltip = tooltip,
        getFunc = function() return sv[key] end,
        setFunc = function(value)
            sv[key] = value
            Reset()
        end,
        disabled = key ~= "enabled" and IsOff or nil,
        default = DEFAULTS[key],
    }
end

local function BorderSlider(key, name, tooltip, min, max, step)
    return {
        type = "slider",
        name = name,
        tooltip = tooltip,
        min = min,
        max = max,
        step = step,
        getFunc = function() return sv[key] end,
        setFunc = function(value)
            sv[key] = value
            Preview("hostile")  -- show the result right away
        end,
        disabled = function() return IsOff() or not sv.border end,
        default = DEFAULTS[key],
    }
end

local function ColorPicker(key, name)
    return {
        type = "colorpicker",
        name = name,
        getFunc = function() return sv[key][1], sv[key][2], sv[key][3] end,
        setFunc = function(r, g, b) sv[key] = { r, g, b } end,
        disabled = function() return IsOff() or sv.useGameColors end,
        default = { r = DEFAULTS[key][1], g = DEFAULTS[key][2], b = DEFAULTS[key][3] },
    }
end

local function PreviewButton(kind, name)
    return {
        type = "button",
        name = name,
        func = function() Preview(kind) end,
        width = "half",
        disabled = IsOff,
    }
end

local function GetSubmenu()
    return {
        type = "submenu",
        name = TITLE,
        tooltip = "Shows whether the Negate you are standing in is hostile or friendly.",
        controls = {
            Checkbox("enabled", "Enabled", "Turns " .. TITLE .. " on or off."),
            Checkbox("friendly", "Show friendly Negates", "Only possible for Absorption Field, because the other variants have no effect on allies."),
            Checkbox("border", "Colored screen border"),
            BorderSlider("borderSize", "Border width", "How far the color reaches into the screen before it has faded out.", 40, 400, 10),
            BorderSlider("borderStrength", "Border strength (%)", "How strong the color is at the edge of the screen.", 10, 100, 5),
            Checkbox("text", "Text on screen"),
            Checkbox("sound", "Sound for enemy Negates"),
            Checkbox("useGameColors", "Use the game's effect colors", "Uses the enemy and friendly ground effect colors from the gameplay settings of the game. If custom colors are turned off there, the colors below are used."),
            ColorPicker("hostileColor", "Enemy color"),
            ColorPicker("friendlyColor", "Friendly color"),
            PreviewButton("hostile", "Test enemy"),
            PreviewButton("friendly", "Test friendly"),
        },
    }
end

local function Initialize()
    sv = ZO_SavedVars:NewAccountWide(TCT.savedVars, 1, "NegateAlert", DEFAULTS)
    CreateWindow()

    EVENT_MANAGER:RegisterForEvent(NAME, EVENT_EFFECT_CHANGED, OnEffectChanged)
    EVENT_MANAGER:AddFilterForEvent(NAME, EVENT_EFFECT_CHANGED, REGISTER_FILTER_UNIT_TAG, "player")
    -- One filtered registration per ability, unfiltered combat events are far too frequent.
    for _, ids in ipairs({ HOSTILE_IDS, FRIENDLY_IDS }) do
        for abilityId in pairs(ids) do
            local name = NAME .. abilityId
            EVENT_MANAGER:RegisterForEvent(name, EVENT_COMBAT_EVENT, OnCombatEvent)
            EVENT_MANAGER:AddFilterForEvent(name, EVENT_COMBAT_EVENT, REGISTER_FILTER_ABILITY_ID, abilityId,
                REGISTER_FILTER_TARGET_COMBAT_UNIT_TYPE, COMBAT_UNIT_TYPE_PLAYER, REGISTER_FILTER_IS_ERROR, false)
        end
    end
    EVENT_MANAGER:RegisterForEvent(NAME, EVENT_PLAYER_DEAD, Reset)
    EVENT_MANAGER:RegisterForEvent(NAME, EVENT_PLAYER_ACTIVATED, Reset)
end

TCT.RegisterModule({ Initialize = Initialize, GetSubmenu = GetSubmenu })
