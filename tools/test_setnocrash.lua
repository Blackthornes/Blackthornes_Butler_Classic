-- A player's report (2026-12-14): on a Mac the whole game closed with
-- "ERROR #134: stack overwrite detected" at login or at the bank, inside
-- C_EquipmentSet.GetItemLocations, called from Butler while it judged the
-- bags for a saved gear set. A pcall can't stop the client itself from
-- crashing, so Butler must never call it.
--
-- What must hold:
--   1. Judging bags with a saved set never calls GetItemLocations.
--   2. Set gear in the bags is still kept.
--   3. The source never names GetItemLocations again.

local env = dofile(lfs_cwd .. "/tools/testenv.lua")
local suite = env.NewSuite("setnocrash")

local ns = env.Load()
env.FakeBags({
    { bag = 0, slot = 1, id = 4253, name = "Toughened Leather Gloves", quality = 2, price = 400 },
    { bag = 0, slot = 2, id = 2318, name = "Light Leather", quality = 1, price = 10, count = 4 },
})
local crashed = 0
C_EquipmentSet = {
    GetEquipmentSetIDs = function() return { 2 } end,
    GetEquipmentSetInfo = function(id) return id == 2 and "Tank" or nil end,
    GetItemIDs = function(id) return id == 2 and { [10] = 4253 } or {} end,
    -- The game's own crash: a pcall would not catch it.
    GetItemLocations = function() crashed = crashed + 1 end,
}
env.Enable(ns)
local Verdicts = ns.Verdicts

-- 1. and 2.
env.Fire("BANKFRAME_OPENED")
Verdicts:SetsChanged()
Verdicts:Changed(true)
local verdict, why = Verdicts:Judge(ns.Bags.ReadSlot(0, 1))
suite.check("judging the bags never asks where set pieces are", crashed == 0, tostring(crashed))
suite.check("the set's gloves in the bags are kept", why == "In your Tank equipment set", tostring(why))

-- 3.
for _, file in ipairs({ "Logic/Verdicts.lua", "Logic/Items.lua", "Logic/Bags.lua" }) do
    local handle = io.open(lfs_cwd .. "/" .. file, "r")
    local text = handle and handle:read("*a") or ""
    if handle then handle:close() end
    suite.check(file .. " never names GetItemLocations", not text:find("GetItemLocations", 1, true))
end

C_EquipmentSet = nil
suite.done()
