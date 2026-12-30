# Changelog

## 1.4.0

- **Renamed from "Temaks Cyrodiil Tools" to "BDF Cyrodiil Tools"**, in memory of the guild "Bruma Defence Force". Delete the old folder `TemaksCyrodiilTools` when updating, see the README for keeping your settings. The settings now open with `/bdf`, `/tct` still works.
- **New: Scroll Quest Picker** abandons Elder Scroll quests you do not want right after you accept them, so you can ask the Grand Warlord again. Choose the scrolls you want in the settings, nothing is accepted or abandoned until you do. The dialog can be skipped.

## 1.3.5

- New option for Cyrodiil Cleanup: "Mark known scripts as junk" marks scribing scripts your current character already knows (off by default)

## 1.3.4

- Cyrodiil Cleanup now also opens "Veterancy Rewards for the Worthy" and "Veterancy Crafting Pouch"

## 1.3.3

- Repair and Recharge now waits until combat has ended before it recharges weapons. The old behavior is available as an option.
- Requires LibAddonMenu-2.0 version 43 or newer
- Uses event filters everywhere, so the addon does less work in the background
- Added an AI disclosure and credits to the README and the ZeniMax notice to the manifest

## 1.3.2

- **New: Negate Alert** shows a fading screen border, a text and a sound when you are standing in an enemy Negate, and a friendly variant for Absorption Field
- Border width, border strength and colors can be adjusted, optionally using the effect colors from the gameplay settings of the game

## 1.2.2

- **New: Auto Sell Junk** sells everything marked as junk at merchants (off by default)
- **New: Repair and Recharge** repairs gear at merchants and recharges weapons with soul gems (off by default)
- Fixed: turning Cyrodiil Cleanup off in the settings now also stops a run that is in progress
- The note about uncollected set items now explains that selling them to a merchant adds them to the collection

## 1.0.0

First public release. Combines two formerly separate addons:

- **Cyrodiil Cleanup:** empties reward mails, opens the containers and marks the gear as junk
- **Quick Keep Claim:** claims a keep instantly, with a guild priority list

Both tools have their own collapsible settings category and can be turned on or off separately.
