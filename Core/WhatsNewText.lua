-- Core/WhatsNewText.lua
-- Written by tools/make_whatsnew.py from NEWS.md. Never edit it by hand:
-- change NEWS.md and run the tool. UI/WhatsNew.lua shows it.

local _, ns = ...

ns.WHATS_NEW = {
    { version = "0.13.0", lines = {
        "Butler Bags has a Disenchant button on its Disenchant heading.",
    } },
    { version = "0.12.0", lines = {
        "Right-click a Train row to skip a spell or bring it back.",
        "The arrow puts itself away once you are there.",
    } },
    { version = "0.11.0", lines = {
        "Auction Only If It Pays sets how much better than a vendor the auction house must be.",
        "Fill mail works without Tradeskills.",
        "A key opens or closes the Butler window.",
        "Item rows link in chat and try on gear.",
        "The way there walks around zones too high for you.",
        "The way there leads a ghost back to its body.",
    } },
}
