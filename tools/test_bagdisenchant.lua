-- The Disenchant button on Butler Bags (the owner picked it, 2026-12-20).
--
-- What must hold:
--   1. It sits on the Disenchant group's heading, left of the price, only
--      on the Bags tab, only when Group By is What To Do, and only while
--      something is under Disenchant.
--   2. It is the same secure button as Butler's main window: aimed at the
--      next item still under Disenchant just before the click, bought
--      items first, and nothing stays aimed after.
--   3. Never in a fight: just before one it is hidden, its aim emptied and
--      handed back to UIParent; after, it is back on its heading.

local env = dofile(lfs_cwd .. "/tools/testenv.lua")
local suite = env.NewSuite("bagdisenchant")

local ns = env.Load()
-- Which game template each named frame was made from.
local templates = {}
local realCreate = _G.CreateFrame
_G.CreateFrame = function(kind, name, parent, template, ...)
    local frame = realCreate(kind, name, parent, template, ...)
    if name then templates[name] = template end
    return frame
end
env.FakeBags({
    { bag = 0, slot = 1, id = 502, name = "Ridge Cleaver", quality = 2, price = 400 },
    { bag = 0, slot = 2, id = 501, name = "Dire Wand", quality = 2, price = 300, count = 1 },
    { bag = 0, slot = 3, id = 503, name = "Linen Cloth", quality = 1, price = 13, count = 20 },
})

_G.hooksecurefunc = function(a, b, c)
    local owner, name, fn = _G, a, b
    if type(a) == "table" then owner, name, fn = a, b, c end
    local before = owner[name]
    owner[name] = function(...)
        local result = before(...)
        fn(...)
        return result
    end
end
_G.ToggleAllBags = function() end
_G.OpenAllBags = function() end
_G.CloseAllBags = function() end
_G.ContainerFrameCombinedBags = env.Stub({ _shown = true })

local marked = { [501] = 1 }
_G.BlackthornesTS = { Butler = {
    Advise = function(_, id)
        if id == 501 then
            return { auction = 50000, disenchant = 11000, canDisenchant = true, bought = marked[501] }
        end
        if id == 502 then return { auction = 100, disenchant = 8500, canDisenchant = true } end
        if id == 503 then return { auction = 40 } end
    end,
} }
_G.IsPlayerSpell = function(spell) return spell == 13262 end

env.Enable(ns)

local queued = {}
_G.C_Timer.After = function(_, fn) queued[#queued + 1] = fn end
local function EndFrame()
    while #queued > 0 do
        local now = queued
        queued = {}
        for _, fn in ipairs(now) do fn() end
    end
end

local BagWindow, BagView, Disenchanting = ns.BagWindow, ns.BagView, ns.Disenchanting

ns.HandleSlash("bags on"); EndFrame()
BagView:SetGroupBy("todo")
ns.Bags:Scan(); EndFrame()
BagWindow:Show(); EndFrame()
BagWindow:Draw()

local function DisenchantHeading()
    for _, section in ipairs(BagView:Sections()) do
        if section.verdict == "disenchant" then return section end
    end
end
-- 1. On the Disenchant heading.
suite.check("something is under Disenchant", DisenchantHeading() ~= nil)
local button = Disenchanting.bagButton
suite.check("the Disenchant button is made", button ~= nil)
suite.check("it shows on the Bags tab in What To Do", button and button:IsShown())
suite.check("it says Disenchant", button and button.label:GetText() == "Disenchant",
    button and button.label:GetText())
suite.check("it is a secure button", button
    and rawget(_G, "BlackthornesButlerBagDisenchant") == button
    and templates.BlackthornesButlerBagDisenchant == "SecureActionButtonTemplate")
suite.check("a different one from the main window's", button ~= Disenchanting.button)
suite.check("inside the bag window", button and button:GetParent() == BagWindow.content)
local point = button and button._point or {}
local heading = BagWindow.disenchantHeading
suite.check("on the Disenchant heading", heading and heading.section.verdict == "disenchant")
-- Placed against the heading, a frame, left of the price by its width: the
-- game refuses a secure button placed against a label.
local function LeftOfPrice(to, on)
    local at = to._point or {}
    return at[1] == "RIGHT" and at[2] == on and at[3] == "RIGHT"
        and at[4] == -(6 + on.worthLabel:GetStringWidth() + 8), tostring(at[4])
end
suite.check("left of its price", heading and LeftOfPrice(button, heading))
suite.check("over the heading", heading and button:GetFrameLevel() == heading:GetFrameLevel() + 2)
suite.check("wide enough for its word", button and button:GetWidth() >= ns.Theme.TextWidth("small", "Disenchant") + 24)

BagWindow:SetTab("bank"); EndFrame()
suite.check("hidden on the Bank tab", not button:IsShown())
BagWindow:SetTab("everyone"); EndFrame()
suite.check("hidden on the Everyone tab", not button:IsShown())
BagWindow:SetTab("bags"); EndFrame()
suite.check("back on the Bags tab", button:IsShown())

for _, groupBy in ipairs({ "type", "grid", "bag" }) do
    BagView:SetGroupBy(groupBy); BagWindow:Draw()
    suite.check("hidden when grouped by " .. groupBy, not button:IsShown())
end
BagView:SetGroupBy("todo"); BagWindow:Draw()
suite.check("back in What To Do", button:IsShown())

-- 2. The same rules as the main window's: aimed just before the click.
suite.check("nothing aimed before a click", button:GetAttribute("target-bag") == nil)
button:GetScript("PreClick")(button)
suite.check("a click casts the spell", button:GetAttribute("type") == "spell"
    and button:GetAttribute("spell") == 13262)
suite.check("on the bought item first", button:GetAttribute("target-bag") == 0
    and button:GetAttribute("target-slot") == 2, button:GetAttribute("target-slot"))
button:GetScript("PostClick")(button)
suite.check("nothing left aimed after", button:GetAttribute("type") == nil
    and button:GetAttribute("target-slot") == nil)
-- A slot that changed under the button is skipped.
env.bags.bags[0][2] = { bag = 0, slot = 2, id = 503, name = "Linen Cloth", quality = 1, price = 13 }
button:GetScript("PreClick")(button)
suite.check("a slot holding something else now is skipped", button:GetAttribute("target-slot") == 1,
    button:GetAttribute("target-slot"))
button:GetScript("PostClick")(button)
env.bags.bags[0][2] = { bag = 0, slot = 2, id = 501, name = "Dire Wand", quality = 2, price = 300 }

-- 3. Never in a fight.
button:GetScript("PreClick")(button)
env.Fire("PLAYER_REGEN_DISABLED")
suite.check("a fight hides it", not button:IsShown())
suite.check("with its aim emptied", button:GetAttribute("target-slot") == nil)
suite.check("handed back to UIParent", button:GetParent() == UIParent)
_G.InCombatLockdown = function() return true end
BagWindow:Draw()
suite.check("a draw in the fight leaves it hidden", not button:IsShown())
_G.InCombatLockdown = function() return false end
env.Fire("PLAYER_REGEN_ENABLED"); EndFrame()
suite.check("back on its heading after", button:IsShown() and button:GetParent() == BagWindow.content)

-- Nothing under Disenchant: no button.
marked[501] = nil
_G.BlackthornesTS.Butler.Advise = function(_, id)
    if id == 501 or id == 502 then return { auction = 50000, disenchant = 10, canDisenchant = true } end
    if id == 503 then return { auction = 40 } end
end
ns.Bags:Scan(); EndFrame()
ns.Verdicts:Changed(true); EndFrame()
BagWindow:Draw()
suite.check("nothing under Disenchant, no button", DisenchantHeading() == nil and not button:IsShown())

-- Suites share one Lua state: take the game's calls away again.
_G.hooksecurefunc, _G.ToggleAllBags, _G.OpenAllBags, _G.CloseAllBags = nil, nil, nil, nil
_G.ContainerFrameCombinedBags, _G.BlackthornesTS, _G.IsPlayerSpell, _G.InCombatLockdown = nil, nil, nil, nil
_G.CreateFrame = realCreate

suite.done()
