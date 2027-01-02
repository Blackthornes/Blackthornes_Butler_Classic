# News

What each release says in the Discord server's #general channel: a few
short bullets per version, in plain words for players, saying what they'll
notice, then one line thanking, by their Discord name, everyone whose
feedback or report led to the changes (each name once; no line when nobody
asked). Each release PR writes the new version's section here next to its
CHANGELOG.md section, and after the upload `tools/post_general.py` posts it
under a line with the addon's name and version that points players to
#announcements for the full list. No link or addon card goes with it. This
is the only report that names players. A version with no section here posts
nothing in #general.
This file does not ship in the addon, but its newest sections do, without
the thanks line: `python tools/make_whatsnew.py` writes them into
Core/WhatsNewText.lua for the in-game What's New window. Run it after
writing a section; the release check refuses a tag while it is behind.

The window shows new features only. Write a section's features first, then
a "Fixes and changes:" line with the fixes and other changes under it: those
go to Discord but stay out of the window, and a section of only fixes puts
nothing in it. Say what each feature does in a few plain words, the way you'd
tell a friend: no hype, no questions to the reader, no exclamation marks
outside the thanks line, no dashes as punctuation, no "now you can". The
tool prints a note for a shipped line that reads like an advert.

## 0.13.1

Fixes and changes:
- Various bug fixes.

## 0.13.0

- Butler Bags has a Disenchant button on its Disenchant heading.

Fixes and changes:
- Various bug fixes.

## 0.12.1

Fixes and changes:
- Various bug fixes.

## 0.12.0

- Right-click a Train row to skip a spell or bring it back.
- The arrow puts itself away once you are there.

Fixes and changes:
- Various bug fixes.

## 0.11.0

- Auction Only If It Pays sets how much better than a vendor the auction house must be.
- Fill mail works without Tradeskills.
- A key opens or closes the Butler window.
- Item rows link in chat and try on gear.
- The way there walks around zones too high for you.
- The way there leads a ghost back to its body.

Fixes and changes:
- Various bug fixes.

## 0.10.0

- Reset This Item clears every choice you made for an item.
- A Butler bar hangs under the vendor, mailbox and bank windows.
- Butler Bags shows your keyring.
- Marks can show on the game's own bags.
- Store in Bank puts items away on your bank alt.
- Extra pet food goes to your bank alt.
- A Butler Bags key opens the bag window.

Fixes and changes:
- Various bug fixes.

0.9.0

- Always Auction puts an item on the auction list from the right-click menu.
- A name picker sits beside the mail To box.
- Hovering a letter in your inbox shows what is inside.
- Jobs warns you when mail is about to run out.
- Mail Rules send items to any player you pick, and each bank alt kind can go to its own character.
- Waiting items say why they wait, with a Sell Anyway button.
- The Bags window can group by bag, and its Bank tab remembers your bank.
- Clear Items on the jobs menu forgets an alt's saved items.
- Mute All Sounds quiets every Blackthornes sound at once.
- Windows remember where you drag them.

Fixes and changes:
- Various bug fixes.

## 0.8.0

- Keep Across Characters lets you keep a set number of an item across all your characters.
- Swap When Full now offers a swap for quest loot.

Fixes and changes:
- Various bug fixes.

## 0.7.5

Fixes and changes:
- Various bug fixes.

## 0.7.4

Fixes and changes:
- Various bug fixes.

## 0.7.3

Fixes and changes:
- Various bug fixes.

## 0.7.2

Fixes and changes:
- Various bug fixes.

## 0.7.1

Fixes and changes:
- Various bug fixes.

## 0.7.0

- Item icons now have a ring and a name colour that match their quality.
- Stack counts show on the corner of item icons.
- Items show a small mark and colour for what to do with them.
- Worth shows in gold, silver and copper coins, lined up in columns.

Fixes and changes:
- Various bug fixes.

## 0.6.0

- All your Blackthornes add-ons now open in one window, with a button for each add-on down the side.
- The window moves beside the auction house, mailbox, vendor and trainer when you open them.

Fixes and changes:
- Various bug fixes.

## 0.5.0

- Every window has a new look that matches the other Blackthornes add-ons.

Fixes and changes:
- Various bug fixes.

## 0.4.0

- The minimap button has a new Blackthornes badge.
- Show the way now puts a gold marker on your map.

Fixes and changes:
- Various bug fixes.

## 0.3.1

Fixes and changes:
- Various bug fixes.

## 0.3.0

- Swap When Full offers to swap your cheapest item for better loot when your bags are full.
- One minimap button now opens all your Blackthornes add-ons.

Fixes and changes:
- Various bug fixes.

## 0.2.1

Fixes and changes:
- Various bug fixes.

## 0.2.0

- You can turn off a craft Butler suggests.
- The Bags window has Group By beside the search.

Fixes and changes:
- Various bug fixes.

## 0.1.1

Fixes and changes:
- Various bug fixes.

## 0.1.0

- Butler is here for Classic Era. It tells you what to do with every item in your bags: keep, sell, bank or look at it.
- One Sell button at the vendor sells 12 items a click, so you can always buy them back.
- Hover an item to see what Butler says about it.
- Hunters can fill their quiver or ammo pouch with one click.
- Gold Goals shows how close you are to your next spells, training and riding.

Thanks for trying it on Era.
