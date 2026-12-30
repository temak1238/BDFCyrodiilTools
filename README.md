# BDF Cyrodiil Tools

An Elder Scrolls Online addon by **@temak1238 (PC/EU)** with a collection of tools for Cyrodiil. Each tool has its own collapsible category in the settings and can be turned on or off separately.

*In memory of the guild "Bruma Defence Force".*

- **Cyrodiil Cleanup** clears out your Cyrodiil rewards with one key press.
- **Auto Sell Junk** sells everything marked as junk when you talk to a merchant.
- **Repair and Recharge** repairs your gear at merchants and recharges your weapons with soul gems.
- **Quick Keep Claim** claims a keep for your guild as soon as you interact with it.
- **Negate Alert** warns you when you are standing in an enemy Negate.
- **Scroll Quest Picker** discards Elder Scroll quests you do not want, so you can ask for another one.

<img src="images/overview.png" alt="Settings panel with one category per tool" width="500">

> **AI disclosure:** The code of this addon was written by an AI assistant (Claude by Anthropic) under the direction of @temak1238, who tests it in the game.

## Installation

1. Install [LibAddonMenu-2.0](https://www.esoui.com/downloads/info7-LibAddonMenu.html), version 43 or newer, which is required.
2. Download `BDFCyrodiilTools-<version>.zip` from the [latest release](https://github.com/temak1238/BDFCyrodiilTools/releases/latest). Do not use the "Source code" archives, they have a different folder layout.
3. Extract it into `Documents\Elder Scrolls Online\live\AddOns`, so that you get `AddOns\BDFCyrodiilTools\BDFCyrodiilTools.txt`.
4. Restart the game and enable **BDF Cyrodiil Tools** in the add-ons list.
5. Bind a key for Cyrodiil Cleanup under Controls > Keybindings > BDF Cyrodiil Tools.
6. Type `/bdf` and choose at least one guild for Quick Keep Claim. Nothing is claimed until you do.

Tamriel Trade Centre is optional and only needed for the price limit.

> **Upgrading from the standalone addons:** Disable or delete **Cyrodiil Cleanup** and **Quick Keep Claim** first, otherwise both versions react at the same time. Your key binding is kept, but the settings are not carried over.

> **Upgrading from Temaks Cyrodiil Tools (1.3.5 or older):** This is the same addon under a new name. Close the game and delete the old folder `AddOns\TemaksCyrodiilTools`, otherwise both versions react at the same time. Your key binding is kept. To keep your settings, rename `SavedVariables\TemaksCyrodiilTools.lua` to `BDFCyrodiilTools.lua` and change `TemaksCyrodiilTools_SV` in its first line to `BDFCyrodiilTools_SV`.

## Cyrodiil Cleanup

1. Finds the "Rewards for the Worthy!" mails and the monthly end-of-campaign mails ("For the Covenant!", "For the Dominion!", "For the Pact!").
2. Takes the attachments and gold, then deletes each mail once it is verifiably empty.
3. Opens the reward containers (including Veterancy Rewards for the Worthy), Veterancy Crafting Pouches, the Cyrodiil rucksacks (Battlemaster's, Bounty Hunter's, Gladiator's, Warmaster's) and the "Waxed ... Parcel" containers.
4. Marks the weapons, armor and jewelry from those containers as junk, and optionally the scribing scripts your character already knows.

Transmutation Geodes are never opened or marked. Gear and scripts that were already in your bag are left alone, and so are containers you have locked. Cyrodiil Cleanup itself never sells or destroys anything.

| Where you press the key | What happens |
|---|---|
| Mailbox or normal gameplay | Empties the reward mails, then opens the containers |
| Inventory | Only opens the containers, the mailbox is not touched |

Press the key again to stop.

<img src="images/cyrodiil-cleanup.png" alt="Settings of Cyrodiil Cleanup" width="500">

| Setting | Default |
|---|---|
| Enabled | on |
| Free inventory slots | 4 |
| Include end-of-campaign mails | on |
| Open Cyrodiil rucksacks and parcels | on |
| Mark gear as junk | on |
| Mark known scripts as junk | **off** |
| Keep valuable items (TTC) | on |
| Minimum TTC price to keep | 5000 |
| Keep uncollected set items | **off** |

> **Note:** By default, gear that is still missing from your set collection is marked as junk too. Selling it to a merchant adds it to the collection once it can no longer be bought back. Turn on "Keep uncollected set items" if you would rather keep the item itself.

> **Note:** Scripts are learned per character. "Mark known scripts as junk" only checks the character you are playing, so leave it off if you want to pass scripts on to your other characters.

## Auto Sell Junk

Sells all junk as soon as a merchant window opens and shows the number of items and the gold in chat.

| Setting | Default |
|---|---|
| Enabled | **off** |

> **Note:** This sells everything marked as junk, no matter what marked it, and without confirmation. Stolen items are not sold.

## Repair and Recharge

Repairs everything you wear and carry as soon as a merchant window opens. Recharges equipped weapons, including the backup bar, when their enchantment runs low. By default this waits until combat has ended.

| Setting | Default |
|---|---|
| Enabled | **off** |
| Repair at merchants | on |
| Recharge weapons | on |
| Also recharge in combat | off |
| Recharge at or below (%) | 10 |
| Use crown soul gems | off |

## Quick Keep Claim

Claims instantly when you open the claim dialog at a keep, without guild selection or a second confirmation. If the claim cooldown is still running, it waits and claims when the cooldown ends, as long as the dialog stays open. If a claim is not possible, the reason is shown on screen.

| Setting | Default |
|---|---|
| Enabled | on |
| Guild priority 1 to 5 | none |
| Claim keeps | on |
| Claim outposts | off |
| Claim resources | off |

The guild list is checked from top to bottom. Guilds that already own a keep, or in which you lack the claim permission, are skipped. If none of your guilds can claim, the normal dialog stays open.

> **Note:** There is no confirmation. Interacting with a claimable keep claims it right away.

## Negate Alert

Shows a colored screen border and a text while a Negate affects you: "ENEMY NEGATE" for a hostile one, "FRIENDLY NEGATE" for a friendly Absorption Field. If both overlap, the enemy one is shown.

| Enemy Negate | Friendly Negate |
|---|---|
| ![Pink screen border with the text ENEMY NEGATE](images/negate-enemy.jpg) | ![Green screen border with the text FRIENDLY NEGATE](images/negate-friendly.jpg) |

*Shown with "Use the game's effect colors" turned on, which is why the enemy border is pink here. The default is red.*

| Setting | Default |
|---|---|
| Enabled | on |
| Show friendly Negates | on |
| Colored screen border | on |
| Border width | 140 |
| Border strength (%) | 45 |
| Text on screen | on |
| Sound for enemy Negates | on |
| Use the game's effect colors | off |
| Enemy color / Friendly color | red / green |

"Use the game's effect colors" takes the enemy and friendly ground effect colors from the gameplay settings of the game. Use the two test buttons to see the result.

> **Note:** Addons cannot recolor the Negate itself or see where other players place one, so the alert appears once you are inside. Friendly Negate Magic and Suppression Field have no effect on allies and cannot be shown.

## Scroll Quest Picker

<img src="images/scroll-quest-picker.png" alt="Settings of Scroll Quest Picker with one scroll chosen" width="500">

The Grand Warlord of your alliance (for example Grand Warlord Dortene) hands out a random Elder Scroll quest. Choose the scrolls you want in the settings. If you accept a quest for a different scroll, it is abandoned right away and you can talk to the Grand Warlord again.

| Setting | Default |
|---|---|
| Enabled | on |
| Skip the dialog | on |
| Elder Scroll of Alma Ruma, Altadoon, Chim, Ghartok, Mnem, Ni-Mohk | none chosen |

"Skip the dialog" selects the answers for you, so talking to the Grand Warlord is enough to get a quest. Once you have a quest you want, the normal dialog is shown again.

Nothing is accepted or abandoned while no scroll is chosen. Quests shared by other players and quests that are already in your journal are never touched. You still talk to the Grand Warlord yourself for every attempt.

## Commands

| Command | Effect |
|---|---|
| `/bdf` or `/keepclaim` | Open the settings |
| `/cleanup` | Start or stop Cyrodiil Cleanup |
| `/cleanup menu` | Open the settings |
| `/cleanup keep` | Toggle keeping uncollected set items |
| `/cleanup name <container name>` | Recognize another container name |

Cleanup settings are saved per account, keep claim settings per account and server.

## Known limitations

- Elder Scroll quests are recognized by their English names, so Scroll Quest Picker only works with the English client.
- Mails and containers are recognized by their English names. On other client languages, use `/cleanup name` to add container names.
- Items without a TTC price are not considered valuable.
- Containers cannot be opened in combat or while swimming. The addon waits up to a minute and then cancels.
- To claim a keep you still have to be there and interact with it yourself, and all of the game's own claim rules apply. Another player may still be faster.
- If you use the Keep Claimer of the RdK Group Tool, turn one of the two off.

## Troubleshooting

The last cleanup run is logged in `SavedVariables\BDFCyrodiilTools.lua` under `log`. The game writes that file on `/reloadui` or logout. It also contains your account name, guild names and mail subjects, so remove those before posting it publicly.

## Credits

These addons were looked at for ideas and for how to use the game's API. No code was copied from them.

- RdK Group Tool by @s0rdrak: claiming keeps with a guild priority list, recharging weapons
- LuiExtended / LuiData by @dack_janiels and others: ability ids of the Negate variants (MIT License)
- PersonalAssistant: opening containers, selling junk, repairing and recharging
- Dolgubon's Lazy Writ Creator: handling reward mails, accepting and abandoning quests

The settings menu uses LibAddonMenu-2.0.

## License

Released under the [MIT License](LICENSE).

## Disclaimer

This Add-on is not created by, affiliated with or sponsored by ZeniMax Media Inc. or its affiliates. The Elder Scrolls® and related logos are registered trademarks or trademarks of ZeniMax Media Inc. in the United States and/or other countries. All rights reserved.
