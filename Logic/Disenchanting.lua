-- Blackthornes Butler -- Logic/Disenchanting.lua
-- The Disenchant button: casts Disenchant on the next item under Disenchant,
-- one cast a click (the owner asked, 2026-10-11).
--
-- Items bought on the auction house to disenchant (Tradeskills marks them,
-- its Logic/DisenchantBuys.lua) head the Disenchant group, so they go first.
--
-- Addon code may not cast a spell, but the player's own click on a secure
-- button may. So, as Tradeskills' Disenchant button does, this is a secure
-- button set to cast Disenchant, aimed at one bag slot through the
-- template's own target-bag and target-slot attributes just before the
-- click runs. Never a "/use bag slot" macro: when the cast did not start,
-- that would equip the item, and equipping binds it.
--
-- Rules:
--   * Every disenchant is the player's own click: nothing is cast for them.
--   * Only rows judged Disenchant are offered, and every slot is read again
--     just before the click: it must still hold that item, unlocked, and
--     still be judged Disenchant, or nothing is cast.
--   * Never in combat: the button hides as combat starts (its aim emptied
--     while that can still be done) and comes back when it ends.
--
-- Like the Sell button, it sits inside the window out of combat
-- (UI:Dock), on the Disenchant line or at the foot left of the Sell or
-- errand buttons, and goes back to UIParent as a fight starts, so the
-- window stays free to move and close in combat. It shows while the
-- window is up on Your bags, not moving, and the Disenchant group has
-- something in it. Only Tradeskills puts items there, and only when it
-- says this character can break them, so the button trusts that rather
-- than a spell check of its own: on Forever the spell checks can all say
-- no for a character that disenchants (2026-10-15). It never touches a
-- Blizzard frame.

local _, ns = ...
local L = ns.L

local Disenchanting = ns.NewModule("Disenchanting")

local Bags = ns.Bags

Disenchanting.SPELL = 13262

local BUTTON_WIDTH = 150
local BUTTON_HEIGHT = 24
-- Between it and the buttons to its right.
local GAP = 6

local function InCombat()
    return type(InCombatLockdown) == "function" and InCombatLockdown() and true or false
end

--- The spell's name in the client's language, so the button casts it by
--- name and a Forever spell ID that differs from Classic's still works.
function Disenchanting:SpellName()
    local spell = rawget(_G, "C_Spell")
    if type(spell) == "table" and type(spell.GetSpellName) == "function" then
        local ok, name = pcall(spell.GetSpellName, self.SPELL)
        if ok and type(name) == "string" and name ~= "" then return name end
    end
    local info = rawget(_G, "GetSpellInfo")
    if type(info) == "function" then
        local ok, name = pcall(info, self.SPELL)
        if ok and type(name) == "string" and name ~= "" then return name end
    end
    return self.SPELL
end

--- Does the character playing know Disenchant? nil when the client won't say.
--- Any check saying yes is a yes, as Tradeskills asks (its
--- Disenchanter:Knows): on Forever IsPlayerSpell can say no for a spell
--- the spellbook knows, which hid the button while Tradeskills, and so
--- the Disenchant group, said this character can break the items.
function Disenchanting:Knows()
    local asked = false
    for _, name in ipairs({ "IsPlayerSpell", "IsSpellKnown" }) do
        local fn = rawget(_G, name)
        if type(fn) == "function" then
            asked = true
            local ok, known = pcall(fn, self.SPELL)
            if ok and known == true then return true end
        end
    end
    local book = rawget(_G, "C_SpellBook")
    if type(book) == "table" and type(book.IsSpellKnown) == "function" then
        asked = true
        local ok, known = pcall(book.IsSpellKnown, self.SPELL)
        if ok and known == true then return true end
    end
    if asked then return false end
    return nil
end

--------------------------------------------------------------------------------
-- What to disenchant
--------------------------------------------------------------------------------

--- The Disenchant group's slots, in the order they go (bought first, as the
--- group sorts them): each { bag, slot, itemID, name }, and how many items
--- that is in all.
function Disenchanting:Queue()
    local queue, total = {}, 0
    local group = ns.Verdicts:Group("disenchant")
    if not group then return queue, total end
    for _, row in ipairs(group.rows) do
        for _, entry in ipairs(row.slots) do
            if not entry.locked then
                queue[#queue + 1] = { bag = entry.bag, slot = entry.slot, itemID = entry.itemID,
                    name = row.name, quality = entry.quality, bought = row.bought }
                total = total + (entry.count or 1)
            end
        end
    end
    return queue, total
end

--- Is this slot still the item, unlocked and judged Disenchant?
local function StillDisenchant(item)
    if not Bags.Holds(item.bag, item.slot, item.itemID) then return false end
    local entry = Bags.ReadSlot(item.bag, item.slot)
    if not entry then return false end
    entry.quest = Bags.ReadQuest(item.bag, item.slot, item.itemID)
    return ns.Verdicts:VerdictOf(entry) == "disenchant"
end

--- The next item to disenchant that the bags still hold, or nil.
function Disenchanting:Next()
    for _, item in ipairs((self:Queue())) do
        if StillDisenchant(item) then return item end
    end
end

--------------------------------------------------------------------------------
-- The button
--------------------------------------------------------------------------------

local function Clear(button)
    button:SetAttribute("type", nil)
    button:SetAttribute("target-bag", nil)
    button:SetAttribute("target-slot", nil)
end

-- The secure part both Disenchant buttons share (Butler's main window and
-- Butler Bags): the spell, a hover, the last look before the click and
-- nothing left aimed after. The template's own OnClick is what casts.
local function Ready(button)
    button:RegisterForClicks("AnyUp")
    button:SetAttribute("useOnKeyDown", false)
    button:SetAttribute("spell", Disenchanting:SpellName())

    button:HookScript("OnEnter", function(frame)
        if frame.tooltipText then
            GameTooltip:SetOwner(frame, "ANCHOR_TOP")
            GameTooltip:SetText(frame.tooltipText, 1, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    button:HookScript("OnLeave", function() GameTooltip:Hide() end)

    -- Last look before the secure action runs: aimed at the next slot that
    -- still holds a Disenchant item, or at nothing.
    button:SetScript("PreClick", function(frame)
        if InCombat() then return end
        local item = Disenchanting:Next()
        if not item then
            Clear(frame)
            ns.Print(L["nothing left to disenchant."])
            return
        end
        frame:SetAttribute("type", "spell")
        frame:SetAttribute("spell", Disenchanting:SpellName())
        frame:SetAttribute("target-bag", item.bag)
        frame:SetAttribute("target-slot", item.slot)
    end)

    -- Nothing is left aimed at a slot between clicks.
    button:SetScript("PostClick", function(frame)
        if not InCombat() then Clear(frame) end
    end)
end

function Disenchanting:Create()
    if self.button then return self.button end

    -- The main action: a gold face with dark ink lettering (the game's red
    -- in the Blizzard style), on the game's secure template, with no
    -- OnClick of its own: the template's is what casts.
    local button = ns.Widgets.CreateButton(UIParent, L["Disenchant"], nil, {
        name = "BlackthornesButlerDisenchant", template = "SecureActionButtonTemplate",
        primary = true, width = BUTTON_WIDTH, height = BUTTON_HEIGHT,
    })
    button:Hide()
    -- Inside the window out of combat (UI:Dock), so it comes to the front
    -- with it and a window in front covers it too.
    button:SetFrameStrata("DIALOG")
    Ready(button)

    self.button = button
    return button
end

--- Butler Bags' own Disenchant button, for the Disenchant group's heading
--- (the owner picked it, 2026-12-20): the same secure button and rules,
--- sized like the heading's Fill Mail and Move to Bank. UI/BagWindow.lua
--- places it (BagWindow:PlaceDisenchant); a fight hands it back to
--- UIParent, hidden, as the main window's.
function Disenchanting:BagButton(parent)
    if self.bagButton then return self.bagButton end
    local word = L["Disenchant"]
    local button = ns.Widgets.CreateButton(parent, word, nil, {
        name = "BlackthornesButlerBagDisenchant", template = "SecureActionButtonTemplate",
        primary = true, height = 18,
    })
    button:SetWidth(ns.Theme.TextWidth("small", word) + 24)
    button:Hide()
    Ready(button)
    self.bagButton = button
    return button
end

--- The hover's line on Butler Bags' button: the next item it breaks.
function Disenchanting:NextLine()
    local first = (self:Queue())[1]
    if not first then return nil end
    local name = ns.Items:ColorName(first.name, first.itemID, first.quality)
    return first.bought and L.Format("Next: %s, bought to disenchant.", name) or L.Format("Next: %s.", name)
end

--- Words for the button and its tooltip, for what is under Disenchant now.
function Disenchanting:Words()
    local queue, total = self:Queue()
    local first = queue[1]
    local text = total > 0 and L.Format("Disenchant (%d left)", total) or L["Nothing to disenchant"]

    local lines = {}
    if first then lines[#lines + 1] = self:NextLine() end
    lines[#lines + 1] = L["Each click breaks the next item under Disenchant."]
    lines[#lines + 1] = L["Items you bought to disenchant go first."]
    return text, table.concat(lines, "\n"), total
end

--- Show it when there is something to disenchant here, left of `room`
--- (how wide the Sell or errand buttons at the foot are, 0 for none).
-- @return how wide it is when shown, else 0
function Disenchanting:Update(room)
    if self.fighting or InCombat() then return 0 end

    local window = ns.UI and ns.UI.frame
    local show = window and ns.UI:IsShown() and not ns.UI.dragging and ns.UI.view ~= "all"
    local button = self.button
    if not show then
        if button then button:Hide() end
        return 0
    end

    local text, tip, total = self:Words()
    if total == 0 then
        if button then button:Hide() end
        return 0
    end

    button = self:Create()
    button:SetText(text)
    button.tooltipText = tip

    -- On the Disenchant group's line while it is on screen (the owner
    -- asked 2026-10-12), else at the window's foot.
    local row = ns.UI:HeaderRow("disenchant")
    if row and ns.UI.PlaceOnLine(button, row) then
        button:Show()
        return 0
    end
    if not ns.UI:Dock(button) then
        button:Hide()
        return 0
    end
    button:ClearAllPoints()
    local inset = ns.UI.SELL_INSET_X + ((room or 0) > 0 and room + GAP or 0)
    button:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -inset, ns.UI.SELL_INSET_Y)
    button:Show()
    return button:GetWidth() or BUTTON_WIDTH
end

--- One line for /bbutler probe: why the button shows or not.
function Disenchanting:ProbeText()
    local function Ask(fn, ...)
        if type(fn) ~= "function" then return "none" end
        local ok, value = pcall(fn, ...)
        if not ok then return "error" end
        local shown, text = pcall(tostring, value)
        return shown and text or "(secret)"
    end
    local book = rawget(_G, "C_SpellBook")
    local _, _, total = self:Words()
    local button = self.button
    local ui = ns.UI
    return ("name %s, IsPlayerSpell %s, IsSpellKnown %s, C_SpellBook %s, knows %s, items %d, "
        .. "window %s, view %s, fighting %s, on its line %s, button %s"):format(
        tostring(self:SpellName()),
        Ask(rawget(_G, "IsPlayerSpell"), self.SPELL), Ask(rawget(_G, "IsSpellKnown"), self.SPELL),
        Ask(type(book) == "table" and book.IsSpellKnown, self.SPELL), tostring(self:Knows()), total,
        tostring(ui and ui.frame and ui:IsShown() or false), tostring(ui and ui.view),
        tostring(self.fighting or false), tostring(ui and ui.HeaderRow and ui:HeaderRow("disenchant") ~= nil),
        button and (button:IsShown() and "shown" or "hidden") or "not made")
        .. self:ProbePlace()
end

--- Where the button is drawn, against the window and its line: parent,
--- layer, level (and how far the game brought each to the front), place,
--- size, anchors, how see-through, whether each parent shows, and its face.
function Disenchanting:ProbePlace()
    local button, ui = self.button, ns.UI
    if not (button and ui and ui.frame) then return "" end
    local function Ask(fn, frame, ...)
        if type(fn) ~= "function" then return nil end
        local ok, a, b, c, d, e = pcall(fn, frame, ...)
        if ok then return a, b, c, d, e end
    end
    local function N(value)
        if type(value) == "number" then return ("%.0f"):format(value) end
        return tostring(value)
    end
    local function Name(frame)
        if frame == nil then return "nil" end
        if frame == UIParent then return "UIParent" end
        if frame == ui.frame then return "window" end
        local name = Ask(frame.GetName, frame)
        return type(name) == "string" and name or "?"
    end
    local row = ui.HeaderRow and ui:HeaderRow("disenchant")

    local anchors = {}
    for index = 1, Ask(button.GetNumPoints, button) or 0 do
        local point, relative, relativePoint, x, y = Ask(button.GetPoint, button, index)
        local to = relative == row and "line" or Name(relative)
        anchors[#anchors + 1] = ("%s %s %s %s,%s"):format(tostring(point), to, tostring(relativePoint), N(x), N(y))
    end

    local chain = {}
    local parent = Ask(button.GetParent, button)
    while parent and #chain < 6 do
        chain[#chain + 1] = ("%s %s"):format(Name(parent), Ask(parent.IsVisible, parent) and "seen" or "unseen")
        parent = Ask(parent.GetParent, parent)
    end

    local face = button.background
    local faceText = face and ("%s a%.2f"):format(Ask(face.IsShown, face) and "shown" or "hidden",
        Ask(face.GetAlpha, face) or -1) or "none"
    local label = button.label
    local labelText = label and ("%s a%.2f"):format(Ask(label.IsShown, label) and "shown" or "hidden",
        Ask(label.GetAlpha, label) or -1) or "none"

    return (", visible %s, parent %s, strata %s/%s, level %s (window %s, line %s, inside %s), "
        .. "at %s,%s size %sx%s, alpha %s, scale %s, anchors [%s], parents [%s], face %s, label %s"):format(
        tostring(Ask(button.IsVisible, button) or false), Name(Ask(button.GetParent, button)),
        tostring(button:GetFrameStrata()), tostring(ui.frame:GetFrameStrata()),
        ui.Standing(button), ui.Standing(ui.frame),
        row and ui.Standing(row) or "none", tostring(ui.InnerTop and ui:InnerTop()),
        N(Ask(button.GetLeft, button)), N(Ask(button.GetBottom, button)),
        N(Ask(button.GetWidth, button)), N(Ask(button.GetHeight, button)),
        tostring(Ask(button.GetEffectiveAlpha, button)), tostring(Ask(button.GetEffectiveScale, button)),
        table.concat(anchors, "; "), table.concat(chain, " > "), faceText, labelText)
end

--------------------------------------------------------------------------------
-- Events
--------------------------------------------------------------------------------

function Disenchanting:OnEnable()
    -- Fires just before combat locks secure frames, so the button can still
    -- be hidden and its aim emptied.
    ns.RegisterEvent(self, "PLAYER_REGEN_DISABLED", function()
        Disenchanting.fighting = true
        local button = Disenchanting.button
        if button then
            button:Hide()
            Clear(button)
        end
        -- Butler Bags' button leaves the bag window too, so the window
        -- stays free to move and close.
        local bag = Disenchanting.bagButton
        if bag then
            Disenchanting.bagWaiting = bag:IsShown() or nil
            bag:Hide()
            Clear(bag)
            bag:ClearAllPoints()
            bag:SetParent(UIParent)
        end
        if ns.UI and ns.UI.FootRoom and ns.UI.frame then ns.UI:FootRoom() end
    end)
    ns.RegisterEvent(self, "PLAYER_REGEN_ENABLED", function()
        Disenchanting.fighting = false
        if ns.UI and ns.UI.FootRoom and ns.UI.frame then ns.UI:FootRoom() end
        if Disenchanting.bagWaiting then
            Disenchanting.bagWaiting = nil
            if ns.BagWindow then ns.BagWindow:Changed() end
        end
    end)
end
