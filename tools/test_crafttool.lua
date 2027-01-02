-- A tool the craft queue uses, brought out of the bank for it (a player's
-- request, 2026-12-29). Tradeskills' FromBank names it and its `need` is 1
-- while the queue uses it.
--
-- What must hold:
--   1. Take From Bank wants the hammer Tradeskills names.
--   2. In the bags it is kept while the queue uses it: never offered to the
--      bank, a vendor or an alt's mail, whatever list or rule it is under.
--   3. Once the queue is done, the player's own lists decide again.
--   4. An older Tradeskills that names no tool changes nothing.

local env = dofile(lfs_cwd .. "/tools/testenv.lua")
local suite = env.NewSuite("crafttool")
local HAMMER, ALT = 5956, "Ana Smith"

local ns = env.Load()
env.FakeBags({
    { bag = 0, slot = 1, id = HAMMER, name = "Blacksmith Hammer", quality = 1, price = 3, count = 1,
        equipLoc = "INVTYPE_WEAPONMAINHAND", classID = 2, subclassID = 4 },
})

local need, wants = 1, { [HAMMER] = 1 }
_G.BlackthornesTS = { Butler = {
    Advise = function(_, id) if id == HAMMER then return { need = need, auction = 500 } end end,
    FromBank = function() return wants end,
    Holdings = function()
        return { { key = "me", short = "Me Here", realm = "R", faction = "Horde", isCurrent = true },
            { key = "alt", short = ALT, name = ALT, realm = "R", faction = "Horde" } }
    end,
} }
env.Enable(ns)
local Verdicts = ns.Verdicts

local function Verdict()
    Verdicts:Changed(true)
    for _, group in ipairs(Verdicts:Groups()) do
        for _, row in ipairs(group.rows) do
            if row.itemID == HAMMER then return row.verdict end
        end
    end
end

-- 1. Wanted from the bank.
suite.check("Take From Bank wants the hammer", ns.Errands:BankWants()[HAMMER] == 1)

-- 2. Kept, under every list and rule that could move it.
ns.UI:Show("bags")
suite.check("kept with no list", Verdict() == "keep", Verdict())
for _, list in ipairs({ "bank", "sell", "auction" }) do
    Verdicts:SetChoice(HAMMER, list)
    suite.check("kept on the Always " .. list .. " list", Verdict() == "keep", Verdict())
    suite.check("not offered for the bank then", #ns.Errands:ToBank() == 0)
end
Verdicts:SetChoice(HAMMER, "mail", ALT)
suite.check("kept on the Always mail list", Verdict() == "keep", Verdict())

-- 3. The queue is done.
Verdicts:SetChoice(HAMMER, "bank")
need, wants = nil, {}
suite.check("the queue done: back to the bank", Verdict() == "bank", Verdict())
suite.check("and nothing to take out", ns.Errands:BankWants()[HAMMER] == nil)

-- 4. An older Tradeskills, or none.
_G.BlackthornesTS.Butler.FromBank = nil
suite.check("no FromBank: nothing wanted", next(ns.Errands:BankWants()) == nil)
_G.BlackthornesTS = nil
suite.check("no Tradeskills: nothing wanted", next(ns.Errands:BankWants()) == nil)

suite.done()
