-- Settings' Add Rule after another menu (a player's report, 2026-12-10).
-- A player right-clicked a jobs line, then pressed Add Rule under Mail
-- Rules. The ADD RULE menu showed the jobs menu's Clear Their Queue,
-- Ignore Until Next Login and Clear Items, drawn over its own box, with
-- Save showing through under them.
--
-- What must hold: Add Rule's box page shows only its box, its note and
-- Save, whatever page the menu showed last (jobs, an item, keep).

local env = dofile(lfs_cwd .. "/tools/testenv.lua")
local suite = env.NewSuite("addrulemenu")

local ns = env.Load()
env.FakeBags({})
local jobs
_G.BlackthornesTS = { Butler = {
    Advise = function() return nil end,
    Holdings = function() return {} end,
    Mailbox = function() end,
    Jobs = function() return jobs end,
    ClearHoldings = function(_, name) return true, name end,
    ClearQueueFor = function() return true, "Blackthornes Wither" end,
} }
env.Enable(ns)
_G.C_Timer.After = function() end
local Jobs, UI, SettingsUI = ns.Jobs, ns.UI, ns.SettingsUI

jobs = {
    { name = "Ana Blackthorne", key = "Player-1", isCurrent = true, steps = {} },
    { name = "Blackthornes Wither", key = "Player-2", canClear = true, steps = {
        { kind = "craft", recipeID = 10, itemID = 2319, name = "Medium Leather", count = 20,
          forNames = { "Ana Blackthorne" }, crafter = "Player-2", ready = false,
          missing = { { itemID = 2318, count = 30, from = "Ana Blackthorne" } } },
    } },
}
UI:Show("bags")
Jobs:Changed()
local jobRow
for _, row in ipairs(Jobs:Lines()) do
    if row.type == "jobnext" and row.job and row.job.name == "Blackthornes Wither" then jobRow = row break end
end
suite.check("found Wither's jobs line", jobRow ~= nil)

local function OnlyTheBox(label)
    local menu = UI.menu
    local strays = {}
    for _, key in ipairs({ "clearSource", "ignoreJobs", "clearItems", "keep", "sell", "bank", "mail",
        "auction", "disenchant", "bought", "hold", "holdAll", "keepHere", "keepAcross", "decide",
        "sellAnyway", "back", "keepBox", "keepNote", "keepSave", "keepAll", "typeName" }) do
        local widget = rawget(menu, key)
        if widget and widget:IsShown() then strays[#strays + 1] = key end
    end
    for _, button in ipairs(menu.characters) do
        if button:IsShown() then strays[#strays + 1] = "character" end
    end
    suite.check(label .. ": the title says ADD RULE", menu.title:GetText() == "ADD RULE", menu.title:GetText())
    suite.check(label .. ": the box, note and Save show", menu.mailBox:IsShown() and menu.mailNote:IsShown()
        and menu.mailSave:IsShown())
    suite.check(label .. ": nothing else shows", #strays == 0, table.concat(strays, ", "))
end

-- 1. After a jobs line's menu.
UI:Clicked(jobRow, "RightButton")
suite.check("the jobs menu showed its rows", UI.menu.ignoreJobs:IsShown() and UI.menu.clearItems:IsShown())
UI:HideMenu()
SettingsUI.AddRule()
OnlyTheBox("after the jobs menu")

-- 2. After an item's main menu.
UI:HideMenu()
UI:ShowMenu({ itemID = 2589, name = "Linen Cloth", verdict = "keep" })
suite.check("the item menu showed its rows", UI.menu.keep:IsShown())
UI:HideMenu()
SettingsUI.AddRule()
OnlyTheBox("after an item's menu")

-- 3. After the keep page.
UI:HideMenu()
UI:ShowMenu({ itemID = 2589, name = "Linen Cloth", verdict = "keep" })
UI:ShowKeepMenu()
UI:HideMenu()
SettingsUI.AddRule()
OnlyTheBox("after the keep page")

-- 4. Typing an item moves on to who it goes to.
UI.menu.mailBox:SetText("2589")
UI.menu.mailSave:GetScript("OnClick")(UI.menu.mailSave)
suite.check("then it asks who it goes to", UI.menu.typeName:IsShown() and not UI.menu.mailBox:IsShown()
    and not UI.menu.ignoreJobs:IsShown())

suite.done()
