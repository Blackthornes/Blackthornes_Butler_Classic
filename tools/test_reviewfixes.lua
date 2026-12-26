-- Bugs found reading the whole addon (2026-12-21), each played out the
-- way it went wrong.
--
-- What must hold:
--   1. Extra pet food stays when the bank alt is on another realm or
--      side, where the game won't mail (it went under Auction).
--   3. Gear on the Always bank list stays in the bank, also when it is an
--      upgrade to wear now.
--   9. A mail Butler filled, then sent to another name or with less in
--      it, is written down as it went.

local dir = lfs_cwd .. "/tools/testenv.lua"
local suite = dofile(dir).NewSuite("reviewfixes")

local ME, BANK, ALLY = "Player-1-0000AAAA", "Player-1-0000BBBB", "Player-1-0000CCCC"

local function Start(items, holdings, butler)
    _G.BlackthornesPets, _G.BlackthornesEquipment, _G.BlackthornesTS = nil, nil, nil
    local env = dofile(dir)
    local ns = env.Load()
    local fake = env.FakeBags(items)
    _G.UnitGUID = function(unit) if unit == "player" then return ME end end
    _G.UnitName = function() return "Mia" end
    butler = butler or {}
    butler.Advise = butler.Advise or function() end
    butler.Holdings = function() return holdings end
    _G.BlackthornesTS = { Butler = butler }
    env.Enable(ns)
    ns.UI:Show("bags")
    return env, ns, fake
end

local function Me(bags)
    return { key = ME, name = "Mia Vale", short = "Mia Vale", realm = "R", faction = "Horde", isCurrent = true,
        playing = true, bags = bags or {}, bank = {}, mail = {} }
end
local function Alt(key, name, bags, faction)
    return { key = key, name = name, short = name, realm = "R", faction = faction or "Horde",
        bags = bags or {}, bank = {}, mail = {} }
end

local function Row(ns, itemID)
    for _, group in ipairs(ns.Verdicts:Groups()) do
        for _, row in ipairs(group.rows) do if row.itemID == itemID then return row end end
    end
end

local MEAT = { bag = 0, slot = 1, id = 2287, name = "Haunch of Meat", count = 10, price = 6, stack = 20,
    class = 0, subclass = 5 }

-- 1. Extra pet food and a bank alt the mail can't reach.
do
    local _, ns = Start({ MEAT }, { Me(), Alt(BANK, "Banky Vault"), Alt(ALLY, "Ally Vault", nil, "Alliance") },
        { Advise = function() return { auction = 500, market = 500 } end })
    _G.BlackthornesPets = { Butler = { Advise = function()
        return { eats = true, buff = false, hours = 2, count = 10, keepAll = 0, keep = 0, extra = 10 }
    end } }
    local function With(name)
        ns.BankAlt:SetName(name)
        ns.Verdicts:Changed(true)
        return Row(ns, 2287)
    end
    local row = With("Banky Vault")
    suite.check("extra pet food goes to a bank alt here", row.verdict == "mail" and row.mailTo == "Banky Vault",
        row.verdict)
    row = With("Ally Vault")
    suite.check("and stays with one the mail can't reach", row.verdict == "keep", row.verdict)
end

-- 3. Always bank and an upgrade to wear now.
do
    local sword = { bag = 0, slot = 1, id = 700, name = "Good Sword", quality = 2, price = 500, class = 2,
        subclass = 7, equipLoc = "INVTYPE_WEAPON" }
    local _, ns, fake = Start({ sword }, { Me() })
    _G.BlackthornesEquipment = { Butler = { Advise = function() return { upgrade = "now", gain = 12 } end } }
    local tab = ns.Errands.BankBagIDs()[1]
    local slots = _G.C_Container.GetContainerNumSlots
    _G.C_Container.GetContainerNumSlots = function(bag) if bag == tab then return 28 end return slots(bag) end
    fake.bags[tab] = fake.bags[tab] or {}
    fake.bags[tab][1] = fake.bags[0][1]
    fake.bags[0][1] = nil
    ns.Bags:Scan()
    ns.Errands.bankOpen = true
    ns.Verdicts:Changed(true)
    suite.check("an upgrade in the bank is offered", #ns.Errands:BankUpgrades() == 1)
    ns.Verdicts:SetChoice(700, "bank")
    suite.check("not once it is on the Always bank list", #ns.Errands:BankUpgrades() == 0)
    suite.check("so Take From Bank has nothing", ns.Errands:Offers().fromBank == 0)
end

-- 9. A filled mail the player changed before Send.
do
    local _, ns = Start({}, { Me(), Alt(BANK, "Bob Reed"), Alt(ALLY, "Cara Finch") })
    local errands = ns.Errands
    errands.hookedSend = true
    local form = {}
    _G.GetSendMailItem = function(slot) if form[slot] then return "x", form[slot][1], 1, form[slot][2] end end
    _G.GetSendMailMoney = function() return 0 end
    local function Send(to, attached)
        ns.db.upgradeMailed = nil
        errands.sending, errands.sendingFull = "Bob Reed", "Bob Reed"
        errands.sendingUpgrades = { { itemID = 700, count = 2 } }
        errands.filled = { ["Bob Reed"] = true }
        form = attached
        errands:OnSendMail(to, errands.SUBJECT)
        errands:Sent()
        return ns.db.upgradeMailed and ns.db.upgradeMailed[700]
    end
    local note = Send("Bob Reed", { { 700, 2 } })
    suite.check("a mail sent as filled is written down", note and note.to == "Bob Reed" and note.count == 2)
    note = Send("bob reed-Somewhere", { { 700, 2 } })
    suite.check("also with a realm after the name", note and note.count == 2)
    note = Send("Bob Reed", { { 700, 1 } })
    suite.check("one taken out is not counted", note and note.count == 1, note and note.count)
    note = Send("Cara Finch", { { 700, 2 } })
    suite.check("sent to another name, Bob gets no note", note == nil, note and note.to)
    suite.check("and Bob's mail is offered again", not errands.filled["Bob Reed"])
end

suite.done()
