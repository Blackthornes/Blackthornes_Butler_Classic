-- The closed Bags window stays quiet (speed check, 2026-12-15).
--
-- What must hold:
--   1. A gold change while Butler Bags is closed draws nothing.
--   2. A gold change while it is open updates the gold line only.
--   3. Items the client loads while it is closed re-judge only those items,
--      and lay the closed window out again only when the bags hold one.
--   4. (Forever only: their worth on the search words.)

local env = dofile(lfs_cwd .. "/tools/testenv.lua")
local suite = env.NewSuite("bagquiet")

local ns = env.Load()
local fake = env.FakeBags({
    { bag = 0, slot = 1, id = 801, name = "Broken Fang", quality = 0, price = 12, count = 3 },
    { bag = 0, slot = 2, id = 802, name = "Linen Cloth", quality = 1, price = 13, count = 20, class = 7 },
    { bag = 0, slot = 5, id = 804, name = "Iron Sword", quality = 1, price = 300, class = 2, equipLoc = "INVTYPE_WEAPON" },
})
_G.hooksecurefunc = function(a, b, c)
    local owner, name, fn = _G, a, b
    if type(a) == "table" then owner, name, fn = a, b, c end
    local before = owner[name]
    owner[name] = function(...) local r = before(...); fn(...); return r end
end
_G.ToggleAllBags = function() end; _G.OpenAllBags = function() end; _G.CloseAllBags = function() end
_G.ContainerFrameCombinedBags = env.Stub({ _shown = true })
env.Enable(ns)
local queued = {}
_G.C_Timer.After = function(_, fn) queued[#queued + 1] = fn end
local function EndFrame()
    for _ = 1, 50 do
        if #queued == 0 then break end
        local now = queued; queued = {}
        for _, fn in ipairs(now) do fn() end
    end
end
local BW = ns.BagWindow
ns.HandleSlash("bags on"); EndFrame()
BW:Show(); EndFrame(); ns.Bags:Scan(); EndFrame()
BW:Hide(); EndFrame()
suite.check("the window is closed", not BW:IsShown())

local draws, decides, judged = 0, 0, {}
local d0 = BW.Draw; BW.Draw = function(...) draws = draws + 1; return d0(...) end
local j0 = ns.Verdicts.Decide
ns.Verdicts.Decide = function(self, entry, ...)
    decides = decides + 1
    judged[entry.itemID] = true
    return j0(self, entry, ...)
end
local function Reset() draws, decides, judged = 0, 0, {} end

-- 1.
for _ = 1, 5 do env.Fire("PLAYER_MONEY"); EndFrame() end
suite.check("gold changes while closed: nothing drawn", draws == 0, tostring(draws))

-- 2.
BW:Show(); EndFrame()
Reset()
local foot = 0
local f0 = BW.UpdateFoot; BW.UpdateFoot = function(...) foot = foot + 1; return f0(...) end
env.Fire("PLAYER_MONEY"); env.Fire("PLAYER_MONEY"); EndFrame()
suite.check("gold changes while open: the gold line is updated", foot >= 1, tostring(foot))
suite.check("and the bags are not drawn again", draws == 0, tostring(draws))
BW.UpdateFoot = f0
BW:Hide(); EndFrame()

-- 3. Items no bag holds.
ns.Verdicts:Groups()
Reset()
for i = 1, 5 do ns.Items.waiting[900 + i] = true; ns.Items:Loaded(900 + i); EndFrame() end
suite.check("loads of items not in the bags: nothing drawn", draws == 0, tostring(draws))
suite.check("and nothing in the bags judged again", decides == 0, tostring(decides))

-- An item the bags hold.
ns.Verdicts:Groups()
Reset()
ns.Items.waiting[802] = true; ns.Items:Loaded(802); EndFrame()
suite.check("a load of an item in the bags lays the window out once", draws == 1, tostring(draws))
suite.check("judging that item again", judged[802] == true)
suite.check("and only that one", not judged[801] and not judged[804])

-- 4. (Forever's search words worth; Classic has no SearchWords.)

suite.done()
