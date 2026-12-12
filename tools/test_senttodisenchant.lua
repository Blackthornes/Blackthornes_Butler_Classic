-- Items mailed to the disenchanter were sent on again there (a player's
-- report, 2026-12-04): Butler told one character to mail gear to the
-- disenchanter, and on the disenchanter the bank alt rule told them to mail
-- it on to the bank alt. Nothing remembered why it had been sent.
--
-- What must hold:
--   1. A mail Butler filled for the disenchanter writes down what went to
--      be broken, under that character's GUID.
--   2. On the disenchanter, what was sent there is under Disenchant, not
--      mailed to the bank alt or put up for auction.
--   3. The same for an item on the sender's Always disenchant list.
--   4. Once broken, a new copy gets Butler's usual verdict again.
--   5. A GUID the client won't read means nothing is read or written.
--   6. A character that can't break it gets the usual rules.

local env = dofile(lfs_cwd .. "/tools/testenv.lua")
local suite = env.NewSuite("senttodisenchant")

local ns = env.Load()
local SWORD, CLOAK = 3000, 3010
local sword = { bag = 0, slot = 1, id = SWORD, name = "Fine Sword", quality = 2, price = 500, class = 2, bind = 2 }
local cloak = { bag = 0, slot = 2, id = CLOAK, name = "Fine Cloak", quality = 2, price = 400, class = 4, bind = 2 }
local fake = env.FakeBags({ sword, cloak })

local ME, DEE, BANK = "Player-1-0000AAAA", "Player-1-0000DDDD", "Player-1-0000BBBB"
local playing = ME
_G.UnitGUID = function(unit) if unit == "player" then return playing end end
_G.UnitName = function(unit)
    if unit == "player" then return playing == DEE and "Dee" or "Mira" end
end

local filled = {}
_G.BlackthornesTS = { Butler = {
    Advise = function(_, id)
        local here = playing == DEE
        if id == SWORD then
            -- Breaks for more than it sells; only Dee can break it.
            return { disenchant = 900, auction = 600, canDisenchant = here, disenchanter = "Dee Chanter",
                enchanter = not here and "Dee Chanter" or nil }
        end
        if id == CLOAK then
            -- Sells for more than it breaks into.
            return { disenchant = 300, auction = 5000, canDisenchant = here,
                enchanter = not here and "Dee Chanter" or nil }
        end
    end,
    Holdings = function()
        return {
            { key = ME, short = "Mira Stone", realm = "R", faction = "Horde", isCurrent = playing == ME },
            { key = DEE, short = "Dee Chanter", realm = "R", faction = "Horde", isCurrent = playing == DEE },
            { key = BANK, short = "Banky Vault", realm = "R", faction = "Horde" },
        }
    end,
    FillMail = function(_, name, list)
        filled[#filled + 1] = { name = name, items = list }
        return true
    end,
    Mailbox = function() end,
} }
env.Enable(ns)
local Verdicts, Errands, UI = ns.Verdicts, ns.Errands, ns.UI

-- A bank alt that takes everything first (the usual pick), gear too.
ns.BankAlt:SetName("Banky Vault")

local function Row(name)
    for _, group in ipairs(Verdicts:Groups()) do
        for _, row in ipairs(group.rows) do
            if row.name == name then return row end
        end
    end
end

local function Rescan()
    ns.Bags:Scan()
    Verdicts:Changed(true)
end

local function Become(guid)
    playing = guid
    Rescan()
end

UI:Show("bags")
Verdicts:Changed(true)
Verdicts:SetChoice(CLOAK, "disenchant")
local row = Row("Fine Sword")
suite.check("on the sender: mail the sword to the disenchanter",
    row and row.verdict == "mail" and row.mailTo == "Dee Chanter", row and row.verdict, row and row.mailTo)
row = Row("Fine Cloak")
suite.check("on the sender: the listed cloak goes to the enchanter",
    row and row.verdict == "mail" and row.mailTo == "Dee Chanter", row and row.verdict, row and row.mailTo)

-- 1. The mail goes.
env.Fire("MAIL_SHOW")
local ok = Errands:FillMail("Dee Chanter")
suite.check("the mail is filled", ok and filled[1] and #filled[1].items == 2)
_G.GetSendMailItem = function(slot)
    if slot == 1 then return "Fine Sword", SWORD, 134400, 1 end
    if slot == 2 then return "Fine Cloak", CLOAK, 134400, 1 end
end
Errands:OnSendMail("Dee Chanter", Errands.SUBJECT)
fake.bags[0][1], fake.bags[0][2] = nil, nil
Errands.hookedSend = true
env.Fire("MAIL_SEND_SUCCESS")
env.Fire("MAIL_CLOSED")
_G.GetSendMailItem = nil
local saved = ns.db.sentToDisenchant and ns.db.sentToDisenchant[DEE]
suite.check("written down under the disenchanter's GUID",
    saved and saved[SWORD] and saved[SWORD].count == 1 and saved[CLOAK] and saved[CLOAK].count == 1)

-- 2. On the disenchanter, both arrive.
fake.Put(sword)
fake.Put(cloak)
Become(DEE)
row = Row("Fine Sword")
suite.check("on the disenchanter: the sword is under Disenchant",
    row and row.verdict == "disenchant", row and row.verdict, row and row.mailTo)
-- 3. Listed on the sender only, it still breaks here, though it sells for more.
row = Row("Fine Cloak")
suite.check("on the disenchanter: the listed cloak is under Disenchant",
    row and row.verdict == "disenchant", row and row.verdict, row and row.mailTo)

-- 4. The sword is broken; a new one is judged as usual.
fake.bags[0][1] = nil
Rescan()
suite.check("broken: the sword's note is gone", ns.db.sentToDisenchant[DEE][SWORD] == nil)
suite.check("the cloak's note stays", ns.db.sentToDisenchant[DEE][CLOAK] ~= nil)
fake.Put(sword)
Rescan()
row = Row("Fine Sword")
suite.check("a new sword gets the usual verdict", row and row.verdict == "mail" and row.mailTo == "Banky Vault",
    row and row.verdict, row and row.mailTo)

-- 5. Not sure who's playing: nothing read.
playing = nil
Rescan()
row = Row("Fine Cloak")
suite.check("no GUID: the cloak is not broken for a note", row and row.verdict ~= "disenchant", row and row.verdict)
suite.check("no GUID: the note is kept", ns.db.sentToDisenchant[DEE][CLOAK] ~= nil)

-- 6. Another character holding the cloak, which can't break it.
Become(BANK)
row = Row("Fine Cloak")
suite.check("on another character: no note, usual rules", row and row.verdict ~= "disenchant", row and row.verdict)

-- A mail to a name with no GUID writes nothing.
Verdicts:SentToDisenchant("Someone Else", { { itemID = SWORD, count = 1 } })
local keys = 0
for _ in pairs(ns.db.sentToDisenchant) do keys = keys + 1 end
suite.check("a name with no GUID writes nothing", keys == 1, keys)

-- 7. A new login (or a /reload) on the disenchanter: the note outlives the
-- window's first draw, which comes before the bags are read. It was wiped
-- there, and the sword went on to the bank alt again (found 2026-12-12).
local tsButler = _G.BlackthornesTS
ns = env.Load()
env.FakeBags({ sword })
playing = DEE
_G.UnitGUID = function(unit) if unit == "player" then return playing end end
_G.UnitName = function(unit) if unit == "player" then return "Dee" end end
_G.BlackthornesTS = tsButler
env.Enable(ns)
ns.BankAlt:SetName("Banky Vault")
-- Taken from the mailbox last time, so the note knows one is carried.
ns.db.sentToDisenchant = { [DEE] = { [SWORD] = { count = 1, at = time() - 3600, held = 1 } } }
suite.check("a new login: no bags read yet", next(ns.Bags.slots) == nil and ns.Bags.stale == true)
ns.UI:Show("bags")
local kept = ns.db.sentToDisenchant[DEE] and ns.db.sentToDisenchant[DEE][SWORD]
suite.check("a new login: the note outlives the window opening", kept ~= nil and kept.count == 1,
    kept and kept.count)
row = nil
for _, group in ipairs(ns.Verdicts:Groups()) do
    for _, each in ipairs(group.rows) do
        if each.name == "Fine Sword" then row = each end
    end
end
suite.check("a new login: the sword is still under Disenchant", row and row.verdict == "disenchant",
    row and row.verdict, row and row.mailTo)
-- Broken after that, the note still goes.
fake = env.FakeBags({})
ns.Bags:Scan()
suite.check("a new login: broken, the note goes", ns.db.sentToDisenchant[DEE][SWORD] == nil)

_G.BlackthornesTS = nil
suite.done()
