-- Shared part: loads the modules and builds one settings panel with a
-- collapsible category per module.
BDFCyrodiilTools = {
    name = "BDFCyrodiilTools",
    title = "BDF Cyrodiil Tools",
    author = "@temak1238 (PC/EU)",
    version = "1.4.0",
    dedication = "In memory of the guild \"Bruma Defence Force\"",
    savedVars = "BDFCyrodiilTools_SV",
}
local BDF = BDFCyrodiilTools

local modules = {}
local settingsPanel

ZO_CreateStringId("SI_KEYBINDINGS_CATEGORY_BDFCYRODIILTOOLS", BDF.title)

-- A module provides:
--   Initialize()       called once when the addon has loaded
--   GetSubmenu()       returns its LibAddonMenu submenu
--   OnPanelOpened()    optional, refreshes dynamic settings
function BDF.RegisterModule(module)
    table.insert(modules, module)
end

function BDF.OpenSettings()
    LibAddonMenu2:OpenToPanel(settingsPanel)
end

local function OnPanelEvent(panel)
    if panel ~= settingsPanel then return end
    for _, module in ipairs(modules) do
        if module.OnPanelOpened then module.OnPanelOpened() end
    end
end

local function AddSettingsMenu()
    local panelName = BDF.name .. "_Settings"
    settingsPanel = LibAddonMenu2:RegisterAddonPanel(panelName, {
        type = "panel",
        name = BDF.title,
        author = BDF.author,
        version = BDF.version,
        registerForRefresh = true,
        registerForDefaults = true,
    })
    local options = {}
    for _, module in ipairs(modules) do
        table.insert(options, module.GetSubmenu())
    end
    table.insert(options, { type = "divider" })
    table.insert(options, { type = "description", text = "|cE6B34D" .. BDF.dedication .. "|r" })
    LibAddonMenu2:RegisterOptionControls(panelName, options)
    CALLBACK_MANAGER:RegisterCallback("LAM-PanelControlsCreated", OnPanelEvent)
    CALLBACK_MANAGER:RegisterCallback("LAM-PanelOpened", OnPanelEvent)
end

local function OnLoaded(_, addonName)
    if addonName ~= BDF.name then return end
    EVENT_MANAGER:UnregisterForEvent(BDF.name, EVENT_ADD_ON_LOADED)
    for _, module in ipairs(modules) do
        module.Initialize()
    end
    AddSettingsMenu()
    SLASH_COMMANDS["/bdf"] = BDF.OpenSettings
    SLASH_COMMANDS["/tct"] = BDF.OpenSettings  -- former command
end

EVENT_MANAGER:RegisterForEvent(BDF.name, EVENT_ADD_ON_LOADED, OnLoaded)
