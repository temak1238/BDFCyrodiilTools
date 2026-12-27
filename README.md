# Temaks Cyrodiil Tools

An Elder Scrolls Online addon by **temak1238** with two tools for Cyrodiil. Each tool has its own collapsible category in the settings and can be turned on or off separately.

- **Cyrodiil Cleanup** clears out your Cyrodiil rewards with one key press.
- **Quick Keep Claim** claims a keep for your guild as soon as you interact with it.

## Installation

1. Install [LibAddonMenu-2.0](https://www.esoui.com/downloads/info7-LibAddonMenu.html), which is required.
2. Download `TemaksCyrodiilTools-<version>.zip` from the [latest release](https://github.com/temak1238/TemaksCyrodiilTools/releases/latest). Do not use the "Source code" archives, they have a different folder layout.
3. Extract it into `Documents\Elder Scrolls Online\live\AddOns`, so that you get `AddOns\TemaksCyrodiilTools\TemaksCyrodiilTools.txt`.
4. Restart the game and enable **Temaks Cyrodiil Tools** in the add-ons list.
5. Bind a key for Cyrodiil Cleanup under Controls > Keybindings > Temaks Cyrodiil Tools.
6. Type `/tct` and choose at least one guild for Quick Keep Claim. Nothing is claimed until you do.

Tamriel Trade Centre is optional and only needed for the price limit.

> **Upgrading from the standalone addons:** Disable or delete **Cyrodiil Cleanup** and **Quick Keep Claim** first, otherwise both versions react at the same time. Your key binding is kept, but the settings are not carried over.

## Cyrodiil Cleanup

1. Finds the "Rewards for the Worthy!" mails and the monthly end-of-campaign mails ("For the Covenant!", "For the Dominion!", "For the Pact!").
2. Takes the attachments and gold, then deletes each mail once it is verifiably empty.
3. Opens the reward containers, the Cyrodiil rucksacks (Battlemaster's, Bounty Hunter's, Gladiator's, Warmaster's) and the "Waxed ... Parcel" containers.
4. Marks the weapons, armor and jewelry from those containers as junk.

Transmutation Geodes are never opened or marked. Gear that was already in your bag is left alone, and so are containers you have locked. The addon never sells or destroys anything.

| Where you press the key | What happens |
|---|---|
| Mailbox or normal gameplay | Empties the reward mails, then opens the containers |
| Inventory | Only opens the containers, the mailbox is not touched |

Press the key again to stop.

| Setting | Default |
|---|---|
| Enabled | on |
| Free inventory slots | 4 |
| Include end-of-campaign mails | on |
| Open Cyrodiil rucksacks and parcels | on |
| Mark gear as junk | on |
| Keep valuable items (TTC) | on |
| Minimum TTC price to keep | 5000 |
| Keep uncollected set items | **off** |

> **Note:** By default, gear that is still missing from your set collection is marked as junk too. Turn on "Keep uncollected set items" if you want to keep it, especially if another addon sells your junk automatically.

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

## Commands

| Command | Effect |
|---|---|
| `/tct` or `/keepclaim` | Open the settings |
| `/cleanup` | Start or stop Cyrodiil Cleanup |
| `/cleanup menu` | Open the settings |
| `/cleanup keep` | Toggle keeping uncollected set items |
| `/cleanup name <container name>` | Recognize another container name |

Cleanup settings are saved per account, keep claim settings per account and server.

## Known limitations

- Mails and containers are recognized by their English names. On other client languages, use `/cleanup name` to add container names.
- Items without a TTC price are not considered valuable.
- Containers cannot be opened in combat or while swimming. The addon waits up to a minute and then cancels.
- To claim a keep you still have to be there and interact with it yourself, and all of the game's own claim rules apply. Another player may still be faster.
- If you use the Keep Claimer of the RdK Group Tool, turn one of the two off.

## Troubleshooting

The last cleanup run is logged in `SavedVariables\TemaksCyrodiilTools.lua` under `log`. The game writes that file on `/reloadui` or logout. It also contains your account name, guild names and mail subjects, so remove those before posting it publicly.

## License

Released under the [MIT License](LICENSE).

## Disclaimer

This Add-on is not created by, affiliated with or sponsored by ZeniMax Media Inc. or its affiliates. The Elder Scrolls® and related logos are registered trademarks or trademarks of ZeniMax Media Inc. in the United States and/or other countries. All rights reserved.
