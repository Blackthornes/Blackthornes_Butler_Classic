-- Saved mail targets on another realm or side (2026-11-28). The bank alt,
-- a kind's own character, a list's Mail to and a learned mail habit are
-- saved once for the account. On a character of another realm or side
-- they still made Mail rows to a character the game won't mail. Now only
-- the player's own characters there are held back; a name typed for
-- another player still goes.

local env = dofile(lfs_cwd .. "/tools/testenv.lua")
local suite = env.NewSuite("mailelsewhere")

local ns = env.Load()
env.FakeBags({
    { bag = 0, slot = 1, id = 2589, name = "Linen Cloth", quality = 1, price = 13, count = 20, class = 7, subclass = 5 },
    { bag = 0, slot = 2, id = 818, name = "Tigerseye", quality = 1, price = 100, class = 7, subclass = 11 },
})

_G.BlackthornesTS = { Butler = {
    Advise = function() return {} end,
    Holdings = function()
        return {
            { key = "Player-1-ME", short = "Me Here", realm = "R", faction = "Horde", isCurrent = true },
            { key = "Player-1-BANK", short = "Banky Vault", realm = "R", faction = "Horde" },
            { key = "Player-1-ALLY", short = "Ally Vault", realm = "R", faction = "Alliance" },
            { key = "Player-2-FAR", short = "Far Vault", realm = "Elsewhere", faction = "Horde" },
        }
    end,
    Lists = function() return {}, nil end,
    FillMail = function() return true end,
    Mailbox = function() end,
} }
env.Enable(ns)

local Verdicts, Errands = ns.Verdicts, ns.Errands

local function Row(name)
    for _, group in ipairs(Verdicts:Groups()) do
        for _, row in ipairs(group.rows) do
            if row.name == name then return row end
        end
    end
end
local function MailTo(name)
    local row = Row(name)
    return row and row.verdict == "mail" and row.mailTo or nil
end
local function Pick(name)
    ns.db.bankAlt = name
    ns.BankAlt:Changed()
    Verdicts:Changed(true)
end

ns.UI:Show("bags")

suite.check("a character of yours on the other side is elsewhere", Errands:Elsewhere("Ally Vault"))
suite.check("one on another realm is elsewhere", Errands:Elsewhere("Far Vault"))
suite.check("one on this realm and side is not", not Errands:Elsewhere("Banky Vault"))
suite.check("another player's name is not", not Errands:Elsewhere("Otto Farside"))
suite.check("the one playing is not", not Errands:Elsewhere("Me Here"))

Pick("Banky Vault")
suite.check("the bank alt here gets the cloth", MailTo("Linen Cloth") == "Banky Vault", MailTo("Linen Cloth"))
Pick("Ally Vault")
suite.check("a bank alt on the other side gets nothing", MailTo("Linen Cloth") == nil, MailTo("Linen Cloth"))
Pick("Far Vault")
suite.check("a bank alt on another realm gets nothing", MailTo("Linen Cloth") == nil, MailTo("Linen Cloth"))
Pick("Otto Farside")
suite.check("a typed name for another player still gets it", MailTo("Linen Cloth") == "Otto Farside",
    MailTo("Linen Cloth"))
Pick(nil)

-- A learned habit of mailing it there.
ns.db.learned = { [818] = { verdict = "mail", to = "Ally Vault" } }
Verdicts:Changed(true)
suite.check("a learned habit to the other side mails nothing", MailTo("Tigerseye") == nil, MailTo("Tigerseye"))
ns.db.learned = { [818] = { verdict = "mail", to = "Banky Vault" } }
Verdicts:Changed(true)
suite.check("a learned habit here still mails", MailTo("Tigerseye") == "Banky Vault", MailTo("Tigerseye"))
ns.db.learned = {}

_G.BlackthornesTS = nil
suite.done()
