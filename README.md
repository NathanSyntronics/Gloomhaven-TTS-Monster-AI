# Monster AI for Gloomhaven Enhanced

An add-on cube for the mod [Gloomhaven Enhanced](https://steamcommunity.com/sharedfiles/filedetails/?id=2891465199) on Tabletop Simulator. You play the characters, the cube plays the monsters: it works out the focus of each monster, moves the figure by the rules, names the targets and sets the conditions. The mod itself stays unchanged.

This is an unofficial fan project. You need Tabletop Simulator and the mod, neither is included here.

> **Status:** This is version 1.7. Version 1.3 has been in use in the game, the changes since then have so far only been tried out in a simulation of the game. If a figure behaves strangely, untick "Idle movement" or "Animations".

## What the cube does

- It reads the table: map tiles, doors, obstacles, traps, hazardous and difficult terrain, monsters, characters and summons.
- It finds focus, path, destination and targets by the rules of the first edition and its FAQ. That includes ranged attacks, several targets, area attacks, line of sight, flying and jumping.
- It starts by itself as soon as a monster group is next in the initiative tracker of the mod.
- It reads the open ability card of each monster and carries it out: move, attack, conditions, healing, shield, retaliate and elements.
- It takes care of Wound, Regenerate, Stun, Immobilize and Disarm, and removes conditions that expire at the end of a turn.
- It can take back every monster turn of the current round, including the order of the modifier decks.
- It keeps the summon marker (S) of summoned monsters if your version of the mod is older than 1.3.11. Those versions lose it, and then the monster drops a coin. Monsters summoned by an ability card get the marker by themselves as soon as they stand next to the summoner.
- It replaces cardboard standees with the animated figures that come with Tabletop Simulator, if you want that.

## What you still do yourselves

- Draw the modifier cards and deal the damage of attacks, traps and hazardous terrain.
- Move figures that are pushed or pulled, and place traps and summoned monsters. The cube marks the right hexes.
- Remove killed monsters.
- Carry out some special actions of bosses. The cube tells you which ones.

## Installation

Only the host needs the file.

1. Open [Monster-AI.json](Monster-AI.json) and click the download button ("Download raw file").
2. Move the file into this folder:
   - Windows: `Documents\My Games\Tabletop Simulator\Saves\Saved Objects`
   - Mac: `~/Library/Tabletop Simulator/Saves/Saved Objects`
   - Linux: `~/.local/share/Tabletop Simulator/Saves/Saved Objects`

   [Monster-AI.png](Monster-AI.png) is optional. In the same folder, it becomes the picture of the cube in the menu.
3. Load Gloomhaven Enhanced, then choose Monster-AI under Objects > Saved Objects.
4. Put the cube next to the board and lock it with <kbd>L</kbd>.

**Update:** Put the new cube beside the old one. It takes over the settings and starts as soon as you delete the old cube.

## How to play

1. Set up a scenario as usual. Press **Show grid** once and check in the chat and on the board what the cube recognises.
2. Play the round with the initiative tracker of the mod. After your turn, click your own row in the tracker as usual.
3. If a monster group is next, it starts by itself. After each monster the cube waits, so that you can draw modifier cards and deal damage. The big green button continues with the next monster.
4. If the rules leave several equally good options, the cube asks you.

| Button | What it does |
| --- | --- |
| Green button | Next monster, or starts the next group by hand |
| Undo | Takes back the last monster's turn. Press again to go back further |
| Other hex | Uses the next one of several equally good hexes |
| New round | Marks all monster groups as open again |
| Show grid | Shows what the cube recognises as the board |
| Choose figures | Changes model, colour, size and direction of single figures, or brings the original back. You can also use a model of your own |
| Language | Switches between English and German |

You can also click a group under "Monsters this round" to let it take its turn now. The key "Monster AI: Continue" can be set under Game Keys and does the same as the green button. A right-click on the cube offers "Straighten the figures", in case something has been knocked over. A right-click on a monster with a summon marker offers "S marker on/off" in the versions of the mod for which the cube keeps the marker.

## Settings

| Setting | At the start | Meaning |
| --- | --- | --- |
| Start monsters automatically | on | A group starts as soon as everyone before it is marked red in the initiative tracker |
| Pause after each monster | on | The cube waits for the green button after every monster. Off: the whole group moves in one go |
| AI sets conditions and healing | on | Off: the cube only announces them |
| Chance decides between equal options | off | On: the cube draws lots instead of asking you |
| Animated 3D figures | on | Off: the original figures come back |
| Replace cardboard standees only | on | Characters keep the miniatures of the mod |
| Animations | on | Figures walk, strike, flinch and collapse. Off: they are only carried |
| Idle movement | on | Figures with moving limbs breathe and look around while nothing happens. Off: they stand still until they act |

## Versions

- **1.7** (27 December 2026): The same cube again with a new number, for the second half of that set of figures (bosses and summons).
- **1.6** (27 December 2026): The same cube as 1.5 with a new number. It goes with a new set of figures for our own table, which is not part of this repository.
- **1.5** (26 December 2026): The cube keeps the summon marker (S) of summoned monsters in versions of the mod before 1.3.11, which lose it when a game is saved. Newly summoned monsters get it by themselves. Fixed: a summoned monster that had been exchanged for a 3D figure could drop a coin in spite of its marker, and a new monster could act in its first round if the game had given it the ID of a defeated one.
- **1.4** (26 December 2026): Figures with moving limbs no longer stand like statues: they breathe, shift their weight and look around, winged ones beat their wings a little. A new switch, "Idle movement", turns that off. Support for bright bases that show the colour of the mod: white for normal monsters, yellow for elites, red for bosses. Wings and spinning parts no longer flutter during attacks in long sessions.
- **1.3** (26 December 2026): Better poses for figures with moving limbs. Long weapons break when their owner is disarmed, fallen weapons lie flat, and hands rest on the ground instead of going through it. The rules of the monsters are the same as before.
- **1.2** (26 December 2026): Missiles of ranged attacks no longer knock figures over. A defeated figure is gone at once, so nothing pushes its coin away.
- **1.1**: Support for animated twins of the mod's own miniatures and for figures that walk when you drag them. The files of such figures are not part of this repository.
- **1.0** (25 December 2026): First public version.

## Limits

- The cube knows the monsters of Gloomhaven (first edition) and Forgotten Circles, but not those of Jaws of the Lion or Frosthaven.
- It does not work with the mod Frosthaven Enhanced yet: it does not know the map tiles and ability cards there.
- It was built with version 1.3.6 of Gloomhaven Enhanced and Tabletop Simulator 2.0. It has not been tested with later versions of the mod, such as 1.3.13.
- Pieces that it does not know are reported in the chat and ignored.

## Spoilers

This page contains none. The source code and Monster-AI.json do: they name monsters, bosses, summons and locked classes.

## Building it yourself

```
python3 tools/build.py
```

This writes Monster-AI.json from the files in `src` and `tools`. It needs Python 3.8 or newer and nothing else.

- `src` holds the script of the cube. Most comments are in German.
- `src/texts.lua` holds all texts. Its first lines explain how to add a language.
- `tools/panel_xml.py` draws the control panel.
- `tools/gen_decks.py` creates `src/data_decks.lua` from a copy of Gloomhaven Secretariat.

The tests are not included because they run on scripts of the mod.

## Credits and licence

- The code is free software under the [GNU Affero General Public License](LICENSE), version 3 or later. If you pass it on, changed or not, do so under the same licence and with the source code.
- The data of the monster ability cards comes from [Gloomhaven Secretariat](https://github.com/Lurkars/gloomhavensecretariat) by Lurkars and contributors (AGPL-3.0-or-later). It was converted in December 2026 and corrected in a few places, see `tools/gen_decks.py`.
- The control panel shows the font, frames and icons of Gloomhaven Enhanced. They are loaded from the addresses of the mod and are not part of this repository.
- Gloomhaven, its names and its contents belong to Cephalofair Games. The licence above does not cover them. This project is not affiliated with or endorsed by Cephalofair Games, the authors of the mod or the makers of Tabletop Simulator.
