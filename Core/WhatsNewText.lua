-- Core/WhatsNewText.lua
-- Written by tools/make_whatsnew.py from NEWS.md. Never edit it by hand:
-- change NEWS.md and run the tool. UI/WhatsNew.lua shows it.

local _, ns = ...

ns.WHATS_NEW = {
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
    { version = "0.7.0", lines = {
        "Item icons now have a ring and a name colour that match their quality.",
        "Stack counts show on the corner of item icons.",
        "Items show a small mark and colour for what to do with them.",
        "Worth shows in gold, silver and copper coins, lined up in columns.",
    } },
}
