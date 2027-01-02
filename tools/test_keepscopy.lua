-- Verdicts:KeepsCopy, which Tradeskills' Sell Marked and Disenchant Next ask
-- about each bag slot. They asked only about the Always lists and numbers, so
-- an item kept for an equipment set or bought back was still offered
-- (2026-12-29).
--
-- What must hold:
--   1. False for what Butler doesn't keep, nil for a slot it can't answer
--      about, and it never raises.
--   2. True for a buyback, the Always keep and bank lists.
--   3. An equipment set keeps its own copies and lets the spare go.
--   4. A number keeps that many, counted across the slots.
--   5. A share for an alt's craft goes in the mail, and the rest is kept.
--   6. "Vendors won't buy it" is no keep: it can still be broken down.
--   7. With Butler's window shut it goes by the bags as they are now, and the
--      window still hears of what changed.

local env = dofile(lfs_cwd .. "/tools/testenv.lua")
local suite = env.NewSuite("keepscopy")
local check = suite.check

-- What an earlier suite left behind.
_G.BlackthornesTS, _G.BlackthornesEquipment, _G.BlackthornesFarmer, _G.BlackthornesPets = nil, nil, nil, nil
_G.C_EquipmentSet = nil
_G.UnitGUID = function(unit) if unit == "player" then return "Player-1-0000000A" end end
local ns = env.Load()
local WAND, BELT, POTION = 901, 902, 903
local fake = env.FakeBags({
    { bag = 0, slot = 1, id = WAND, name = "Sample Wand", quality = 2, price = 900 },
    { bag = 0, slot = 2, id = BELT, name = "Sample Belt", quality = 2, price = 700 },
    { bag = 0, slot = 3, id = BELT, name = "Sample Belt", quality = 2, price = 700 },
})
env.Enable(ns)
local Verdicts, Bags = ns.Verdicts, ns.Bags
local function Keeps(id, slot) return Verdicts:KeepsCopy(id, 0, slot) end

-- 1. The window is shut and the bags were never read.
check("a plain item is not kept", Keeps(WAND, 1) == false, tostring(Keeps(WAND, 1)))
check("another item's slot: no answer", Keeps(WAND, 2) == nil)
check("an empty slot: no answer", Keeps(WAND, 9) == nil)
check("no slot or no item: no answer", Verdicts:KeepsCopy(WAND) == nil and Verdicts:KeepsCopy() == nil)

-- 2.
ns.Learning:Learn(WAND, "keep")
check("bought back", Keeps(WAND, 1) == true)
Verdicts:SetRuleOn("buyback", false)
check("bought back, with that rule off", Keeps(WAND, 1) == false)
Verdicts:SetRuleOn("buyback", true)
ns.Learning:Forget(WAND)
for _, choice in ipairs({ "keep", "bank" }) do
    Verdicts:SetChoice(WAND, choice)
    check("Always " .. choice, Keeps(WAND, 1) == true)
end
Verdicts:SetChoice(WAND, "sell")
check("Always sell", Keeps(WAND, 1) == false)
Verdicts:SetChoice(WAND, nil)

-- 3.
_G.C_EquipmentSet = {
    GetEquipmentSetIDs = function() return { 1 } end,
    GetEquipmentSetInfo = function() return "Tank" end,
    GetItemIDs = function() return { [6] = BELT } end,
}
env.Fire("EQUIPMENT_SETS_CHANGED")
check("the set's copy is kept", Keeps(BELT, 2) == true)
check("a spare beside it is not", Keeps(BELT, 3) == false)
_G.C_EquipmentSet = nil
env.Fire("EQUIPMENT_SETS_CHANGED")
check("the set is gone", Keeps(BELT, 2) == false)

-- 4.
fake.Put({ bag = 0, slot = 4, id = POTION, name = "Sample Potion", count = 20, price = 50 })
fake.Put({ bag = 0, slot = 5, id = POTION, name = "Sample Potion", count = 11, price = 50 })
env.Fire("BAG_UPDATE_DELAYED")
ns.KeepHere:Set(POTION, 20)
check("a number: the stack it keeps", Keeps(POTION, 4) == true)
check("and the stack past it goes", Keeps(POTION, 5) == false)
ns.KeepHere:Set(POTION, nil)

-- 5.
_G.BlackthornesTS = { Butler = { Advise = function(_, item)
    if tonumber(item) == POTION or tostring(item):find("item:" .. POTION) then
        return { mailTo = "Mira Vale", mailCount = 11 }
    end
end } }
Verdicts:Changed(true)
check("an alt's share alone is no keep", Keeps(POTION, 4) == false)
ns.Learning:Learn(POTION, "keep")
check("bought back, with a share for an alt: the rest is kept", Keeps(POTION, 4) == true)
ns.Learning:Forget(POTION)
_G.BlackthornesTS = { Butler = { Advise = function() return { need = 5 } end } }
local For = ns.ListRules.For
ns.ListRules.For = function(_, id) return id == POTION and { name = "Pots", mailTo = "Mira Vale" } or nil end
Verdicts:Changed(true)
check("a list mails the spare: what the queue needs is kept", Keeps(POTION, 4) == true)
ns.ListRules.For = For
_G.BlackthornesTS = nil

-- 6.
fake.Put({ bag = 0, slot = 1, id = WAND, name = "Sample Wand", quality = 2, price = 0, noValue = true })
env.Fire("BAG_UPDATE_DELAYED")
Verdicts:Changed(true)
check("vendors won't buy it: not kept for that", Keeps(WAND, 1) == false)

-- A set's copy and a spare that no vendor buys share a row.
for slot = 2, 3 do
    fake.Put({ bag = 0, slot = slot, id = BELT, name = "Sample Belt", quality = 2, price = 0, noValue = true })
end
_G.C_EquipmentSet = {
    GetEquipmentSetIDs = function() return { 1 } end,
    GetEquipmentSetInfo = function() return "Tank" end,
    GetItemIDs = function() return { BELT } end,
}
env.Fire("BAG_UPDATE_DELAYED")
env.Fire("EQUIPMENT_SETS_CHANGED")
check("no vendor buys it: the set's copy is kept, the spare is not",
    Keeps(BELT, 2) == true and Keeps(BELT, 3) == false)
_G.C_EquipmentSet = nil
for slot = 2, 3 do fake.Put({ bag = 0, slot = slot, id = BELT, name = "Sample Belt", quality = 2, price = 700 }) end
env.Fire("BAG_UPDATE_DELAYED")
env.Fire("EQUIPMENT_SETS_CHANGED")

-- 7. Two belts, one kept by number; a third comes with the window shut.
ns.KeepHere:Set(BELT, 1)
check("one belt of two is kept", Keeps(BELT, 2) ~= Keeps(BELT, 3))
fake.Put({ bag = 0, slot = 6, id = BELT, name = "Sample Belt", quality = 2, price = 700 })
env.Fire("BAG_UPDATE_DELAYED")
local kept = 0
for _, slot in ipairs({ 2, 3, 6 }) do if Keeps(BELT, slot) then kept = kept + 1 end end
check("a new spare is known at once, still one kept", kept == 1, kept)

local reads, readSlot = 0, Bags.ReadSlot
Bags.ReadSlot = function(...) reads = reads + 1 return readSlot(...) end
for _ = 1, 10 do Keeps(BELT, 2) end
check("asked again, the bags are not read again", reads == 10, reads)
Bags.ReadSlot = readSlot

local redrawn = 0
local changed = Verdicts.BagsChanged
Verdicts.BagsChanged = function(...) redrawn = redrawn + 1 return changed(...) end
Bags:Scan()
check("the window still hears that the bags changed", redrawn == 1, redrawn)
Verdicts.BagsChanged = changed

Verdicts.Judge, changed = function() error("boom") end, Verdicts.Judge
Verdicts:Changed(true)
local ok, answer = pcall(Keeps, BELT, 2)
check("an error is no answer, never raised", ok and answer == nil)
Verdicts.Judge = changed

suite.done()
