-- Tradeskills' disenchanter (the owner asked 2026-10-11: "butler should
-- follow the mail disenchantable ... setting from Tradeskills for your DE
-- character when suggesting mails").
--
-- What must hold:
--   1. Gear Tradeskills names its `disenchanter` for goes under Mail to
--      them, even when the auction house pays more, with a Fill mail target.
--   2. A soulbound copy is never mailed, and the character playing never
--      gets mail.
--   3. Keeping still wins: an upgrade here stays.
--   4. With nobody typed in Tradeskills, nothing changes.
--   5. With "Always Disenchant" unticked (the default), only when breaking
--      it pays as much as selling it (a player asked, 2026-10-16).

local env = dofile(lfs_cwd .. "/tools/testenv.lua")
local suite = env.NewSuite("disenchantermail")

local ns = env.Load()
env.FakeBags({
    { bag = 0, slot = 1, id = 601, name = "Ridge Cleaver", quality = 2, price = 400 },
    { bag = 0, slot = 2, id = 602, name = "Dire Wand", quality = 2, price = 300, bound = true },
    { bag = 0, slot = 3, id = 603, name = "Linen Cloth", quality = 1, price = 13, count = 20 },
    { bag = 0, slot = 4, id = 604, name = "Pearl Boots", quality = 2, price = 300 },
    { bag = 0, slot = 5, id = 604, name = "Pearl Boots", quality = 2, price = 300 },
    { bag = 0, slot = 6, id = 604, name = "Pearl Boots", quality = 2, price = 300 },
})
env.Enable(ns)
-- 1 to 4 tick "Always Disenchant"; 5 checks the default.
ns.db.disenchantAnyPrice = true

local Verdicts = ns.Verdicts

local function Find(name)
    for _, group in ipairs(Verdicts:Groups()) do
        for _, row in ipairs(group.rows) do
            if row.name == name then return row end
        end
    end
end

local typed, upgrade, auction = "Dusty Anvil", false, 50000
local marked, boots = nil, 500
_G.BlackthornesTS = { Butler = {
    Advise = function(_, id)
        if id == 601 or id == 602 then
            return { auction = auction, disenchant = 900, canDisenchant = false, disenchanter = typed }
        end
        if id == 604 then
            return { auction = boots, disenchant = 900, canDisenchant = false,
                disenchanter = marked and typed or nil, disenchanterCount = marked }
        end
        if id == 603 then return { auction = 40 } end
    end,
} }
_G.BlackthornesEquipment = { Butler = { Advise = function(_, link)
    local id = tonumber(tostring(link):match("item:(%d+)"))
    if id ~= 601 then return nil end
    if upgrade then return { upgrade = "now", gain = 5 } end
end } }

-- 1. Mailed to the disenchanter, though the auction house pays more.
ns.UI:Show()
Verdicts:Changed(true)
local cleaver = Find("Ridge Cleaver")
suite.check("gear for the disenchanter goes under Mail", cleaver.verdict == "mail", cleaver.verdict)
suite.check("addressed to them", cleaver.mailTo == "Dusty Anvil", cleaver.mailTo)
suite.check("saying why", cleaver.reason:find("For your disenchanter: mail to Dusty Anvil", 1, true) ~= nil,
    cleaver.reason)
suite.check("cloth is not touched", Find("Linen Cloth").verdict ~= "mail")

-- 2. Never soulbound, never the character playing.
suite.check("a soulbound copy is never mailed", Find("Dire Wand").verdict ~= "mail", Find("Dire Wand").verdict)
local isMe = ns.Errands.IsMe
ns.Errands.IsMe = function(_, name) return name == "Dusty Anvil" end
Verdicts:Changed(true)
suite.check("never to the character playing", Find("Ridge Cleaver").verdict ~= "mail")
ns.Errands.IsMe = isMe

-- 3. Keeping wins.
upgrade = true
Verdicts:Changed(true)
suite.check("an upgrade here is kept", Find("Ridge Cleaver").verdict == "keep", Find("Ridge Cleaver").verdict)
upgrade = false

-- 4. Nobody typed: the old verdict (the auction house pays most).
typed = nil
Verdicts:Changed(true)
suite.check("nobody typed: no disenchanter mail", Find("Ridge Cleaver").verdict == "auction",
    Find("Ridge Cleaver").verdict)

-- 5. Unticked: the auction house pays more, so it goes to auction.
typed = "Dusty Anvil"
Verdicts:SetAlwaysDisenchant(false)
suite.check("selling pays more: not mailed", Find("Ridge Cleaver").verdict == "auction",
    Find("Ridge Cleaver").verdict)
auction = 500
Verdicts:Changed(true)
suite.check("breaking it pays more: mailed", Find("Ridge Cleaver").verdict == "mail",
    Find("Ridge Cleaver").verdict)

-- 6. Crafted gear: only as many as the craft queue marked Disenchant (a
-- player's report, 2026-12-30: none of it went).
local function Boots()
    local mailed, others = 0, 0
    for _, group in ipairs(Verdicts:Groups()) do
        for _, row in ipairs(group.rows) do
            if row.itemID == 604 then
                if group.verdict == "mail" then mailed = mailed + row.count else others = others + row.count end
            end
        end
    end
    return mailed, others
end
Verdicts:Changed(true)
local mailed, others = Boots()
suite.check("none marked: none go to the disenchanter", mailed == 0 and others == 3, mailed .. " " .. others)
marked = 2
Verdicts:Changed(true)
mailed, others = Boots()
suite.check("two marked: two go and one stays", mailed == 2 and others == 1, mailed .. " " .. others)
local sending = 0
for _, recipient in ipairs(ns.Errands:Recipients()) do
    for _, item in ipairs(recipient.to == typed and recipient.items or {}) do
        if item.itemID == 604 then sending = sending + item.count end
    end
end
suite.check("Fill Mail sends the two", sending == 2, sending)
boots = 5000
Verdicts:Changed(true)
suite.check("they go though the auction house pays more: the player marked them", (Boots()) == 2)
boots = 500
marked = 5
Verdicts:Changed(true)
suite.check("never more than are carried", (Boots()) == 3)

suite.done()
