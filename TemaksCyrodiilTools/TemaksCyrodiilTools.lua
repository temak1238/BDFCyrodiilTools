-- Shared part: loads the modules and builds one settings panel with a
-- collapsible category per module.
TemaksCyrodiilTools = {
    name = "TemaksCyrodiilTools",
    title = "Temaks Cyrodiil Tools",
    author = "@temak1238 (PC/EU)",
    version = "1.3.5",
    savedVars = "TemaksCyrodiilTools_SV",
}
local TCT = TemaksCyrodiilTools

local modules = {}
local settingsPanel

ZO_CreateStringId("SI_KEYBINDINGS_CATEGORY_TEMAKSCYRODIILTOOLS", TCT.title)

-- A module provides:
--   Initialize()       called once when the addon has loaded
--   GetSubmenu()       returns its LibAddonMenu submenu
--   OnPanelOpened()    optional, refreshes dynamic settings
function TCT.RegisterModule(module)
    table.insert(modules, module)
end

function TCT.OpenSettings()
    LibAddonMenu2:OpenToPanel(settingsPanel)
end

local function OnPanelEvent(panel)
    if panel ~= settingsPanel then return end
    for _, module in ipairs(modules) do
        if module.OnPanelOpened then module.OnPanelOpened() end
    end
end

local function AddSettingsMenu()
    local panelName = TCT.name .. "_Settings"
    settingsPanel = LibAddonMenu2:RegisterAddonPanel(panelName, {
        type = "panel",
        name = TCT.title,
        author = TCT.author,
        version = TCT.version,
        registerForRefresh = true,
        registerForDefaults = true,
    })
    local options = {}
    for _, module in ipairs(modules) do
        table.insert(options, module.GetSubmenu())
    end
    LibAddonMenu2:RegisterOptionControls(panelName, options)
    CALLBACK_MANAGER:RegisterCallback("LAM-PanelControlsCreated", OnPanelEvent)
    CALLBACK_MANAGER:RegisterCallback("LAM-PanelOpened", OnPanelEvent)
end

local function OnLoaded(_, addonName)
    if addonName ~= TCT.name then return end
    EVENT_MANAGER:UnregisterForEvent(TCT.name, EVENT_ADD_ON_LOADED)
    for _, module in ipairs(modules) do
        module.Initialize()
    end
    AddSettingsMenu()
    SLASH_COMMANDS["/tct"] = TCT.OpenSettings
end

EVENT_MANAGER:RegisterForEvent(TCT.name, EVENT_ADD_ON_LOADED, OnLoaded)
