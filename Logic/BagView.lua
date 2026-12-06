-- Blackthornes Butler -- Logic/BagView.lua
-- What the Bags window shows: the items in groups, the marks on them, what a
-- search or a chip keeps lit, which items are new, and the bank's and every
-- character's items for the view-only tabs.
--
-- The owner asked (2026-10-19, players kept asking for a bag addon in the
-- house style) for a bag window inside Butler, with a one big bag choice.
-- Nothing here changes the bags: it only reads what Bags, Verdicts, the
-- sisters and Tradeskills' Holdings already know. UI/BagWindow.lua draws it.
--
-- Saved, account wide, never rename them: `bagWindow` (on only when true),
-- `bagGroupBy` ("todo", "type", "grid" or "bag"), `bagItemSize` ("normal",
-- "large" or "larger"), `bagItemLevel` and `bagNewGlow` (on unless false),
-- `bagScale` (the size grip's). `bagEmptySlots` stays in the save, unread:
-- empty slots always show now.
-- `bankCopies[guid] = { at, items = { [itemID] = count } }` (account wide,
-- never rename it): each character's bank as Butler last read it, so the
-- Bank tab still shows it away from the banker without Tradeskills (a
-- player's report, 2026-11-10). Written only from a read that saw the
-- bank's slots, so an empty read never wipes a good copy.

local _, ns = ...
local L = ns.L

local BagView = ns.NewModule("BagView")

local Items = ns.Items

BagView.GROUPS = { "todo", "type", "grid", "bag" }
BagView.GROUP_WORDS = {
    todo = L["What To Do"],
    type = L["Item Type"],
    grid = L["One Grid"],
    bag = L["By Bag"],
}

BagView.SIZES = { "normal", "large", "larger" }
BagView.SIZE_WORDS = {
    normal = L["Normal"],
    large = L["Large"],
    larger = L["Larger"],
}
-- An item's square, in pixels, at each size.
BagView.SIZE_PIXELS = { normal = 37, large = 43, larger = 49 }

-- The chips, one lit at a time: what each keeps bright.
BagView.CHIPS = { "upgrade", "sell", "craft", "goal" }
BagView.CHIP_WORDS = {
    upgrade = L["Upgrades"],
    sell = L["To Sell"],
    craft = L["For My Crafts"],
    goal = L["For My Goals"],
}

-- Item Type: the game's item classes, in this order. Greys go under Sell.
BagView.TYPE_ORDER = { "quest", "armor", "weapons", "trade", "food", "other", "sell" }
BagView.TYPE_WORDS = {
    quest = L["QUEST"],
    armor = L["ARMOR"],
    weapons = L["WEAPONS"],
    trade = L["TRADE GOODS"],
    food = L["FOOD AND DRINK"],
    other = L["OTHER"],
    sell = L["Sell"]:upper(),
}

-- Moves whenever what the window shows could change.
BagView.version = 0

--------------------------------------------------------------------------------
-- Settings
--------------------------------------------------------------------------------

local function DB()
    return ns.db or {}
end

--- Is Butler's bag window in use? Off unless ticked (a big new feature).
function BagView:On()
    return DB().bagWindow == true
end

local function Pick(list, value, fallback)
    for _, item in ipairs(list) do
        if item == value then return value end
    end
    return fallback
end

function BagView:GroupBy()
    return Pick(self.GROUPS, DB().bagGroupBy, "todo")
end

function BagView:SetGroupBy(value)
    if not ns.db then return end
    ns.db.bagGroupBy = Pick(self.GROUPS, value, "todo")
    self:Changed()
end

function BagView:ItemSize()
    return Pick(self.SIZES, DB().bagItemSize, "normal")
end

function BagView:SetItemSize(value)
    if not ns.db then return end
    ns.db.bagItemSize = Pick(self.SIZES, value, "normal")
    self:Changed()
end

function BagView:Pixels()
    return self.SIZE_PIXELS[self:ItemSize()]
end

function BagView:ItemLevelOn()
    return DB().bagItemLevel ~= false
end

function BagView:SetItemLevelOn(on)
    if ns.db then ns.db.bagItemLevel = on and true or false end
    self:Changed()
end

function BagView:NewGlowOn()
    return DB().bagNewGlow ~= false
end

function BagView:SetNewGlowOn(on)
    if ns.db then ns.db.bagNewGlow = on and true or false end
    self:Changed()
end

--- Something the window shows moved: draw it again.
function BagView:Changed()
    self.version = self.version + 1
    if ns.BagWindow then ns.BagWindow:Changed() end
end

--------------------------------------------------------------------------------
-- Marks
--------------------------------------------------------------------------------

-- [link or ID] = marks, for one Verdicts.version, and the item each is for.
local marks, marksItem, marksVersion = {}, {}, -1

--- What an item's square says at a glance: { upgrade, sell, vendor, mail, goal,
--- craft, quest, verdict }. The sisters are asked once per item each time
--- the verdicts move, as the Butler window asks them.
function BagView:Marks(entry)
    if not entry or not entry.itemID then return nil end
    local verdicts = ns.Verdicts
    if marksVersion ~= verdicts.version then
        marks, marksItem, marksVersion = {}, {}, verdicts.version
    end
    local key = tostring(entry.link or entry.itemID) .. "|" .. tostring(entry.count or 1)
        .. "|" .. entry.bag .. ":" .. entry.slot
    local known = marks[key]
    if known then return known end

    local verdict = verdicts:VerdictOf(entry)
    local said = ns.Sisters:AskAll(entry)
    local Sisters = ns.Sisters
    local result = {
        verdict = verdict,
        upgrade = Sisters.String(said.equipment, "upgrade") == "now",
        sell = verdict == "sell" or verdict == "auction",
        vendor = verdict == "sell",
        mail = verdict == "mail",
        goal = (Sisters.Number(said.farmer, "need") or 0) > 0,
        craft = (Sisters.Number(said.ts, "need") or 0) > 0 or (Sisters.Number(said.ts, "mailCount") or 0) > 0,
        quest = entry.quest ~= nil,
    }
    marks[key] = result
    marksItem[key] = entry.itemID
    return result
end

--- Drop the marks kept for these items (`ids`: [itemID] = true), so they
--- are read again with their new verdict (Verdicts:ForgetItems).
function BagView:ForgetItems(ids)
    if marksVersion ~= ns.Verdicts.version then return end
    for key, itemID in pairs(marksItem) do
        if ids[itemID] then
            marks[key] = nil
            marksItem[key] = nil
        end
    end
end

--- Does an item answer the chip lit (nil: every item does)?
function BagView:MatchesChip(entry, chip)
    if not chip then return true end
    local found = self:Marks(entry)
    return found ~= nil and found[chip] == true
end

--------------------------------------------------------------------------------
-- Search
--------------------------------------------------------------------------------

--- The words typed, folded for matching, or nil for none.
function BagView.Fold(text)
    if type(text) ~= "string" then return nil end
    text = text:gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then return nil end
    return text:lower()
end

--- Does an item's name or number match what was typed?
function BagView.Matches(name, itemID, search)
    if not search then return true end
    if type(name) == "string" and name:lower():find(search, 1, true) then return true end
    return itemID ~= nil and tostring(itemID) == search
end

--- An item's name from its link, else the client.
function BagView.NameOf(entry)
    local name = Items.NameFromLink(entry.link)
    if name then return name end
    local info = ns.Everyone and ns.Everyone.Info(entry.itemID)
    return info and info.name or nil
end

--------------------------------------------------------------------------------
-- New items
--
-- The game keeps its own new item flag on each bag slot (C_NewItems), set when
-- an item comes in and cleared when the player looks, and it lasts through a
-- /reload, so a reload never makes old items new. Butler asks it first. A
-- client without it falls back to a count: how many of each item the bags
-- held at the first full read this session, more than that being new. That
-- count is taken only once a whole read is done, never from the empty list a
-- /reload starts with (which made every item glow). Hovering a square ends
-- its glow either way. Nothing is saved.
--------------------------------------------------------------------------------

BagView.seen = nil
BagView.looked = {}

--- The game's own flag for a slot: true or false, or nil without the call.
function BagView.GameSaysNew(bag, slot)
    local api = _G.C_NewItems
    if type(api) ~= "table" or type(api.IsNewItem) ~= "function" then return nil end
    local ok, new = pcall(api.IsNewItem, bag, slot)
    if not ok then return nil end
    local okBool, value = pcall(function() return new and true or false end)
    if not okBool then return nil end
    return value
end

local function LookKey(entry)
    return ("%s:%s:%s:%s"):format(tostring(entry.bag), tostring(entry.slot), tostring(entry.link or entry.itemID), tostring(entry.count))
end

function BagView:NoteSeen()
    if self.seen or self.noting then return end
    self.noting = true
    local function Take()
        BagView.noting = nil
        if BagView.seen then return end
        BagView:ClearNew()
        if ns.BagWindow and ns.BagWindow.Changed then ns.BagWindow:Changed() end
    end
    -- Only a finished read counts as what was already there.
    if ns.Bags.scanning or ns.Bags.stale or not next(ns.Bags.slots) then
        ns.Bags:Scan(Take)
    else
        Take()
    end
end

function BagView:IsNew(entry)
    if not (entry and entry.itemID) then return false end
    if self.looked[LookKey(entry)] then return false end
    local game = BagView.GameSaysNew(entry.bag, entry.slot)
    if game ~= nil then return game end
    if not self.seen then return false end
    return ns.Bags:Carried(entry.itemID) > (self.seen[entry.itemID] or 0)
end

local function RemoveFlag(bag, slot)
    local api = _G.C_NewItems
    if type(api) == "table" and type(api.RemoveNewItem) == "function" then
        pcall(api.RemoveNewItem, bag, slot)
    end
end

--- Everything carried now has been seen: the game's flags go and the count
--- starts again from here. Run at the first full read and when the window
--- closes.
function BagView:ClearNew()
    self.seen, self.looked = {}, {}
    for _, entry in pairs(ns.Bags.slots) do
        if entry.itemID then
            self.seen[entry.itemID] = (self.seen[entry.itemID] or 0) + (entry.count or 1)
            RemoveFlag(entry.bag, entry.slot)
        end
    end
end

--- The player looked at it: not new any more. True when it was.
function BagView:Saw(entry)
    if type(entry) ~= "table" or not entry.itemID then return end
    local was = self:IsNew(entry)
    self.looked[LookKey(entry)] = true
    -- The game's own bags clear its flag on a hover too.
    RemoveFlag(entry.bag, entry.slot)
    if self.seen then
        local now = ns.Bags:Carried(entry.itemID)
        if now > (self.seen[entry.itemID] or 0) then self.seen[entry.itemID] = now end
    end
    return was
end

--------------------------------------------------------------------------------
-- Sections
--------------------------------------------------------------------------------

local function BagOrder(a, b)
    if a.bag ~= b.bag then return a.bag < b.bag end
    return a.slot < b.slot
end

--- An item's place under Item Type.
function BagView.TypeOf(entry)
    if entry.quest then return "quest" end
    if entry.quality == 0 then return "sell" end
    local _, _, _, _, _, classID, subclassID = Items.Call({ "C_Item.GetItemInfoInstant", "GetItemInfoInstant" }, entry.itemID)
    classID, subclassID = tonumber(classID), tonumber(subclassID)
    if classID == 4 then return "armor" end
    if classID == 2 then return "weapons" end
    if classID == 7 then return "trade" end
    if classID == 0 and subclassID == 5 then return "food" end
    return "other"
end

--- Every slot of the carried bags in bag order, empty ones too, for One
--- Grid: { bag, slot, entry or nil }.
function BagView.AllSlots()
    local list = {}
    for _, bag in ipairs(ns.Bags.BagIDs()) do
        local count = tonumber(Items.Call({ "C_Container.GetContainerNumSlots", "GetContainerNumSlots" }, bag)) or 0
        for slot = 1, count do
            list[#list + 1] = { bag = bag, slot = slot, entry = ns.Bags.slots[bag .. ":" .. slot] }
        end
    end
    return list
end

--- The bags that take only some things (a profession bag, the reagent
--- bag), as FreeSpace reads them: [bag] = true.
function BagView.SpecialBags()
    local special = {}
    local read = ns.FreeSpace and ns.FreeSpace.Read and ns.FreeSpace.Read()
    if type(read) == "table" and type(read.special) == "table" then
        for _, entry in ipairs(read.special) do
            if entry.bag then special[entry.bag] = true end
        end
    end
    return special
end

--- One Grid: the bags that take anything as one grid, then each bag that
--- takes only some things on rows of its own, so what the game's Sort puts
--- there (a pick in a mining bag) never looks dropped in the middle.
function BagView.GridSections()
    local special = BagView.SpecialBags()
    local sections = { { key = "grid", places = {} } }
    local byBag = {}
    for _, place in ipairs(BagView.AllSlots()) do
        if special[place.bag] then
            local section = byBag[place.bag]
            if not section then
                section = { key = "grid:" .. place.bag, places = {} }
                byBag[place.bag] = section
                sections[#sections + 1] = section
            end
            section.places[#section.places + 1] = place
        else
            local places = sections[1].places
            places[#places + 1] = place
        end
    end
    if #sections[1].places == 0 then table.remove(sections, 1) end
    return sections
end

--- A carried bag's name, icon and inventory slot, from the game: the
--- bag's own item for bags 1 and up, the game's backpack for bag 0.
function BagView.BagInfo(bag)
    local name = Items.Call({ "C_Container.GetBagName", "GetBagName" }, bag)
    if type(name) ~= "string" or name == "" then
        name = bag == 0 and L["Backpack"] or L.Format("Bag %d", bag)
    end
    local invSlot, icon
    if bag > 0 then
        invSlot = Items.Call({ "C_Container.ContainerIDToInventoryID", "ContainerIDToInventoryID" }, bag)
        if type(invSlot) ~= "number" then invSlot = nil end
        if invSlot then
            icon = Items.Call({ "GetInventoryItemTexture" }, "player", invSlot)
        end
    end
    if bag == 0 then icon = "Interface\\Buttons\\Button-Backpack-Up" end
    if type(icon) ~= "string" and type(icon) ~= "number" then icon = nil end
    return name, icon, invSlot
end

--- By Bag (a player asked, the owner said build it, 2026-11-08): each
--- carried bag a section of its own, in bag bar order, its slots in the
--- game's own order, empty ones too. The heading has the bag's icon, name,
--- slot count and free slots.
function BagView.BagSections()
    local sections, byBag = {}, {}
    for _, place in ipairs(BagView.AllSlots()) do
        local section = byBag[place.bag]
        if not section then
            local name, icon, invSlot = BagView.BagInfo(place.bag)
            section = {
                key = "bag:" .. place.bag, bag = place.bag, label = name:upper(),
                icon = icon, invSlot = invSlot, places = {}, free = 0,
            }
            byBag[place.bag] = section
            sections[#sections + 1] = section
        end
        section.places[#section.places + 1] = place
        if not place.entry then section.free = section.free + 1 end
    end
    return sections
end

--- The carried bags as the window lays them out: a list of sections, each
--- { key, label, verdict, places = { { bag, slot, entry } } }. A section
--- with no label is One Grid.
function BagView:Sections(groupBy)
    groupBy = groupBy or self:GroupBy()
    local sections = {}

    if groupBy == "grid" then
        return self.GridSections()
    end

    if groupBy == "bag" then
        return self.BagSections()
    end

    if groupBy == "type" then
        local byType = {}
        for _, key in ipairs(self.TYPE_ORDER) do
            byType[key] = { key = key, label = self.TYPE_WORDS[key], places = {} }
        end
        local entries = {}
        for _, entry in pairs(ns.Bags.slots) do entries[#entries + 1] = entry end
        table.sort(entries, function(a, b)
            local an, bn = self.NameOf(a) or "", self.NameOf(b) or ""
            if an ~= bn then return an < bn end
            return BagOrder(a, b)
        end)
        for _, entry in ipairs(entries) do
            local places = byType[self.TypeOf(entry)].places
            places[#places + 1] = { bag = entry.bag, slot = entry.slot, entry = entry }
        end
        for _, key in ipairs(self.TYPE_ORDER) do
            if #byType[key].places > 0 then sections[#sections + 1] = byType[key] end
        end
        return self:WithEmpty(sections)
    end

    -- What To Do: Butler's own groups, in its order, most worth first.
    for _, group in ipairs(ns.Verdicts:Groups()) do
        local places = {}
        for _, row in ipairs(group.rows) do
            for _, entry in ipairs(row.slots) do
                places[#places + 1] = { bag = entry.bag, slot = entry.slot, entry = entry }
            end
        end
        if #places > 0 then
            sections[#sections + 1] = {
                key = group.verdict, verdict = group.verdict,
                label = (group.label or ""):upper(), places = places,
                worth = (group.worth or 0) > 0 and group.worth or nil,
            }
        end
    end
    return self:WithEmpty(sections)
end

--- The empty slots as a last group of their own (the owner, 2026-11-01:
--- always shown). The heading counts only the bags that take anything, as
--- the foot's "N free" does (a player saw 5 over 2 free, 2026-11-01: a
--- quiver's or a herb bag's empty slots were counted too). A bag that takes
--- only some things keeps its empty slots on rows of its own under it, as
--- One Grid lays them out, with no heading or count.
function BagView:WithEmpty(sections)
    local special = self.SpecialBags()
    local general, extra, byBag = {}, {}, {}
    for _, place in ipairs(self.AllSlots()) do
        if not place.entry then
            if special[place.bag] then
                local section = byBag[place.bag]
                if not section then
                    section = { key = "empty:" .. place.bag, places = {} }
                    byBag[place.bag] = section
                    extra[#extra + 1] = section
                end
                section.places[#section.places + 1] = place
            else
                general[#general + 1] = place
            end
        end
    end
    if #general > 0 or #extra > 0 then
        sections[#sections + 1] = { key = "empty", label = L["EMPTY SLOTS"], places = general }
    end
    for _, section in ipairs(extra) do sections[#sections + 1] = section end
    return sections
end

--------------------------------------------------------------------------------
-- Bank and Everyone (view only)
--------------------------------------------------------------------------------

--- Read the bank as it is now (only while it is open). Its items, and
--- whether any of its containers had slots to read.
local function ReadBank(errands)
    local list, sawSlots = {}, false
    for _, bag in ipairs(errands.BankBagIDs()) do
        local count = tonumber(Items.Call({ "C_Container.GetContainerNumSlots", "GetContainerNumSlots" }, bag)) or 0
        if count > 0 then sawSlots = true end
        for slot = 1, count do
            local entry = ns.Bags.ReadSlot(bag, slot)
            if entry then
                list[#list + 1] = {
                    itemID = entry.itemID, count = entry.count, link = entry.link,
                    icon = entry.icon, quality = entry.quality, name = BagView.NameOf(entry),
                }
            end
        end
    end
    return list, sawSlots
end

--- Keep the character playing's bank, by GUID, from a live read. A read
--- that saw no slots (the bank not really open) keeps the copy there was.
function BagView:KeepBank(list, sawSlots)
    local db = ns.db
    if not (db and sawSlots) then return false end
    local guid = ns.KeepHere and ns.KeepHere.PlayerGUID()
    if not guid then return false end
    local items = {}
    for _, item in ipairs(list) do
        if type(item.itemID) == "number" then
            items[item.itemID] = (items[item.itemID] or 0) + (tonumber(item.count) or 1)
        end
    end
    db.bankCopies = type(db.bankCopies) == "table" and db.bankCopies or {}
    db.bankCopies[guid] = { at = time(), items = items }
    return true
end

--- Read the bank and keep a copy, while it is open.
function BagView:NoteBank()
    local errands = ns.Errands
    if not (errands and errands.bankOpen) then return false end
    local ok, list, sawSlots = pcall(ReadBank, errands)
    if not ok then return false end
    return self:KeepBank(list, sawSlots)
end

--- Butler's own copy of the character playing's bank: counts and when.
function BagView:OwnBankCopy()
    local copies = ns.db and ns.db.bankCopies
    local guid = ns.KeepHere and ns.KeepHere.PlayerGUID()
    local copy = type(copies) == "table" and guid and copies[guid]
    if type(copy) ~= "table" or type(copy.items) ~= "table" then return nil end
    return copy.items, tonumber(copy.at) or 0
end

--- The character playing's bank: read live at a banker, else the newer of
--- Butler's own copy and Tradeskills' saved one. A list of { itemID, count,
--- link, icon, quality, name }, and whether it was read live.
function BagView:BankItems()
    local list = {}
    local errands = ns.Errands
    if errands and errands.bankOpen then
        local live, sawSlots = ReadBank(errands)
        self:KeepBank(live, sawSlots)
        return live, true
    end

    local _, me
    if errands then _, me = errands:Holdings() end
    local bank = me and type(me.bank) == "table" and me.bank or {}
    local tsAt = me and tonumber(me.bankAt) or 0
    local own, ownAt = self:OwnBankCopy()
    if own and (ownAt >= tsAt or not next(bank)) then bank = own end
    for itemID, count in pairs(bank) do
        if type(itemID) == "number" and type(count) == "number" and count > 0 then
            local info = ns.Everyone.Info(itemID)
            list[#list + 1] = {
                itemID = itemID, count = count,
                icon = info and info.icon, quality = info and info.quality, name = info and info.name,
            }
        end
    end
    table.sort(list, function(a, b)
        local an, bn = a.name or "~", b.name or "~"
        if an ~= bn then return an < bn end
        return a.itemID < b.itemID
    end)
    return list, false
end

--- Every character's items, from All characters' list (Logic/Everyone.lua).
--- `done` runs once it is built.
function BagView:EveryoneItems(done)
    local everyone = ns.Everyone
    -- Only a build under way or one still to do calls back: a list already
    -- fresh would call `done` at once, and its redraw would ask again.
    if everyone.building or everyone:IsStale() then everyone:Fresh(done) end
    return everyone.sorted or {}
end

--------------------------------------------------------------------------------
-- The foot
--------------------------------------------------------------------------------

--- Free slots in the bags that take anything, or nil when the client won't
--- say.
function BagView.Free()
    local read = ns.FreeSpace and ns.FreeSpace.Read()
    return read and read.free or nil
end

--- The gold the character playing carries, or nil when the client won't say.
function BagView.MyGold()
    return tonumber((Items.Call({ "GetMoney" })))
end

--- The gold of every character on this realm and side Tradeskills knows,
--- the one playing as it is now. nil without Tradeskills. Characters
--- another account shared (`linked`) are left out, and so are those on
--- another realm or side: they are not this purse's to count (a shared
--- character from another realm was added in, 2026-10-25).
function BagView.Gold()
    local errands = ns.Errands
    local list, me
    if errands then list, me = errands:Holdings() end
    if type(list) ~= "table" then return nil end
    if type(me) ~= "table" then
        for _, entry in ipairs(list) do
            if type(entry) == "table" and entry.isCurrent == true then me = entry break end
        end
    end
    local function Text(value)
        return type(value) == "string" and value ~= "" and value or nil
    end
    local realm = me and Text(me.realm)
    local faction = me and Text(me.faction)
    local function Counts(entry)
        if entry.linked ~= nil and entry.linked ~= false then return false end
        if realm and Text(entry.realm) and Text(entry.realm) ~= realm then return false end
        if faction and Text(entry.faction) and Text(entry.faction) ~= faction then return false end
        return true
    end
    local total, any, seen = 0, false, {}
    for _, entry in ipairs(list) do
        if type(entry) == "table" then
            local key = Text(entry.key)
            if entry.isCurrent == true then
                local money = Items.Call({ "GetMoney" })
                money = tonumber(money) or tonumber(entry.gold)
                if money then total, any = total + money, true end
            elseif entry.playing ~= true and tonumber(entry.gold) and Counts(entry)
                and not (key and seen[key]) then
                -- An old record of the character playing (`playing` without
                -- `isCurrent`) is the same purse: counted once.
                if key then seen[key] = true end
                total, any = total + tonumber(entry.gold), true
            end
        end
    end
    return any and total or nil
end

--------------------------------------------------------------------------------
-- Item level
--------------------------------------------------------------------------------

-- [link] = item level or false.
local levels = {}

--- The item level shown on gear (armor and weapons), or nil.
function BagView.ItemLevel(entry)
    if not (entry and entry.itemID) then return nil end
    local kind = BagView.TypeOf(entry)
    if kind ~= "armor" and kind ~= "weapons" then
        local classID = Items.ClassID(entry.itemID)
        if classID ~= 2 and classID ~= 4 then return nil end
    end
    local key = entry.link or entry.itemID
    local known = levels[key]
    if known ~= nil then return known or nil end
    local level = Items.Call({ "C_Item.GetDetailedItemLevelInfo", "GetDetailedItemLevelInfo" }, key)
    level = tonumber(level)
    if not level or level <= 1 then
        levels[key] = false
        return nil
    end
    levels[key] = math.floor(level + 0.5)
    return levels[key]
end
