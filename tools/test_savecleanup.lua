-- Saved data kept by character key, and let go when it is done with
-- (the speed and save check, 2026-12-15).
--
-- What must hold:
--   1. Gold on its way is kept under the character's GUID, so a rename
--      keeps it counted. A note kept under the name before still counts,
--      and moves to the GUID when read: nothing is lost.
--   2. Notes past 30 days (gold and alt upgrades) are let go at login,
--      whoever they were for; a fresh note for a character on another
--      realm, or never seen by Tradeskills, stays.
--   3. Forget Character (Tradeskills' Characters tab) drops what Butler
--      keeps under that GUID and nothing of anyone else's; skipped spells
--      stay. Never the character playing, and nothing while the client
--      won't say who is playing.
--   4. Clear Items lets go of gold notes kept under the GUID too.
local env = dofile(lfs_cwd .. "/tools/testenv.lua")
local suite = env.NewSuite("savecleanup")
local ns = env.Load()
local fake = env.FakeBags({})
fake.money = 500 * 10000
local G = 10000
local now = 5000000
_G.time = function() return now end
local ME, BOB, ANA, FAR = "Player-1-AAAA", "Player-1-BBBB", "Player-1-CCCC", "Player-2-DDDD"
local playing = ME
_G.UnitGUID = function(unit) if unit == "player" then return playing end end
local holdings = {
    { key = ME, short = "Me Here", realm = "R", faction = "Horde", isCurrent = true, gold = 500 * G, goldAt = now },
    { key = BOB, short = "Bob Stone", realm = "R", faction = "Horde", gold = 5 * G, goldAt = now - 7200 },
    { key = ANA, short = "Ana Ash", realm = "R", faction = "Horde", gold = 40 * G, goldAt = now - 7200 },
}
local cleared = {}
_G.BlackthornesTS = { Butler = {
    Advise = function() end,
    Holdings = function() return holdings end,
    Mailbox = function() end,
    ClearHoldings = function(_, name)
        for _, entry in ipairs(holdings) do
            if entry.short == name then cleared[#cleared + 1] = entry.key return true, name end
        end
        return false, "unknown"
    end,
} }
ns.db.goldSent = {
    -- An old note by name, still fresh.
    ["Bob Stone"] = { { amount = 45 * G, at = now - 600, before = 5 * G } },
    -- An old note by name, long gone back.
    ["Old Gone"] = { { amount = 9 * G, at = now - 40 * 86400 } },
    -- A fresh note for a character on another realm.
    [FAR] = { { amount = 3 * G, at = now - 600, name = "Far Away" } },
}
ns.db.upgradeMailed = {
    [100] = { to = "Bob Stone", count = 1, at = now - 600 },
    [101] = { to = "Old Gone", count = 1, at = now - 40 * 86400 },
}
env.Enable(ns)
local Funds, Jobs, Verdicts = ns.Funds, ns.Jobs, ns.Verdicts
Funds:SetMinimum(50 * G)

-- 2. Login lets go of old notes only.
suite.check("a gold note past 30 days goes at login", ns.db.goldSent["Old Gone"] == nil)
suite.check("a fresh note for another realm stays", ns.db.goldSent[FAR] ~= nil)
suite.check("a fresh note by name stays", ns.db.goldSent["Bob Stone"] ~= nil)
suite.check("an upgrade note past 30 days goes at login", ns.db.upgradeMailed[101] == nil)
suite.check("a fresh upgrade note stays", ns.db.upgradeMailed[100] ~= nil)

-- 1. The old note by name still counts, and moves to the GUID.
Funds:Plan()
local bob = Funds:For("Bob Stone")
suite.check("an old note by name still counts", bob == nil, bob and bob.amount)
suite.check("it moved to his GUID", ns.db.goldSent[BOB] and ns.db.goldSent[BOB][1].amount == 45 * G
    and ns.db.goldSent["Bob Stone"] == nil)

-- A new send is kept under the GUID, with the name beside it.
Funds:Sent("Ana Ash", 10 * G, 40 * G, ANA)
suite.check("a new note is kept by GUID", ns.db.goldSent[ANA] and ns.db.goldSent[ANA][1].name == "Ana Ash"
    and ns.db.goldSent["Ana Ash"] == nil)
-- A fill carries the GUID through to the note.
holdings[4] = { key = "Player-1-EEEE", short = "Eve Low", realm = "R", faction = "Horde", gold = 0, goldAt = now }
Funds:Changed()
suite.check("the plan knows the GUID", Funds:For("Eve Low") and Funds:For("Eve Low").key == "Player-1-EEEE")
Funds:Filled("Eve Low", 50 * G)
Funds:MailWent("Eve Low", 50 * G)
suite.check("the sent mail is kept under it", ns.db.goldSent["Player-1-EEEE"]
    and ns.db.goldSent["Player-1-EEEE"][1].amount == 50 * G)
holdings[4] = nil

-- Bob is renamed: his gold on its way still counts.
holdings[2].short = "Bob Newname"
Funds:Changed()
suite.check("renamed, his gold on its way still counts", Funds:For("Bob Newname") == nil,
    Funds:For("Bob Newname") and Funds:For("Bob Newname").amount)

-- 3. Forget Character.
ns.db.myCharacters = { [ME] = { name = "Me Here" }, [BOB] = { name = "Bob Newname" }, [ANA] = { name = "Ana Ash" } }
ns.db.bankCopies = { [BOB] = { at = 1, items = { [5] = 2 } }, [ANA] = { at = 1, items = {} } }
ns.db.sentToDisenchant = { [BOB] = { [7] = { count = 1, at = now } } }
ns.db.classTrainingData = {
    prices = { [1] = 10 }, notTaught = {}, trainers = {},
    characters = { [BOB] = { name = "Bob Newname" }, [ANA] = { name = "Ana Ash" } },
    learned = { [BOB] = { [1] = true } },
    skipped = { [BOB] = { [1] = now } },
    skippedLines = { [BOB] = { [1] = now } },
}
ns.db.goldGoalsData = { prices = {}, characters = {
    [BOB] = { name = "Bob Newname", level = 20, goals = {}, realm = "R", faction = "Horde" },
    [ANA] = { name = "Ana Ash", level = 30, goals = {}, realm = "R", faction = "Horde" },
} }
local ok, why = Jobs:ForgetCharacter(ME)
suite.check("never the character playing", ok == false and why == "playing" and ns.db.myCharacters[ME] ~= nil)
playing = nil
ok, why = Jobs:ForgetCharacter(BOB)
suite.check("nothing while the client won't say who is playing", ok == false and why == "unsure"
    and ns.db.myCharacters[BOB] ~= nil and ns.db.goldSent[BOB] ~= nil)
playing = ME
ok = Jobs:ForgetCharacter(BOB)
suite.check("forgotten", ok == true)
suite.check("his name goes from the list", ns.db.myCharacters[BOB] == nil)
suite.check("his bank copy goes", ns.db.bankCopies[BOB] == nil)
suite.check("what went to him to break goes", ns.db.sentToDisenchant[BOB] == nil)
suite.check("his training record goes", ns.db.classTrainingData.characters[BOB] == nil
    and ns.db.classTrainingData.learned[BOB] == nil)
suite.check("gold on its way to him goes", ns.db.goldSent[BOB] == nil)
suite.check("his gold goals note goes (All Characters stops listing him)",
    ns.db.goldGoalsData.characters[BOB] == nil and ns.db.goldGoalsData.characters[ANA] ~= nil)
suite.check("his skipped spells stay", ns.db.classTrainingData.skipped[BOB] ~= nil
    and ns.db.classTrainingData.skippedLines[BOB] ~= nil)
suite.check("prices learned at trainers stay", ns.db.classTrainingData.prices[1] == 10)
suite.check("everyone else is kept", ns.db.myCharacters[ME] and ns.db.myCharacters[ANA]
    and ns.db.bankCopies[ANA] and ns.db.classTrainingData.characters[ANA] and ns.db.goldSent[ANA]
    and ns.db.goldSent[FAR])
suite.check("a GUID never seen is fine", Jobs:ForgetCharacter("Player-9-ZZZZ") == true)
suite.check("nonsense is refused", Jobs:ForgetCharacter(nil) == false and Jobs:ForgetCharacter("") == false)
suite.check("the global reaches it", _G.BlackthornesButler.Jobs.ForgetCharacter == Jobs.ForgetCharacter)

-- 4. Clear Items lets go of the note under the GUID.
ok, why = Jobs:ClearItems("Ana Ash")
suite.check("Clear Items clears Ana", ok == true and cleared[#cleared] == ANA, tostring(why))
suite.check("her note by GUID goes too", ns.db.goldSent[ANA] == nil)
suite.check("the other realm's note stays", ns.db.goldSent[FAR] ~= nil)

-- 2 again: a long time later, every note has gone back.
now = now + 31 * 86400
Funds:TrimSent()
Verdicts:TrimMailed()
suite.check("31 days on, the last gold note goes", next(ns.db.goldSent) == nil)
suite.check("and the last upgrade note", next(ns.db.upgradeMailed) == nil)

suite.done()
