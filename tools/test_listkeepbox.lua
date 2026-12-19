-- Settings, Bank Alt page, Your Tradeskills Lists. A number typed in
-- "Keep Here:" for one list, then another list picked while the box still
-- has the keyboard (a click on a drop-down does not take it), is saved on
-- the list it was typed for, never on the one picked second. It went to the
-- second list before (a bug pass, 2026-12-14).
local env = dofile(lfs_cwd .. "/tools/testenv.lua")
local suite = env.NewSuite("listkeepbox")

local ns = env.Load()
env.FakeBags({
    { bag = 0, slot = 1, id = 2447, name = "Peacebloom", quality = 1, price = 10, count = 20 },
})
_G.UnitGUID = function(unit) if unit == "player" then return "Player-1-0000AAAA" end end
_G.UnitName = function() return "Me Here" end
local lists = {
    { name = "Herbs", id = 1, items = { [2447] = 20 } },
    { name = "Cloth", id = 2, items = { [2589] = 20 } },
}
_G.BlackthornesTS = { Butler = {
    Advise = function() return { auction = 0 } end,
    Holdings = function()
        return {
            { key = "me", short = "Me Here", realm = "R", faction = "Horde", isCurrent = true },
            { key = "bob", short = "Bob Wither", realm = "R", faction = "Horde" },
        }
    end,
    Mailbox = function() end,
    Lists = function() return lists, 1 end,
} }
env.Enable(ns)
local Rules = ns.ListRules

ns.SettingsUI:Show("bankalt")
local controls = ns.SettingsUI.controls
local pick, box = controls.listsPick, controls.listsKeep
suite.check("Herbs is picked first", pick:GetName() == "Herbs", pick:GetName())

-- The player clicks into the box and types 20: the box has the keyboard.
local edit = box.editBox
local focused = true
edit.HasFocus = function() return focused end
edit:SetText("20")
-- Without pressing Enter, they pick Cloth in the drop-down. In the game a
-- click on a button leaves the keyboard with the edit box.
pick:Pick(2)
suite.check("Cloth is picked now", pick:GetName() == "Cloth", pick:GetName())
-- Then the box lets go of the keyboard (Enter, a click in another box, or
-- the window closing).
focused = false
edit:GetScript("OnEditFocusLost")(edit)

local herbs, cloth = Rules:Get(1).keep, Rules:Get(2).keep
suite.check("the number typed for Herbs is not saved on Cloth", cloth == nil,
    ("Cloth keeps %s, Herbs keeps %s"):format(tostring(cloth), tostring(herbs)))
suite.check("it is saved on Herbs", herbs == 20, tostring(herbs))
suite.done()
