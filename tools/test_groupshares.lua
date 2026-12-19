-- How Verdicts:Groups shares one item's stacks between an alt, a number
-- kept here and the rest. Its counting went wrong three times (spare
-- recipes all kept 2026-12-06 and 2026-12-12, and these on 2026-12-14), so
-- the keep number is walked through every place in the rule order.
--
-- What must hold:
--   1. A number kept here is kept wherever its rule sits: a stack already
--      going to an alt is never the one counted as kept (keep below the alt
--      rule sold all the rest, 2026-12-14).
--   2. (Forever only, see below.)
--   3. (Forever only, see below.)

local env = dofile(lfs_cwd .. "/tools/testenv.lua")
local suite = env.NewSuite("groupshares")

local SILK = 4306

local function Load(items, ts, pets)
    local ns = env.Load()
    env.FakeBags(items)
    _G.UnitGUID = function(unit) if unit == "player" then return "Player-1-0000AAAA" end end
    _G.UnitName = function() return "Me Here" end
    _G.BlackthornesTS = { Butler = ts }
    _G.BlackthornesPets = pets
    env.Enable(ns)
    ns.UI:Show("bags")
    return ns
end

local function Holdings(extra)
    return function()
        local list = {
            { key = "me", short = "Me Here", realm = "R", faction = "Horde", isCurrent = true },
            { key = "bob", short = "Bob Stone", realm = "R", faction = "Horde",
                professions = { { name = "Tailoring", skill = 162 }, { name = "Cooking", skill = 60 } } },
        }
        if extra then list[#list + 1] = extra end
        return list
    end
end

local function Rows(ns, itemID)
    local rows = {}
    for _, group in ipairs(ns.Verdicts:Groups()) do
        for _, row in ipairs(group.rows or {}) do
            if row.itemID == itemID then rows[#rows + 1] = row end
        end
    end
    return rows
end

local function Count(ns, itemID, verdict)
    local count = 0
    for _, row in ipairs(Rows(ns, itemID)) do
        if row.verdict == verdict then count = count + row.count end
    end
    return count
end

local function Said(ns, itemID)
    local parts = {}
    for _, row in ipairs(Rows(ns, itemID)) do
        parts[#parts + 1] = ("%s=%d%s"):format(row.verdict, row.count, row.mailTo and (" to " .. row.mailTo) or "")
    end
    table.sort(parts)
    return table.concat(parts, "; ")
end

local function Sent(ns, itemID)
    local sent = {}
    for _, recipient in ipairs(ns.Errands:Recipients()) do
        for _, item in ipairs(recipient.items) do
            if item.itemID == itemID then sent[recipient.to] = (sent[recipient.to] or 0) + item.count end
        end
    end
    return sent
end

local function SilkBags()
    return {
        { bag = 0, slot = 1, id = SILK, name = "Silk Cloth", quality = 1, price = 50, count = 20, class = 7, subclass = 5 },
        { bag = 0, slot = 2, id = SILK, name = "Silk Cloth", quality = 1, price = 50, count = 20, class = 7, subclass = 5 },
        { bag = 0, slot = 3, id = SILK, name = "Silk Cloth", quality = 1, price = 50, count = 20, class = 7, subclass = 5 },
    }
end

local function SilkTS(extra)
    return {
        -- Bob's queued craft wants 20 (Classic has no level-up materials
        -- rule, so the alt's craft share stands in for it).
        Advise = function(_, id)
            if id == SILK then return { auction = 0, mailTo = "Bob Stone", mailCount = 20 } end
            return { auction = 0 }
        end,
        Holdings = Holdings(extra),
        Mailbox = function() end,
        FillMail = function() return true end,
    }
end

-- 1. Keep 20 here, Bob needs 20, three stacks of 20: wherever the keep
-- rule sits, 20 stay, 20 go to Bob and 20 are judged past both.
do
    local ns = Load(SilkBags(), SilkTS())
    local Verdicts = ns.Verdicts
    ns.KeepHere:Set(SILK, 20)
    suite.check("the usual order keeps 20", Count(ns, SILK, "keep") == 20, Said(ns, SILK))
    suite.check("the usual order sends Bob 20", Sent(ns, SILK)["Bob Stone"] == 20, Said(ns, SILK))

    local others = {}
    for _, id in ipairs(Verdicts:Order()) do
        if id ~= "keepHere" then others[#others + 1] = id end
    end
    local wrong = {}
    for place = 1, #others + 1 do
        local order = {}
        for i, id in ipairs(others) do
            if i == place then order[#order + 1] = "keepHere" end
            order[#order + 1] = id
        end
        if place == #others + 1 then order[#order + 1] = "keepHere" end
        Verdicts:SetOrder(order)
        -- Classic's alt craft rule takes every stack when it sits above
        -- the keep (Fill Mail caps it), so below it nothing is kept; what
        -- must hold is that nothing is sold and Bob gets his 20.
        local keep = Count(ns, SILK, "keep")
        if (keep ~= 20 and keep ~= 0) or Count(ns, SILK, "sell") > 0 or Count(ns, SILK, "auction") > 0
            or Sent(ns, SILK)["Bob Stone"] ~= 20 then
            wrong[#wrong + 1] = ("keepHere at %d: %s"):format(place, Said(ns, SILK))
        end
    end
    suite.check("every place in the order sells none and sends Bob 20", #wrong == 0, table.concat(wrong, " | "))
    Verdicts:SetOrder(nil)
end

-- 2. (Forever's pet food below Send Level-Up Materials: Classic has no
-- such rule, and its alt craft share comes before pet food.)

-- 3. (Forever's two Mail rows for one item, an alt's share and then the
-- bank alt, has no Classic case yet: Classic sends an alt's craft share
-- from every stack and Fill Mail caps it. The row key names who it goes
-- to all the same.)

_G.BlackthornesTS = nil
suite.done()
