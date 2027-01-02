# Forever sync

Where this Classic Era copy stands against Forever Butler
(`Blackthornes/Blackthornes_Butler`). Forever is only ever read from here.

Last Forever commit copied over: `8636f22` (Forever main, 2027-01-02; only the ideas below).
The first copy was made from `3cd8d77` (Forever main, the merge of
its PR #183, 2026-10-23). This copy was made from it with its history on
2026-10-24.

Copied over since, one at a time:
- `dd85a97` Start release posts with the game name (2026-10-24, copied
  by hand with "Classic Era" in place of "Forever"; see
  `docs/CLASSIC_DIFFERENCES.md`).
- `d3fefc3` Let Butler's rows grow to fit long notes (2026-10-28, only
  its safer row measure: `UI.RowHeight` counts each label by its width
  too and leaves room for a shown button; Classic's own row growing from
  its PR #20 stays).
- `dea75f5` Let the way there card's rows grow when a step wraps
  (2026-10-28, as it is).
- `4d590bb` One minimap button for every Blackthornes addon (2026-10-28,
  Forever PR #194, cherry-picked as it is; `UI/SharedMinimap.lua` and its test
  are the same in all five Classic repos).
- `e8b1d78` Shared minimap button shows the Blackthornes thorn B (2026-10-29,
  taken as it is: `UI/SharedMinimap.lua` at FILE_VERSION 2,
  `Media/Frame/MinimapBadge.tga` and `tools/make_minimap_art.py`, the same
  in all five Classic repos).
- `7811b27` Slim the shared minimap menu: names only, sized to fit (2026-10-29,
  taken as it is: `UI/SharedMinimap.lua` at FILE_VERSION 3 and its test, the
  same in all five Classic repos).
- `c288a7d` Time arrow flights by their real length (2026-10-29, as it is).
- `dcb596e` Show the way lays our own map marker on the class trainer
  (2026-10-29, as it is; `UI/SpotMarker.lua` is the same in Farmer, Butler,
  Tradeskills and Pets Classic).
- `ccabe0b` Settings moves to the last tab, bottom right (2026-10-29,
  Forever PR #189, as it is).
- `9d29494` Right-click menu in the house look (2026-10-29, Forever PR
  #190; Classic's "Don't Suggest This Craft" line became a menu row too).
- `7564279` One look across the five addons (2026-10-29, Forever PR #200):
  `UI/HouseKit.lua`, `UI/RowMenu.lua`, `UI/Notice.lua` and
  `UI/SharedChoices.lua` as they are (the same in all five Classic repos),
  the Bags window's hanging tabs and house chips, footers, hovers, Title
  Case buttons and the General page. Left out: Arrow Size (Butler Classic
  has none). The chips give up some room round their words when a
  language runs long, so they never run under Group By.
- `407f339` One Window steps aside for an open letter (2026-10-31): docked at
  the mailbox it moves beside the letter and back, and tells side panels
  when it docks, moves or undocks (`SharedWindow.Watch`, `DockedFrame`).
  `UI/SharedWindow.lua` is FILE_VERSION 5, the same in all five Classic
  repos. Butler's buy box (`UI/BuyMany.lua`) sits past the docked window at a vendor.
- `e85da58` Set Default under Window Position keeps pages in the one
  window (2026-11-02; its test sits beside Classic's vendor test).
- `448c647` A vendor, mailbox or bank that closes before the bag read keeps
  Butler shut, by visit number (2026-11-02), on top of Classic's own
  `merchantOpen` check from PR #54; both guards stay.
- `0d0c22d`, `cbc6c57` Empty slots always show in the Bags window and EMPTY
  SLOTS counts only the bags that take anything (2026-11-02). The Empty
  Slots tick box is gone; `bagEmptySlots` stays in the save, unread. The
  search box keeps Classic's Sort button room.
- `112ff29` Bank alt "Full Stacks Only:" (2026-11-02, `bankAltFullStacks`,
  off unless ticked).

- Fixes of 2026-11-05 to 11-07 (copied 2026-11-07): `f3155dd` One Window
  keeps its size when it docks or undocks while folded
  (`UI/SharedWindow.lua` FILE_VERSION 8, the same in all five Classic
  repos); `3d46e22` Swap When Full never destroys a quest item (with
  `Swap.IsQuestLoot` from `27546f4`, but not that commit's quest loot
  swap; Classic also reads `Bags.ReadQuest` again on the click);
  `f22dec5` the Bags window sits in HIGH so the split stack box shows over
  it; `06799f2` Full Stacks Only judges full and short stacks apart.

- Keep Across Characters (copied 2026-11-07): `ffd115a`, `75516f3`,
  `894d937`, `09ce1da`, cherry-picked as they are. In the right-click
  menu Classic's "Don't Suggest This Craft" row stays, with Keep Across
  Characters after Keep on This Character. Nothing changes until an item
  is added (`keepAcross`, `keepAcrossBank`, `keepAcrossMail`).

- `27546f4` Swap When Full offers the swap for quest loot (copied
  2026-11-07, by hand: Classic already had `Swap.IsQuestLoot` and the
  quest item check on the click). Quest loot comes first, against
  `Trash:Pick`, else the cheapest Wait item (`Swap.QUEST_FROM`);
  `tools/test_swapquest.lua` as it is.

- Clear Items (copied 2026-11-15): `f154f3b`, `9753fbd`. Clear Items
  shows on the jobs menu only once Tradeskills has `Butler:ClearHoldings`
  (Forever Tradeskills `16a6195`, not yet in Tradeskills Classic;
  `Sisters:CanClearHoldings`).
- Bags window (copied 2026-11-15): `1ff74f5` By Bag, `50e1245` the Bank
  tab remembers the bank, `17f9613` Alt + right-click a square for
  Butler's item menu. Classic's Sort stays on the tabs' row and the search
  box keeps its place (`PlaceSearch`); the hint sits at the foot beside
  the gold (`PlaceHint`).
- Why it waits, Sell Anyway, Craft Details and the auction price (copied
  2026-11-15): `a47ae72` (also on the Always Auction branch), `611e126`,
  `851e00f`, `40fa73a`. Classic keeps its marks and coin columns on the
  rows (`UI.SetMoney`) and its "Don't Suggest This Craft" row. The
  tooltip's grey line under the verdict is only for Craft Details; the
  Forever line that says why under a Mail verdict is not brought over.
- Mail to anyone and Mail Rules (copied 2026-11-15): `6b54eb1`, `f43deae`,
  `9acaf07`, `bedb895`, `be6f9c3`, `983b0e7`, cherry-picked in that order.
  Era names are one word, so `MailRules:TypeName` and
  `BankAlt:TypeKindTo` take a name as typed (no first and last check), the
  kind box shows "Name" and the mail box says "Type the character's
  name." The menu's mail page reads `Errands:MailNames()`.
- Mail helpers (copied 2026-11-15): `13f4c3f` the Pick button by the
  mail To box, `2ecadaf` what a mail holds on its inbox tooltip,
  `0d94ee7` Mail Running Out and `5819493` (Name Picker and Mail Contents
  start off). All three are off unless ticked. Mail Running Out asks
  `Everyone.Ours` (Classic's same realm and side test) where Forever asks
  `Everyone.SameSide`, and needs Tradeskills Classic to give the inbox
  fields on Holdings (Forever Tradeskills' `776effe`); without them it
  says nothing.
- Always Auction (copied 2026-11-15): `a47ae72` (the real auction
  price, and today's cheapest when it is higher, `Verdicts.AuctionPrice`;
  Classic's `SellsForMore` keeps its three arguments), `a1c2b6b` and
  `1b2346b` (the right-click menu's "Always Auction", `alwaysAuction`,
  nothing changes until an item is put on it). Classic's "Don't Suggest
  This Craft" row stays in the menu and its row count.
- `670e463` Windows remember where they were dragged, and Window Spots: Set
  Default (copied 2026-11-15). `UI/SharedWindow.lua` (FILE_VERSION 9),
  `UI/WhatsNew.lua` (FILE_VERSION 7) and `tools/test_sharedwindow.lua` are
  taken from the Classic copies so all five stay the same.
- `b6ba9c5` Mute All Sounds (copied 2026-11-15): `UI/SharedChoices.lua` as
  it is (the same in all five Classic repos); Classic's own Bags window
  sort sound and Butler's voice ask `ns.Muted()` too. No Arrow Size here.
- Fixes from the idea check of 2026-11-14 (copied 2026-11-15, cherry-picked;
  Classic's own CLAUDE.md notes kept and Forever's added by hand):
  `0a4760a` Show the way skips class trainers that don't teach your level
  (Classic's `CT.Spells` list kept; `Logic/ClassTraining.lua` is shared with
  Equipment Classic), `c36335e` no swap while two stacks can merge,
  `3ed0f0b` and `730a6d8` Full Stacks Only covers every Always mail and
  learned mail, `0b081fe` bank alt postage per mail, `339ca70` Levelling
  Enchanting only while a sale pays at most twice as much, `d986bfe`
  tradeable quest items follow the usual rules, `3ceeca8` sell soulbound
  gear the class can never wear (needs Equipment's `never`), `b23ca20` the
  mail line's reason on the tooltip.

- The idea check of 2026-11-21 (copied 2026-11-30, cherry-picked;
  Classic's own CLAUDE.md notes kept and Forever's added by hand):
  `2b1c3cd` and `1d48700` the keyring opens with Butler Bags on,
  `565644c` and `b9aae1f` Reset This Item, `72005a9` the Butler bar and
  `5f953cd` Buy on it, `0ac6765` marks on the game's bags, `881bac5`,
  `88d6e60` and `424f6bb` Butler Bags in a fight and its key binding,
  `58a391b` Store in Bank, `2b1b78f` "You have N" and what vendors pay,
  `69d34de` extra pet food to the bank alt (needs Pets Classic's Food to
  Keep). Classic keeps its own separate Settings rows.

- The catch-up of 2026-12-06 (cherry-picked; Classic's own CLAUDE.md notes
  kept): `48a9f72` gold goals scroll when tall (the window keeps its size
  on Classic, so only the scrolling came over), `16cc425`, `8761fa1`,
  `343c09c`, `ec7d96e`, `c013bfd` Butler Bags in a fight and Item Size,
  `7e23bf1`, `baac300`, `f402041`, `2685d42`, `02eb15f` judging fixes,
  `b7468ae` bag gold with coin icons, `fe79bc6` and `bb13996` Fill mail
  without Tradeskills (`Logic/MailFill.lua`), `4fec13d` mail rules stay on
  this realm and side (Classic's `Everyone.SameSide`), `a0e4281`,
  `72b9fd3`, `cf1492f`, `1a9687b` and `e6d24c7` Take from bank and the
  keep (no Restock yet, so only its own crafts and the keep),
  `be5110a` the Wait tag's words, `8dd956b`, `bac4167`, `4862cfa`
  (with Classic's own `Errands:CharacterEntries`), `b9b176e`, `6f70cc1`
  Auction Only If It Pays, `d1a93f8` Shift and Ctrl clicks on item rows,
  `07b84f8` a key for the window.
  Left out: `7398b52` (Classic keeps its size already), `4908290`
  (`Logic/ClassTraining.lua` stays the same as Equipment Classic's),
  `9cb5a62` (Forever's blank realm), `889e11a` (no open-reason rows here),
  `6548649` (Forever quest data), `da98782` and `b7573a9` (new looks wait
  for a mockup), the Tradeskills-only work (Upgrade Mail list and the
  rest), and the bigger features still to come one at a time: Quick
  Marks, per-character marks, the Quest Items group and kinds, Restock,
  search words and the Butler Bank tab.

- 2026-12-19: Veil fixes `1cf7fba` and `e43ae74` (the wheel part of
  `4cf11da` stays out); `4c66cf8` the one window stays shut after a close on
  leaving a vendor (Classic SharedWindow FILE_VERSION 11, with its test).
  Not taken: `d2d62e1`, since Classic has no switches or toggle chips and
  its house kit chips already measure their own label.
  Also taken the same day: `189af01` and `ca4d87e` (set pieces are never
  looked up with the game's set calls, the Mac crash; each set counts its
  own copy), `1426050` (a keep here below an alt rule, one Mail row a
  character), `9bbc554` (a list's Keep Here saves on the list it was typed
  for), `ab39460` (the trash can stacks only stacks with one verdict),
  `66c7f25` (Swap When Full asks the verdict again before it destroys),
  `d5f3791` and `dd47fb4` (item loads judge only those items; gold moves
  only the gold line), `b7f6838` (bank moves check the bank is shown, a
  mail split checks its slot), `414ef09` and `74408d6` (gold on its way
  kept by GUID, old notes let go at login, `Jobs:ForgetCharacter` for
  Tradeskills' Forget Character; its restock asks part is Forever only),
  `e994a81` (the notes), `90cc4f3` (a trainer's own level wins; the same
  `Logic/ClassTraining.lua` as Equipment Classic's) and `6ddb3eb` (Butler's
  own Key Bindings section; only the two keys Era has).
  Not taken: `1078dfa` (Classic Butler has no Settings Set Default), the
  SearchWords and Butler Bank parts of `dd47fb4`, `b7f6838` and their tests
  (Classic has neither), and `test_groupshares.lua`'s Send Level-Up
  Materials cases (that rule is Forever only; Classic's test uses the alt
  craft share instead).

- The 2026-12-26 idea check (2026-12-26, cherry-picked): `814d6fa` (Gold
  Goals skip Apprentice Riding for a paladin or warlock with the class
  mount), `3c33c3f` (Disenchant on Butler Bags' Disenchant heading),
  `dffdb1f` (Keep What I Buy Back, `learnBuybacks`, off to start; its
  Settings row added by hand on Classic's page), `6f6da56` (its Kinds,
  Right Now, Restock, Butler Bank and Everyone tab checks left out of the
  test), `7b30ca0`, `4f9c5d9`, `ceaa1e1`, `968312c` (its restock and
  bank Keep parts left out), `26f309d` (without the Boxes test), `28e42ba`
  and the font fix from `df8982a` (`UI/WhatsNew.lua` FILE_VERSION 8, the
  same in all five). Not taken, built on Forever-only parts: `2c159f0`,
  `bab2e85`, `94c13c9`, `dcaf357`, `1bc2818`, `2b5c8be`, `fa8b6d8`,
  `3b9ae78`, `ddb388f` (bank and bank alt by realm, bank toward Keep),
  `23a50c2` (kinds), `0e22afe` and `3580e18` (class training, which stays
  the same as Equipment Classic's), `ec00c13`, `a1f0556`, `dc81f42` (Mail
  Upgrades Within), `82d2b8e`, `c450933`, `cc60d2b`, `814c442` (Sell
  Common Gear Drops) and `4b8367f` (Forever's own windows).

Every catch-up reads `docs/CLASSIC_DIFFERENCES.md` first, and the PR that
brings Forever commits over updates the line above to the newest one it took.
- Shared travel and arrow files, the same in all five Classic repos
  (2026-12-06): `56ef6fa`, `9a4b4fa`, `c966260`, `b44f7eb`, `837b2c9`,
  `f5a2a54` and `47bd0bd` (Farmer's; the same files here): mage portals and teleports, Walk
  Around Danger, roads and paths (`Data/TravelPaths.lua`: six walked
  borders, all in zones Era shares), the trail, steadier steps, boats and the
  corpse run, with "Use Teleports:", "Walk Around Danger:", "Show Trail:"
  and "Corpse Run:" under Guide Me (on unless unticked, shared through
  `UI/SharedChoices.lua`). The card and arrow looks those commits came
  with (`671a4fc`, `c3f783e`, `9015c91`, `9e47da4`) were not taken: Era
  keeps its own card and dial, and only the words and the ghost tint came.
- `7bcffb2`, `8187fbe` and `131497c` the arrow put away for good: its close
  gem (or TomTom's arrow cleared) cancels what it tracked, and a newer
  Blackthornes arrow puts it away (2026-12-06, as they are).
- Shared fixes (2026-12-06, the same in all five): `b16792e` notes pushed
  out are reused (`UI/Notice.lua`; its HouseKit part has nothing to fix on
  Era); `07b3699` an addon drawer that takes the minimap button keeps it
  (`UI/SharedMinimap.lua` FILE_VERSION 4, `SharedMinimap.TakenAway`);
  `e408e2f` vendor pop-ups show over the one window (`UI/SharedWindow.lua`
  FILE_VERSION 10, `SharedWindow.STRATA`, `Strata`, the vendor's `below`).
  Not taken: `bd73884` (a launcher needs another library), `564cda0` and
  `d12dbff` (built on Forever's newer window, which Era's has not caught up to).
- The 2026-12-12 idea check (2026-12-13): `aeb6190` (the arrow puts itself
  away after you arrive), `f4730ec`, `3f78155`, `0a2094b` (Last Mailed
  keeps to this realm and side; `Everyone.SameSide` now matches Forever's,
  a character key's server standing in for a realm not given), `532806e`,
  `c4fd9fd`, the Skip a Spell menu on Train rows from `45d8d46` (its
  Settings list left out; `Logic/ClassTraining.lua` the same as
  Equipment's again), Farmer's middle-click line on the shared minimap
  button (`UI/SharedMinimap.lua` FILE_VERSION 5) and the travel file at
  FILE_VERSION 9 (Hearthstone spots). Not taken: `976de8f` (Forever's
  recipes), `c7ac209` (Forever's recipe rules), `ee8988f` and `a9f3606`
  (Restock, not here yet), `62b66ad` (Forever only), `a0efb59`, `1827833`
  and `97c5bbc` (Settings and bank windows Era doesn't have), `c1865ec`
  (built on a panel Era doesn't have) and `8cfa04e` (notes only).
- The 2027-01-02 idea check (2027-01-02): `3f6598f` and `382ff14` (crafts
  marked Disenchant go to the disenchanter, only as many as were marked),
  `83f231f` and `e09ee31` (the keep line says whether Butler keeps the copy
  in that bag slot; list keeps are counted; Keep For Now cases left out,
  Era has none), `a452e39` and `b2d9803` (Butler's tooltip line in teal,
  ported into `VerdictTip:AddLine`, since Forever's sits in BlockLines),
  `0e62034` (the craft tool test, with the Always bank list keeping what
  the craft queue needs; its commonDrops case left out) and the secure
  button placement check from `059c765`.
