-- Core/WhatsNewText.lua
-- Written by tools/make_whatsnew.py from NEWS.md. Never edit it by hand:
-- change NEWS.md and run the tool. UI/WhatsNew.lua shows it.

local _, ns = ...

ns.WHATS_NEW = {
    { version = "0.11.0", lines = {
        "Auction Only If It Pays sets how much better than a vendor the auction house must be.",
        "Fill mail works without Tradeskills.",
        "A key opens or closes the Butler window.",
        "Item rows link in chat and try on gear.",
        "The way there walks around zones too high for you.",
        "The way there leads a ghost back to its body.",
    } },
    { version = "0.10.0", lines = {
        "Reset This Item clears every choice you made for an item.",
        "A Butler bar hangs under the vendor, mailbox and bank windows.",
        "Butler Bags shows your keyring.",
        "Marks can show on the game's own bags.",
        "Store in Bank puts items away on your bank alt.",
        "Extra pet food goes to your bank alt.",
        "A Butler Bags key opens the bag window.",
    } },
    { version = "0.8.0", lines = {
        "Keep Across Characters lets you keep a set number of an item across all your characters.",
        "Swap When Full now offers a swap for quest loot.",
    } },
}
