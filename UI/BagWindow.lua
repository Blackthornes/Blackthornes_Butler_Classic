-- Blackthornes Butler -- UI/BagWindow.lua
-- The Bags window: every bag in one window in the house frame, with Bags,
-- Bank and Everyone tabs, a search, chips and three ways to group (What To
-- Do, Item Type, One Grid). The owner asked for it, 2026-10-19, with the
-- words he approved from the mockup.
--
-- Off unless ticked ("Use Butler Bags", `bagWindow`). On, it opens and
-- closes when the game's bags do, and the game's own bag frames are put out
-- of sight with ns.Veil (see-through and no mouse; never Hide or Show), so
-- they are still there underneath. Turned off, they are put back.
--
-- What it shows comes from Logic/BagView.lua. The item squares on the Bags
-- tab are the game's own item button template, bound to a bag and slot, so a
-- click, a right-click, a drag and the tooltip are the game's. Buttons are
-- made a few a frame and laid out only out of combat; in a fight only their
-- look is refreshed.

local _, ns = ...
local L = ns.L

local BagWindow = ns.NewModule("BagWindow")

local Theme = ns.Theme
local Widgets = ns.Widgets
local Items = ns.Items

local WIDTH = 520
local HEIGHT = 600
local PADDING = 18
local EDGE_PAD = 11
local SORT_RIGHT = 32   -- clear of the close gem in the top right corner
local FOOT = 40
-- The free count's size over large: well above the foot's other words, so
-- it reads at a glance.
BagWindow.FREE_SIZE_UP = 6
-- One step under the game's own pop-ups. The box that splits a stack, the
-- "Delete this item?" box and the like sit in DIALOG, and a click on a
-- square brings this window to the front of its layer, so in DIALOG it
-- covered the split box it had just opened (a player's report,
-- 2026-11-05). In HIGH it stays over the game's bags (MEDIUM) and under
-- those boxes. Nothing is written on the game's frames.
BagWindow.STRATA = "HIGH"
local WELL_TOP = 82
local GAP = 4
local HEADING = 24
local SECTION_GAP = 8
local SCROLL_STEP = 48
local MAKE_BUDGET = 24
local SCALE_MIN = 0.6
local SCALE_MAX = 1.5
local GRIP_SIZE = 20

BagWindow.tab = "bags"
BagWindow.chip = nil

-- The game's bag windows, veiled while Butler Bags is on.
local GAME_FRAMES = { "ContainerFrameCombinedBags" }
for i = 1, 13 do GAME_FRAMES[#GAME_FRAMES + 1] = "ContainerFrame" .. i end

local function InCombat()
    local fn = rawget(_G, "InCombatLockdown")
    if type(fn) ~= "function" then return false end
    local ok, value = pcall(fn)
    return ok and value == true
end

-- In a fight the window can't be shown, hidden or moved by addon code once
-- the game guards it (its squares are the game's own item buttons).
function BagWindow:Locked()
    local frame = self.frame
    if not (frame and InCombat()) then return false end
    if type(frame.IsProtected) ~= "function" then return false end
    local ok, protected = pcall(frame.IsProtected, frame)
    return ok and protected and true or false
end

local function QualityColor(quality)
    local r, g, b = Items.QualityRGB(quality or 1)
    if not r then return 1, 1, 1 end
    return r, g, b
end

--------------------------------------------------------------------------------
-- On and off
--------------------------------------------------------------------------------

function BagWindow:On()
    return ns.BagView:On()
end

--- True while the game's bags are veiled under this window.
function BagWindow:Covering()
    return self:On()
end

function BagWindow:SetOn(on)
    if ns.db then ns.db.bagWindow = on and true or false end
    if on then
        self:Hook()
        self:CoverGame()
        self:Secure()
    else
        self:UncoverGame()
        self:Hide()
    end
    if ns.Trash then ns.Trash:Changed() end
end

--------------------------------------------------------------------------------
-- The game's bags
--------------------------------------------------------------------------------

local function GameFrame(name)
    local frame = rawget(_G, name)
    return type(frame) == "table" and frame or nil
end

-- The keyring is a bag Butler Bags doesn't show, so its game window is never
-- veiled and opening it never opens or closes this window.
function BagWindow.KeyringID()
    local enum = rawget(_G, "Enum")
    local index = type(enum) == "table" and type(enum.BagIndex) == "table" and enum.BagIndex.Keyring
    if type(index) == "number" then return index end
    local classic = rawget(_G, "KEYRING_CONTAINER")
    if type(classic) == "number" then return classic end
    return -2
end

function BagWindow.IsKeyring(bag)
    return type(bag) == "number" and bag == BagWindow.KeyringID()
end

function BagWindow.HoldsKeyring(frame)
    if type(frame) ~= "table" then return false end
    for _, method in ipairs({ "GetBagID", "GetID" }) do
        local fn = frame[method]
        if type(fn) == "function" then
            local ok, bag = pcall(fn, frame)
            if ok and type(bag) == "number" then return BagWindow.IsKeyring(bag) end
        end
    end
    return false
end

-- Veils a shown game bag window, or lifts the veil off the keyring's (the
-- game reuses its bag windows, so one veiled as a bag can come back holding
-- the keyring). False when it has to wait for a fight to end.
local function CoverFrame(frame)
    if BagWindow.HoldsKeyring(frame) then
        if ns.Veil:Covers(frame) then return ns.Veil:Uncover(frame) end
        return true
    end
    return ns.Veil:Cover(frame)
end

function BagWindow:CoverGame()
    if not self:On() then return end
    local waiting = false
    for _, name in ipairs(GAME_FRAMES) do
        local frame = GameFrame(name)
        if frame and frame.IsShown and frame:IsShown() then
            if not CoverFrame(frame) then waiting = true end
        end
    end
    self.coverWaiting = waiting
end

function BagWindow:UncoverGame()
    local waiting = false
    for _, name in ipairs(GAME_FRAMES) do
        local frame = GameFrame(name)
        if frame and ns.Veil:Covers(frame) then
            if not ns.Veil:Uncover(frame) then waiting = true end
        end
    end
    self.uncoverWaiting = waiting
end

-- What the game did to its bags this frame, settled once the frame is over:
-- a toggle flips this window once; with no toggle an open shows it and a
-- close hides it. The game's own state is never read or changed.
local pending

local function Settle()
    local seen = pending
    pending = nil
    if not (seen and BagWindow:On()) then return end
    -- In a fight the game guards the window: the secure lines on the game's
    -- bag windows (BagWindow:Secure) show and hide it with them.
    if BagWindow:Locked() then return end
    if InCombat() then
        -- Follow the game's own bags, so the two can't drift apart.
        if BagWindow.GameBagsShown() then BagWindow:Show() else BagWindow:Hide() end
        return
    end
    if seen.toggle then
        BagWindow:Toggle()
    elseif seen.open then
        BagWindow:Show()
    elseif seen.close then
        BagWindow:Hide()
    end
end

local function Saw(kind, bag)
    if not BagWindow:On() then return end
    if BagWindow.IsKeyring(bag) then return end
    if not pending then
        pending = {}
        C_Timer.After(0, Settle)
        if not pending then return end
    end
    pending[kind] = true
end

local HOOKS = {
    ToggleAllBags = "toggle", ToggleBackpack = "toggle", ToggleBag = "toggle",
    OpenAllBags = "open", OpenBackpack = "open",
    CloseAllBags = "close", CloseBackpack = "close",
}
-- These take the bag as their first value, so the keyring's can be left out.
local TAKES_BAG = { ToggleBag = true }

function BagWindow:Hook()
    if self.hooked then return end
    local hook = rawget(_G, "hooksecurefunc")
    if type(hook) ~= "function" then return end
    self.hooked = true
    for name, kind in pairs(HOOKS) do
        if type(rawget(_G, name)) == "function" then
            local takesBag = TAKES_BAG[name]
            pcall(hook, name, function(bag) Saw(kind, takesBag and bag or nil) end)
        end
    end
    -- A game bag window that shows while Butler Bags is on goes under the
    -- veil at once.
    for _, name in ipairs(GAME_FRAMES) do
        local frame = GameFrame(name)
        if frame and type(frame.HookScript) == "function" then
            pcall(frame.HookScript, frame, "OnShow", function(shown)
                if BagWindow:On() and not CoverFrame(shown) then BagWindow.coverWaiting = true end
            end)
        end
    end
end

--- True while any of the game's bag windows (not the keyring) is shown.
function BagWindow.GameBagsShown()
    for _, name in ipairs(GAME_FRAMES) do
        local frame = GameFrame(name)
        if frame and not BagWindow.HoldsKeyring(frame) and type(frame.IsShown) == "function" then
            local ok, shown = pcall(frame.IsShown, frame)
            if ok and shown then return true end
        end
    end
    return false
end

-- Run by the game, in its own guarded code, when one of its bag windows
-- shows or hides in a fight. Out of a fight Settle does the work.
local SHOW_BODY = [[
    if not PlayerInCombat() then return end
    local game = self
    if game:GetID() == owner:GetAttribute("keyring") then return end
    local bags = owner:GetFrameRef("bags")
    if bags and bags:IsProtected() and not bags:IsShown() then bags:Show() end
]]
local HIDE_BODY = [[
    if not PlayerInCombat() then return end
    local keyring = owner:GetAttribute("keyring")
    local closing = self
    if closing:GetID() == keyring then return end
    for i = 1, owner:GetAttribute("count") or 0 do
        local game = owner:GetFrameRef("g" .. i)
        if game and game:IsShown() and game:GetID() ~= keyring then return end
    end
    local bags = owner:GetFrameRef("bags")
    if bags and bags:IsProtected() and bags:IsShown() then bags:Hide() end
]]
local CLOSE_BODY = [[
    local gem = self
    local bags = gem:GetFrameRef("bags")
    if bags then bags:Hide() end
]]

--- Ready the window before any fight: built, placed and its squares made,
--- with secure lines on the game's bag windows so it can still open and
--- close with them in a fight. Never in a fight; it waits for one to end.
function BagWindow:Secure()
    if self.secured or not self:On() then return end
    if InCombat() then
        self.secureWaiting = true
        return
    end
    self.secureWaiting = nil
    self.secured = true
    local frame = self:Build()
    self:RestorePosition()
    self:MakeButtons(function() BagWindow:SecureClose(); BagWindow:Prepare() end)
    if self.key then pcall(self.key.SetFrameRef, self.key, "bags", frame) end

    local wrap = rawget(_G, "SecureHandlerWrapScript")
    if type(wrap) ~= "function" then return end
    local ok, header = pcall(CreateFrame, "Frame", nil, UIParent, "SecureHandlerBaseTemplate")
    if not (ok and header and type(header.SetFrameRef) == "function") then return end
    self.header = header
    pcall(header.SetFrameRef, header, "bags", frame)
    pcall(header.SetAttribute, header, "keyring", BagWindow.KeyringID())
    local count = 0
    for _, name in ipairs(GAME_FRAMES) do
        local game = GameFrame(name)
        if game then
            count = count + 1
            pcall(header.SetFrameRef, header, "g" .. count, game)
            pcall(wrap, game, "OnShow", header, SHOW_BODY)
            pcall(wrap, game, "OnHide", header, HIDE_BODY)
        end
    end
    pcall(header.SetAttribute, header, "count", count)
end

--- A secure button over the close gem, up only in a fight, so the gem still
--- closes a guarded window. Made only when the game guards the window, since
--- a guarded child would guard it too.
function BagWindow:SecureClose()
    if self.closeCover or InCombat() then return end
    local frame, close = self.frame, self.trim and self.trim.closeButton
    if not (frame and close and type(frame.IsProtected) == "function") then return end
    local ok, protected = pcall(frame.IsProtected, frame)
    if not (ok and protected) then return end
    local made, cover = pcall(CreateFrame, "Button", nil, close, "SecureHandlerClickTemplate")
    if not (made and cover and type(cover.SetFrameRef) == "function") then return end
    cover:SetAllPoints(close)
    cover:SetFrameLevel((close:GetFrameLevel() or 0) + 5)
    pcall(cover.RegisterForClicks, cover, "AnyUp")
    pcall(cover.SetFrameRef, cover, "bags", frame)
    pcall(cover.SetAttribute, cover, "_onclick", CLOSE_BODY)
    cover:SetScript("OnEnter", function() local f = close:GetScript("OnEnter"); if f then f(close) end end)
    cover:SetScript("OnLeave", function() local f = close:GetScript("OnLeave"); if f then f(close) end end)
    cover:Hide()
    self.closeCover = cover
end

--------------------------------------------------------------------------------
-- The Butler Bags key
--------------------------------------------------------------------------------

-- A key on the game's Key Bindings page (Bindings.xml, under Blackthornes
-- Butler) opens and closes this window on its own, whether Use Butler Bags
-- is on or off, so a player can keep another bag addon on the game's bag
-- key. With the box off nothing is hooked or veiled: the game's bags stay
-- as they are. The key clicks a hidden secure button. Out of a fight its
-- click opens or closes the window as /bbutler bags does; in a fight, once
-- the game guards the window, the button's own guarded line does it.
BagWindow.KEY_BUTTON = "BlackthornesButlerBagsKey"
BagWindow.BINDING = "CLICK " .. BagWindow.KEY_BUTTON .. ":LeftButton"
BagWindow.KEY_NAME = L["Butler Bags"]
_G.BINDING_HEADER_BLACKTHORNESBUTLER = L["Blackthornes Butler"]
_G.BINDING_CATEGORY_BLACKTHORNESBUTLER = _G.BINDING_HEADER_BLACKTHORNESBUTLER
_G["BINDING_NAME_" .. BagWindow.BINDING] = BagWindow.KEY_NAME

local KEY_BODY = [[
    if not PlayerInCombat() then return end
    local button = self
    local bags = button:GetFrameRef("bags")
    if not (bags and bags:IsProtected()) then return end
    if bags:IsShown() then bags:Hide() else bags:Show() end
]]

--- True when a key is bound to Butler Bags.
function BagWindow.KeyBound()
    local fn = rawget(_G, "GetBindingKey")
    if type(fn) ~= "function" then return false end
    local ok, key = pcall(fn, BagWindow.BINDING)
    return ok and type(key) == "string" and key ~= ""
end

--- What a press of the key does from addon code. In a fight a guarded
--- window was already shown or hidden by the button's guarded line.
function BagWindow:KeyPressed()
    if self:Locked() then return end
    self:Toggle()
    self:ReadyKey()
end

--- The key's hidden button, made as the addon loads.
function BagWindow:MakeKey()
    if self.key then return self.key end
    local ok, key = pcall(CreateFrame, "Button", BagWindow.KEY_BUTTON, UIParent, "SecureHandlerClickTemplate")
    if not (ok and type(key) == "table") then return nil end
    key:Hide()
    -- A binding clicks on the key going down and coming up; registered for
    -- the release only, with useOnKeyDown off, it acts once a press.
    pcall(key.RegisterForClicks, key, "AnyUp")
    pcall(key.SetAttribute, key, "useOnKeyDown", false)
    pcall(key.SetAttribute, key, "_onclick", KEY_BODY)
    if type(key.HookScript) == "function" then
        pcall(key.HookScript, key, "OnClick", function() BagWindow:KeyPressed() end)
    end
    self.key = key
    if self.frame then pcall(key.SetFrameRef, key, "bags", self.frame) end
    return key
end

--- Ready the window for the key before any fight: built, placed, its
--- squares made, and handed to the key's guarded line. Only once a key is
--- bound, so nothing is built for a player who never sets one. Never in a
--- fight; it waits for one to end.
function BagWindow:ReadyKey()
    if self.keyReady or not (self.key and BagWindow.KeyBound()) then return end
    if InCombat() then
        self.keyWaiting = true
        return
    end
    self.keyWaiting = nil
    self.keyReady = true
    local frame = self:Build()
    if not self.secured then
        self:RestorePosition()
        self:MakeButtons(function() BagWindow:SecureClose(); BagWindow:Prepare() end)
    end
    pcall(self.key.SetFrameRef, self.key, "bags", frame)
end

BagWindow:MakeKey()

--------------------------------------------------------------------------------
-- Size and place
--------------------------------------------------------------------------------

function BagWindow.ClampScale(value)
    value = tonumber(value)
    if not value or value ~= value then return 1 end
    value = math.max(SCALE_MIN, math.min(SCALE_MAX, value))
    return math.floor(value * 100 + 0.5) / 100
end

function BagWindow:SavePosition()
    if not (ns.db and self.frame) then return end
    local point, _, relativePoint, x, y = self.frame:GetPoint()
    ns.db.bagPoint, ns.db.bagRelPoint, ns.db.bagX, ns.db.bagY = point, relativePoint, x, y
end

function BagWindow:RestorePosition()
    if not self.frame then return end
    local db = ns.db or {}
    self.frame:ClearAllPoints()
    self.frame:SetPoint(db.bagPoint or "BOTTOMRIGHT", UIParent, db.bagRelPoint or "BOTTOMRIGHT",
        db.bagX or -80, db.bagY or 120)
end

function BagWindow:SetScale(value)
    local scale = BagWindow.ClampScale(value)
    if ns.db then ns.db.bagScale = scale end
    local frame = self.frame
    if not frame then return end
    local old = frame:GetScale()
    if type(old) ~= "number" or old <= 0 then old = 1 end
    local left, top = frame:GetLeft(), frame:GetTop()
    frame:SetScale(scale)
    if type(left) == "number" and type(top) == "number" then
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left * old / scale, top * old / scale)
        self:SavePosition()
    end
end

--- The house size grip below the bottom right corner (as the Butler
--- window's): drag for size, right-click for normal. Only the scale moves.
function BagWindow:BuildSizeGrip()
    local frame = self.frame
    local below = 3
    if self.trim and ns.Titanforged and ns.Titanforged.Reach then
        local _, _, _, bottom = ns.Titanforged.Reach(self.trim)
        if type(bottom) == "number" then below = bottom + 3 end
    end

    local grip = Theme.CreatePanel(frame, "panel", "borderLit")
    grip:SetSize(GRIP_SIZE, GRIP_SIZE)
    grip:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", -6, -below)
    grip:SetFrameLevel((frame:GetFrameLevel() or 0) + 20)
    grip:EnableMouse(true)
    if Theme.TopSheen then Theme.TopSheen(grip) end
    self.sizeGrip = grip

    local dots = {}
    for row = 0, 2 do
        for column = 2 - row, 2 do
            local dot = grip:CreateTexture(nil, "ARTWORK")
            dot:SetSize(3, 3)
            dot:SetPoint("BOTTOMRIGHT", grip, "BOTTOMRIGHT", -3 - (2 - column) * 5, 3 + (2 - row) * 5)
            dot:SetColorTexture(Theme.Unpack("accent"))
            dots[#dots + 1] = dot
        end
    end

    local function Light(on)
        Theme.SetBorderColor(grip, on and "accent" or "borderLit")
        for _, dot in ipairs(dots) do dot:SetColorTexture(Theme.Unpack(on and "accentHi" or "accent")) end
    end

    local function ScaleText(scale)
        return ("%d%%"):format(math.floor((tonumber(scale) or 1) * 100 + 0.5))
    end

    local function Track(self)
        local cx, cy = GetCursorPosition()
        local uiScale = UIParent:GetEffectiveScale()
        if not (cx and cy and type(uiScale) == "number" and uiScale > 0) then return end
        cx, cy = cx / uiScale, cy / uiScale
        local width = cx - self.grabX - self.anchorLeft
        local height = self.anchorTop - (cy + self.grabY)
        local scale = BagWindow.ClampScale((width / WIDTH + height / HEIGHT) / 2)
        if math.abs(scale - (frame:GetScale() or 1)) < 0.005 then return end
        frame:SetScale(scale)
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", self.anchorLeft / scale, self.anchorTop / scale)
        if GameTooltip:IsOwned(self) then
            GameTooltip:SetText(ScaleText(scale), Theme.Unpack("accentHi"))
            GameTooltip:Show()
        end
    end

    local function StopSizing(self)
        if not self.sizing then return end
        self.sizing = false
        self:SetScript("OnUpdate", nil)
        if ns.db then ns.db.bagScale = BagWindow.ClampScale(frame:GetScale()) end
        BagWindow:SavePosition()
    end

    grip:SetScript("OnMouseDown", function(self, button)
        if button == "RightButton" then
            BagWindow:SetScale(1)
            return
        end
        if button ~= "LeftButton" then return end
        if ns.Motion and ns.Motion.Stop then pcall(ns.Motion.Stop, ns.Motion, frame, "open", true) end
        local scale = frame:GetScale() or 1
        local left, top = frame:GetLeft(), frame:GetTop()
        local cx, cy = GetCursorPosition()
        local uiScale = UIParent:GetEffectiveScale()
        if not (type(left) == "number" and type(top) == "number" and cx and cy
            and type(uiScale) == "number" and uiScale > 0) then
            return
        end
        self.anchorLeft, self.anchorTop = left * scale, top * scale
        self.grabX = cx / uiScale - (self.anchorLeft + WIDTH * scale)
        self.grabY = (self.anchorTop - HEIGHT * scale) - cy / uiScale
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
        self.sizing = true
        self:SetScript("OnUpdate", Track)
    end)
    grip:SetScript("OnMouseUp", StopSizing)
    grip:SetScript("OnHide", StopSizing)
    grip:SetScript("OnEnter", function(self)
        Light(true)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(ScaleText(frame:GetScale()), Theme.Unpack("accentHi"))
        GameTooltip:AddLine(L["Drag to make the window bigger or smaller."], 1, 1, 1, true)
        GameTooltip:AddLine(L["Right-click to go back to the normal size."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    grip:SetScript("OnLeave", function()
        Light(false)
        GameTooltip:Hide()
    end)
end

--------------------------------------------------------------------------------
-- Construction
--------------------------------------------------------------------------------

local TABS = { "bags", "bank", "everyone" }
local TAB_WORDS = { bags = L["Bags"], bank = L["Bank"], everyone = L["Everyone"] }

function BagWindow:Build()
    if self.frame then return self.frame end

    local frame = CreateFrame("Frame", "BlackthornesButlerBags", UIParent)
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetScale(BagWindow.ClampScale(ns.db and ns.db.bagScale or 1))
    frame:SetFrameStrata(BagWindow.STRATA)
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    Theme.Fill(frame, "window")

    if ns.Titanforged then
        local trim = ns.Titanforged:Dress(frame, {
            title = L["Bags"],
            portrait = true,
            close = function() BagWindow:Hide() end,
        })
        self.trim = trim
        local left, right, top, bottom = ns.Titanforged.Reach(trim)
        if frame.SetClampRectInsets then frame:SetClampRectInsets(-left, right, top, -bottom) end
    else
        Theme.Border(frame, "borderLit")
    end

    frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        BagWindow:SavePosition()
    end)
    -- The work of opening runs here, so it also runs when the game's guarded
    -- code shows the window in a fight.
    frame:SetScript("OnShow", function() BagWindow:Opened() end)
    frame:SetScript("OnHide", function()
        GameTooltip:Hide()
        -- Closing the bags is looking at them, as with the game's own.
        if ns.BagView.seen then ns.BagView:ClearNew() end
        if ns.Trash then ns.Trash:Changed() end
        -- Back to Your bags, laid out, ready for a fight.
        if (BagWindow.tab or "bags") ~= "bags" then BagWindow:PrepareSoon() end
    end)
    -- The fold gem beside the close gem (UI/FoldWindow.lua). Folded, the
    -- squares are out of sight, so the trash can leaves them.
    if ns.FoldWindow then
        ns.FoldWindow:Add(frame, { onToggle = function(folded)
            if not folded then BagWindow:Changed(true) end
            if ns.Trash then ns.Trash:Changed() end
        end })
    end
    if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "BlackthornesButlerBags") end
    self.frame = frame

    self:BuildHeader()
    self:BuildWell()
    self:BuildFoot()
    self:BuildSizeGrip()

    frame:Hide()
    return frame
end

--- Bags, Bank and Everyone hang below the window as Butler's own tabs do
--- (the unified look, card 22). The header row is the search past the
--- portrait and Group By on the right; the chips sit under a gold rule.
BagWindow.TAB_INSET = 34
BagWindow.TAB_REACH = 32
BagWindow.SEARCH_WIDTH = 260

function BagWindow:BuildHeader()
    local frame = self.frame
    local tabs = {}
    for _, key in ipairs(TABS) do tabs[#tabs + 1] = { key = key, text = TAB_WORDS[key] } end
    local strip = Widgets.CreateTabStrip(frame, tabs, function(picked)
        if picked ~= BagWindow.tab then BagWindow:SetTab(picked) end
    end, { width = WIDTH - 2 * BagWindow.TAB_INSET, hanging = true })
    strip:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", BagWindow.TAB_INSET, 0)
    self.tabStrip = strip
    if self.trim and ns.Titanforged and ns.Titanforged.Reach and frame.SetClampRectInsets then
        local left, right, top, bottom = ns.Titanforged.Reach(self.trim)
        frame:SetClampRectInsets(-left, right, top, -math.max(bottom or 0, BagWindow.TAB_REACH))
    end

    -- Past the portrait, which reaches 48 pixels into the window; wider
    -- where the words run long.
    local placeholder = L["Search all your characters"]
    local search = Widgets.CreateSearchBox(frame, placeholder, function()
        BagWindow:Changed(true)
    end)
    search:SetPoint("TOPLEFT", 59, -EDGE_PAD - 6)
    search:SetWidth(math.max(BagWindow.SEARCH_WIDTH, Theme.TextWidth("small", placeholder) + 40))
    self.search = search

    local words = {}
    for _, key in ipairs(ns.BagView.GROUPS) do words[#words + 1] = ns.BagView.GROUP_WORDS[key] end
    local group = Widgets.CreateChoice(frame, {
        min = 1, max = #ns.BagView.GROUPS, step = 1,
        value = BagWindow.GroupIndex(),
        format = function(v) return ns.BagView.GROUP_WORDS[ns.BagView.GROUPS[v]] end,
        onChange = function(v) ns.BagView:SetGroupBy(ns.BagView.GROUPS[v]) end,
    })
    if ns.SettingsPages and ns.SettingsPages.FitStepper then ns.SettingsPages.FitStepper(group, words) end
    group:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -SORT_RIGHT, -52)
    self.groupStepper = group

    local groupLabel = Theme.CreateLabel(frame, "small", "muted", "RIGHT")
    groupLabel:SetPoint("RIGHT", group, "LEFT", -6, 0)
    groupLabel:SetText(L["Group By:"])
    self.groupLabel = groupLabel

    local rule = frame:CreateTexture(nil, "ARTWORK")
    rule:SetPoint("TOPLEFT", EDGE_PAD, -44)
    rule:SetPoint("TOPRIGHT", -EDGE_PAD, -44)
    rule:SetHeight(1)
    Theme.SetGradientAlpha(rule, "HORIZONTAL", "accent", 0.6, 0.05)

    -- The house chips (UI/HouseKit.lua): one picked at a time, a click on
    -- the lit one lets it go.
    self.chips = {}
    local row = {}
    for _, key in ipairs(ns.BagView.CHIPS) do
        local chip = Widgets.CreateChip(frame, ns.BagView.CHIP_WORDS[key], function()
            BagWindow.chip = BagWindow.chip ~= key and key or nil
            BagWindow:PaintChips()
            BagWindow:Changed(true)
        end)
        self.chips[key] = chip
        row[#row + 1] = chip
    end
    -- The chips share their row with Group By: where the words run long,
    -- each chip gives up some of the room round its word, so the row always
    -- fits inside the window and never runs under the label.
    local used = 0
    for _, chip in ipairs(row) do used = used + (tonumber(chip:GetWidth()) or 34) end
    local room = WIDTH - SORT_RIGHT - PADDING - (tonumber(group:GetWidth()) or 0)
        - (Theme.TextWidth("small", L["Group By:"]) or 0) - 12 - 4 * #row
    local over = used - room
    if over > 0 and #row > 0 then
        local less = math.min(10, math.ceil(over / #row))
        for _, chip in ipairs(row) do chip:SetWidth((tonumber(chip:GetWidth()) or 34) - less) end
    end
    local x = PADDING
    for _, chip in ipairs(row) do
        chip:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -52)
        x = x + chip:GetWidth() + 4
    end

    self:PaintTabs()
    self:PaintChips()
end

function BagWindow.GroupIndex()
    local now = ns.BagView:GroupBy()
    for i, key in ipairs(ns.BagView.GROUPS) do
        if key == now then return i end
    end
    return 1
end

function BagWindow:PaintTabs()
    local strip = rawget(self, "tabStrip")
    if strip and strip.Select and strip.selected ~= (self.tab or "bags") then
        strip:Select(self.tab or "bags", true)
    end
    local bags = self.tab == "bags"
    for _, chip in pairs(self.chips or {}) do chip:SetShown(bags) end
    if self.groupStepper then self.groupStepper:SetShown(bags) end
    if self.groupLabel then self.groupLabel:SetShown(bags) end
    self:PlaceSearch(bags)
end

--- The search sits on the header row past the portrait, as Forever's does,
--- and runs up to Sort while it shows (Bags), else up to the close gem. The chips and Group By have the row under the gold rule
--- to themselves, so nothing lies on top of the search on any open.
BagWindow.SEARCH_GAP = 10
function BagWindow:PlaceSearch(beside)
    local search = self.search
    if not search then return end
    local right = SORT_RIGHT
    local sort = rawget(self, "sortButton")
    if beside and sort and sort:IsShown() then
        right = right + (tonumber(sort:GetWidth()) or 0) + BagWindow.SEARCH_GAP
    end
    search:ClearAllPoints()
    search:SetPoint("TOPLEFT", 59, -EDGE_PAD - 6)
    search:SetPoint("TOPRIGHT", -right, -EDGE_PAD - 6)
end

function BagWindow:PaintChips()
    for key, chip in pairs(self.chips or {}) do
        local on = key == self.chip
        if chip.SetSelected then
            chip:SetSelected(on)
        else
            if chip.SetLabelColor then chip:SetLabelColor(on and "good" or nil) end
            Theme.SetBorderColor(chip, on and "good" or "border")
        end
    end
end

--- The sunk well the items sit in, scrolled by the wheel or the bar.
function BagWindow:BuildWell()
    local frame = self.frame
    local well = Theme.CreatePanel(frame, "panel", "border")
    well:SetPoint("TOPLEFT", PADDING, -WELL_TOP)
    well:SetPoint("BOTTOMRIGHT", -PADDING, FOOT)
    if Theme.Recess then Theme.Recess(well) end
    self.well = well

    local scroll = CreateFrame("ScrollFrame", nil, well)
    scroll:SetPoint("TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", -16, 6)
    self.scroll = scroll

    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(WIDTH - 2 * PADDING - 22, 10)
    scroll:SetScrollChild(content)
    self.content = content

    local bar = Widgets.CreateScrollbar and Widgets.CreateScrollbar(well, "metal")
    if bar then
        bar:ClearAllPoints()
        bar:SetPoint("TOPRIGHT", well, "TOPRIGHT", -4, -6)
        bar:SetPoint("BOTTOMRIGHT", well, "BOTTOMRIGHT", -4, 6)
        bar.onValueChanged = function(value) scroll:SetVerticalScroll(value) end
        self.bar = bar
    end

    well:EnableMouseWheel(true)
    well:SetScript("OnMouseWheel", function(_, delta) BagWindow:ScrollBy(-delta * SCROLL_STEP) end)

    local empty = Theme.CreateLabel(well, "normal", "muted", "CENTER")
    empty:SetPoint("CENTER", 0, 0)
    empty:SetWidth(WIDTH - 4 * PADDING)
    empty:SetWordWrap(true)
    empty:Hide()
    self.emptyLabel = empty
end

function BagWindow:ScrollBy(pixels)
    local scroll = self.scroll
    if not scroll then return end
    local most = math.max(0, (self.contentHeight or 0) - (tonumber(scroll:GetHeight() or 0) or 0))
    local value = math.max(0, math.min(most, (tonumber(scroll:GetVerticalScroll() or 0) or 0) + pixels))
    scroll:SetVerticalScroll(value)
    if self.bar then self.bar:SetValue(value) end
end

function BagWindow:SizeScroll()
    local scroll, bar = self.scroll, self.bar
    local view = tonumber(scroll:GetHeight() or 0) or 0
    local most = math.max(0, (self.contentHeight or 0) - view)
    if (tonumber(scroll:GetVerticalScroll() or 0) or 0) > most then scroll:SetVerticalScroll(most) end
    if bar then
        bar:SetMinMaxValues(0, most)
        bar:SetValue(tonumber(scroll:GetVerticalScroll() or 0) or 0)
        bar:SizeThumb(view, math.max(view, self.contentHeight or 0))
        bar:SetShown(most > 0)
    end
end

--- Free slots, this character's gold and the gold on every character along
--- the foot; Sort at the
--- top right, on the tabs' row, clear of the close gem.
function BagWindow:BuildFoot()
    local frame = self.frame
    local free = Theme.CreateLabel(frame, Theme.sizes.large + BagWindow.FREE_SIZE_UP, "text")
    free:SetPoint("BOTTOMLEFT", PADDING, 11)
    self.freeLabel = free

    -- This character's gold first and brighter, the total after it.
    local mine = Theme.CreateLabel(frame, "normal", "text")
    mine:SetPoint("LEFT", free, "RIGHT", 16, 0)
    self.myGoldLabel = mine

    local gold = Theme.CreateLabel(frame, "small", "muted")
    gold:SetPoint("LEFT", mine, "RIGHT", 16, 0)
    self.goldLabel = gold

    local sort = Widgets.CreateButton(frame, L["Sort"], function() BagWindow:Sort() end,
        { height = 22 })
    sort:SetWidth(math.max(70, Theme.TextWidth("small", L["Sort"]) + 28))
    sort:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -SORT_RIGHT, -EDGE_PAD - 6)
    self.sortButton = sort
    sort:SetShown(BagWindow.CanSort())

    self:PlaceSearch(self.tab == "bags")
    -- How to choose for one item from here: a small dim line, Bags tab only.
    local hint = Theme.CreateLabel(frame, "small", "muted")
    hint:SetText(L["Alt + right-click an item to choose what Butler does with it."])
    if hint.SetWordWrap then hint:SetWordWrap(true) end
    self.hintLabel = hint
end

-- Room the hint needs beside the gold before it takes a line of its own.
BagWindow.HINT_ROOM = 150

--- Beside the gold on the right when it fits in two lines, else on a line
--- of its own under the gold, which moves up to make room.
function BagWindow:PlaceHint()
    local hint, gold, mine = self.hintLabel, self.goldLabel, self.myGoldLabel
    if not hint then return end
    local frame = self.frame
    local shown = (self.tab or "bags") == "bags"
    hint:SetShown(shown)
    local width = tonumber(frame:GetWidth()) or WIDTH
    local used = PADDING + Theme.TextWidth(Theme.sizes.large + BagWindow.FREE_SIZE_UP, self.freeLabel:GetText() or "") + 16
        + Theme.TextWidth("normal", mine:GetText() or "") + 16
        + Theme.TextWidth("small", gold:GetText() or "") + 16
    local room = width - PADDING - used
    hint:ClearAllPoints()
    mine:ClearAllPoints()
    if not shown or room >= BagWindow.HINT_ROOM then
        mine:SetPoint("LEFT", self.freeLabel, "RIGHT", 16, 0)
        if shown then
            hint:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -PADDING, 8)
            hint:SetWidth(room)
            if hint.SetJustifyH then hint:SetJustifyH("RIGHT") end
        end
    else
        mine:SetPoint("BOTTOMLEFT", self.freeLabel, "BOTTOMRIGHT", 16, 12)
        hint:SetPoint("TOPLEFT", mine, "BOTTOMLEFT", 0, -2)
        hint:SetPoint("RIGHT", frame, "RIGHT", -PADDING, 0)
        if hint.SetJustifyH then hint:SetJustifyH("LEFT") end
    end
end


--- The game's own bag sort, where the client has one.
function BagWindow.GameSorts()
    local container = rawget(_G, "C_Container")
    return type(container) == "table" and type(container.SortBags) == "function"
end

--- Sort shows when the game sorts, or Butler can do it itself (Era has no
--- bag sort; Logic/BagSort.lua moves the items one at a time).
function BagWindow.CanSort()
    if BagWindow.GameSorts() then return true end
    return ns.BagSort ~= nil and ns.BagSort.CanSort()
end

-- The sound the game's own bag sort button plays: SOUNDKIT's name when the
-- client has it, else its ID. Played by ID, so no game audio ships here.
BagWindow.SORT_SOUND = 73933

function BagWindow.SortSound()
    local kit = rawget(_G, "SOUNDKIT")
    local id = type(kit) == "table" and kit.UI_BAG_SORTING_01
    return type(id) == "number" and id or BagWindow.SORT_SOUND
end

function BagWindow:Sort()
    if InCombat() or not BagWindow.CanSort() then return end
    -- No channel, as the game's button: it follows the player's sound effects.
    local play = rawget(_G, "PlaySound")
    if BagWindow.GameSorts() then
        if type(play) == "function" and not (ns.Muted and ns.Muted()) then pcall(play, BagWindow.SortSound()) end
        pcall(C_Container.SortBags)
        return
    end
    if ns.BagSort:Running() then return end
    if ns.BagSort:Start() and type(play) == "function" and not (ns.Muted and ns.Muted()) then pcall(play, BagWindow.SortSound()) end
    self:UpdateFoot()
end

function BagWindow:UpdateFoot()
    local free = ns.BagView.Free()
    self.freeLabel:SetText(free and L.Format("%d free", free) or "")
    if free and ns.FreeSpace then
        local color = ns.FreeSpace.COLORS[ns.FreeSpace.Level(free)]
        self.freeLabel:SetTextColor(color[1], color[2], color[3])
    end
    local mine = ns.BagView.MyGold()
    self.myGoldLabel:SetText(mine and L.Format("Gold: %s", Items.FormatCoins(mine)) or "")
    local gold = ns.BagView.Gold()
    self.goldLabel:SetText(gold and L.Format("All characters: %s", Items.FormatCoins(gold)) or "")
    self.sortButton:SetShown(BagWindow.CanSort() and self.tab == "bags")
    self:PlaceSearch(self.tab == "bags")
    if self.sortButton.SetEnabled then
        local busy = ns.BagSort and ns.BagSort:Running()
        self.sortButton:SetEnabled(not InCombat() and not busy)
    end
    self:PlaceHint()
end

--------------------------------------------------------------------------------
-- Item buttons (Bags tab)
--------------------------------------------------------------------------------

-- [bag] = holder frame whose ID is the bag, as the game's template reads it.
local holders = {}
-- ["bag:slot"] = the game's item button for that slot.
local buttons = {}
local made = 0

local function Holder(bag)
    local holder = holders[bag]
    if holder then return holder end
    holder = CreateFrame("Frame", nil, BagWindow.content)
    holder:SetAllPoints(BagWindow.content)
    if holder.SetID then pcall(holder.SetID, holder, bag) end
    holders[bag] = holder
    return holder
end

--- The pieces every square wears, on the game's button or our own.
local function Dress(button, size)
    if rawget(button, "bfrDressed") then return end
    button.bfrDressed = true

    local back = button:CreateTexture(nil, "BACKGROUND", nil, -7)
    back:SetPoint("TOPLEFT", -1, 1)
    back:SetPoint("BOTTOMRIGHT", 1, -1)
    back:SetColorTexture(Theme.Unpack("border", 0.9))
    button.bfrBack = back
    local glass = button:CreateTexture(nil, "BACKGROUND", nil, -6)
    glass:SetAllPoints(button)
    glass:SetColorTexture(Theme.Unpack("glass"))
    button.bfrGlass = glass

    local over = CreateFrame("Frame", nil, button)
    over:SetAllPoints(button)
    over:SetFrameLevel((button:GetFrameLevel() or 1) + 3)
    button.bfrOver = over

    local mark = over:CreateTexture(nil, "OVERLAY")
    mark:SetSize(14, 14)
    mark:SetPoint("TOPRIGHT", -1, -1)
    mark:Hide()
    button.bfrMark = mark

    local level = Theme.CreateLabel(over, "tiny", "accentHi", "LEFT")
    level:SetPoint("TOPLEFT", 2, -2)
    button.bfrLevel = level

    local glow = CreateFrame("Frame", nil, over)
    glow:SetAllPoints(button)
    Theme.Border(glow, "accentHi")
    if Theme.Halo then Theme.Halo(glow, 4, 0.5, "accentHi") end
    glow:Hide()
    button.bfrGlow = glow
end

-- The game's template draws its rarity glow, frame and overlays at a fixed
-- size for a 37 pixel square, and Butler's item level and mark were fixed
-- too. At Large or Larger they stayed small in the middle of a big square
-- (a player saw it, 2026-11-21), so each grows by the square's share. A
-- piece is measured the first time it is seen, before anything resized it.
local TEMPLATE_PIECES = { "IconBorder", "IconOverlay", "IconOverlay2", "IconQuestTexture",
    "ItemContextOverlay", "searchOverlay", "NewItemTexture", "BattlepayItemTexture", "flash" }
local MARK_SIZE = 14

local function FitPiece(piece, base, share)
    if type(piece) ~= "table" then return end
    local first = base[piece]
    if first == nil then
        local ok, w, h = pcall(function() return piece:GetSize() end)
        if ok and type(w) == "number" and type(h) == "number" and w > 0 and h > 0 then
            first = { w, h }
        else
            first = false
        end
        base[piece] = first
    end
    if first then pcall(piece.SetSize, piece, first[1] * share, first[2] * share) end
end

--- Grows what sits on a square with it, from the Normal size.
function BagWindow.FitSquare(button, size)
    if type(button) ~= "table" or type(size) ~= "number" or size <= 0 then return end
    if rawget(button, "bfrFitSize") == size then return end
    button.bfrFitSize = size
    local share = size / ((ns.BagView and ns.BagView.SIZE_PIXELS.normal) or 37)
    local base = rawget(button, "bfrFitBase")
    if not base then
        base = {}
        button.bfrFitBase = base
    end
    for _, key in ipairs(TEMPLATE_PIECES) do
        FitPiece(rawget(button, key), base, share)
    end
    if type(button.GetNormalTexture) == "function" then
        local ok, art = pcall(button.GetNormalTexture, button)
        if ok then FitPiece(art, base, share) end
    end

    local mark = rawget(button, "bfrMark")
    if type(mark) == "table" then
        pcall(mark.SetSize, mark, MARK_SIZE * share, MARK_SIZE * share)
    end
    local level = rawget(button, "bfrLevel")
    if type(level) == "table" and type(level.GetFont) == "function" then
        local font = base[level]
        if font == nil then
            local ok, path, points, flags = pcall(level.GetFont, level)
            font = (ok and path and type(points) == "number" and points > 0) and { path, points, flags } or false
            base[level] = font
        end
        if font then
            local points = share == 1 and font[2] or math.floor(font[2] * share + 0.5)
            pcall(level.SetFont, level, font[1], points, font[3] or "")
        end
    end
end

-- The game's template brings its own new item glow (a blue wash and a flash)
-- that its bag frames turn on and off. On our squares it stayed lit, empty
-- slots too (2026-10-20), so it is kept out of sight; Butler's gold glow is
-- the only one.
local TEMPLATE_GLOWS = { "NewItemTexture", "BattlepayItemTexture" }
local TEMPLATE_ANIMS = { "flashAnim", "newitemglowAnim" }

local function QuietTemplateGlow(button)
    for _, key in ipairs(TEMPLATE_GLOWS) do
        local texture = rawget(button, key)
        if type(texture) == "table" then
            if texture.SetAlpha then pcall(texture.SetAlpha, texture, 0) end
            if texture.Hide then pcall(texture.Hide, texture) end
        end
    end
    for _, key in ipairs(TEMPLATE_ANIMS) do
        local anim = rawget(button, key)
        if type(anim) == "table" and anim.Stop then pcall(anim.Stop, anim) end
    end
end
BagWindow.QuietTemplateGlow = QuietTemplateGlow

-- Our own picture, for a client without the game's template.
local function OwnIcon(button)
    if rawget(button, "bfrIcon") then return button.bfrIcon end
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints(button)
    button.bfrIcon = icon
    local count = Theme.CreateLabel(button.bfrOver or button, "small", "text", "RIGHT")
    count:SetPoint("BOTTOMRIGHT", -2, 2)
    button.bfrCount = count
    return icon
end

--- The bag the game's own click reads from a square, or nil.
function BagWindow.ReadsBag(button)
    if type(button) ~= "table" or type(button.GetBagID) ~= "function" then return nil end
    local ok, bag = pcall(button.GetBagID, button)
    if ok and type(bag) == "number" then return bag end
    return nil
end

local function MakeButton(bag, slot)
    local place = bag .. ":" .. slot
    if buttons[place] then return buttons[place] end
    made = made + 1
    local name = "BlackthornesButlerBagItem" .. made
    local holder = Holder(bag)
    local ok, button = pcall(CreateFrame, "ItemButton", name, holder, "ContainerFrameItemButtonTemplate")
    if ok and type(button) == "table" then
        BagWindow.templateOK = true
    else
        BagWindow.templateOK = false
        button = CreateFrame("Button", name, holder)
    end
    if button.SetID then pcall(button.SetID, button, slot) end
    -- The holder carries the bag (SetID), which the game's own click reads.
    -- A bag written onto the square by addon code would be read by that
    -- click too and mark it as ours, and the game then refuses to use an
    -- item from it in a fight (a potion). So only when the holder's ID is
    -- not read already.
    if type(button.SetBagID) == "function" and BagWindow.ReadsBag(button) ~= bag then
        pcall(button.SetBagID, button, bag)
    end
    button.bfrBag, button.bfrSlot = bag, slot
    Dress(button)
    if not BagWindow.templateOK then OwnIcon(button) end
    QuietTemplateGlow(button)
    -- The template turns its glow back on by itself; ours turns it off after.
    for _, method in ipairs({ "UpdateNewItem" }) do
        if type(rawget(button, method) or button[method]) == "function" and hooksecurefunc then
            pcall(hooksecurefunc, button, method, QuietTemplateGlow)
        end
    end
    button:HookScript("OnShow", QuietTemplateGlow)

    -- Alt + right-click opens Butler's item menu (a player asked, the owner
    -- said build it, 2026-11-12). Only hooked, so the game's own click runs
    -- as before; an Alt click has no use of its own on a bag item.
    button:HookScript("OnClick", function(self, which)
        BagWindow:AltClick(self, which)
    end)

    button:HookScript("OnEnter", function(self)
        local entry = ns.Bags.slots[self.bfrBag .. ":" .. self.bfrSlot]
        if entry and BagWindow.newShown and BagWindow.newShown[self] then
            if ns.BagView:Saw(entry) then
                if GameTooltip:IsOwned(self) then
                    GameTooltip:AddLine(L["New since you last looked."], Theme.Unpack("accentHi"))
                    GameTooltip:Show()
                end
                BagWindow:Changed()
            end
        end
    end)
    button:Hide()
    buttons[place] = button
    return button
end

--- The row Butler's window shows for this bag slot's item, or one made
--- from the slot alone when the list isn't laid out yet.
function BagWindow.MenuData(entry)
    if type(entry) ~= "table" or not entry.itemID then return nil end
    local ok, groups = pcall(ns.Verdicts.Groups, ns.Verdicts)
    if ok and type(groups) == "table" then
        for _, group in ipairs(groups) do
            for _, row in ipairs(group.rows or {}) do
                for _, slot in ipairs(row.slots or {}) do
                    if slot == entry then return row end
                end
            end
        end
    end
    return {
        type = "item",
        itemID = entry.itemID,
        link = entry.link,
        name = Items.NameFromLink(entry.link),
        quality = entry.quality,
        bound = entry.bound,
        count = entry.count,
        slots = { entry },
    }
end

--- Alt + right-click on a square on the Bags tab: Butler's item menu, the
--- same one a right-click on a row in Butler's window opens. Not in a fight.
function BagWindow:AltClick(button, which)
    if which ~= "RightButton" then return false end
    local alt = rawget(_G, "IsAltKeyDown")
    if type(alt) ~= "function" or not alt() then return false end
    if InCombat() or (self.tab or "bags") ~= "bags" or not ns.UI then return false end
    local entry = ns.Bags.slots[(button.bfrBag or "") .. ":" .. (button.bfrSlot or "")]
    local data = BagWindow.MenuData(entry)
    if not data then return false end
    ns.UI:ShowMenu(data)
    return true
end

--- Make every square the bags need, a few a frame, out of combat. `done`
--- runs once they are all there.
function BagWindow:MakeButtons(done)
    if InCombat() then
        self:MakeAfterFight(done)
        return
    end
    local places = ns.BagView.AllSlots()
    local index = 0
    local function Step()
        if InCombat() then
            BagWindow:MakeAfterFight(done)
            return
        end
        local stop = math.min(#places, index + MAKE_BUDGET)
        for i = index + 1, stop do MakeButton(places[i].bag, places[i].slot) end
        index = stop
        if index < #places then
            C_Timer.After(0, Step)
        elseif done then
            done()
        end
    end
    Step()
end

--- A fight stopped the squares being made: carry on once it ends, so
--- `done` still runs (it was lost before, and a half made window stayed so).
function BagWindow:MakeAfterFight(done)
    self.layoutWaiting = true
    self.makeWaiting = self.makeWaiting or {}
    self.makeWaiting[#self.makeWaiting + 1] = done or false
end

function BagWindow:MakeWaited()
    local waiting = self.makeWaiting
    if not waiting then return end
    self.makeWaiting = nil
    self:MakeButtons(function()
        for _, done in ipairs(waiting) do
            if done then done() end
        end
    end)
end

-- The coin is for vendor items only; an item for the auction house gets no
-- mark (the To Sell chip still finds both).
local MARK_ORDER = { "quest", "upgrade", "goal", "craft", "mail", "vendor" }

local ShowMark
-- The game's own bag squares wear the same marks (UI/BagMarks.lua).
BagWindow.MARK_ORDER = MARK_ORDER
function BagWindow.ShowMark(texture, kind) return ShowMark(texture, kind) end

function ShowMark(texture, kind)
    if kind == "upgrade" then
        local ok = texture.SetAtlas and pcall(texture.SetAtlas, texture, "bags-greenarrow")
        if not ok then
            texture:SetTexture("Interface\\Buttons\\UI-MicroStream-Green")
            texture:SetTexCoord(0, 1, 1, 0)
        end
    else
        texture:SetTexCoord(0, 1, 0, 1)
        local files = {
            vendor = "Interface\\MoneyFrame\\UI-GoldIcon",
            mail = "Interface\\Minimap\\Tracking\\Mailbox",
            goal = "Interface\\RaidFrame\\ReadyCheck-Ready",
            craft = "Interface\\RaidFrame\\ReadyCheck-Ready",
            quest = "Interface\\GossipFrame\\AvailableQuestIcon",
        }
        texture:SetTexture(files[kind])
    end
    texture:Show()
end

--- How a square looks: the item, its count and colour, its mark, item
--- level, the new glow and whether the search or chip leaves it dim.
function BagWindow:Paint(button, entry, search)
    local icon = entry and entry.icon or nil
    local count = entry and entry.count or 0
    if self.templateOK then
        local G = _G
        if type(G.SetItemButtonTexture) == "function" then pcall(G.SetItemButtonTexture, button, icon) end
        if type(G.SetItemButtonCount) == "function" then pcall(G.SetItemButtonCount, button, count) end
        if type(G.SetItemButtonQuality) == "function" then
            pcall(G.SetItemButtonQuality, button, entry and entry.quality or nil, entry and entry.link or nil)
        end
        if type(G.SetItemButtonDesaturated) == "function" then
            pcall(G.SetItemButtonDesaturated, button, entry and entry.locked and true or false)
        end
    else
        local own = OwnIcon(button)
        own:SetTexture(icon)
        button.bfrCount:SetText(count > 1 and tostring(count) or "")
    end

    local marks = entry and ns.BagView:Marks(entry)
    button.bfrMark:Hide()
    if marks then
        for _, kind in ipairs(MARK_ORDER) do
            if marks[kind] then
                ShowMark(button.bfrMark, kind)
                break
            end
        end
    end

    local level = entry and ns.BagView:ItemLevelOn() and ns.BagView.ItemLevel(entry)
    button.bfrLevel:SetText(level and tostring(level) or "")

    QuietTemplateGlow(button)
    local new = entry and ns.BagView:NewGlowOn() and ns.BagView:IsNew(entry)
    button.bfrGlow:SetShown(new and true or false)
    self.newShown[button] = new and true or nil


    local lit = true
    if entry then
        lit = ns.BagView.Matches(ns.BagView.NameOf(entry), entry.itemID, search)
            and ns.BagView:MatchesChip(entry, self.chip)
    elseif search or self.chip then
        lit = false
    end
    button:SetAlpha(lit and 1 or 0.25)
end

--------------------------------------------------------------------------------
-- View-only squares (Bank and Everyone tabs)
--------------------------------------------------------------------------------

local plain = {}

local function PlainButton(index)
    local button = plain[index]
    if button then return button end
    button = CreateFrame("Button", nil, BagWindow.content)
    Dress(button)
    OwnIcon(button)
    button:SetScript("OnEnter", function(self)
        local item = self.bfrItem
        if not item then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if item.link then
            pcall(GameTooltip.SetHyperlink, GameTooltip, item.link)
        elseif item.itemID then
            pcall(GameTooltip.SetItemByID, GameTooltip, item.itemID)
        end
        -- Who has it is already on the tooltip with Who Has It on.
        for _, holder in ipairs(not ns.WhoHas:Enabled() and item.holders or {}) do
            GameTooltip:AddDoubleLine(holder.character.short, ns.Everyone.Where(holder), 1, 1, 1, 1, 1, 1)
        end
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- Shift-click with the chat box open links it, Ctrl-click tries it on,
    -- as the game's own bag squares do.
    button:SetScript("OnClick", function(self)
        local item = self.bfrItem
        if item then Widgets.ItemClick(item.itemID, item.link) end
    end)
    plain[index] = button
    return button
end

local function PaintPlain(button, item)
    button.bfrItem = item
    button.bfrIcon:SetTexture(item.icon)
    local count = item.total or item.count or 1
    button.bfrCount:SetText(count > 1 and tostring(count) or "")
    local r, g, b = QualityColor(item.quality)
    -- The edge in the item's rarity colour, as the game's own squares have.
    button.bfrBack:SetColorTexture(r, g, b, 0.9)
    button.bfrGlass:SetColorTexture(r * 0.18, g * 0.18, b * 0.18, 0.9)
    button.bfrMark:Hide()
    button.bfrLevel:SetText("")
    button.bfrGlow:Hide()
    button:SetAlpha(1)
end

--------------------------------------------------------------------------------
-- Section headings
--------------------------------------------------------------------------------

local headings = {}
-- How far in the words on a heading's right end, and the room between them
-- and a button.
local HEADING_RIGHT = 6
local HEADING_BUTTON_GAP = 8

--- Put a button on a heading, left of its worth. Placed against the heading,
--- a frame, by how wide the worth is: the game raises an error when a secure
--- button is placed against a label.
function BagWindow.PlaceOnHeading(button, heading)
    local label = heading.worthLabel
    local ok, wide = pcall(label.GetStringWidth, label)
    if not (ok and type(wide) == "number") then wide = Theme.TextWidth("small", label:GetText() or "") end
    button:ClearAllPoints()
    button:SetPoint("RIGHT", heading, "RIGHT", -(HEADING_RIGHT + wide + HEADING_BUTTON_GAP), 0)
    button:SetFrameLevel(heading:GetFrameLevel() + 2)
end

-- The bag's name as the game gives it, for a tooltip with no bag item.
local function BagName(section)
    local name = ns.BagView.BagInfo(section.bag)
    return name
end

local function Heading(index)
    local heading = headings[index]
    if heading then return heading end
    heading = CreateFrame("Frame", nil, BagWindow.content)
    heading:SetHeight(HEADING - 2)
    Theme.Fill(heading, "glassAlt")
    local line = heading:CreateTexture(nil, "ARTWORK")
    line:SetPoint("BOTTOMLEFT")
    line:SetPoint("BOTTOMRIGHT")
    line:SetHeight(1)
    line:SetColorTexture(Theme.Unpack("border", 0.6))

    -- By Bag: the bag's own icon before its name, and the game's tooltip
    -- for the bag on hover.
    local icon = heading:CreateTexture(nil, "OVERLAY")
    icon:SetSize(HEADING - 8, HEADING - 8)
    icon:SetPoint("LEFT", 6, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:Hide()
    heading.icon = icon

    local name = Theme.CreateLabel(heading, "small", "accent", "LEFT")
    name:SetPoint("LEFT", 6, 0)
    heading.nameLabel = name
    heading:SetScript("OnEnter", function(self)
        local section = self.section
        if not (section and section.bag) then return end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        local shown = false
        if section.invSlot then
            shown = pcall(GameTooltip.SetInventoryItem, GameTooltip, "player", section.invSlot)
        end
        if not shown or (GameTooltip.NumLines and GameTooltip:NumLines() == 0) then
            GameTooltip:SetText(BagName(section) or "", 1, 1, 1)
        end
        GameTooltip:Show()
    end)
    heading:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local count = Theme.CreateLabel(heading, "small", "muted", "LEFT")
    count:SetPoint("LEFT", name, "RIGHT", 6, 0)
    heading.countLabel = count
    local worth = Theme.CreateLabel(heading, "small", "text", "RIGHT")
    worth:SetPoint("RIGHT", -HEADING_RIGHT, 0)
    heading.worthLabel = worth
    headings[index] = heading
    return heading
end

-- Fill mail on MAIL at a mailbox, Move to bank on BANK at the bank.
function BagWindow:HeadingButton(kind)
    self.headingButtons = self.headingButtons or {}
    local button = self.headingButtons[kind]
    if button then return button end
    local function Run(fn)
        return function()
            local _, message = fn(ns.Errands)
            if message then ns.Print(message) end
        end
    end
    if kind == "mail" then
        button = Widgets.CreateButton(self.content, L["Fill Mail"], Run(ns.Errands.FillMail), { height = 18, primary = true })
    else
        button = Widgets.CreateButton(self.content, L["Move to bank"], Run(ns.Errands.MoveToBank), { height = 18, primary = true })
    end
    button:SetWidth(Theme.TextWidth("small", kind == "mail" and L["Fill Mail"] or L["Move to bank"]) + 24)
    button:Hide()
    self.headingButtons[kind] = button
    return button
end

--------------------------------------------------------------------------------
-- Drawing
--------------------------------------------------------------------------------

BagWindow.newShown = {}

--- Something moved: draw again, once, in a moment. `now` draws at once.
--- `ids` ([itemID] = true): only these items moved, so the closed window
--- is laid out again only when the bags hold one of them.
function BagWindow:Changed(now, ids)
    if not self:IsShown() then
        if type(ids) == "table" and not self.Holds(ids) then return end
        return self:PrepareSoon()
    end
    if now then return self:Draw() end
    if self.drawSoon then return end
    self.drawSoon = true
    C_Timer.After(0.05, function()
        BagWindow.drawSoon = false
        BagWindow:Draw()
    end)
end

local function Columns(width, size)
    return math.max(1, math.floor((width + GAP) / (size + GAP)))
end

function BagWindow:Draw()
    if not (self:IsShown() or self.preparing) then return end
    local content = self.content
    local width = (tonumber(self.scroll:GetWidth()) or (WIDTH - 2 * PADDING - 22))
    if width < 100 then width = WIDTH - 2 * PADDING - 22 end
    -- A guarded window in a fight: the squares and what holds them can't
    -- be sized, moved or hidden, and DrawBags only repaints them, so the
    -- headings over them stay as they are (hidden here, they were never
    -- shown again until the fight ended).
    local locked = self:Locked()
    if not locked then content:SetWidth(width) end

    if not (locked and self.tab == "bags") then
        for _, heading in ipairs(headings) do heading:Hide() end
        for _, button in pairs(self.headingButtons or {}) do button:Hide() end
    end
    for _, button in ipairs(plain) do button:Hide() end
    self.emptyLabel:Hide()

    local search = ns.BagView.Fold(self.search:GetText())
    if self.tab == "bags" then
        self:DrawBags(width, search)
    else
        if not locked then
            for _, button in pairs(buttons) do button:Hide() end
        end
        self:DrawList(width, search)
    end
    self:PlaceDisenchant(self.tab == "bags" and self.disenchantHeading or nil)
    self:UpdateFoot()
    self:SizeScroll()
end

--- The Disenchant button on the Disenchant group's heading, left of its
--- price (the owner picked it, 2026-12-20): only on Your bags in What To
--- Do, and only while something is under Disenchant, which Tradeskills
--- fills only for a character that can break it. Butler's main window's
--- secure button and rules (Logic/Disenchanting.lua). Never touched in a
--- fight: it left the window, hidden, as the fight started.
function BagWindow:PlaceDisenchant(heading)
    local Disenchanting = ns.Disenchanting
    if not Disenchanting or InCombat() or Disenchanting.fighting then return end
    local button = Disenchanting.bagButton
    if not heading then
        if button then button:Hide() end
        return
    end
    button = button or Disenchanting:BagButton(self.content)
    if button:GetParent() ~= self.content then button:SetParent(self.content) end
    button.tooltipText = Disenchanting:NextLine()
    BagWindow.PlaceOnHeading(button, heading)
    button:Show()
end

function BagWindow:DrawBags(width, search)
    local size = ns.BagView:Pixels()
    local columns = Columns(width, size)
    self.newShown = {}

    -- In a fight a guarded window can't move its squares: only what each
    -- square shows is refreshed. Not guarded, it lays out as ever.
    if self:Locked() then
        for place, button in pairs(buttons) do
            if button:IsShown() then self:Paint(button, ns.Bags.slots[place], search) end
        end
        self.layoutWaiting = true
        return
    end

    local sections = ns.BagView:Sections()
    local missing = false
    for _, section in ipairs(sections) do
        for _, place in ipairs(section.places) do
            if not buttons[place.bag .. ":" .. place.slot] then missing = true end
        end
    end
    if missing and InCombat() then
        self.layoutWaiting = true
    elseif missing and not self.making then
        self.making = true
        self:MakeButtons(function()
            BagWindow.making = false
            BagWindow:Changed()
        end)
    end

    local used = {}
    local y = 0
    local headingIndex = 0
    local errands = ns.Errands
    local todo = ns.BagView:GroupBy() == "todo"
    self.disenchantHeading = nil
    for _, section in ipairs(sections) do
        if section.label then
            headingIndex = headingIndex + 1
            local heading = Heading(headingIndex)
            heading:ClearAllPoints()
            heading:SetPoint("TOPLEFT", self.content, "TOPLEFT", 0, -y)
            heading:SetPoint("RIGHT", self.content, "RIGHT", 0, 0)
            heading.section = section
            heading:EnableMouse(section.bag ~= nil)
            heading.nameLabel:ClearAllPoints()
            if section.bag and section.icon then
                heading.icon:SetTexture(section.icon)
                heading.icon:Show()
                heading.nameLabel:SetPoint("LEFT", heading.icon, "RIGHT", 5, 0)
            else
                heading.icon:Hide()
                heading.nameLabel:SetPoint("LEFT", 6, 0)
            end
            heading.nameLabel:SetText(section.label)
            heading.countLabel:SetText(tostring(#section.places))
            if section.bag then
                heading.worthLabel:SetText(L.Format("%d free", section.free or 0))
            else
                heading.worthLabel:SetText(section.worth and Items.FormatMoney(section.worth) or "")
            end
            heading:Show()
            local kind = (section.verdict == "mail" and errands and errands.mailOpen and "mail")
                or (section.verdict == "bank" and errands and errands.bankOpen and "bank") or nil
            if kind then
                local button = self:HeadingButton(kind)
                BagWindow.PlaceOnHeading(button, heading)
                button:Show()
            end
            if todo and section.verdict == "disenchant" and #section.places > 0 then
                self.disenchantHeading = heading
            end
            y = y + HEADING
        end
        local column = 0
        for _, place in ipairs(section.places) do
            local key = place.bag .. ":" .. place.slot
            local button = buttons[key]
            if button then
                button:SetSize(size, size)
                BagWindow.FitSquare(button, size)
                button:ClearAllPoints()
                button:SetPoint("TOPLEFT", self.content, "TOPLEFT", column * (size + GAP), -y)
                self:Paint(button, place.entry, search)
                button:Show()
                used[key] = true
            end
            column = column + 1
            if column >= columns then
                column = 0
                y = y + size + GAP
            end
        end
        if column > 0 then y = y + size + GAP end
        y = y + SECTION_GAP
    end
    for key, button in pairs(buttons) do
        if not used[key] then button:Hide() end
    end
    self.layoutWaiting = missing and InCombat() or false
    self.contentHeight = y
    self.content:SetHeight(math.max(10, y))
    -- The trash can and its glow sit on these squares (UI/Trash.lua): a
    -- look once the layout settles, so a new square or size is followed.
    if ns.Trash then ns.Trash:Changed() end
end

function BagWindow:DrawList(width, search)
    local size = ns.BagView:Pixels()
    local columns = Columns(width, size)
    local list, note
    if self.tab == "bank" then
        list = ns.BagView:BankItems()
        if #list == 0 then note = L["Nothing here yet. Open your bank once and it shows here."] end
    else
        list = ns.BagView:EveryoneItems(function() BagWindow:Changed() end)
        if #list == 0 then note = L["Needs Blackthornes Tradeskills to see your other characters."] end
    end

    local index, column, y = 0, 0, 0
    for _, item in ipairs(list) do
        if ns.BagView.Matches(item.name, item.itemID, search) then
            index = index + 1
            local button = PlainButton(index)
            button:SetSize(size, size)
            BagWindow.FitSquare(button, size)
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", self.content, "TOPLEFT", column * (size + GAP), -y)
            PaintPlain(button, item)
            button:Show()
            column = column + 1
            if column >= columns then
                column = 0
                y = y + size + GAP
            end
        end
    end
    if column > 0 then y = y + size + GAP end
    if note then
        self.emptyLabel:SetText(note)
        self.emptyLabel:Show()
    end
    self.contentHeight = y
    self.content:SetHeight(math.max(10, y))
end

--------------------------------------------------------------------------------
-- Showing
--------------------------------------------------------------------------------

function BagWindow:IsShown()
    return self.frame ~= nil and self.frame:IsShown() == true
end

function BagWindow:SetTab(tab)
    -- A guarded window in a fight can't hide or show its squares, so
    -- another tab's list would be drawn over them: it stays where it is.
    if tab ~= self.tab and self:Locked() then return end
    self.tab = tab
    self:PaintTabs()
    if self.scroll then self.scroll:SetVerticalScroll(0) end
    self:Changed(true)
    if ns.Trash then ns.Trash:Changed() end
end

--- True while the window is up on Your bags, where the squares are.
function BagWindow:ShowsBags()
    if ns.FoldWindow and self.frame and ns.FoldWindow:IsFolded(self.frame) then return false end
    return self:IsShown() and (self.tab or "bags") == "bags"
end

--- The square made for a bag slot, shown or not, or nil.
function BagWindow.SquareAt(bag, slot)
    return buttons[bag .. ":" .. slot]
end

--- The section heading made at a place in the list, shown or not, or nil.
function BagWindow.HeadingAt(index)
    return headings[index]
end

--- The square shown for a bag slot, for the trash can, or nil.
function BagWindow:ButtonFor(bag, slot)
    if not self:ShowsBags() then return nil end
    local button = buttons[bag .. ":" .. slot]
    if not button then return nil end
    local ok, shown = pcall(button.IsShown, button)
    if ok and shown then return button end
    return nil
end

function BagWindow:Show()
    self:Build()
    -- In a fight a guarded window is shown only by the game's own code.
    if self:Locked() then return end
    if ns.FoldWindow then ns.FoldWindow:Unfold(self.frame) end
    if self.frame:IsShown() then return end
    self:RestorePosition()
    self.frame:Show()
    if ns.Motion and ns.Motion.Open then pcall(ns.Motion.Open, ns.Motion, self.frame) end
end

--- What opening the window does, from its OnShow: nothing here moves or
--- sizes it, so it is safe in a fight.
function BagWindow:Opened()
    ns.BagView:NoteSeen()
    if ns.Titanforged and ns.Titanforged.Opened then pcall(ns.Titanforged.Opened, ns.Titanforged, self.frame) end
    self:CoverGame()
    self:Draw()
    -- The bags may not have been read while nothing was looking.
    ns.Bags:Fresh(function() BagWindow:Changed() end)
    if ns.Trash then ns.Trash:Changed() end
end

function BagWindow:Hide()
    if self.frame and not self:Locked() then self.frame:Hide() end
end

--- Lay the squares out while the window is closed, out of a fight, so it
--- opens full in one (a player's report, 2026-11-21: in a fight it opened
--- empty, since its squares were only placed once it had been opened).
--- Only once the window is readied (`Secure` or `ReadyKey`). It opens on
--- Your bags next, where the squares are. Never in a fight: it waits.
function BagWindow:Prepare()
    self.prepareSoon = nil
    if not (self.frame and (self.secured or self.keyReady)) or self:IsShown() then return end
    if InCombat() then
        self.layoutWaiting = true
        return
    end
    if (self.tab or "bags") ~= "bags" then
        self.tab = "bags"
        self:PaintTabs()
    end
    self.preparing = true
    local ok, err = pcall(self.Draw, self)
    self.preparing = false
    self.prepared = ok
    if not ok and ns.Debug then ns.Debug("bag window prepare: " .. tostring(err)) end
end

--- Something changed while the window was closed: lay it out a little
--- later, once for a burst. A fight starting first does it then.
BagWindow.PREPARE_DELAY = 1
--- Do the bags hold any of these items ([itemID] = true)?
function BagWindow.Holds(ids)
    for itemID in pairs(ids) do
        if ns.Bags:Carried(itemID) > 0 then return true end
    end
    return false
end

function BagWindow:PrepareSoon()
    if not (self.frame and (self.secured or self.keyReady)) then return end
    self.prepared = false
    if InCombat() then
        self.layoutWaiting = true
        return
    end
    if self.prepareSoon then return end
    self.prepareSoon = true
    C_Timer.After(BagWindow.PREPARE_DELAY, function()
        if BagWindow.prepareSoon then BagWindow:Prepare() end
    end)
end

function BagWindow:Toggle()
    if self:IsShown() then self:Hide() else self:Show() end
end

--------------------------------------------------------------------------------
-- Settings (UI/Settings.lua's General page)
--------------------------------------------------------------------------------

function BagWindow:AddSettings(pages, controls, x)
    pages:Section("general", 2, L["BAGS"])

    local onRow = pages:Row("general", 2, L["Use Butler Bags:"],
        L["Opens Butler's bag window when you open your bags. The game's own bags are still there underneath."])
    controls.bagWindow = Widgets.CreateCheckbox(onRow, L["On"], function(checked)
        BagWindow:SetOn(checked)
    end, false)
    controls.bagWindow:SetPoint("TOPLEFT", x, -2)

    local groupRow = pages:Row("general", 2, L["Group By:"], nil)
    local words = {}
    for _, key in ipairs(ns.BagView.GROUPS) do words[#words + 1] = ns.BagView.GROUP_WORDS[key] end
    local group = Widgets.CreateChoice(groupRow, {
        min = 1, max = #ns.BagView.GROUPS, step = 1, value = BagWindow.GroupIndex(),
        format = function(v) return ns.BagView.GROUP_WORDS[ns.BagView.GROUPS[v]] end,
        onChange = function(v) ns.BagView:SetGroupBy(ns.BagView.GROUPS[v]) end,
    })
    if ns.SettingsPages and ns.SettingsPages.FitStepper then ns.SettingsPages.FitStepper(group, words) end
    group:SetPoint("TOPLEFT", x, -2)
    controls.bagGroupBy = group

    local sizeRow = pages:Row("general", 2, L["Item Size:"], nil)
    local sizeWords = {}
    for _, key in ipairs(ns.BagView.SIZES) do sizeWords[#sizeWords + 1] = ns.BagView.SIZE_WORDS[key] end
    local size = Widgets.CreateChoice(sizeRow, {
        min = 1, max = #ns.BagView.SIZES, step = 1, value = BagWindow.SizeIndex(),
        format = function(v) return ns.BagView.SIZE_WORDS[ns.BagView.SIZES[v]] end,
        onChange = function(v) ns.BagView:SetItemSize(ns.BagView.SIZES[v]) end,
    })
    if ns.SettingsPages and ns.SettingsPages.FitStepper then ns.SettingsPages.FitStepper(size, sizeWords) end
    size:SetPoint("TOPLEFT", x, -2)
    controls.bagItemSize = size

    local levelRow = pages:Row("general", 2, L["Item Level on Gear:"], nil)
    controls.bagItemLevel = Widgets.CreateCheckbox(levelRow, L["On"], function(checked)
        ns.BagView:SetItemLevelOn(checked)
    end, true)
    controls.bagItemLevel:SetPoint("TOPLEFT", x, -2)

    local glowRow = pages:Row("general", 2, L["New Item Glow:"], nil)
    controls.bagNewGlow = Widgets.CreateCheckbox(glowRow, L["On"], function(checked)
        ns.BagView:SetNewGlowOn(checked)
    end, true)
    controls.bagNewGlow:SetPoint("TOPLEFT", x, -2)
end

function BagWindow.SizeIndex()
    local now = ns.BagView:ItemSize()
    for i, key in ipairs(ns.BagView.SIZES) do
        if key == now then return i end
    end
    return 1
end

--- Put the Settings controls back in step with what is saved.
function BagWindow:SyncSettings(controls)
    if not controls.bagWindow then return end
    controls.bagWindow:SetChecked(self:On())
    controls.bagGroupBy:SetValue(BagWindow.GroupIndex(), true)
    controls.bagItemSize:SetValue(BagWindow.SizeIndex(), true)
    controls.bagItemLevel:SetChecked(ns.BagView:ItemLevelOn())
    controls.bagNewGlow:SetChecked(ns.BagView:NewGlowOn())
    if self.groupStepper then self.groupStepper:SetValue(BagWindow.GroupIndex(), true) end
end

--------------------------------------------------------------------------------
-- Probe
--------------------------------------------------------------------------------

function BagWindow:ProbeText()
    local parts = {}
    parts[#parts + 1] = self:On() and "on" or "off"
    local template = "not made yet"
    if self.templateOK == true then template = "game template" elseif self.templateOK == false then template = "own buttons" end
    parts[#parts + 1] = "buttons " .. template
    local _, any = next(buttons)
    if any and type(any.IsProtected) == "function" then
        local ok, protected = pcall(any.IsProtected, any)
        parts[#parts + 1] = "protected " .. tostring(ok and protected or "?")
    end
    parts[#parts + 1] = "SetBagID " .. tostring(any and type(any.SetBagID) == "function" or false)
    parts[#parts + 1] = "SortBags " .. tostring(BagWindow.GameSorts()) .. " own sort " .. tostring(ns.BagSort ~= nil and ns.BagSort.CanSort())
    local container = rawget(_G, "C_Item")
    parts[#parts + 1] = "item level " .. tostring(type(rawget(_G, "GetDetailedItemLevelInfo")) == "function"
        or (type(container) == "table" and type(container.GetDetailedItemLevelInfo) == "function"))
    local found = 0
    for _, name in ipairs(GAME_FRAMES) do if GameFrame(name) then found = found + 1 end end
    parts[#parts + 1] = "game bag frames " .. found
    return table.concat(parts, ", ")
end

--------------------------------------------------------------------------------
-- Events and command
--------------------------------------------------------------------------------

function BagWindow:OnEnable()
    if self:On() then
        self:Hook()
        self:Secure()
    end
    -- A key set for Butler Bags readies the window for it.
    self:ReadyKey()
    ns.RegisterEvent(self, "UPDATE_BINDINGS", function() BagWindow:ReadyKey() end)
    ns.RegisterEvent(self, "PLAYER_REGEN_ENABLED", function()
        if BagWindow.closeCover then BagWindow.closeCover:Hide() end
        if BagWindow.makeWaiting then BagWindow:MakeWaited() end
        if BagWindow.secureWaiting then BagWindow:Secure() end
        if BagWindow.keyWaiting then BagWindow:ReadyKey() end
        if BagWindow.coverWaiting then BagWindow:CoverGame() end
        if BagWindow.uncoverWaiting then BagWindow:UncoverGame() end
        if BagWindow.layoutWaiting then BagWindow:Changed() end
    end)
    ns.RegisterEvent(self, "PLAYER_REGEN_DISABLED", function()
        -- Still allowed as the fight starts: the close gem's secure cover,
        -- and squares not yet laid out since the bags last changed.
        if BagWindow.closeCover then BagWindow.closeCover:Show() end
        if BagWindow.prepareSoon or BagWindow.prepared == false then BagWindow:Prepare() end
        if BagWindow.sortButton then BagWindow:UpdateFoot() end
    end)
    for _, event in ipairs({ "MAIL_SHOW", "MAIL_CLOSED", "BANKFRAME_OPENED", "BANKFRAME_CLOSED" }) do
        ns.RegisterEvent(self, event, function() C_Timer.After(0.1, function() BagWindow:Changed() end) end)
    end
    -- Gold moves only the gold line, and only while the window shows: the
    -- closed window is never laid out again for it (speed check, 2026-12-15).
    ns.RegisterEvent(self, "PLAYER_MONEY", function()
        if BagWindow.footSoon then return end
        BagWindow.footSoon = true
        C_Timer.After(0.1, function()
            BagWindow.footSoon = false
            if BagWindow:IsShown() and BagWindow.sortButton then BagWindow:UpdateFoot() end
        end)
    end)
end

ns.RegisterCommand("bags", L["open your bags in Butler's bag window, or turn it on or off (bags on|off)"], function(rest)
    rest = (rest or ""):lower()
    if rest == "on" then
        BagWindow:SetOn(true)
        ns.Print(L["Butler Bags is on."])
    elseif rest == "off" then
        BagWindow:SetOn(false)
        ns.Print(L["Butler Bags is off."])
    else
        BagWindow:Toggle()
    end
end)
