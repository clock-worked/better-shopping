# Better Shopping

GTA VI single-player mod (runs through [VISE](https://github.com/letilav0/VISE)).

**Author:** clock-worked. ViceMods verification: `VM-SXF95N`

![Better Shopping](docs/images/thumbnail.jpg)

Buying every piece of clothing in GTA VI means opening the same racks again and again to see what you missed. **Better Shopping** shows it before you open anything: on the rack, on the map and on the store's card.

## What it does

#### On the racks
- A **checkmark** when you own everything on the rack
- A **number** when you own part of it, like 7/14
- With Jason and Lucia together, each has their own row with their own progress

#### On the map
- **One checkmark** on a store's icon when one of the two owns everything it sells
- **Two checkmarks** when both do
- Works for stores you have never visited

#### On the store's card
- Hover over a store to see **Jason's and Lucia's progress**, like 41/41 and 24/38
- A checkmark on the portrait of whoever is done

#### Your way (optional)
With [Mod Settings](https://github.com/clock-worked/mod-settings) installed, this mod gets a page in the pause menu:
- **Racks:** 3/13, 23%, 10 left, or only the checkmark
- **Store cards:** 24/36, 66%, 12 left, or off
- **Checkmarks on the map:** on or off

Without it, everything works as described above.

![The settings page](docs/images/settings.jpg)

It uses the game's own prompts, icons and cards, and updates when you buy something. Clothing, shoe and souvenir stores are covered. It never buys anything or changes your save.

## Requirements

- **GTA VI build 1.0.2.1** on PC. On another build the plugin does nothing.
- **[VISE](https://github.com/letilav0/VISE/releases/latest)**. Made and tested with 0.9.10.

> **Do not put this mod in the `mods` folder.** It runs through VISE.

## Good to know

- After loading, give it about half a minute to count everything.
- The map pauses mods. If you just bought something, play a few seconds before you open the map.
- Racks you own nothing from keep the game's normal prompt.
- Gun shops and the bargain stores are not covered yet.

## Install

1. Install [VISE](https://github.com/letilav0/VISE/releases/latest) (made and tested with 0.9.10) and start the game once to check that it works.
2. Close the game.
3. Extract the zip into the folder with your launcher's `.exe` (VODKA: the folder with `vodka.exe`; LMB: the `bin` folder). You should now have a `packages/better_shopping` folder there.
4. Start the game, wait about half a minute, and open the map.

**Optional:** install [Mod Settings](https://github.com/clock-worked/mod-settings) to change this mod's settings in the pause menu. The mod works without it.

**Update:** close the game, delete `packages/better_shopping`, then install as above.

**Uninstall:** close the game and delete `packages/better_shopping`.

### Not working?

Open `vise.log` in the game folder. It should have the line `better_shopping: loaded`. If not, check your VISE version and that `packages/better_shopping/vise.mod.json` exists.
