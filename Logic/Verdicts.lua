-- Blackthornes Butler -- Logic/Verdicts.lua
-- One verdict for every item in the bags, and the reason for it.
--
-- The first rule that applies wins, and keeping always beats selling.
-- This is the usual order (Verdicts.DEFAULT_ORDER, the steps in
-- Verdicts.STEPS). Since 2026-10-17 the player can move the rules between
-- sets and quests (always first) and the best price and Look at it
-- (always last) on Settings' Order page, and turn them off, saved account
-- wide as ruleOrder (a list of rule ids, nil for the usual order) and
-- rulesOff ([id] = true); never rename either. Whatever the order, an
-- upgrade to wear now is never sold, auctioned, broken or mailed but by
-- the player's own lists, nothing bound is mailed and nothing is mailed
-- to the character playing (Allowed).
--
--   0. In one of the player's equipment sets       Keep
--   0b. Kept on this character: the player keeps a number of it here
--      (Logic/KeepHere.lua); stacks past that number go on down the
--      rules                                        Keep
--   1. On the player's Always keep list            Keep
--      ... or Always bank list                     Bank
--      ... or learned: bought back after Butler sold it   Keep
--   1b. On one of the player's Tradeskills lists with Mail To set here
--      (Logic/ListRules.lua), less what is kept    Mail
--   2. A quest item, or one that starts one        Keep
--      ... or one an open quest collects           Keep
--   3. A vendor won't buy it                       Keep
--   4. On the player's Always sell list            Sell, unless Equipment
--      says it is an upgrade to wear now          Look at it
--   4a. On the player's Always disenchant list     Disenchant, or Mail to
--                                                  the enchanter
--   4b. Ammo for the hunter's bow or gun           Keep
--   5. Equipment: an upgrade now or later, a tool  Keep
--   6. Farmer: a goal of this character needs it   Keep
--   7. Tradeskills: the craft queue needs it here  Keep
--      ... or an alt needs it for theirs           Mail
--   8. Pets: the pet eats it                       Keep
--   8b. Tradeskills: bought on the auction house
--      to disenchant                              Disenchant, or Mail to
--                                                  the enchanter
--   8bb. Tradeskills: a green, not crafted, that
--      gives a material this character's
--      Enchanting still lacks for a sure point,
--      even when it sells for more                 Disenchant
--   8be. "Disenchant greens here" ticked, and this
--      character is the disenchanter (Tradeskills'
--      Mail page): a green it can break, not
--      crafted, whatever it would sell for         Disenchant
--   8c. Tradeskills: gear its Mail page sends to
--      the disenchanter typed in its Settings,
--      when breaking it pays as much as selling   Mail to the disenchanter
--      ... on the character a mail Butler filled
--      sent it to, to be broken there             Disenchant
--   8d. Learned: the player mails it to one of
--      their characters by hand                    Mail
--   9. Its price has not loaded yet                Look at it
--   9b. Learned: the player sells it by hand       Sell
--  10. Grey (worth vendor only)                    Sell
--  11. Worth less than the player's Sell below amount (vendor, auction
--      and disenchant, whichever is most)          Sell
--  12. The best of vendor, auction (marked down when it sells slowly)
--      and disenchant                              Sell, Auction,
--                                                  Disenchant or Mail
--      ... Auction, but today's cheapest listing
--      is well under its usual price               Wait for a better price
--  13. Anything else                               Look at it
--  14. The bank alt, when the player picked one and ticked the item's kind
--      or listed it (Logic/BankAlt.lua): what step 12 or 13 said becomes
--      Mail to the bank alt, all of it, or only Sell and Look at it, or
--      only Look at it, as the player picked.  Mail
--
-- Steps 5 to 8, 11 and 12 ask the other four addons (Logic/Sisters.lua); a
-- sister that is not loaded is skipped. "Look at it" is never sold for the
-- player, and neither is soulbound green or better gear: it can only be
-- disenchanted or looked at.
--
-- The Always keep, Always sell and Always bank lists are the player's own
-- choices, account wide, by item ID: BlackthornesButlerDB.alwaysKeep,
-- .alwaysSell, .alwaysBank, .alwaysDisenchant and .alwaysAuction ([itemID] = true), and
-- .alwaysMail ([itemID] = the character's short name). Never rename them.
--
-- Sell below (a player asked, the owner agreed 2026-10-11) is
-- BlackthornesButlerDB.sellBelow, copper, account wide, nil when off (never
-- rename it). It only ever adds to Sell, never deletes, and only once
-- Tradeskills has said what the auction house pays: without it Butler can't
-- tell junk from a white item that sells well, so the step is skipped.
--
-- A Mail row also says who it goes to and how many (row.mailTo,
-- row.mailCount), for the Fill mail button (Logic/Errands.lua).

local _, ns = ...
local L = ns.L

local Verdicts = ns.NewModule("Verdicts")

local Items = ns.Items
local Sisters = ns.Sisters

-- The order the groups show in: what to do first at the top.
Verdicts.ORDER = { "craft", "sell", "auction", "disenchant", "mail", "bank", "look", "wait", "keep" }

Verdicts.LABELS = {
    craft = L["Craft"],
    sell = L["Sell"],
    auction = L["Auction"],
    disenchant = L["Disenchant"],
    mail = L["Mail"],
    bank = L["Bank"],
    look = L["Look at it"],
    wait = L["Wait for a better price"],
    keep = L["Keep"],
}

-- An auction price is worth this much of itself when Tradeskills says the
-- item sells slowly: a slow sale ties up the slot and the deposit.
Verdicts.SLOW = 0.75

-- A green broken for a skill point (Levelling Enchanting) goes on to its
-- best price instead when a vendor or the auction house pays more than
-- this many times what breaking it gives (the owner, 2026-11-10: a green
-- worth 20s was broken for 4s of essence).
Verdicts.SKILL_LOSS = 2

-- An item to auction waits for a better price when today's cheapest listing
-- by someone else (Tradeskills' auctionNow) would fetch less than this much
-- of its usual price (auction). A little under is normal: the usual price is
-- an average of the cheapest listings, so only a real dip counts.
Verdicts.LOW_NOW = 0.85

-- Craft When It Pays More: a craft is offered only when one of the item made
-- into it is worth this much more than Butler's best price for it, and the
-- whole stack gains at least CRAFT_LEAST copper, so a copper or two never
-- sends the player to the profession window.
Verdicts.CRAFT_MARGIN = 1.1
Verdicts.CRAFT_LEAST = 200


-- Moves whenever a judgement could change (a choice made, an item loaded),
-- so kept answers and the drawn list are known to be stale.
Verdicts.version = 0

-- [link] = { verdict, reason, unit, extra, itemID }, for Verdicts.version.
local memo, memoVersion = {}, 0

--------------------------------------------------------------------------------
-- The player's own choices
--------------------------------------------------------------------------------

local function List(name)
    if not ns.db then return {} end
    if type(ns.db[name]) ~= "table" then ns.db[name] = {} end
    return ns.db[name]
end

--- "keep", "sell", "auction", "bank", "disenchant", "mail" or nil: what the player
--- said about this item. For "mail", the second return is who it goes to.
function Verdicts:Choice(itemID)
    if not itemID then return nil end
    if List("alwaysKeep")[itemID] then return "keep" end
    if List("alwaysSell")[itemID] then return "sell" end
    if List("alwaysAuction")[itemID] then return "auction" end
    if List("alwaysBank")[itemID] then return "bank" end
    if List("alwaysDisenchant")[itemID] then return "disenchant" end
    local to = List("alwaysMail")[itemID]
    if type(to) == "string" and to ~= "" then
        -- Saved before names were whole ("Ana S."): read as the full name.
        if ns.Errands and ns.Errands.FullName then to = ns.Errands:FullName(to) end
        return "mail", to
    end
    return nil
end

--- Put an item on the Always keep, Always sell, Always bank, Always
--- disenchant or Always mail list (`to` the character, for "mail"), or take
--- it off all five (`choice` nil) so Butler decides again.
function Verdicts:SetChoice(itemID, choice, to)
    if not itemID then return end
    if choice == "mail" and not (type(to) == "string" and to ~= "") then return end
    List("alwaysKeep")[itemID] = (choice == "keep") or nil
    List("alwaysSell")[itemID] = (choice == "sell") or nil
    List("alwaysAuction")[itemID] = (choice == "auction") or nil
    List("alwaysBank")[itemID] = (choice == "bank") or nil
    List("alwaysDisenchant")[itemID] = (choice == "disenchant") or nil
    List("alwaysMail")[itemID] = (choice == "mail") and to or nil
    -- The player's own pick (or Let Butler decide) replaces what was learned.
    if ns.Learning then ns.Learning:Forget(itemID) end
    self:Changed(true)
end

--- True when the player made any choice of their own for this item: an
--- Always list, a keep number here or across characters, a habit Butler
--- learned, a held upgrade mail or Sell Anyway (Reset This Item).
function Verdicts:HasOwnChoices(itemID)
    if not itemID then return false end
    if self:Choice(itemID) ~= nil then return true end
    if ns.Learning and ns.Learning:Get(itemID) ~= nil then return true end
    if ns.KeepHere and (ns.KeepHere:Count(itemID) or 0) > 0 then return true end
    if ns.KeepAcross and (ns.KeepAcross:Count(itemID) or 0) > 0 then return true end
    if type(List("noUpgradeMail")[itemID]) == "table" and next(List("noUpgradeMail")[itemID]) then return true end
    if self.sellAnyway and self.sellAnyway[itemID] then return true end
    return false
end

--- Reset This Item (the owner said build it, 2026-11-15): clears every
--- choice the player made for this one item, so Butler decides again.
--- Other items, global settings, other characters' keep numbers, list
--- rules and Tradeskills' marks are left alone.
function Verdicts:ResetItem(itemID)
    if not itemID then return false end
    List("alwaysKeep")[itemID] = nil
    List("alwaysSell")[itemID] = nil
    List("alwaysAuction")[itemID] = nil
    List("alwaysBank")[itemID] = nil
    List("alwaysDisenchant")[itemID] = nil
    List("alwaysMail")[itemID] = nil
    if ns.Learning then ns.Learning:Forget(itemID) end
    if ns.KeepHere and (ns.KeepHere:Count(itemID) or 0) > 0 then pcall(ns.KeepHere.Set, ns.KeepHere, itemID, 0) end
    if ns.KeepAcross and (ns.KeepAcross:Count(itemID) or 0) > 0 then pcall(ns.KeepAcross.Set, ns.KeepAcross, itemID, 0) end
    List("noUpgradeMail")[itemID] = nil
    if self.sellAnyway then self.sellAnyway[itemID] = nil end
    self:Changed(true)
    local settings = ns.SettingsUI
    if settings then
        for _, sync in ipairs({ "SyncKeepHere", "SyncKeepAcross", "SyncMailRules", "SyncHeld" }) do
            if type(settings[sync]) == "function" then pcall(settings[sync], settings) end
        end
    end
    return true
end

--------------------------------------------------------------------------------
-- Judging
--------------------------------------------------------------------------------

local function Each(unit)
    if not unit or unit <= 0 then return "" end
    return L.Format("Vendor %s each", Items.FormatMoney(unit))
end

--- The verdict for one carried item, why, what a vendor pays for one, and
--- for Mail { to, count }. `entry` is a slot from Bags (itemID, link,
--- quality, noValue, quest).
--- `noAlt` judges a copy past what an alt's upgrade needs, or past the
--- greens that already cover what Enchanting lacks (Verdicts:Groups): as
--- if no alt and no skill-up wanted it.
--- `pastKeep` judges a copy past what the player keeps on this character
--- (Logic/KeepHere.lua, Verdicts:Groups).
--- `pastWear` judges a copy of an upgrade for this character past the
--- one it wears (two rings or trinkets): the spare gets its own verdict.
--- Tradeskills' prices moved since the verdicts were judged (a scan, a
--- search, a guildmate's prices): judge again. Its `Prices.changes` counts
--- every price it writes, read without a call. Without this, Wait kept the
--- prices from before a scan beside a tooltip that had asked again
--- (a player's report, 2026-11-25).
function Verdicts:PricesMoved()
    local ts = rawget(_G, "BlackthornesTS")
    local prices = type(ts) == "table" and rawget(ts, "Prices")
    local changes = type(prices) == "table" and rawget(prices, "changes")
    if type(changes) ~= "number" or changes == self.pricesSeen then return false end
    self.pricesSeen = changes
    self.version = self.version + 1
    return true
end

function Verdicts:Judge(entry, noAlt, pastKeep, pastWear, pastMark)
    self:PricesMoved()
    if memoVersion ~= self.version then
        memo, memoVersion = {}, self.version
    end
    -- How many are carried is part of the key: what the sisters say (how
    -- many an alt's queue still wants mailed, a goal's count, pet food)
    -- moves with it, so an item is asked again only when its own count
    -- changed (eight Medium Leather crafted one at a time were mailed as
    -- one, 2026-10-11).
    local carried = entry.itemID and ns.Bags.Carried and ns.Bags:Carried(entry.itemID) or 0
    -- Soulbound too: a link doesn't say it, and a bound copy of gear can't
    -- be mailed or auctioned as an unbound one beside it can.
    local key = (noAlt and "x|" or "") .. (pastKeep and "k|" or "") .. (pastWear and "w|" or "")
        .. (pastMark and "m|" or "") .. (entry.bound and "b|" or "")
        .. tostring(entry.link or entry.itemID) .. "#" .. carried
    -- With Full Stacks Only ticked a full stack and a short one of the same
    -- item can get different answers, so each is kept apart (a short stack
    -- judged after a full one was mailed with it, 2026-11-05).
    local bankAlt = ns.BankAlt
    if bankAlt and bankAlt.FullStacksOn and bankAlt:FullStacksOn() then
        key = key .. (bankAlt:FullStack(entry) and "|full" or "|short")
    end
    -- The set's own copy and a spare beside it share a link but not an
    -- answer (STEPS.sets).
    if entry.itemID and self:InSet(entry.itemID) and Verdicts.SetCopyHere(entry.itemID, entry.bag, entry.slot) then
        key = key .. "|set"
    end
    local known = memo[key]
    if known then return known[1], known[2], known[3], known[4] end

    local verdict, reason, unit, final, extra = self:Decide(entry, noAlt, pastKeep, pastWear, pastMark)
    -- An answer that waits on the client loading the item is asked again.
    if final then memo[key] = { verdict, reason, unit, extra, entry.itemID } end
    return verdict, reason, unit, extra
end

--------------------------------------------------------------------------------
-- The order the rules are asked in
--------------------------------------------------------------------------------

-- The player can drag the rules into their own order and turn some off on
-- the Order page of Settings (the owner said build it, 2026-10-17). Two
-- rules always come first (equipment sets and quest items), and the best
-- price, then Look at it, always come last. Saved account wide, never
-- renamed: ruleOrder (a list of the ids below, in the player's order) and
-- rulesOff ([id] = true for a rule turned off). Without either, Butler
-- judges exactly as it always has.
Verdicts.FIRST = { "sets", "quests" }
Verdicts.DEFAULT_ORDER = {
    "keepHere", "keepList", "bankList", "mailList", "lists", "buyback", "noValue", "sellList", "auctionList", "disenchantList", "ammo",
    "upgrades", "altCrafts", "goals", "queue", "altUpgrades", "petFood",
    "bought", "levelEnch", "greensHere", "disenchanter", "mailHabit",
    "sellHabit", "greys", "bankAlt", "sellBelow",
}
Verdicts.LAST = { "best", "look" }

-- Rules that are turned on and off by a setting of their own rather than
-- rulesOff: Verdicts:RuleOn and :SetRuleOn read and write that setting.
local OWN_SWITCH = {
    altUpgrades = { on = function() return Verdicts:AltUpgradesOn() end,
        set = function(on) Verdicts:SetAltUpgrades(on) end },
    greensHere = { on = function() return Verdicts:DisenchantGreensOn() end,
        set = function(on) Verdicts:SetDisenchantGreens(on) end },
    -- These need an amount or a character, so their own page turns them on.
    sellBelow = { on = function() return Verdicts:SellBelow() ~= nil end },
    bankAlt = { on = function() return ns.BankAlt ~= nil and ns.BankAlt:Active() end },
}
Verdicts.OWN_SWITCH = OWN_SWITCH

local KNOWN = {}
for _, id in ipairs(Verdicts.DEFAULT_ORDER) do KNOWN[id] = true end

local orderCache, orderSaved

--- The movable rules in the player's order: the saved list with any id it
--- doesn't know dropped and any it lacks put back where the default has
--- it (after the rule it follows there), so an update that adds a rule
--- never loses the player's order.
function Verdicts:Order()
    local saved = ns.db and ns.db.ruleOrder
    if orderCache and orderSaved == saved then return orderCache end
    local order, seen = {}, {}
    if type(saved) == "table" then
        for _, id in ipairs(saved) do
            if type(id) == "string" and KNOWN[id] and not seen[id] then
                order[#order + 1] = id
                seen[id] = true
            end
        end
    end
    for i, id in ipairs(self.DEFAULT_ORDER) do
        if not seen[id] then
            local at = 1
            for back = i - 1, 1, -1 do
                local before = self.DEFAULT_ORDER[back]
                for j, have in ipairs(order) do
                    if have == before then at = j + 1 break end
                end
                if at > 1 then break end
            end
            table.insert(order, at, id)
            seen[id] = true
        end
    end
    orderCache, orderSaved = order, saved
    return order
end

--- Whether the order is the one Butler ships with.
function Verdicts:IsDefaultOrder()
    local order = self:Order()
    for i, id in ipairs(self.DEFAULT_ORDER) do
        if order[i] ~= id then return false end
    end
    return true
end

--- Save a new order (a list of ids); nil puts back the default.
function Verdicts:SetOrder(order)
    if not ns.db then return end
    if order == nil then
        ns.db.ruleOrder = nil
    else
        local copy = {}
        for i, id in ipairs(order) do copy[i] = id end
        ns.db.ruleOrder = copy
        orderCache = nil
        if self:IsDefaultOrder() then ns.db.ruleOrder = nil end
    end
    orderCache = nil
    self:Changed(true)
end

--- Is this rule on? Rules are on unless turned off.
function Verdicts:RuleOn(id)
    local own = OWN_SWITCH[id]
    if own then return own.on() == true end
    local off = ns.db and ns.db.rulesOff
    return not (type(off) == "table" and off[id] == true)
end

--- Turn a rule on or off. False for one that its own page turns on.
function Verdicts:SetRuleOn(id, on)
    if not ns.db or not KNOWN[id] then return false end
    local own = OWN_SWITCH[id]
    if own then
        if not own.set then return false end
        own.set(on)
        return true
    end
    if type(ns.db.rulesOff) ~= "table" then ns.db.rulesOff = {} end
    ns.db.rulesOff[id] = (not on) or nil
    if next(ns.db.rulesOff) == nil then ns.db.rulesOff = nil end
    self:Changed(true)
    return true
end

--- Set Default: the shipped order with every rule on that rulesOff turned
--- off. The rules with their own setting keep it.
function Verdicts:SetDefault()
    if not ns.db then return end
    ns.db.ruleOrder, ns.db.rulesOff = nil, nil
    orderCache = nil
    self:Changed(true)
end

--------------------------------------------------------------------------------
-- The rules
--------------------------------------------------------------------------------

-- What a rule reads, worked out once per item and only when a rule asks.
local function Unit(c)
    if not c.unitRead then c.unit, c.unitRead = Items:SellPrice(c.itemID), true end
    return c.unit
end

local function Choice(c)
    if not c.choiceRead then
        c.choice, c.mailTo = Verdicts:Choice(c.itemID)
        c.choiceRead = true
        -- On the character it is mailed to, it has arrived: the usual rules
        -- decide it there, and only that character's own keep holds it
        -- (the owner, 2026-10-18).
        if c.choice == "mail" and Verdicts:IsMe(c.mailTo) then
            c.choice, c.mailTo = nil, nil
        end
    end
    return c.choice, c.mailTo
end

-- What Butler learned from the player (Logic/Learning.lua), only for an
-- item on none of the player's lists.
local function Learned(c)
    if not c.learnedRead then
        c.learnedRead = true
        if not Choice(c) and ns.Learning then c.learned, c.learnedTo = ns.Learning:Get(c.itemID) end
    end
    return c.learned, c.learnedTo
end

local function Said(c)
    if not c.said then c.said = Sisters:AskAll(c.entry) end
    return c.said
end

-- What Equipment says, asked once whichever rule asks first.
local function Eq(c)
    if c.said then return c.said.equipment end
    if not c.eqRead then c.eq, c.eqRead = Sisters:Ask("equipment", c.entry), true end
    return c.eq
end

-- Tradeskills' disenchanter only takes an item that pays as much broken
-- as sold (a player asked, the owner said yes, 2026-10-16), unless
-- "Always Disenchant" is ticked. Levelling Enchanting takes it while a sale
-- pays at most Verdicts.SKILL_LOSS times as much (the owner, 2026-11-10).
local function BreakIt(c)
    if c.breakIt == nil then
        c.breakIt = not Verdicts:SellsForMore(c.entry, Said(c), Unit(c))
    end
    return c.breakIt
end

-- A sister's answer: what one is worth falls back to the vendor's price,
-- and it holds once that price has loaded.
local function FromSister(c, verdict, reason, worth, extra)
    if not verdict then return nil end
    local unit = Unit(c)
    return verdict, reason, worth or unit, unit ~= nil, extra
end

local STEPS = {}
Verdicts.STEPS = STEPS

-- Gear in one of the player's equipment sets is never sold, mailed or
-- broken, whatever a list or a sister says (a player asked, 2026-10-13).
function STEPS.sets(self, c)
    local set = self:InSet(c.itemID)
    local entry = c.entry or {}
    if set and Verdicts.SetCopyHere(c.itemID, entry.bag, entry.slot) then
        return "keep", type(set) == "string" and L.Format("In your %s equipment set", set)
            or L["In one of your equipment sets"], nil, true
    end
end

--- Can this quest item go on the auction house? By how it binds: not on
--- pickup (1) or as a quest item (4). nil until the client has loaded it,
--- and the quest rule keeps it until then.
function Verdicts.QuestItemTrades(itemID)
    if not Items or not itemID then return nil end
    local ok, results = pcall(function()
        return { Items.Call({ "C_Item.GetItemInfo", "GetItemInfo" }, itemID) }
    end)
    if not ok or type(results) ~= "table" then return nil end
    local bind = tonumber(results[14])
    if not results[1] or bind == nil then
        if Items.RequestLoad then Items:RequestLoad(itemID) end
        return nil
    end
    return bind ~= 1 and bind ~= 4
end

function STEPS.quests(self, c)
    local entry = c.entry
    if entry.quest == "starts" then
        return "keep", L["Starts a quest"], nil, true
    elseif entry.quest == "item" then
        -- Kept while an open quest wants it or it can't be traded. A quest
        -- item that can go on the auction house and that no open quest
        -- needs (2026-11-10, a player's report) follows the usual rules:
        -- their lists, the bank alt, mail, auction or sell.
        local forQuest = ns.Quests and ns.Quests:Reason(c.itemID)
        if forQuest then
            return "keep", forQuest, nil, true
        end
        if entry.bound or not Verdicts.QuestItemTrades(c.itemID) then
            return "keep", L["Quest item"], nil, true
        end
        return
    end
    -- An item an open quest collects, Murloc Eyes and the like, which the
    -- game does not mark as a quest item (Logic/Quests.lua).
    local forQuest = ns.Quests and ns.Quests:Reason(c.itemID)
    if forQuest then
        return "keep", forQuest, nil, true
    end
end

-- A number the player keeps on this character (Logic/KeepHere.lua; the
-- bigger of Butler's and Tradeskills', KeepHere:Effective). Every
-- copy says Keep here; Groups keeps only enough stacks for the number and
-- judges the rest again past this rule.
function STEPS.keepHere(self, c)
    if c.pastKeep or not ns.KeepHere then return nil end
    local count, listName, across = ns.KeepHere:Effective(c.itemID)
    if not count then return nil end
    if across then
        if ns.KeepHere.IsAll(count) then
            return "keep", L["Keeping all for your characters"], nil, true, { keepHere = count }
        end
        return "keep", L.Format("Keeping %d for your characters", count), nil, true, { keepHere = count }
    end
    if listName then
        return "keep", L.Format("Your %s list keeps %d here", listName, count), nil, true, { keepHere = count }
    end
    if ns.KeepHere.IsAll(count) then
        return "keep", L["Keeping all on this character"], nil, true, { keepHere = count }
    end
    return "keep", L.Format("Keeping %d on this character", count), nil, true, { keepHere = count }
end

function STEPS.keepList(self, c)
    if Choice(c) ~= "keep" then return nil end
    -- An alt's queued craft still gets its share, and the list keeps
    -- the rest (the owner, 2026-10-11, whose leather on the
    -- Always keep list was never offered to the alt crafting with it).
    local verdict, reason, extra = self:ForAltCraft(c.entry)
    if verdict then
        return verdict, reason, Unit(c), true, extra
    end
    return "keep", L["On your Always keep list"], nil, true
end

function STEPS.bankList(self, c)
    if Choice(c) ~= "bank" then return nil end
    -- This character's own queued crafts come first, as on the Always mail
    -- list. The bank takes whole stacks, so the item stays while the queue
    -- needs any (from Forever 0e62034; Take From Bank and Move to Bank
    -- offered the same items).
    local queued = Sisters.Number(Sisters:Ask("ts", c.entry), "need")
    if queued and queued > 0 then
        return "keep", L.Format("On your Always bank list, but your craft queue needs %d", queued), nil, true
    end
    return "bank", L["On your Always bank list"], Unit(c), true
end

-- Full Stacks Only (the bank alt page) is ticked and this carried stack
-- is not full yet, so it waits in the bags rather than go in the mail.
local function Short(entry)
    local bankAlt = ns.BankAlt
    return bankAlt and bankAlt.FullStacksOn and bankAlt:FullStacksOn()
        and not bankAlt:FullStack(entry) or false
end

function STEPS.mailList(self, c)
    local choice, mailTo = Choice(c)
    if choice ~= "mail" then return nil end
    local entry, itemID = c.entry, c.itemID
    -- Soulbound can't go in the mail, whatever the list says. On the
    -- character it names, Choice gives nothing, so the usual rules decide.
    if entry.bound then
        return "keep", L.Format("Soulbound, so it can't be mailed to %s", mailTo), nil, true
    end
    -- Gear Equipment says is an upgrade to wear now is not mailed away,
    -- as on the Always sell list (the owner, 2026-10-17).
    local eq = Eq(c)
    if eq and eq.upgrade == "now" then
        return "look", L["On your Always mail list, but it's an upgrade for you"], Unit(c), true
    end
    -- With Full Stacks Only ticked, an Always mail item waits in the bags
    -- until its stack is full, whoever it goes to, as the bank alt's own
    -- picks do (players' reports, 2026-11-07 and 2026-11-11: herbs listed
    -- for the Herbs character still went as small stacks).
    if Short(entry) then
        return "keep", L["On your Always mail list, waiting for a full stack"], Unit(c), true
    end
    -- This character's own queued crafts come first (the owner,
    -- 2026-10-14): Tradeskills' `need` is what they still use from the
    -- bags, so only what is left over goes in the mail.
    local queued = Sisters.Number(Sisters:Ask("ts", entry), "need")
    if queued and queued > 0 then
        local spare = math.max(ns.Bags:Carried(itemID), entry.count or 1) - queued
        if spare <= 0 then
            return "keep", L.Format("On your Always mail list, but your craft queue needs %d", queued),
                nil, true
        end
        return "mail", L.Format("Mail %d to %s, keep %d for your craft queue", spare, mailTo, queued),
            Unit(c), true, { to = mailTo, count = spare }
    end
    return "mail", L.Format("On your Always mail list, to %s", mailTo), Unit(c), true,
        { to = mailTo }
end

-- Your Lists (Logic/ListRules.lua): a list's Mail To sends what is on it
-- to that character, less what this character keeps (Keep Here, its own
-- keep or Tradeskills', the bigger) and what its own queued crafts need.
-- Soulbound stays; on the character it names, it has arrived, as with the
-- Always mail list, and the usual rules decide.
function STEPS.lists(self, c)
    local rule = ns.ListRules and ns.ListRules:For(c.itemID)
    local mailTo = rule and rule.mailTo
    if not mailTo or c.entry.bound or self:IsMe(mailTo) then return nil end
    local entry, itemID = c.entry, c.itemID
    local keep = 0
    -- Stacks the keep holds were set aside before this rule was asked
    -- (pastKeep); otherwise keep them back here.
    if not c.pastKeep and ns.KeepHere then keep = ns.KeepHere:Effective(itemID) or 0 end
    local queued = Sisters.Number(Sisters:Ask("ts", entry), "need") or 0
    local held = math.max(keep, queued)
    local shown = c.pastKeep and ns.KeepHere and ns.KeepHere:Effective(itemID) or held
    local unit = Unit(c)
    if held > 0 then
        local spare = math.max(ns.Bags:Carried(itemID), entry.count or 1) - held
        if spare <= 0 then
            return "keep", L.Format("Your %s list keeps %d here", rule.name, held), nil, true
        end
        return "mail", L.Format("On your %s list, keeping %d", rule.name, held), unit, unit ~= nil,
            { to = mailTo, count = spare, keepsRest = true }
    end
    if shown and shown > 0 then
        return "mail", L.Format("On your %s list, keeping %d", rule.name, shown), unit, unit ~= nil,
            { to = mailTo }
    end
    return "mail", L.Format("On your %s list", rule.name), unit, unit ~= nil, { to = mailTo }
end

-- Butler sold it and the player bought it back: kept from then on, but an
-- alt's queued craft still gets its share, as the Always keep list gives it.
function STEPS.buyback(self, c)
    if Learned(c) ~= "keep" then return nil end
    local verdict, reason, extra = self:ForAltCraft(c.entry)
    if verdict then
        return verdict, reason, Unit(c), true, extra
    end
    return "keep", ns.Learning.Reason("keep"), nil, true
end

function STEPS.noValue(self, c)
    local entry, unit = c.entry, Unit(c)
    if not (entry.noValue or unit == 0) then return nil end
    -- No vendor pays for it, but an alt's queued craft may need it:
    -- that share still goes in the mail (a player's alchemist was
    -- never sent its materials, 2026-10-14).
    local share = self:AltCraftShare(entry)
    if share then
        return "mail", L.Format("Mail %d to %s for their crafts", share.count, share.to),
            (not entry.noValue) and 0 or nil, true, share
    end
    return "keep", L["Vendors won't buy it"], (not entry.noValue) and 0 or nil, true
end

function STEPS.sellList(self, c)
    if Choice(c) ~= "sell" then return nil end
    local entry, unit = c.entry, Unit(c)
    -- Always sell gives way to one thing: gear Equipment says is an
    -- upgrade to wear now. It is not sold on a list made when it was junk.
    local eq = Eq(c)
    if eq and eq.upgrade == "now" then
        return "look", L["On your Always sell list, but it's an upgrade for you"], unit, unit ~= nil
    end
    -- Nor what another character's queued craft needs: its share goes
    -- in the mail first, as from the Always keep list (2026-10-14).
    local share = self:AltCraftShare(entry)
    if share then
        return "mail", L.Format("Mail %d to %s for their crafts", share.count, share.to),
            unit, unit ~= nil, share
    end
    -- Nor what a Farmer goal or this character's craft queue still
    -- needs (the owner, 2026-10-14): the list is kept, and it sells
    -- again once nothing needs it.
    local goalNeed = Sisters.Number(Sisters:Ask("farmer", entry), "need")
    if goalNeed and goalNeed > 0 then
        return "keep", L.Format("On your Always sell list, but your goal needs %d more", goalNeed),
            unit, unit ~= nil
    end
    local queued = Sisters.Number(Sisters:Ask("ts", entry), "need")
    if queued and queued > 0 then
        return "keep", L.Format("On your Always sell list, but your craft queue needs %d", queued),
            unit, unit ~= nil
    end
    return "sell", L["On your Always sell list"], unit, unit ~= nil
end

-- The player's Always auction list (a player asked, the owner said build
-- it 2026-11-12): it goes under Auction whatever a vendor pays. It gives way
-- as Always sell does: to an upgrade to wear now, another character's
-- queued craft, a Farmer goal and this character's craft queue. Soulbound
-- can't be listed, so it is Look at it.
function STEPS.auctionList(self, c)
    if Choice(c) ~= "auction" then return nil end
    local entry, unit = c.entry, Unit(c)
    local eq = Eq(c)
    if eq and eq.upgrade == "now" then
        return "look", L["On your Always auction list, but it's an upgrade for you"], unit, unit ~= nil
    end
    if entry.bound then
        return "look", L["On your Always auction list, but it's soulbound"], unit, unit ~= nil
    end
    local share = self:AltCraftShare(entry)
    if share then
        return "mail", L.Format("Mail %d to %s for their crafts", share.count, share.to),
            unit, unit ~= nil, share
    end
    local goalNeed = Sisters.Number(Sisters:Ask("farmer", entry), "need")
    if goalNeed and goalNeed > 0 then
        return "keep", L.Format("On your Always auction list, but your goal needs %d more", goalNeed),
            unit, unit ~= nil
    end
    local ts = Said(c).ts
    local queued = Sisters.Number(ts, "need")
    if queued and queued > 0 then
        return "keep", L.Format("On your Always auction list, but your craft queue needs %d", queued),
            unit, unit ~= nil
    end
    local worth = Verdicts.AuctionPrice(ts) or unit
    return "auction", L["On your Always auction list"], worth, true
end

-- The player's Always disenchant list (the owner, 2026-10-17: a green that
-- sells for more goes to auction, unless the player says to break it).
-- Broken here when this character can, else mailed to the enchanter
-- Tradeskills names; an upgrade to wear now is never broken.
function STEPS.disenchantList(self, c)
    if Choice(c) ~= "disenchant" then return nil end
    local entry, unit = c.entry, Unit(c)
    local eq = Eq(c)
    if eq and eq.upgrade == "now" then
        return "look", L["On your Always disenchant list, but it's an upgrade for you"], unit, unit ~= nil
    end
    local Number, String, True = Sisters.Number, Sisters.String, Sisters.True
    local ts = Said(c).ts
    local value = Number(ts, "disenchant") or unit
    if True(ts, "canDisenchant") then
        return "disenchant", L["On your Always disenchant list"], value, unit ~= nil
    end
    local enchanter = not entry.bound and String(ts, "enchanter") or nil
    if enchanter and not self:IsMe(enchanter) then
        return "mail", L.Format("On your Always disenchant list: mail to %s", enchanter), value, unit ~= nil,
            { to = enchanter, forDisenchant = true }
    end
    return "look", L["On your Always disenchant list, but none of your characters can break it yet"],
        unit, unit ~= nil
end

-- A vendor always pays most for arrows and bullets, so the hunter's own
-- ammo is kept (Logic/Ammo.lua).
function STEPS.ammo(self, c)
    local ammo = ns.Ammo and ns.Ammo:Keeps(c.itemID)
    if ammo then
        local unit = Unit(c)
        return "keep", ammo, unit, unit ~= nil
    end
end

function STEPS.upgrades(self, c)
    return FromSister(c, self:KeptUpgrade(Said(c), c.itemID, c.pastWear))
end

function STEPS.altCrafts(self, c)
    return FromSister(c, self:KeptAltCraft(Said(c), c.entry))
end

function STEPS.goals(self, c)
    return FromSister(c, self:KeptGoal(Said(c)))
end

function STEPS.queue(self, c)
    return FromSister(c, self:KeptQueue(Said(c), c.entry))
end

function STEPS.altUpgrades(self, c)
    return FromSister(c, self:KeptAltUpgrade(Said(c), c.entry, c.noAlt))
end

function STEPS.petFood(self, c)
    return FromSister(c, self:KeptPetFood(Said(c), c.entry, c.pastKeep))
end

function STEPS.bought(self, c)
    return FromSister(c, self:Bought(c.entry, Said(c)))
end

function STEPS.levelEnch(self, c)
    if c.noAlt then return nil end
    if self:SellsForMore(c.entry, Said(c), Unit(c), Verdicts.SKILL_LOSS) then return nil end
    return FromSister(c, self:ForEnchanting(c.entry, Said(c)))
end

function STEPS.greensHere(self, c)
    -- A green that sells for more goes on to the best price, as for the
    -- disenchanter, unless "Always Disenchant" is ticked (2026-10-20: a
    -- green worth 4s at auction was broken for 1s 35c).
    if not BreakIt(c) then return nil end
    return FromSister(c, self:GreensHere(c.entry, Said(c)))
end

function STEPS.disenchanter(self, c)
    -- Mailed here to be broken: the character that sent it already
    -- weighed it, so it is broken here, never sent on (a player's report,
    -- 2026-12-04: the bank alt rule mailed it on from the disenchanter).
    local verdict, reason, worth = self:SentHere(c.entry, Said(c))
    if verdict then return FromSister(c, verdict, reason, worth) end
    -- Crafts the queue marked Disenchant go whatever they sell for.
    local marked = Sisters.Number(Said(c).ts, "disenchanterCount")
    if not marked and not BreakIt(c) then return nil end
    return FromSister(c, self:ForDisenchanter(c.entry, Said(c), c.pastMark))
end

-- A habit of mailing it to one of the player's characters: soulbound
-- can't go, and never to the character playing or one on another realm
-- or side.
function STEPS.mailHabit(self, c)
    local learned, learnedTo = Learned(c)
    if learned == "mail" and not c.entry.bound and not self:IsMe(learnedTo)
        and not self:Elsewhere(learnedTo) then
        local unit = Unit(c)
        if Short(c.entry) then
            return "keep", L.Format("You usually mail this to %s, waiting for a full stack", learnedTo),
                unit, true
        end
        return "mail", ns.Learning.Reason("mail", learnedTo), unit, unit ~= nil, { to = learnedTo }
    end
end

-- A habit of selling it by hand. Soulbound green or better is never sold
-- for the player, habit or not. The rules from here on wait for the price.
function STEPS.sellHabit(self, c)
    local unit = Unit(c)
    if unit == nil or Learned(c) ~= "sell" then return nil end
    if c.entry.bound and (c.entry.quality or 0) >= 2 then return nil end
    return "sell", L.Format("%s: %s each", ns.Learning.Reason("sell"), Items.FormatMoney(unit)), unit, true
end

function STEPS.greys(self, c)
    local unit = Unit(c)
    if unit ~= nil and c.entry.quality == 0 then
        return "sell", L["Grey, vendor only"], unit, true
    end
end

-- The bank alt (Logic/BankAlt.lua) takes what the player's pick says from
-- the best price on: everything, or only what a vendor would get, or only
-- what is left to look at.
function STEPS.bankAlt(self, c)
    local unit = Unit(c)
    if unit == nil or not ns.BankAlt then return nil end
    -- Mailed here by the Always mail list, it stays: sent on to the bank
    -- alt, that character's list would only mail it back.
    local choice, mailTo = self:Choice(c.itemID)
    if choice == "mail" and self:IsMe(mailTo) then return nil end
    local verdict, _, worth = self:Best(c.entry, unit, Said(c))
    local bank, why, to = ns.BankAlt:Verdict(c.entry, verdict, worth)
    if bank then return bank, why, worth, true, to end
end

function STEPS.sellBelow(self, c)
    local unit = Unit(c)
    if unit == nil then return nil end
    local verdict, reason, worth = self:BelowAmount(c.entry, unit, Said(c))
    if verdict then return verdict, reason, worth, true end
end

function STEPS.best(self, c)
    local unit = Unit(c)
    if unit == nil then return nil end
    local verdict, reason, worth, extra = self:Best(c.entry, unit, Said(c), true)
    return verdict, reason, worth, true, extra
end

-- What no rule may do, whatever order they are in: mail soulbound, to
-- the character playing or to one on another realm or side, sell what no
-- vendor buys, or let go of gear Equipment says to wear now (the two
-- lists that ask about it themselves already said Look at it).
local LETS_GO = { sell = true, auction = true, disenchant = true, mail = true }
local function Allowed(self, c, id, verdict, extra)
    if verdict == "mail" then
        if c.entry.bound then return false end
        if type(extra) == "table" and self:IsMe(extra.to) then return false end
        -- Nor to one of the player's characters on another realm or side.
        if type(extra) == "table" and self:Elsewhere(extra.to) then return false end
    end
    if verdict == "sell" and (c.entry.noValue or Unit(c) == 0) then return false end
    if LETS_GO[verdict] and id ~= "mailList" and id ~= "sellList" and not c.pastWear then
        local eq = Eq(c)
        if eq and eq.upgrade == "now" then return false end
    end
    return true
end

local function Ask(self, c, id)
    local step = STEPS[id]
    if not step then return nil end
    local verdict, reason, unit, final, extra = step(self, c)
    if verdict and Allowed(self, c, id, verdict, extra) then
        return verdict, reason, unit, final, extra
    end
end

--- The rules, in the player's order. The fourth return says whether the
--- answer will hold (false while the price is still loading); the fifth
--- is who a Mail row goes to and how many ({ to, count }).
function Verdicts:Decide(entry, noAlt, pastKeep, pastWear, pastMark)
    local c = { entry = entry, itemID = entry.itemID, noAlt = noAlt, pastKeep = pastKeep, pastWear = pastWear,
        pastMark = pastMark }
    for _, id in ipairs(self.FIRST) do
        local verdict, reason, unit, final, extra = Ask(self, c, id)
        if verdict then return verdict, reason, unit, final, extra end
    end
    local off = ns.db and ns.db.rulesOff
    if type(off) ~= "table" then off = nil end
    for _, id in ipairs(self:Order()) do
        if not (off and off[id] and not OWN_SWITCH[id]) then
            local verdict, reason, unit, final, extra = Ask(self, c, id)
            if verdict then return verdict, reason, unit, final, extra end
        end
    end
    local verdict, reason, unit, final, extra = Ask(self, c, "best")
    if verdict then return verdict, reason, unit, final, extra end
    unit = Unit(c)
    if unit == nil then
        return "look", L["Still loading from the game"], nil, false
    end
    return "look", Each(unit), unit, true
end

--------------------------------------------------------------------------------
-- Equipment sets
--------------------------------------------------------------------------------

-- [itemID] = the first set's name, read again after EQUIPMENT_SETS_CHANGED.
local setItems

--- Call a client function by dotted name inside a pcall: its results, or
--- nothing when it is missing or raises.
local function Client(path, ...)
    local fn = _G
    for part in path:gmatch("[^%.]+") do
        fn = type(fn) == "table" and fn[part] or nil
    end
    if type(fn) ~= "function" then return nil end
    return ns.Items.Answers(pcall(fn, ...))
end

--- Every item in the player's equipment sets, by ID: the retail calls
--- (C_EquipmentSet) first, then the classic ones. A client with neither
--- has no sets, so nothing is held back.
function Verdicts.ReadSets()
    local items = {}
    local function Add(ids, name)
        if type(ids) ~= "table" then return end
        for _, id in pairs(ids) do
            id = tonumber(id)
            if id and id > 0 and not items[id] then items[id] = name end
        end
    end
    local setIDs = Client("C_EquipmentSet.GetEquipmentSetIDs")
    if type(setIDs) == "table" then
        for _, setID in ipairs(setIDs) do
            local name = Client("C_EquipmentSet.GetEquipmentSetInfo", setID)
            name = type(name) == "string" and name ~= "" and name or true
            Add(Client("C_EquipmentSet.GetItemIDs", setID), name)
        end
        return items
    end
    local count = tonumber(Client("GetNumEquipmentSets")) or 0
    for index = 1, count do
        local name = Client("GetEquipmentSetInfo", index)
        if type(name) == "string" and name ~= "" then
            Add(Client("GetEquipmentSetItemIDs", name), name)
        end
    end
    return items
end

--- The name of an equipment set holding this item, or nil.
function Verdicts:InSet(itemID)
    if not itemID then return nil end
    if not setItems then setItems = Verdicts.ReadSets() end
    return setItems[itemID]
end

--- How many of this item the player wears right now.
local function WornCount(itemID)
    local worn = 0
    for slot = 1, 19 do
        if tonumber((Client("GetInventoryItemID", "player", slot))) == itemID then worn = worn + 1 end
    end
    return worn
end

--- Where each set item sits in the bags, in bag and slot order:
--- [itemID] = { "bag:slot", ... }. Read again whenever the bags may have
--- moved since the last read, kept while they hold still.
local copyPlaces, copyPlacesVersion

local function SetCopyPlaces(itemID)
    local Bags = ns.Bags
    if not Bags then return {} end
    if not Bags:IsRead() or copyPlacesVersion ~= Bags.version or not copyPlaces then
        copyPlaces = {}
        for _, bag in ipairs(Bags.BagIDs()) do
            local slots = tonumber((ns.Items.Call({ "C_Container.GetContainerNumSlots", "GetContainerNumSlots" }, bag))) or 0
            for slot = 1, slots do
                local entry = Bags.ReadSlot(bag, slot)
                local id = entry and tonumber(entry.itemID)
                if id and Verdicts:InSet(id) then
                    copyPlaces[id] = copyPlaces[id] or {}
                    local list = copyPlaces[id]
                    list[#list + 1] = bag .. ":" .. slot
                end
            end
        end
        copyPlacesVersion = Bags:IsRead() and Bags.version or nil
    end
    return copyPlaces[itemID] or {}
end

--- Is the copy in this bag slot one a set uses? InSet answers by item, so
--- a new crafted copy read as the set's while the set's own copy was worn
--- (a player's Toughened Leather Gloves, 2026-11-27). Butler keeps copies,
--- worn and carried, up to the sets' total: each set that uses the item
--- counts its own copies (the owner, 2026-12-15; two sets with their own
--- copy of one weapon lost the one in the bags). Only copies past that
--- total can go, the last ones in bag order. With no bag slot to rank,
--- a copy under the total is kept.
---
--- Never ask the game where a set's pieces are: on a Mac it closed the whole
--- game ("ERROR #134: stack overwrite detected", 2026-12-14), and a pcall
--- can't catch that. tools/test_setnocrash.lua guards it.
function Verdicts.SetCopyHere(itemID, bag, slot)
    itemID = tonumber(itemID)
    if not itemID then return true end
    local setIDs = Client("C_EquipmentSet.GetEquipmentSetIDs")
    if type(setIDs) ~= "table" then return true end
    local needed = 0
    for _, setID in ipairs(setIDs) do
        local ids = Client("C_EquipmentSet.GetItemIDs", setID)
        if type(ids) ~= "table" then return true end
        for _, id in pairs(ids) do
            if tonumber(id) == itemID then needed = needed + 1 end
        end
    end
    if needed == 0 then return true end
    local room = needed - WornCount(itemID)
    if room <= 0 then return false end
    if bag == nil or slot == nil then return true end
    local place = bag .. ":" .. slot
    for rank, here in ipairs(SetCopyPlaces(itemID)) do
        if here == place then return rank <= room end
    end
    return true
end

--- The sets changed: read them again and judge again.
function Verdicts:SetsChanged()
    setItems, copyPlaces = nil, nil
    self:Changed()
end

function Verdicts:OnEnable()
    ns.RegisterEvent(self, "EQUIPMENT_SETS_CHANGED", function() Verdicts:SetsChanged() end)
    ns.RegisterEvent(self, "AUCTION_HOUSE_CLOSED", function() Verdicts:ClearSellAnyway() end)
    self:TrimMailed()
end

--------------------------------------------------------------------------------
-- Sell Anyway (the owner, 2026-11-14)
--------------------------------------------------------------------------------

-- Items the player said to sell anyway: [itemID] = true, for this visit
-- to the auction house only. Nothing is saved.
Verdicts.sellAnyway = {}

--- Move a waiting item to Auction until the auction house closes.
function Verdicts:SellAnyway(itemID)
    itemID = tonumber(itemID)
    if not itemID then return false end
    self.sellAnyway[itemID] = true
    self:Changed(true)
    return true
end

--- True while the player said to sell this item anyway.
function Verdicts:SoldAnyway(itemID)
    return itemID ~= nil and self.sellAnyway[itemID] == true
end

--- The auction house closed: every waiting item waits again.
function Verdicts:ClearSellAnyway()
    if next(self.sellAnyway) == nil then return end
    self.sellAnyway = {}
    self:Changed()
end

--- For Tradeskills' auction house drawer (read in a pcall): what Butler
--- says about the item in this bag slot when it says wait, else nil.
--- { short, reason, cost, now, usual } (copper; any may be nil but short
--- and reason). Never raises.
function Verdicts:Waiting(itemID, bag, slot)
    local ok, answer = pcall(function()
        itemID = tonumber(itemID)
        if not itemID or not bag or not slot or not ns.Bags or not ns.Bags.ReadSlot then return nil end
        local entry = ns.Bags.ReadSlot(bag, slot)
        if not entry or entry.itemID ~= itemID then return nil end
        local cache = self.groupCache
        local known = cache and cache.slots and cache.slots[bag .. ":" .. slot]
        if known and known.key == entry.key and known.verdict ~= "wait" then return nil end
        local verdict, reason, _, extra = self:Judge(entry)
        if verdict ~= "wait" then return nil end
        local wait = type(extra) == "table" and extra.wait or {}
        return { short = wait.short or reason, reason = reason, cost = wait.cost,
            now = wait.now, usual = wait.usual }
    end)
    if ok then return answer end
    return nil
end

--- "mail", why and { to, count } when Tradeskills says an alt's queued
--- crafts want some of an item on the Always keep list (only what
--- this character's own crafts can spare); nil otherwise.
function Verdicts:ForAltCraft(entry)
    local share = self:AltCraftShare(entry)
    if not share then return nil end
    share.keepsRest = true
    return "mail", L.Format("Mail %d to %s for their crafts, keep the rest", share.count, share.to), share
end

--- { to, count } when Tradeskills says another character's queued crafts
--- want some of this item and this character's own crafts can spare it;
--- nil for soulbound, the character playing, or nothing to send.
function Verdicts:AltCraftShare(entry)
    if entry.bound then return nil end
    local ts = Sisters:Ask("ts", entry)
    local mailTo = Sisters.String(ts, "mailTo")
    local count = Sisters.Number(ts, "mailCount")
    if not mailTo or self:IsMe(mailTo) or not (count and count > 0) then return nil end
    return { to = mailTo, count = count }
end

--- The short name of the character playing, as Tradeskills gives it (the
--- way Always mail and mail rows name characters), read once per
--- Verdicts.version (its last name can arrive after login). nil without
--- Tradeskills. Nothing is ever mailed to it.
local playing, playingVersion
--- Is this name the character playing? Errands:IsMe, the one test: never
--- a mail, an upgrade or a learned habit to it. No name is not.
function Verdicts:IsMe(name)
    if type(name) ~= "string" or name == "" then return false end
    local errands = ns.Errands
    return errands ~= nil and errands.IsMe ~= nil and errands:IsMe(name) == true
end

--- Is this name one of the player's own characters on another realm or
--- side (Errands:Elsewhere)? A mail rule never sends there.
function Verdicts:Elsewhere(name)
    if type(name) ~= "string" or name == "" then return false end
    local errands = ns.Errands
    return errands ~= nil and errands.Elsewhere ~= nil and errands:Elsewhere(name) == true
end

function Verdicts:Playing()
    if playingVersion ~= self.version then
        playingVersion = self.version
        playing = ns.Errands and ns.Errands.PlayingName and ns.Errands:PlayingName() or nil
    end
    return playing
end

--- Steps 5 to 8: a sister says to keep the item (or mail it to the alt who
--- needs it). Returns verdict, reason, what one is worth and, for Mail,
--- { to, count }; or nil. `entry` (the bag slot) says whether it is
--- soulbound, which can't be mailed.
function Verdicts:Kept(said, entry, noAlt)
    local verdict, reason, worth, extra = self:KeptUpgrade(said, entry and entry.itemID)
    if verdict then return verdict, reason, worth, extra end
    verdict, reason, worth, extra = self:KeptAltCraft(said, entry)
    if verdict then return verdict, reason, worth, extra end
    verdict, reason, worth, extra = self:KeptGoal(said)
    if verdict then return verdict, reason, worth, extra end
    verdict, reason, worth, extra = self:KeptQueue(said, entry)
    if verdict then return verdict, reason, worth, extra end
    verdict, reason, worth, extra = self:KeptAltUpgrade(said, entry, noAlt)
    if verdict then return verdict, reason, worth, extra end
    return self:KeptPetFood(said)
end

--- Equipment: an upgrade now or later, or a tool. Only as many copies as
--- the character wears are kept (one, two rings or trinkets): `wear` tells
--- Groups how many, and a spare copy (`pastWear`) gets its own verdict (a
--- player's five robes were all kept, 2026-10-18).
function Verdicts:KeptUpgrade(said, itemID, pastWear)
    local eq = said.equipment
    if not eq then return nil end
    if (eq.upgrade == "now" or eq.upgrade == "later") and pastWear then return nil end
    local wear = { wear = itemID and self.Wears(itemID) or 1 }
    if eq.upgrade == "now" then
        return "keep", L["An upgrade: wear it"], nil, wear
    elseif eq.upgrade == "later" then
        return "keep", L["An upgrade at a later level"], nil, wear
    elseif Sisters.True(eq, "tool") then
        return "keep", L["A tool you use"]
    end
end

-- Tradeskills: what this character's queue needs, and the alt whose queue
-- wants it.
local function QueueMail(said, entry)
    local ts = said.ts
    local queued = Sisters.Number(ts, "need")
    local mailTo = Sisters.String(ts, "mailTo")
    -- An older Tradeskills could name the character playing, and a
    -- soulbound stack can't go in the mail, whoever's craft wants it.
    if mailTo and (Verdicts:IsMe(mailTo) or (entry and entry.bound)) then mailTo = nil end
    return queued, mailTo, Sisters.Number(ts, "mailCount")
end

--- An alt's queued craft: only what this character's own crafts can spare
--- goes. It comes before a Farmer goal by default: the goal is usually
--- Tradeskills' Set goal gathering for that queue, and Fill mail left two
--- herbs out while it kept them (2026-10-13).
function Verdicts:KeptAltCraft(said, entry)
    local queued, mailTo, share = QueueMail(said, entry)
    if mailTo and share and share > 0 then
        local reason = (queued and queued > 0)
            and L.Format("Mail %d to %s for their crafts, keep %d for yours", share, mailTo, queued)
            or L.Format("Mail %d to %s for their crafts", share, mailTo)
        return "mail", reason, nil, { to = mailTo, count = share, keepsRest = (queued and queued > 0) or nil }
    end
end

--- Farmer: a goal of this character needs it.
function Verdicts:KeptGoal(said)
    local farmer = said.farmer
    local need = Sisters.Number(farmer, "need")
    if need and need > 0 then
        local goal = Sisters.String(farmer, "goal")
        return "keep", goal and L.Format("Your %s goal needs %d more", goal, need)
            or L.Format("A goal needs %d more", need)
    end
end

--- Tradeskills: the craft queue here needs it, or an alt's does.
function Verdicts:KeptQueue(said, entry)
    local queued, mailTo, count = QueueMail(said, entry)
    if queued and queued > 0 then
        -- The alt's share goes in the mail too: Tradeskills' mailCount is
        -- what is left once this character's own crafts are kept back, so
        -- Fill mail sends that many and the rest stays (a player's leather
        -- was all kept while an alt's craft waited on it, 2026-10-11).
        if mailTo and count and count > 0 then
            return "mail", L.Format("Mail %d to %s for their crafts, keep %d for yours", count, mailTo, queued),
                nil, { to = mailTo, count = count, keepsRest = true }
        end
        return "keep", L.Format("Your craft queue needs %d", queued)
    end
    if mailTo then
        return "mail", count and L.Format("Mail %d to %s for their crafts", count, mailTo)
            or L.Format("Mail to %s for their crafts", mailTo), nil, { to = mailTo, count = count }
    end
end

--- No use here, but an upgrade for another of the player's characters
--- (the owner asked 2026-10-11): mail it to them. Equipment says which
--- by GUID, and Tradeskills' record names it.
--- An alt needs one (two rings or trinkets): `count` says how many go,
--- less any already mailed to them, and Groups judges the rest as if no
--- alt wanted them (a pair too many went in the mail, 2026-10-11).
--- Bought to disenchant (Tradeskills' mark) is for breaking, never an
--- alt's upgrade (a player was told to mail one, 2026-10-13): step 8b.
--- Off unless the player ticks "Mail upgrades to your characters" (the
--- owner, 2026-10-13): Verdicts:AltUpgradesOn.
function Verdicts:KeptAltUpgrade(said, entry, noAlt)
    local Number = Sisters.Number
    local eq = said.equipment
    local alt = eq and eq.alt
    local bought = Number(said.ts, "bought")
    if bought and bought > 0 then alt = nil end
    if not Verdicts:AltUpgradesOn() then alt = nil end
    if type(alt) == "table" and not noAlt and not (entry and entry.bound) then
        local to = ns.Errands and ns.Errands.NameOf and ns.Errands:NameOf(alt.key)
        local wanted = to and Verdicts:UpgradeWanted(entry.itemID, to) or 0
        if to and not Verdicts:IsMe(to) and wanted > 0 and not Verdicts:UpgradeHeld(entry.itemID, to) then
            local gain = Number(alt, "gain")
            local level = Number(alt, "level")
            local reason
            if gain and level then
                reason = L.Format("An upgrade for %s (+%d%%) at level %d", to, gain, level)
            elseif gain then
                reason = L.Format("An upgrade for %s (+%d%%)", to, gain)
            elseif level then
                reason = L.Format("An upgrade for %s (an empty slot) at level %d", to, level)
            else
                reason = L.Format("An upgrade for %s (an empty slot)", to)
            end
            return "mail", reason, nil, { to = to, count = wanted, upgrade = true }
        end
    end
end

--- Pets: the pet eats it. Pets' hours are for all the food carried, and
--- only a rough guess (classic's hunger rule), so they are shown, never
--- used to sell food.
---
--- Food to Keep (Pets' Pet page, 2026-11-20): when Pets says some of this
--- food is past the number it keeps (`extra`) and a bank alt is picked,
--- only `keep` of it stays (Groups keeps enough stacks, as Keep on This
--- Character does) and the rest, judged `pastKeep`, is mailed to the bank
--- alt. Never sold or deleted for it; with no bank alt it all stays.
function Verdicts:KeptPetFood(said, entry, pastKeep)
    local pets = said.pets
    if not Sisters.True(pets, "eats") then return nil end
    local buff = Sisters.True(pets, "buff")
    local what = buff and L["Buff food for your pet"] or L["Your pet eats it"]
    local hours = Sisters.Number(pets, "hours")
    if hours and hours > 0 then
        what = buff and L.Format("Buff food for your pet (about %s h of food carried)", Verdicts.Hours(hours))
            or L.Format("Your pet eats it (about %s h of food carried)", Verdicts.Hours(hours))
    end
    local extra, keep = Sisters.Number(pets, "extra"), Sisters.Number(pets, "keep")
    local to = extra and extra > 0 and keep and self:PetFoodTo(entry)
    if to then
        if pastKeep then
            local all = Sisters.Number(pets, "keepAll") or keep
            return "mail", L.Format("Extra pet food. Pets keeps %d.", all), nil, { to = to, bankAlt = true }
        end
        return "keep", what, nil, { keepHere = keep }
    end
    return "keep", what
end

--- Where Food to Keep mails extra pet food: the bank alt, when one is
--- picked, the stack can be mailed and it is not the character playing or
--- one on another realm or side, where the game won't mail.
function Verdicts:PetFoodTo(entry)
    if not (entry and entry.itemID) or entry.bound then return nil end
    local name = ns.BankAlt and ns.BankAlt:Name()
    if not name or self:IsMe(name) or self:Elsewhere(name) then return nil end
    return name
end

-- Rings and trinkets: a character wears two.
local PAIRS = { INVTYPE_FINGER = true, INVTYPE_TRINKET = true }

--- How many of an item an alt wears at once: 2 for rings and trinkets.
function Verdicts.Wears(itemID)
    local _, _, _, equipLoc = Items.Call({ "C_Item.GetItemInfoInstant", "GetItemInfoInstant" }, itemID)
    return PAIRS[equipLoc] and 2 or 1
end

-- An alt's upgrade mailed is counted for 30 days, when unclaimed mail
-- goes back; by then the alt has worn it or Equipment stops calling it one.
Verdicts.MAILED_KEEP = 30 * 24 * 60 * 60

local function Mailed()
    if not ns.db then return {} end
    if type(ns.db.upgradeMailed) ~= "table" then ns.db.upgradeMailed = {} end
    return ns.db.upgradeMailed
end

--- Let go of upgrade notes past MAILED_KEEP, which are never read again
--- (an alt deleted or never played left them for good). Run at login.
function Verdicts:TrimMailed(now)
    local mailed = ns.db and ns.db.upgradeMailed
    if type(mailed) ~= "table" then return end
    now = now or time()
    for itemID, sent in pairs(mailed) do
        local at = type(sent) == "table" and tonumber(sent.at)
        if not (at and now - at < self.MAILED_KEEP) then mailed[itemID] = nil end
    end
end

--- How many more of `itemID` the alt `to` wants as an upgrade: what it
--- wears at once, less what Butler saw mailed to it.
function Verdicts:UpgradeWanted(itemID, to)
    local wants = self.Wears(itemID)
    local sent = Mailed()[itemID]
    if type(sent) == "table" and sent.to == to and type(sent.at) == "number"
        and (time() - sent.at) < self.MAILED_KEEP then
        wants = wants - (tonumber(sent.count) or 0)
    end
    return math.max(0, wants)
end

-- The player can hold an upgrade back from an alt (the owner asked
-- 2026-10-12): one item (`noUpgradeMail[itemID][name] = true`) or every
-- upgrade (`noUpgradesFor[name] = true`), account wide, by full name.
-- Held back, the item gets its next verdict and Fill mail leaves it.
-- Never rename these keys.

--- True when the player said not to mail `itemID` to `to` as an upgrade.
--- Whether Butler offers to mail upgrades to the player's other
--- characters: off unless ticked (`altUpgrades`, account wide; the owner,
--- 2026-10-13). Never rename it.
function Verdicts:AltUpgradesOn()
    return ns.db ~= nil and ns.db.altUpgrades == true
end

function Verdicts:SetAltUpgrades(on)
    if not ns.db then return end
    ns.db.altUpgrades = on and true or false
    self:Changed(true)
end

function Verdicts:UpgradeHeld(itemID, to)
    if type(to) ~= "string" then return false end
    if List("noUpgradesFor")[to] then return true end
    local held = List("noUpgradeMail")[itemID]
    return type(held) == "table" and held[to] == true
end

--- Hold `itemID` back from `to` (`held` true), or let it go to them again.
function Verdicts:HoldUpgrade(itemID, to, held)
    if not itemID or type(to) ~= "string" or to == "" then return end
    local list = List("noUpgradeMail")
    local names = type(list[itemID]) == "table" and list[itemID] or {}
    names[to] = held and true or nil
    list[itemID] = next(names) and names or nil
    self:Changed(true)
end

--- Stop (`held` true) or start again mailing every upgrade to `to`.
function Verdicts:HoldAllUpgrades(to, held)
    if type(to) ~= "string" or to == "" then return end
    List("noUpgradesFor")[to] = held and true or nil
    self:Changed(true)
end

--- The items held back from `to` one by one, as item IDs in order.
function Verdicts:HeldItems(to)
    local ids = {}
    for itemID, names in pairs(List("noUpgradeMail")) do
        if type(names) == "table" and names[to] then ids[#ids + 1] = itemID end
    end
    table.sort(ids)
    return ids
end

--- Everyone with an upgrade held back, by full name in order.
function Verdicts:HeldNames()
    local seen, names = {}, {}
    local function Add(name)
        if type(name) == "string" and not seen[name] then
            seen[name] = true
            names[#names + 1] = name
        end
    end
    for name in pairs(List("noUpgradesFor")) do Add(name) end
    for _, held in pairs(List("noUpgradeMail")) do
        if type(held) == "table" then
            for name in pairs(held) do Add(name) end
        end
    end
    table.sort(names)
    return names
end

--- Undo both kinds for `to`: every upgrade goes to them again.
function Verdicts:UnholdUpgrades(to)
    if type(to) ~= "string" then return end
    List("noUpgradesFor")[to] = nil
    local list = List("noUpgradeMail")
    for itemID, names in pairs(list) do
        if type(names) == "table" then
            names[to] = nil
            if not next(names) then list[itemID] = nil end
        end
    end
    self:Changed(true)
end

--- A mail Butler filled went: write down the alt upgrades in it
--- (`upgradeMailed[itemID] = { to, count, at }`, account wide), so a copy
--- left in the bags isn't offered again.
function Verdicts:UpgradesMailed(to, items)
    if type(to) ~= "string" or type(items) ~= "table" or #items == 0 then return end
    local mailed = Mailed()
    for _, item in ipairs(items) do
        local sent = mailed[item.itemID]
        local count = item.count
        if type(sent) == "table" and sent.to == to then count = count + (tonumber(sent.count) or 0) end
        mailed[item.itemID] = { to = to, count = count, at = time() }
    end
    self:Changed()
end

-- Sent to be broken (a player's report, 2026-12-04): a mail Butler filled
-- for the disenchanter or enchanter (Always disenchant, Your Disenchanter,
-- or the best price being a disenchant) is written down once it goes, so
-- on that character it is broken rather than sent on to the bank alt.
-- Saved account wide, never renamed: sentToDisenchant[GUID][itemID] =
-- { count, at, held }, by the GUID of the character it went to (never a
-- name). `held` is how many that character last carried: each one fewer
-- (broken, sold, mailed or banked) takes one off the count. A note is
-- read for 30 days, as unclaimed mail goes back by then.

local function SentNotes(make)
    local all = ns.db and ns.db.sentToDisenchant
    if type(all) ~= "table" then
        if not (make and ns.db) then return nil end
        all = {}
        ns.db.sentToDisenchant = all
    end
    return all
end

local function PlayerGUID()
    return ns.KeepHere and ns.KeepHere.PlayerGUID and ns.KeepHere.PlayerGUID() or nil
end

local function Fresh(note)
    return type(note) == "table" and (tonumber(note.count) or 0) > 0
        and type(note.at) == "number" and (time() - note.at) < Verdicts.MAILED_KEEP
end

--- A mail Butler filled went to `to`: write down what in it went to be
--- broken there. Nothing when `to` has no GUID Butler knows.
function Verdicts:SentToDisenchant(to, items)
    if type(items) ~= "table" or #items == 0 then return end
    local key = ns.Errands and ns.Errands.KeyOf and ns.Errands:KeyOf(to)
    if type(key) ~= "string" or key == "" then return end
    local all = SentNotes(true)
    if not all then return end
    all[key] = type(all[key]) == "table" and all[key] or {}
    local notes = all[key]
    for _, item in ipairs(items) do
        local count = tonumber(item.count) or 0
        if item.itemID and count > 0 then
            local note = notes[item.itemID]
            if Fresh(note) then count = count + note.count end
            notes[item.itemID] = { count = count, at = time(), held = Fresh(note) and note.held or nil }
        end
    end
    self:Changed()
end

--- The character playing's notes, or nil when the client won't say who
--- that is.
local function MyNotes()
    local guid = PlayerGUID()
    local all = guid and SentNotes()
    return all and type(all[guid]) == "table" and all[guid] or nil
end

--- Take off what the character playing no longer carries. Called as the
--- bags change; true when a note changed.
function Verdicts:SettleSent()
    -- Only a finished read counts. Before the first read of a login the
    -- bags look empty, and the window's first draw took every note off
    -- (found 2026-12-12).
    local bags = ns.Bags
    if not bags or bags.stale or bags.scanning then return false end
    local notes = MyNotes()
    if not notes then return false end
    local changed = false
    for itemID, note in pairs(notes) do
        if not Fresh(note) then
            notes[itemID] = nil
            changed = true
        else
            local carried = ns.Bags:Carried(itemID)
            local held = tonumber(note.held)
            if held and carried < held then
                note.count = note.count - (held - carried)
                changed = true
            end
            if note.held ~= carried then note.held = carried end
            if note.count <= 0 then notes[itemID] = nil end
        end
    end
    return changed
end

--- How many of `itemID` were mailed to the character playing to be broken.
function Verdicts:SentHereCount(itemID)
    local notes = MyNotes()
    local note = notes and notes[itemID]
    return Fresh(note) and note.count or 0
end

--- On the character it was mailed to, to be broken: Disenchant when this
--- character can. Returns verdict, reason and worth, or nil.
function Verdicts:SentHere(entry, said)
    if not entry or self:SentHereCount(entry.itemID) <= 0 then return nil end
    local ts = said.ts
    if not Sisters.True(ts, "canDisenchant") then return nil end
    local value = Sisters.Number(ts, "disenchant")
    return "disenchant", value and L.Format("Disenchant, about %s", Items.FormatMoney(value))
        or L["Disenchant"], value
end

--- Step 8b: bought on the auction house to disenchant (Tradeskills' mark,
--- a player's purchase after a search from its Disenchanting tab, or marked
--- by hand). Disenchant it whatever else it would fetch; mail it to the
--- enchanter when this character can't. Returns verdict, reason, worth and
--- { bought, to }; or nil when it was not bought to disenchant.
function Verdicts:Bought(entry, said)
    local Number, String, True = Sisters.Number, Sisters.String, Sisters.True
    local ts = said.ts
    local bought = Number(ts, "bought")
    if not bought or bought <= 0 then return nil end

    local value = Number(ts, "disenchant")

    if True(ts, "canDisenchant") then
        return "disenchant", value and L.Format("Bought to disenchant, about %s", Items.FormatMoney(value))
            or L["Bought to disenchant"], value, { bought = bought }
    end

    local enchanter = not entry.bound and String(ts, "enchanter") or nil
    if enchanter and self:IsMe(enchanter) then enchanter = nil end
    if enchanter then
        return "mail", L.Format("Bought to disenchant: mail to %s", enchanter), value,
            { to = enchanter, bought = bought }
    end

    return "look", L["Bought to disenchant, but none of your characters can yet"], value, { bought = bought }
end

--- Step 8bb: level Enchanting with your own greens (the owner asked
--- 2026-10-13). Tradeskills' `forEnchanting` names a green this character
--- can break, not crafted, whose likely material its Enchanting still lacks
--- for the crafts that give a point every time, after what it owns. Then
--- Disenchant (the owner, 2026-10-17: a skill point beats a better sale),
--- unless a sale pays more than Verdicts.SKILL_LOSS times as much
--- (STEPS.levelEnch asks first; the owner, 2026-11-10). Returns
--- verdict, reason, worth and { enchanting, yield }; or nil.
--- Verdicts:Groups stops once the greens already picked cover the shortfall.
function Verdicts:ForEnchanting(entry, said)
    local Number, String, True = Sisters.Number, Sisters.String, Sisters.True
    local ts = said.ts
    local wanted = ts and ts.forEnchanting
    if type(wanted) ~= "table" or not True(ts, "canDisenchant") then return nil end
    if (entry.quality or 2) ~= 2 then return nil end
    local material = Number(wanted, "material")
    local short = Number(wanted, "short")
    local recipe = String(wanted, "recipe")
    if not material or not short or short <= 0 or not recipe then return nil end

    local value = Number(ts, "disenchant")
    local name = String(wanted, "materialName")
    if name then name = Items:ColorName(name, material) end
    local reason = name and L.Format("To level Enchanting: %s needs %s", recipe, name)
        or L.Format("To level Enchanting: %s needs what it gives", recipe)
    return "disenchant", reason, value,
        { enchanting = material, short = short, yield = Number(wanted, "yield") or 1 }
end

--- Step 8be: "Disenchant greens here" (the owner asked 2026-10-14). On the
--- character Tradeskills' Mail page names as the disenchanter (its
--- `youDisenchant`), every green it can break goes under Disenchant,
--- unless a vendor or the auction house pays more (STEPS.greensHere asks
--- SellsForMore, so "Always Disenchant" breaks them all). Off unless ticked
--- (`disenchantGreens`, account wide, never rename it). Never crafted
--- greens, which are made to sell; everything kept before this step (sets,
--- the player's lists, quest items, upgrades and tools, goals, the craft
--- queue, an alt's craft, pet food) is still kept. Returns verdict, reason
--- and worth; or nil.
function Verdicts:GreensHere(entry, said)
    if not self:DisenchantGreensOn() then return nil end
    if (entry.quality or 0) ~= 2 then return nil end
    local Number, True = Sisters.Number, Sisters.True
    local ts = said.ts
    if not (True(ts, "youDisenchant") and True(ts, "canDisenchant")) then return nil end
    if True(ts, "crafted") then return nil end
    local value = Number(ts, "disenchant")
    return "disenchant", value and L.Format("You disenchant greens on this character, about %s",
        Items.FormatMoney(value)) or L["You disenchant greens on this character"], value
end

--- Whether "Disenchant greens here" is ticked: off unless the player ticks
--- it (the owner, 2026-10-14).
function Verdicts:DisenchantGreensOn()
    return ns.db ~= nil and ns.db.disenchantGreens == true
end

function Verdicts:SetDisenchantGreens(on)
    if not ns.db then return end
    ns.db.disenchantGreens = on and true or false
    self:Changed(true)
end

--- One sold at auction, after the cut: Tradeskills' usual price, or
--- today's cheapest listing by someone else when that is higher and the
--- scan is fresh (`auctionNow`; a player saw a number well under the AH's
--- lowest while prices were rising, 2026-11-11). Nil when not priced.
function Verdicts.AuctionPrice(ts)
    local usual = Sisters.Number(ts, "auction")
    local now = Sisters.Number(ts, "auctionNow")
    if usual and now and now > usual then return now end
    return usual
end

--- Does a vendor or the auction house pay more for the item than what
--- breaking it gives? Asked before Tradeskills' disenchanter (a player asked, the owner said yes, 2026-10-16), so a
--- green that sells for more is sold instead. The auction house counts as
--- Verdicts:Best counts it (after the cut, less when it sells slowly).
--- `times` asks whether a sale pays more than that many times as much
--- (Levelling Enchanting's Verdicts.SKILL_LOSS). False when nothing says
--- what breaking it gives, or while "Always Disenchant" is ticked.
function Verdicts:SellsForMore(entry, said, unit, times)
    if self:AlwaysDisenchantOn() then return false end
    local Number = Sisters.Number
    local ts = said and said.ts
    local disenchant = Number(ts, "disenchant")
    if not disenchant then return false end
    local most = unit or 0
    local auction = not entry.bound and Verdicts.AuctionPrice(ts) or nil
    if auction then
        if ts.fast == false then auction = math.floor(auction * Verdicts.SLOW) end
        most = math.max(most, auction)
    end
    return most > disenchant * (times or 1)
end

--- Whether "Always Disenchant" is ticked: off unless the player ticks it.
function Verdicts:AlwaysDisenchantOn()
    return ns.db ~= nil and ns.db.disenchantAnyPrice == true
end

function Verdicts:SetAlwaysDisenchant(on)
    if not ns.db then return end
    ns.db.disenchantAnyPrice = on and true or false
    self:Changed(true)
end

--- Step 8c: Tradeskills' disenchanter (the owner asked 2026-10-11: Butler
--- follows that setting). Gear its Mail page would send there (green up
--- to the quality picked, can be disenchanted, never bind on pickup or an
--- upgrade for this character) is mailed there, whatever else it would
--- fetch. Crafted gear goes only when the craft queue marked it Disenchant,
--- and only as many as it marked (`disenchanterCount`; Groups counts them
--- and judges the rest with `pastMark`). Never a soulbound copy, never the
--- character playing. Returns verdict, reason, worth and { to }; or nil.
function Verdicts:ForDisenchanter(entry, said, pastMark)
    if entry.bound then return nil end
    local Number, String = Sisters.Number, Sisters.String
    local ts = said.ts
    local to = String(ts, "disenchanter")
    if not to then return nil end
    if ns.Errands and ns.Errands.FullName then to = ns.Errands:FullName(to) or to end
    if self:IsMe(to) then return nil end
    local marked = Number(ts, "disenchanterCount")
    if marked and pastMark then return nil end

    local value = Number(ts, "disenchant")
    local reason = value and L.Format("For your disenchanter: mail to %s, about %s", to, Items.FormatMoney(value))
        or L.Format("For your disenchanter: mail to %s", to)
    return "mail", reason, value, { to = to, forDisenchant = true, count = marked, marked = marked ~= nil }
end

--------------------------------------------------------------------------------
-- Sell below
--------------------------------------------------------------------------------

--- The Sell below amount in copper, or nil when it is off.
function Verdicts:SellBelow()
    local amount = ns.db and ns.db.sellBelow
    if type(amount) == "number" and amount >= 1 then return math.floor(amount) end
    return nil
end

--- Save the Sell below amount (copper; nil or 0 turns it off) and judge
--- every item again.
function Verdicts:SetSellBelow(copper)
    if not ns.db then return end
    copper = tonumber(copper)
    if copper then copper = math.floor(copper) end
    if copper and copper < 1 then copper = nil end
    if copper == ns.db.sellBelow then return end
    ns.db.sellBelow = copper
    self:Changed(true)
end

--- Auction Only If It Pays (the owner said build it, 2026-11-26, from a
--- mockup): how much more, in percent, the auction house must pay after
--- its cut before Butler picks it over a vendor. 0 (the start) keeps the
--- old way, where one copper more is enough. It only moves items toward
--- the vendor; it never stops a post. Account wide as `auctionMargin`.
Verdicts.AUCTION_MARGINS = { 0, 5, 10, 20, 30, 50 }

function Verdicts:AuctionMargin()
    local margin = ns.db and tonumber(ns.db.auctionMargin)
    if not margin or margin <= 0 then return 0 end
    return math.min(math.floor(margin), 1000)
end

--- Save the percent (nil or 0 turns it off) and judge every item again.
function Verdicts:SetAuctionMargin(percent)
    if not ns.db then return end
    percent = tonumber(percent)
    if percent then percent = math.floor(percent) end
    if percent and percent < 1 then percent = nil end
    if percent == ns.db.auctionMargin then return end
    ns.db.auctionMargin = percent
    self:Changed(true)
end

--- Copper from "1g 50s", "75s", "30c" or "2g5s"; 0 for "off", "0" or
--- nothing. nil when it can't be read. A plain number counts as gold.
function Verdicts.ParseMoney(text)
    text = tostring(text or ""):lower():gsub("%s+", "")
    if text == "" or text == "off" or text == "0" then return 0 end
    if text:match("^%d+$") then return tonumber(text) * 10000 end
    local total, rest = 0, text
    for _, unit in ipairs({ { "g", 10000 }, { "s", 100 }, { "c", 1 } }) do
        local amount, after = rest:match("^(%d+)" .. unit[1] .. "(.*)$")
        if amount then
            total = total + tonumber(amount) * unit[2]
            rest = after
        end
    end
    if rest ~= "" then return nil end
    return total
end

--- Step 11: worth less than the player's Sell below amount, judged on the
--- most it could fetch (vendor, auction after the cut, a disenchant this
--- character or an enchanter can do). Only once Tradeskills has priced it,
--- and never soulbound green or better, which always gets a second look.
function Verdicts:BelowAmount(entry, unit, said)
    local below = self:SellBelow()
    local ts = said.ts
    local bound = entry.bound == true
    if not below or not ts or (bound and (entry.quality or 0) >= 2) then return nil end
    local Number, String, True = Sisters.Number, Sisters.String, Sisters.True
    local auction = not bound and Verdicts.AuctionPrice(ts) or nil
    local disenchant = Number(ts, "disenchant")
    local enchanter = not bound and String(ts, "enchanter") or nil
    if enchanter and self:IsMe(enchanter) then enchanter = nil end
    if disenchant and not True(ts, "canDisenchant") and not enchanter then disenchant = nil end
    local most = math.max(unit, auction or 0, disenchant or 0)
    if most < below then
        return "sell", L.Format("Worth less than %s: %s each", Items.FormatMoney(below),
            Items.FormatMoney(unit)), unit
    end
end

--- Step 12: the best of what a vendor pays, the auction house (after the
--- cut) and disenchanting. Returns verdict, reason and one's worth.
--- Sell below is asked first unless `noBelow` (the Order page puts it
--- where the player wants it).
function Verdicts:Best(entry, unit, said, noBelow)
    local Number, String, True = Sisters.Number, Sisters.String, Sisters.True
    local ts, eq = said.ts, said.equipment

    -- Soulbound gear can only be sold or disenchanted, and green or better
    -- is never sold for the player (the plan: it needs a second look).
    local bound = entry.bound == true

    -- `auction` is what one brings after the cut, and what the row shows.
    -- A slow seller is weighed at less (`auctionWorth`) only to choose
    -- between the auction house and a vendor (2026-11-11: the lowered
    -- number used to show as the price).
    local usual = not bound and Number(ts, "auction") or nil
    local auction = not bound and Verdicts.AuctionPrice(ts) or nil
    local slow = auction and ts.fast == false
    local auctionWorth = auction and math.floor(auction * (slow and Verdicts.SLOW or 1)) or nil

    local disenchant = Number(ts, "disenchant")
    local canDisenchant = True(ts, "canDisenchant")
    local enchanter = not bound and String(ts, "enchanter") or nil
    if enchanter and self:IsMe(enchanter) then enchanter = nil end
    if disenchant and not canDisenchant and not enchanter then disenchant = nil end

    if not noBelow then
        local verdict, reason, worth = self:BelowAmount(entry, unit, said)
        if verdict then return verdict, reason, worth end
    end

    -- Auction Only If It Pays: the auction house must beat a vendor by
    -- the player's percent (0 keeps the old way, one copper is enough).
    local margin = self:AuctionMargin()
    local needed = margin > 0 and math.floor((unit or 0) * (100 + margin) / 100) or unit
    local best, value = "sell", unit
    if auctionWorth and auctionWorth > needed then best, value = "auction", auctionWorth end
    if disenchant and disenchant > value then best, value = "disenchant", disenchant end

    local craft = self:CraftPays(entry, value)
    if craft then return "craft", craft.reason, craft.perItem, { craft = craft } end

    if best == "disenchant" then
        if canDisenchant then
            return "disenchant", L.Format("Disenchant, about %s", Items.FormatMoney(disenchant)), disenchant
        end
        return "mail", L.Format("Mail to %s to disenchant, about %s", enchanter, Items.FormatMoney(disenchant)),
            disenchant, { to = enchanter, forDisenchant = true }
    end

    if best == "auction" then
        -- Tradeskills won't list it: the price it would list at is under
        -- what one costs to make, and selling at a loss is off there.
        -- Wait, as its Sell list does, rather than say Auction.
        -- Sell Anyway (the owner, 2026-11-14) lets one go to Auction for
        -- this visit to the auction house.
        local anyway = self:SoldAnyway(entry.itemID)
        local cost = Number(ts, "belowCost")
        local now = Number(ts, "auctionNow")
        if cost and not anyway then
            return "wait", L.Format("Costs about %s to make, more than it sells for now",
                Items.FormatMoney(cost)), auction,
                { wait = { short = L["Costs more to make"], cost = cost, now = now,
                    usual = usual, auction = auction } }
        end
        -- Today's price is well under the usual one: hold it back, folded
        -- away under Wait for a better price (the owner asked 2026-10-13).
        if now and usual and now < usual * Verdicts.LOW_NOW and not anyway then
            return "wait", L.Format("Selling for about %s right now, usually about %s",
                Items.FormatMoney(now), Items.FormatMoney(usual)), usual,
                { wait = { short = L.Format("Auction usually %s, now %s", Items.FormatMoney(usual),
                    Items.FormatMoney(now)), cost = cost, now = now, usual = usual,
                    auction = auction } }
        end
        local text = slow and L.Format("Auction: you get about %s each, sells slowly", Items.FormatMoney(auction))
            or L.Format("Auction: you get about %s each", Items.FormatMoney(auction))
        return "auction", text, auction
    end

    -- A vendor pays the most. Sold only when something says so: the auction
    -- house was asked and pays less, or Equipment found no use for it.
    local judged = auction ~= nil or (eq and True(eq, "sell"))
    if judged and not (bound and (entry.quality or 0) >= 2) then
        -- Say which: the auction house pays less once its cut and deposit
        -- are taken, or it pays more but sells too slowly to wait for (a
        -- player read "vendor pays more" under a higher auction price).
        if margin > 0 and auctionWorth and auctionWorth > unit then
            return "sell", L.Format("Auction pays only a little more (about %s after the cut). Vendor pays %s each",
                Items.FormatMoney(auction), Items.FormatMoney(unit)), unit
        end
        if auction and auction > unit then
            return "sell", L.Format("Sells slowly at auction (about %s after the cut), vendor pays %s each",
                Items.FormatMoney(auction), Items.FormatMoney(unit)), unit
        end
        if auction then
            return "sell", L.Format("Vendor pays more than the auction house after its cut (about %s): %s each",
                Items.FormatMoney(auction), Items.FormatMoney(unit)), unit
        end
        return "sell", L.Format("Not an upgrade: %s each", Items.FormatMoney(unit)), unit
    end

    -- Soulbound green or better that this class can never wear (Equipment's
    -- `never`), with nothing left to weigh: the disenchant value is known
    -- and lower, or this character can't disenchant at all. Nothing to look
    -- at, so say Sell (a player's report, 2026-11-10).
    if bound and (entry.quality or 0) >= 2 and eq and True(eq, "never") and ts
        and unit and unit > 0 and (disenchant or not canDisenchant) then
        if disenchant then
            return "sell", L.Format("Your class can't use it. Vendor pays more than disenchanting (about %s): %s each",
                Items.FormatMoney(disenchant), Items.FormatMoney(unit)), unit
        end
        return "sell", L.Format("Your class can't use it. Vendor pays %s each", Items.FormatMoney(unit)), unit
    end

    if bound and (entry.quality or 0) >= 2 and eq and True(eq, "sell") then
        if unit and unit > 0 then
            return "look", L.Format("Not an upgrade. Vendor %s each", Items.FormatMoney(unit)), unit
        end
        return "look", L["Not an upgrade."], unit
    end

    -- Short enough for the row; the tooltip says right-click decides it.
    return "look", Each(unit), unit
end

--- Whether "Craft When It Pays More" is ticked: off unless the player
--- ticks it (a player asked, the owner said build it, 2026-10-19).
function Verdicts:CraftPaysOn()
    return ns.db ~= nil and ns.db.craftPays == true
end

function Verdicts:SetCraftPays(on)
    if not ns.db then return end
    ns.db.craftPays = on and true or false
    self:Changed(true)
end

function Verdicts.NeedName(itemID)
    local name = Items.Call({ "C_Item.GetItemNameByID", "C_Item.GetItemInfo", "GetItemInfo" }, itemID)
    if type(name) == "string" and name ~= "" then return name end
    Items:RequestLoad(itemID)
    return L.Format("item %s", tostring(itemID))
end

--- A craft the character knows that makes the item worth more than `value`
--- (Butler's best price for one), from Tradeskills, while the setting is on.
--- { recipeID, crafts, perItem, gain, reason, name, needs, others }, or nil.
function Verdicts:CraftPays(entry, value)
    if not self:CraftPaysOn() or not entry.itemID then return nil end
    local carried = ns.Bags.Carried and ns.Bags:Carried(entry.itemID) or entry.count
    local craft = Sisters:CraftFor(entry.itemID, carried, self:SkippedCrafts())
    if not craft or self:CraftSkipped(craft.recipeID) then return nil end
    value = value or 0
    if craft.perItem <= value * Verdicts.CRAFT_MARGIN or craft.perItem <= value then return nil end
    local used = math.min(carried or 0, craft.crafts * craft.per)
    local gain = math.floor((craft.perItem - value) * used)
    if gain < Verdicts.CRAFT_LEAST then return nil end
    local reason
    if #craft.needs > 0 then
        local parts = {}
        for i, need in ipairs(craft.needs) do
            parts[i] = ("%d %s"):format(need.count, Verdicts.NeedName(need.itemID))
        end
        reason = L.Format("Make %s (needs %s), about %s more than selling it",
            craft.name, table.concat(parts, ", "), Items.FormatMoney(gain))
    else
        reason = L.Format("Make %s, about %s more than selling it", craft.name, Items.FormatMoney(gain))
    end
    return { recipeID = craft.recipeID, name = craft.name, crafts = craft.crafts, perItem = craft.perItem,
        gain = gain, reason = reason, needs = craft.needs, others = craft.others or {} }
end

-- Crafts the player said no to (the owner, 2026-10-26: Butler kept saying
-- to make Handstitched Leather Vests). Right-click a Craft row for "Don't
-- Suggest This Craft"; Settings' "Crafts You Turned Off:" brings them all
-- back. Kept account wide by recipe ID, craftSkip[recipeID] = its name;
-- never rename it. Tradeskills is told which to pass over, so the next
-- best craft for the item still shows.

--- The recipes turned off, { [recipeID] = name }; never nil.
function Verdicts:SkippedCrafts()
    local skip = ns.db and ns.db.craftSkip
    return type(skip) == "table" and skip or {}
end

function Verdicts:CraftSkipped(recipeID)
    return recipeID ~= nil and self:SkippedCrafts()[recipeID] ~= nil
end

function Verdicts:SkippedCraftCount()
    local count = 0
    for _ in pairs(self:SkippedCrafts()) do count = count + 1 end
    return count
end

--- Stop suggesting one recipe.
function Verdicts:SkipCraft(recipeID, name)
    recipeID = tonumber(recipeID)
    if not (ns.db and recipeID) then return end
    if type(ns.db.craftSkip) ~= "table" then ns.db.craftSkip = {} end
    name = type(name) == "string" and name or tostring(recipeID)
    ns.db.craftSkip[recipeID] = name
    ns.Print(L.Format("Butler won't suggest %s again.", name))
    self:Changed(true)
end

--- Bring back every craft turned off.
function Verdicts:ShowSkippedCrafts()
    if not ns.db then return end
    ns.db.craftSkip = nil
    self:Changed(true)
end

--- "2.5" or "8": hours as the row shows them.
function Verdicts.Hours(hours)
    local rounded = math.floor(hours * 10 + 0.5) / 10
    if rounded == math.floor(rounded) then return tostring(math.floor(rounded)) end
    return tostring(rounded)
end

--------------------------------------------------------------------------------
-- Groups
--------------------------------------------------------------------------------

--- The bags as groups, in Verdicts.ORDER: { verdict, label, rows, count,
--- worth }, each row one item (stacks of the same link put together) with
--- its slots. Kept until the bags or a verdict change.
function Verdicts:Groups()
    self:PricesMoved()
    local bagsVersion = ns.Bags.version
    local cache = self.groupCache
    if cache and cache.bags == bagsVersion and cache.verdicts == self.version then
        return cache.groups
    end

    -- What was sent here to be broken and has left the bags since.
    if self:SettleSent() then self.version = self.version + 1 end

    local byVerdict, rowsByKey = {}, {}
    for _, verdict in ipairs(self.ORDER) do
        byVerdict[verdict] = { verdict = verdict, label = self.LABELS[verdict], rows = {}, count = 0, worth = 0 }
    end

    local entries = {}
    for _, entry in pairs(ns.Bags.slots) do entries[#entries + 1] = entry end
    -- Soulbound copies first, so the copy of an upgrade kept to wear is
    -- one that can't be sold anyway.
    table.sort(entries, function(a, b)
        if (a.bound and true or false) ~= (b.bound and true or false) then return a.bound and true or false end
        if a.bag ~= b.bag then return a.bag < b.bag end
        return a.slot < b.slot
    end)

    -- Each item's slots, for what the player keeps on this character.
    local byItem = {}
    for _, entry in ipairs(entries) do
        local id = entry.itemID
        if id then
            byItem[id] = byItem[id] or {}
            byItem[id][#byItem[id] + 1] = entry
        end
    end
    local plans, splits = {}, {}

    -- How many of each item have gone to an alt's upgrade so far: past
    -- what it wants, a copy gets its own verdict.
    local allotted, slotVerdicts, judged = {}, {}, {}
    for _, entry in ipairs(entries) do
        local verdict, reason, unit, extra = self:Judge(entry)
        -- Kept on this character: only enough stacks for the number; the
        -- rest are judged past it. A stack holding more is split.
        local pastKeep
        if extra and extra.keepHere and ns.KeepHere then
            local id = entry.itemID
            local plan = plans[id]
            if not plan then
                -- Only stacks not yet given a verdict: one already going
                -- to an alt (a rule above the keep) is not kept here, so
                -- picking it kept nothing and sold the rest (2026-12-14).
                local open = {}
                for _, other in ipairs(byItem[id] or { entry }) do
                    if other == entry or not judged[other] then open[#open + 1] = other end
                end
                local kept, split = ns.KeepHere.Plan(open, extra.keepHere)
                plan = { kept = kept, split = split }
                plans[id] = plan
                if split then
                    splits[#splits + 1] = { bag = split.entry.bag, slot = split.entry.slot,
                        itemID = id, count = split.entry.count, extra = split.extra }
                end
            end
            if not plan.kept[entry] then
                pastKeep = true
                verdict, reason, unit, extra = self:Judge(entry, nil, true)
            elseif plan.split and plan.split.entry == entry and not ns.KeepHere:CanSplitNow() then
                reason = L.Format("Keeping %d on this character. Free one bag slot so Butler can split off the rest.",
                    extra.keepHere)
            end
        end
        -- An upgrade for this character: only the copies it wears are kept,
        -- counted by link, so two different random suffixes are both kept
        -- (each is judged on its own).
        local pastWear
        if extra and extra.wear then
            local id = tostring(entry.link or entry.itemID)
            if (allotted["w" .. id] or 0) >= extra.wear then
                pastWear = true
                verdict, reason, unit, extra = self:Judge(entry, nil, pastKeep, true)
            else
                allotted["w" .. id] = (allotted["w" .. id] or 0) + (entry.count or 1)
            end
        end
        -- Greens broken to level Enchanting: once those before it should give
        -- enough of the material, a copy gets its own verdict.
        if extra and extra.enchanting then
            local id = extra.enchanting
            if (allotted["e" .. id] or 0) >= (extra.short or 0) then
                verdict, reason, unit, extra = self:Judge(entry, true, pastKeep, pastWear)
            else
                allotted["e" .. id] = (allotted["e" .. id] or 0) + (extra.yield or 1) * (entry.count or 1)
            end
        end
        if extra and extra.upgrade then
            local id = entry.itemID
            if (allotted[id] or 0) >= (extra.count or 1) then
                verdict, reason, unit, extra = self:Judge(entry, true, pastKeep, pastWear)
            else
                allotted[id] = (allotted[id] or 0) + entry.count
            end
        end
        -- Crafted gear for the disenchanter: only as many copies as the
        -- craft queue marked Disenchant.
        if extra and extra.marked then
            local id = "m" .. tostring(entry.itemID)
            if (allotted[id] or 0) >= (extra.count or 0) then
                verdict, reason, unit, extra = self:Judge(entry, nil, pastKeep, pastWear, true)
            else
                allotted[id] = (allotted[id] or 0) + entry.count
            end
        end
        slotVerdicts[entry.bag .. ":" .. entry.slot] = { key = entry.key, verdict = verdict, reason = reason,
            keepsRest = type(extra) == "table" and extra.keepsRest or nil }
        judged[entry] = true
        local group = byVerdict[verdict]
        local key = verdict .. "|" .. (entry.bound and "b|" or "") .. tostring(entry.link or entry.itemID)
        -- A Mail row goes to one character: stacks of one item going to
        -- two (an alt's share, then the bank alt) are two rows, or Fill
        -- Mail sent the first name all of it, capped at its share
        -- (2026-12-14).
        if verdict == "mail" and extra and type(extra.to) == "string" then
            key = key .. "|to|" .. extra.to
            -- Marked crafts for an alt who also wants one to wear: each
            -- row has a number of its own.
            if extra.marked then key = key .. "|marked" end
        end
        local row = rowsByKey[key]
        if not row then
            row = {
                type = "item", verdict = verdict, reason = reason, unit = unit,
                itemID = entry.itemID, link = entry.link, icon = entry.icon,
                quality = entry.quality, bound = entry.bound,
                mailTo = extra and extra.to, mailCount = extra and extra.count,
                upgrade = extra and extra.upgrade or nil,
                keptUpgrade = verdict == "keep" and extra and extra.wear ~= nil or nil,
                forDisenchant = extra and extra.forDisenchant or nil,
                bought = extra and extra.bought,
                craft = extra and extra.craft, wait = extra and extra.wait,
                keepsRest = extra and extra.keepsRest or nil,
                name = Items:Name(entry.link, entry.itemID) or L.Format("item %s", tostring(entry.itemID)),
                count = 0, slots = {},
            }
            rowsByKey[key] = row
            group.rows[#group.rows + 1] = row
        end
        row.count = row.count + entry.count
        row.slots[#row.slots + 1] = entry
        group.count = group.count + 1
    end

    local groups = {}
    for _, verdict in ipairs(self.ORDER) do
        local group = byVerdict[verdict]
        for _, row in ipairs(group.rows) do
            -- A craft row shows what crafting gains over selling, for
            -- the whole stack.
            row.worth = row.craft and row.craft.gain or (row.unit or 0) * row.count
            group.worth = group.worth + row.worth
            -- Slots in bag order, so a sale goes through the bags as the
            -- player reads them.
            table.sort(row.slots, function(a, b)
                if a.bag ~= b.bag then return a.bag < b.bag end
                return a.slot < b.slot
            end)
        end
        -- Bought to disenchant first, then most valuable, then by name.
        table.sort(group.rows, function(a, b)
            if (a.bought ~= nil) ~= (b.bought ~= nil) then return a.bought ~= nil end
            if a.worth ~= b.worth then return a.worth > b.worth end
            return a.name < b.name
        end)
        group.count = #group.rows
        groups[#groups + 1] = group
    end

    self.groupCache = { bags = bagsVersion, verdicts = self.version, groups = groups,
        slots = slotVerdicts }
    if #splits > 0 and ns.KeepHere then ns.KeepHere:SplitSoon(splits) end
    return groups
end

--- What the window shows for a slot, when the last Groups read it as it is.
function Verdicts:KeptRow(entry)
    local cache = self.groupCache
    local known = cache and cache.slots and cache.slots[entry.bag .. ":" .. entry.slot]
    return known and known.key == entry.key and known or nil
end

--- The verdict a slot shows in the window: a copy past an alt's upgrade
--- has its own (Groups). Asked again before a click acts on a slot.
function Verdicts:VerdictOf(entry)
    self:Groups()
    local cache = self.groupCache
    local known = cache and cache.slots and cache.slots[entry.bag .. ":" .. entry.slot]
    if known and known.key == entry.key then return known.verdict end
    return (self:Judge(entry))
end

--- For Tradeskills' Sell Marked and Disenchant Next (read in a pcall): does
--- Butler keep the copy in this bag slot? True for one under Keep or Bank,
--- whichever rule put it there, and for what stays when an alt's craft gets
--- its share. False when it may go. "Vendors won't buy it" is not a wish to
--- keep it, so that is false. nil when the slot holds something else or
--- can't be judged. Never raises.
function Verdicts:KeepsCopy(itemID, bag, slot)
    local ok, keeps = pcall(function()
        itemID = tonumber(itemID)
        if not itemID or not bag or not slot then return nil end
        ns.Bags:ReadNow()
        local entry = ns.Bags.ReadSlot(bag, slot)
        if not entry or entry.itemID ~= itemID then return nil end
        entry.quest = ns.Bags.ReadQuest(bag, slot, itemID)
        self:ForgetIfOld()
        self:Groups()
        local verdict, reason, _, extra
        local row = self:KeptRow(entry)
        if row then
            verdict, reason, extra = row.verdict, row.reason, row
        else
            verdict, reason, _, extra = self:Judge(entry)
        end
        if verdict == "keep" then return reason ~= L["Vendors won't buy it"] end
        return verdict == "bank" or (type(extra) == "table" and extra.keepsRest == true)
    end)
    if ok then return keeps end
    return nil
end

--- One group by its verdict.
function Verdicts:Group(verdict)
    for _, group in ipairs(self:Groups()) do
        if group.verdict == verdict then return group end
    end
end

--------------------------------------------------------------------------------
-- Change
--------------------------------------------------------------------------------

--- Something a verdict leans on moved (a choice, an item loaded): judge
--- again and redraw what shows. `now` redraws at once, for a click.
function Verdicts:Changed(now)
    self.version = self.version + 1
    self:Redraw(now)
end

--- Judge only these items again (`ids`: [itemID] = true), and redraw. What
--- an open quest wants moved for them alone; every other item keeps its
--- answer, so the four sisters are not asked about the whole bag again.
function Verdicts:ForgetItems(ids)
    if memoVersion == self.version then
        for key, known in pairs(memo) do
            if known[5] == nil or ids[known[5]] then memo[key] = nil end
        end
    end
    self.groupCache = nil
    -- Lists drawn once per Verdicts.version look at this too.
    self.forgot = (self.forgot or 0) + 1
    if ns.BagView and type(ns.BagView.ForgetItems) == "function" then ns.BagView:ForgetItems(ids) end
    self:Redraw(nil, ids)
end

--- Judge every item again next time it is asked, without a redraw: the
--- window opening, so what the other addons say is fresh for each look.
function Verdicts:Forget()
    -- Sets read again too: at login the client can answer before it has them.
    setItems = nil
    self.version = self.version + 1
    local clock = rawget(_G, "GetTime")
    self.forgotAt = type(clock) == "function" and clock() or nil
end

-- How long verdicts are trusted while the window is closed.
Verdicts.FRESH_FOR = 30

--- The trash can and the tooltip line judge while the window is closed,
--- when a craft queued or a goal set since the window was last open would
--- go unseen: ask the other addons again once the verdicts are older than
--- FRESH_FOR. Never while the window shows (opening it asked them) and at
--- most once in that time, so a burst of hovers stays one read.
function Verdicts:ForgetIfOld()
    if ns.UI and ns.UI.IsShown and ns.UI:IsShown() then return end
    local clock = rawget(_G, "GetTime")
    if type(clock) ~= "function" then return end
    local now = clock()
    if self.forgotAt and now - self.forgotAt < self.FRESH_FOR then return end
    self:Forget()
end

--- The bags changed (Bags.version moved).
function Verdicts:BagsChanged()
    -- What was sent here to be broken and has left the bags since.
    if self:SettleSent() then self.version = self.version + 1 end
    self:Redraw(true)
end

--- Redraw what shows. `ids` ([itemID] = true): only these items moved.
function Verdicts:Redraw(now, ids)
    if ns.UI then ns.UI:Refresh() end
    if ns.Selling then ns.Selling:Update() end
    if ns.Trash then ns.Trash:Changed() end
    if ns.SwapWhenFull then ns.SwapWhenFull:Changed() end
    if ns.BagWindow then ns.BagWindow:Changed(nil, ids) end
    if ns.PlaceBar then ns.PlaceBar:Changed() end
    if ns.BagMarks then ns.BagMarks:Changed() end
end

--------------------------------------------------------------------------------
-- Commands
--------------------------------------------------------------------------------

local function PrintList(name, title)
    local ids = {}
    for itemID in pairs(List(name)) do ids[#ids + 1] = itemID end
    table.sort(ids)
    if #ids == 0 then
        ns.PrintRaw(("  |c%s%s|r"):format(ns.COLORS.muted, L.Format("%s: none", title)))
        return
    end
    local names = {}
    for _, itemID in ipairs(ids) do
        local itemName, link = Items.Call({ "C_Item.GetItemInfo", "GetItemInfo" }, itemID)
        if not itemName then Items:RequestLoad(itemID) end
        local to = List(name)[itemID]
        local shown = link or itemName or L.Format("item %s", tostring(itemID))
        names[#names + 1] = type(to) == "string" and L.Format("%s to %s", shown, to) or shown
    end
    ns.PrintRaw(("  |c%s%s|r %s"):format(ns.COLORS.muted, L.Format("%s (%d):", title, #ids), table.concat(names, ", ")))
end

ns.RegisterCommand("lists", L["show your Always keep, Always sell, Always bank and Always mail lists"], function()
    ns.Print(L["your lists (right-click a row in the Butler window to change them)"])
    PrintList("alwaysKeep", L["Always keep"])
    PrintList("alwaysSell", L["Always sell"])
    PrintList("alwaysAuction", L["Always auction"])
    PrintList("alwaysBank", L["Always bank"])
    PrintList("alwaysDisenchant", L["Always disenchant"])
    PrintList("alwaysMail", L["Always mail"])
    if ns.KeepHere then ns.KeepHere:PrintMine() end
    if ns.Learning then ns.Learning:PrintLearned() end
end)

local function ItemName(itemID)
    local itemName, link = Items.Call({ "C_Item.GetItemInfo", "GetItemInfo" }, itemID)
    if not itemName then Items:RequestLoad(itemID) end
    return link or itemName or L.Format("item %d", itemID)
end

ns.RegisterCommand("greens", L["turn disenchanting every green on your disenchanter on or off"], function(arg)
    arg = (arg or ""):lower():match("^%s*(.-)%s*$")
    local on
    if arg == "on" then on = true elseif arg == "off" then on = false
    else on = not Verdicts:DisenchantGreensOn() end
    Verdicts:SetDisenchantGreens(on)
    ns.Print(on and L["On your disenchanter, Butler says to disenchant every green it can break."]
        or L["On your disenchanter, Butler goes back to judging greens by what they're worth."])
end)

-- Craft When It Pays More: typed only, so it stays out of the help line.
ns.commands.craft = { fn = function(arg)
    arg = (arg or ""):lower():match("^%s*(.-)%s*$")
    local on
    if arg == "on" then on = true elseif arg == "off" then on = false
    else on = not Verdicts:CraftPaysOn() end
    Verdicts:SetCraftPays(on)
    ns.Print(L["Craft When It Pays More:"] .. " " .. (on and L["On"] or L["Off"]))
end }

-- Upgrades held back from a character (right-click a Mail upgrade row).
-- Undo lets them go again; nothing else is deleted.
ns.RegisterCommand("altupgrades", L["turn offering to mail upgrades to your other characters on or off"], function()
    Verdicts:SetAltUpgrades(not Verdicts:AltUpgradesOn())
    ns.Print(Verdicts:AltUpgradesOn() and L["Butler offers to mail gear to the character it's an upgrade for."]
        or L["Butler no longer offers to mail upgrades to your other characters."])
end)

ns.RegisterCommand("upgrademail", L["list upgrades you hold back from your characters (upgrademail undo Name to mail them again)"], function(rest)
    rest = (rest or ""):match("^%s*(.-)%s*$")
    local name = rest:match("^undo%s+(.+)$")
    if name then
        if ns.Errands and ns.Errands.FullName then name = ns.Errands:FullName(name) end
        local known = false
        for _, held in ipairs(Verdicts:HeldNames()) do
            if held == name then known = true end
        end
        if not known then
            ns.Print(L.Format("nothing is held back from %s.", name))
            return
        end
        Verdicts:UnholdUpgrades(name)
        ns.Print(L.Format("upgrades go to %s again.", name))
        return
    end
    local names = Verdicts:HeldNames()
    if #names == 0 then
        ns.Print(L["every upgrade goes to your characters. Right-click an upgrade under Mail to hold it back."])
        return
    end
    ns.Print(L["upgrades you hold back (type /bbutler upgrademail undo Name to mail them again)"])
    for _, who in ipairs(names) do
        if List("noUpgradesFor")[who] then
            ns.PrintRaw(("  |c%s%s|r"):format(ns.COLORS.muted, L.Format("%s: no upgrades", who)))
        end
        local items = {}
        for _, itemID in ipairs(Verdicts:HeldItems(who)) do items[#items + 1] = ItemName(itemID) end
        if #items > 0 then
            ns.PrintRaw(("  |c%s%s (%d):|r %s"):format(ns.COLORS.muted, who, #items, table.concat(items, ", ")))
        end
    end
end)

ns.RegisterCommand("vendor", L["turn the Butler window coming up at a vendor on or off"], function()
    ns.db.openAtVendor = not ns.db.openAtVendor
    ns.Print(ns.db.openAtVendor and L["the Butler window comes up at every vendor."]
        or L["the Butler window no longer comes up at a vendor."])
end)

-- Deletes the player's choices, so typed only, with "confirm" (a house
-- rule: no button deletes data).
ns.RegisterCommand("reset", L["empty your Always keep, sell, bank and mail lists and what Butler learned (type: reset confirm)"], function(rest)
    if rest ~= "confirm" then
        ns.Print(L["this empties your Always keep, Always sell, Always bank and Always mail lists, and forgets what Butler learned from you. To do it, type /bbutler reset confirm"])
        return
    end
    ns.db.alwaysKeep, ns.db.alwaysSell, ns.db.alwaysBank, ns.db.alwaysMail = {}, {}, {}, {}
    -- The two lists added later too, so "decides every item again" is true.
    ns.db.alwaysAuction, ns.db.alwaysDisenchant = {}, {}
    if ns.Learning then ns.Learning:ForgetAll() end
    Verdicts:Changed(true)
    ns.Print(L["your Always keep, Always sell, Always bank and Always mail lists are empty, and Butler has forgotten what it learned from you. Butler decides every item again."])
end)

-- Asked 2026-10-11: anything worth less than an amount the player sets
-- joins Sell. It never deletes or sells by itself; Sell is still a click.
ns.RegisterCommand("sellbelow", L["sell anything worth less than an amount, e.g. sellbelow 50s (sellbelow off to stop)"], function(rest)
    rest = rest or ""
    if rest:match("^%s*$") then
        local below = Verdicts:SellBelow()
        ns.Print(below and L.Format("items worth less than %s go under Sell. Type /bbutler sellbelow off to stop.", Items.FormatMoney(below))
            or L["Sell below is off. Type an amount to turn it on, e.g. /bbutler sellbelow 50s or /bbutler sellbelow 1g 20s"])
        return
    end
    local copper = Verdicts.ParseMoney(rest)
    if not copper then
        ns.Print(L["type an amount like 50s, 1g 20s or 75c, or off."])
        return
    end
    Verdicts:SetSellBelow(copper)
    local below = Verdicts:SellBelow()
    ns.Print(below and L.Format("items worth less than %s now go under Sell. Nothing sells until you click Sell.", Items.FormatMoney(below))
        or L["Sell below is off."])

end)
