# Mindful

*Puts your weapons away while you are mind controlled, then equips them again.*

A small addon for World of Warcraft: Wrath of the Lich King (3.3.5a).

[Features](#features) · [Installation](#installation) · [Usage](#usage) · [Limitations](#limitations) · [Development](#development)

When a boss or enemy player takes control of your character, your weapons go with you, straight into your own group. Mindful moves them into your bags the moment you lose control, asks for crowd control, and equips them again once you are yourself. There is nothing to set up.

## Features

- **Disarms you automatically.** Main hand, off hand and ranged weapons go into your bags. Shields, held off-hand items and relics stay on.
- **Calls for help.** Yells `I am mind controlled, crowd control me!` once per mind control.
- **Gives your weapons back.** It waits until you are alive and not casting, channeling or targeting a spell, and retries once a second if the server refuses the swap.
- **Remembers across reloads.** Removed weapons are saved per character, so a disconnect or `/reload` does not lose track of them.
- **Handles tight bag space.** Only ordinary bags are used, not quivers or soul bags. Hunters have their ranged weapon removed first. If your bags are full, you get a warning.
- **Detects many kinds of control.** It combines a list of spell IDs with the game's own "charmed" flag, so controls missing from the list can still be caught.

> [!NOTE]
> Mindful tries to equip each weapon at most 5 times, one second apart. If that fails (for example, you are stunned the whole time, or you sold it), it tells you to re-equip by hand.

## Installation

1. Download the source archive of the [latest release](https://github.com/pepetrov0/Mindful/releases/latest), extract it and rename the folder to `Mindful`.
2. Copy it into your client's `Interface/AddOns` directory, so that you have `Interface/AddOns/Mindful/Mindful.toc`.
3. Restart the game, and check that **Mindful** is enabled in the AddOns list on the character selection screen.

## Usage

Mindful works on its own. To see it in action without a mind control, run a simulation:

```
/mindful test        -- 5 seconds
/mindful test 10     -- 10 seconds
```

`/mindful` on its own prints the command help.

> [!WARNING]
> The test really removes your weapons and really yells, with a `[test]` prefix. Everyone nearby will see it.

## Limitations

- Vehicles and things you control yourself (your own Mind Control, hunter taming, Enslave Demon) and quest charms are not meant to trigger it.
- There are no in-game options. The yell and the chat messages are in English; to change the yell, edit `YELL` in [`Mindful.lua`](Mindful.lua).

## Development

The whole addon is in [`Mindful.lua`](Mindful.lua). The offline self-check fakes the game's item API, including server lag, so you can run it without the client:

```bash
lua5.1 test.lua
```

`test.lua` is not listed in the `.toc` file, so the game never loads it.
