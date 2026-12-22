-- Bugs found reading the whole addon (2026-12-21), each played out the
-- way it went wrong.
--
-- What must hold:
--   1. Extra pet food stays when the bank alt is on another realm or
--      side, where the game won't mail (it went under Auction).
--   2. A Pet Food rule of Bank or Sell leaves what this character's craft
--      queue needs (Move to Bank and Take From Bank offered it in turn).
--   3. Gear on the Always bank list stays in the bank, also when it is an
--      upgrade to wear now.
--   4. The Right Now card says Move to Bank when the bank opens with
--      Butler already up.
--   5. A restock ask is done once mailed, also when the one who asked has
--      a new name.
--   6. Its row names the character that was asked.
--   7. Turning Butler Bank off at the banker gives back the game's bank,
--      still open.
--   8. The Everyone tab's hover never lists counts with no name.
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

-- 2. A Pet Food rule and the craft queue.
do
    local need = 10
    local _, ns = Start({ MEAT }, { Me() }, {
        Advise = function() return { need = need } end,
        FromBank = function() return { [2287] = 10 } end,
    })
    _G.BlackthornesPets = { Butler = { Advise = function()
        return { eats = true, buff = false, hours = 2, count = 10 }
    end } }
    for _, rule in ipairs({ "bank", "sell" }) do
        ns.Kinds:SetRule("petFood", rule)
        need = 10
        ns.Verdicts:Changed(true)
        local row = Row(ns, 2287)
        suite.check(rule .. ": food the craft queue needs stays", row.verdict == "keep", row.verdict)
        ns.Errands.bankOpen = true
        suite.check(rule .. ": nothing to move to the bank", #ns.Errands:ToBank() == 0)
        ns.Errands.bankOpen = false
        need = 0
        ns.Verdicts:Changed(true)
        suite.check(rule .. ": the rule holds without a craft", Row(ns, 2287).verdict == rule, Row(ns, 2287).verdict)
    end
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

-- 4. Right Now at a bank opened with Butler already up.
do
    local env, ns = Start({ { bag = 0, slot = 1, id = 403, name = "Linen Cloth", quality = 1, price = 13,
        count = 20 } }, { Me() })
    ns.db.rightNow = true
    ns.Verdicts:SetChoice(403, "bank")
    ns.UI:Show()
    local function Bank()
        for _, line in ipairs(ns.UI.list.data) do
            if line.type == "now" and line.key == "bank" then return line end
        end
    end
    local away = Bank()
    env.Fire("BANKFRAME_OPENED")
    local there = Bank()
    suite.check("Right Now changes as the bank opens", there and there.lit and not (away and away.lit),
        there and there.title)
    env.Fire("BANKFRAME_CLOSED")
    suite.check("and back as it closes", not (Bank() and Bank().lit))
end

-- 5 and 6. Restock asks after a new name, and who was asked.
do
    local BAND = 1251
    local band = { bag = 0, slot = 1, id = BAND, name = "Linen Bandage", count = 40, price = 5, stack = 20,
        class = 0, subclass = 7 }
    local _, ns = Start({ band }, { Me({ [BAND] = 40 }), Alt(BANK, "Ana Newname") })
    ns.Bags:Scan()
    ns.db.restockAsks = { { from = ME, fromName = "Mia Vale", to = "Ana Oldname", toGUID = BANK,
        itemID = BAND, count = 20 } }
    local ask = ns.Restock:AsksHere()[1]
    suite.check("the mail goes to the new name", ask and ask.to == "Ana Newname", ask and ask.to)
    ns.Restock:Mailed("Bob Reed", { [BAND] = 20 })
    suite.check("a mail to someone else leaves the ask", #ns.db.restockAsks == 1)
    ns.Restock:Mailed(ask.to, { [BAND] = 20 })
    suite.check("and the ask is done once it went", #ns.db.restockAsks == 0)

    local ana, bob = Alt(BANK, "Ana Stone", { [BAND] = 20 }), Alt(ALLY, "Bob Reed", { [BAND] = 60 })
    band.count = 1
    _, ns = Start({ band }, { Me({ [BAND] = 1 }), ana, bob })
    ns.Bags:Scan()
    ns.Restock:Set(BAND, 15)
    ns.Restock:Ask(BAND, ana, 14)
    ns.Verdicts:Changed(true)
    local reason
    for _, row in ipairs(ns.Restock:Rows()) do
        if row.low and row.low.item == BAND then reason = ns.Restock.RowReason(row) end
    end
    suite.check("the row names who was asked", reason and reason:find("Asked Ana Stone to mail 14.", 1, true) ~= nil,
        reason)
end

-- 7. Butler Bank turned off at the banker.
do
    local _, ns, fake = Start({}, { Me() })
    _G.Enum = { BagIndex = { Bank = -1, CharacterBankTab_1 = 6, CharacterBankTab_6 = 11 } }
    fake.bags[6] = {}
    local game = dofile(dir).Stub({ _shown = true })
    _G.BankFrame = game
    local ended = 0
    _G.C_Bank = { CloseBankFrame = function() ended = ended + 1 end }
    ns.db.bagWindow = true
    ns.Errands.bankOpen = true
    ns.BankWindow:SetOn(true)
    suite.check("Butler Bank covers the game's", ns.BankWindow:IsShown() and ns.Veil:Covers(game))
    ns.BankWindow:SetOn(false)
    suite.check("off, it goes and the game's bank is back", not ns.BankWindow:IsShown() and not ns.Veil:Covers(game))
    suite.check("and the bank stays open", ended == 0 and ns.Errands.bankOpen == true, ended)
    ns.BankWindow:SetOn(true)
    ns.BankWindow:Close()
    suite.check("its close gem still ends the visit", ended == 1, ended)
    _G.C_Bank, _G.BankFrame, _G.Enum = nil, nil, nil
end

-- 8. The Everyone tab's hover.
do
    local cloth = { bag = 0, slot = 1, id = 501, name = "Linen Cloth", quality = 1, price = 13, count = 20 }
    local env, ns = Start({ cloth }, { Me(), Alt(BANK, "Ana Stone", { [501] = 3 }) })
    ns.db.bagWindow = true
    local window = ns.BagWindow
    window:Show()
    window:SetTab("everyone")
    window:Draw()
    local bare, named = {}, {}
    _G.GameTooltip.AddLine = function(_, text) bare[#bare + 1] = text end
    _G.GameTooltip.AddDoubleLine = function(_, left, right) named[#named + 1] = left .. ": " .. right end
    local function Hover()
        bare, named = {}, {}
        for _, square in ipairs(env.Descendants(window.frame)) do
            local item = rawget(square, "bfrItem")
            if item and item.holders and square:IsShown() then square:GetScript("OnEnter")(square) return true end
        end
    end
    suite.check("the Everyone tab has a square", Hover())
    suite.check("who has it is said once", #bare == 0 and #named == 0, table.concat(bare, "; "))
    ns.db.whoHas = false
    Hover()
    suite.check("with Who Has It off, each count has a name", #bare == 0 and #named == 2
        and table.concat(named, "; "):find("Ana Stone: 3", 1, true) ~= nil, table.concat(named, "; "))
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
