# Monster AI for Gloomhaven Enhanced and Frosthaven Enhanced

An add-on cube for the mods [Gloomhaven Enhanced](https://steamcommunity.com/sharedfiles/filedetails/?id=2891465199) and [Frosthaven Enhanced](https://steamcommunity.com/sharedfiles/filedetails/?id=3307604810) on Tabletop Simulator. You play the characters, the cube plays the monsters: it works out the focus of each monster, moves the figure by the rules, names the targets and sets the conditions. The mods themselves stay unchanged, and the same cube works in both. It adds one button to their running interface, nothing of that is saved.

This is an unofficial fan project. You need Tabletop Simulator and one of the two mods. None of this is included here.

> **Status:** This is version 3.3. Versions up to 3.1 have been in use in the real game, in multiplayer as well, summons that act by themselves included. What is new since 3.2, above all the special actions of bosses, and most of the rules for Frosthaven have so far only been tried out in a simulation of the game. Reports about them are very welcome. If a figure behaves strangely, untick "Idle movement" or "Animations".

## What the cube does

- It reads the table: map tiles, doors, obstacles, traps, hazardous and difficult terrain, monsters, characters and summons.
- It finds focus, path, destination and targets by the rules and the FAQ of Gloomhaven (first edition) or Frosthaven. That includes ranged attacks, several targets, area attacks, line of sight, flying and jumping.
- With "Autoplay" on, it starts by itself as soon as a monster group is next in the initiative tracker of the mod, and goes on until the characters can react: it stops at every attack.
- It reads the open ability card of each monster and carries it out: move, attack, conditions, healing, shield, retaliate and elements.
- It takes care of Wound, Regenerate, Stun, Immobilize and Disarm, and removes conditions that expire at the end of a turn.
- It pushes and pulls: the figure slides to its new hex, and traps and hazardous terrain on the way take effect. If several hexes are equally good, you choose, or chance does.
- It carries out everything else that an ability card says besides move and attack: damage without an attack, heals that depend on the damage dealt, damage that a monster does to itself, a last strike when it dies, mind control, a change between normal and elite. For damage without an attack it asks whether a character loses a card instead, and enters the rest.
- If an attack has such an effect, the cube first waits until you have resolved the attack. The next click goes on.
- It carries out the special actions of nearly all bosses in both games: it opens doors, lays terrain and tokens, teleports, moves the characters and summons what belongs to it. The few exceptions are listed under [Limits](#limits).
- It springs the traps and hazardous terrain that a monster walks into: damage, healing and conditions come first, then the monster goes on and attacks, if it still can. Sprung traps leave the board, and Undo puts them back. A trap on which nothing is noted deals the trap damage of the scenario level. See [Traps with an effect of their own](#traps-with-an-effect-of-their-own).
- It lets monsters summon other monsters and lets oozes split. It picks the hex by the rules and has the mod set up the figure, with the summon marker and the right hit points. For bosses it knows number and rank for 2, 3 and 4 characters. A summoned monster acts from the next round on.
- It lays the traps that an ability card tells a monster to create: on the adjacent empty hex closest to an enemy, with the damage or the condition from the card. In Frosthaven it does the same with the obstacle and the water tile that some cards create, and whoever stands beside the new obstacle suffers the damage. Undo takes the pieces away again.
- It puts shield and retaliate from ability cards on the figures as markers. They stay until the end of the round, as the official FAQ has it. Attack bonuses are not shown, the cube remembers them and adds them up. If your table lacks the tokens for them, they stand beside the values of the figure, for example "+1" next to a shield.
- When a monster loots, the coins or loot tokens within its range leave the board. Treasure chests stay.
- It takes account of cards and items of the characters that change a monster's turn, for example Provoking Roar of the Brute. See [Cards that lie on the table](#cards-that-lie-on-the-table).
- In Frosthaven it also knows icy terrain (whoever walks onto it slides on), the conditions Bane, Brittle and Ward, monsters that are your allies, wild elements, and cards that let another monster act. Bless and Curse for your allies go into their own modifier deck.
- Allies that a scenario brings along are enemies of the monsters, just like the characters. So are the objects that you have to protect in Frosthaven. If the cube is wrong about a piece, right-click it and choose "Monsters attack this: yes/no".
- If you switch it on, the summons and companions of the characters act by themselves as well. See [Summons that act by themselves](#summons-that-act-by-themselves).
- Its green button is also at the bottom of the mod's own "Enemy Interface". So the cube can lie anywhere at the edge of the table.
- It can take back every monster turn of the current round, including the order of the modifier decks.
- It keeps the summon marker (S) of summoned monsters if your version of the mod is older than 1.3.11. Those versions lose it, and then the monster drops a coin. Monsters summoned by an ability card get the marker by themselves as soon as they stand next to the summoner.
- It replaces cardboard standees with the animated figures that come with Tabletop Simulator, if you want that. Miniatures that the mod already has in 3D stay as they are.

## What you still do yourselves

- Draw the modifier cards and deal the damage of attacks.
- Everything a character does in answer to an attack: shield, retaliate, armour and the like.
- Tell the cube the effect of a trap that you have built, if it does something else than the trap damage of the scenario level.
- Place monsters that the scenario text brings into play.
- Remove killed monsters.
- Apply the special rules of the scenario. The cube does not know them.
- Move a monster that a card lets you control. The cube tells you when it is that monster's turn and waits.
- Whatever a monster or a boss does to your cards and items: losing a card or getting one back, for example. The cube tells you. The turn of a character under mind control is yours as well.
- Carry out the few special actions that the cube does not know. It says so, and if they come in the middle of a turn, it waits for the green button and then goes on.
- Play the turns of your summons, unless you have switched on "Summons act by themselves".
- Play the turns of allies that the scenario brings along, then click their row in the tracker. "Autoplay" waits for that. If "Summons act by themselves" is on, the cube does it for those whose card says nothing but move and attack.

## Installation

Only the host needs the file.

1. Open [Monster-AI.json](Monster-AI.json) and click the download button ("Download raw file").
2. Move the file into this folder:
   - Windows: `Documents\My Games\Tabletop Simulator\Saves\Saved Objects`
   - Mac: `~/Library/Tabletop Simulator/Saves/Saved Objects`
   - Linux: `~/.local/share/Tabletop Simulator/Saves/Saved Objects`

   [Monster-AI.png](Monster-AI.png) is optional. In the same folder, it becomes the picture of the cube in the menu.
3. Load Gloomhaven Enhanced or Frosthaven Enhanced, then choose Monster-AI under Objects > Saved Objects.
4. Put the cube next to the board, or anywhere at the edge of the table, and lock it with <kbd>L</kbd>.

**Update:** Put the new cube beside the old one. It takes over the settings and starts as soon as you delete the old cube.

## How to play

1. Set up a scenario as usual. Press **Show grid** once and check in the chat and on the board what the cube recognises.
2. Play the round with the initiative tracker of the mod. After your turn, click your own row in the tracker as usual.
3. If a monster group is next, press the big green button. Every press moves one monster, so that you can draw modifier cards and deal damage in between. With "Autoplay" on, the monsters move by themselves and stop at every attack. The green button goes on then. You find it on the cube and in the "Enemy Interface" of the mod (menu at the top right). There it appears about ten seconds after the mod has loaded its pictures.
4. If the rules leave several equally good options, the cube asks you. Hexes and figures get a number on the map to click, other questions open a small window beside the Enemy Interface.

| Button | What it does |
| --- | --- |
| Green button | Next monster, or starts the next group by hand |
| Undo | Takes back the last monster's turn. Press again to go back further |
| Other hex | Uses the next one of several equally good hexes |
| New round | Marks all monster groups as open again |
| Show grid | Shows what the cube recognises as the board |
| Choose figures | Changes model, colour, size and direction of single figures, or brings the original back. You can also use a model of your own. Where the cube has a figure with moving limbs, you choose between that one and the original |
| Language | Switches between English and German |

You can also click a group in the list at the bottom of the panel to let it take its turn now. The key "Monster AI: Continue" can be set under Game Keys and does the same as the green button. A right-click on the cube offers "Straighten the figures", in case something has been knocked over, "Refresh the figures", which builds all figures anew, and "Health bar is stuck", see [below](#if-the-bar-above-a-monster-takes-no-clicks). "Enemy Interface button" switches that button off and on. A right-click on a monster with a summon marker offers "S marker on/off" in the versions of the mod for which the cube keeps the marker.

## Summons that act by themselves

This is a switch of its own, "Summons act by themselves", and it is off at the start. When it is on:

- A summon takes its turn right before its character, by the same rules as a monster: focus, path, targets, conditions and elements. Several summons of a character act in the order in which they came into play. A summon waits in the round in which it appears.
- With "Autoplay" on, it starts by itself as soon as its character is next in the tracker. Without it, the green button plays it.
- You draw the modifier card and enter the damage. The chat names the deck, and it reminds you if the target has Retaliate.
- The cube reads the values from the figure. It also knows the small print of single summons as far as it matters in their own turn, for example a heal at the end of the turn or a bonus from a banner nearby. What happens when a summon is attacked or killed stays with you.
- Have you enhanced a summon? Right-click its figure and choose "Enhancement: Move +1", "Attack +1" or "Range +1". That counts for every summon of this name until you choose "Enhancement: none".
- Summons also attack objects with hit points, such as an altar that you have to destroy. If they should leave one alone, right-click it and choose "Summons attack this: yes/no".
- In Frosthaven, a summon that finds no enemy may move towards its character. The cube asks you once for all summons of that character.

## Cards that lie on the table

Some cards of the characters change what a monster does in its own turn. The cube looks for them:

- **Cards in the active area.** They count while they lie face up on one of the spaces for active abilities of the player mat. A card in the play area does not count.
- **Cards with a marker on a monster.** They need the class marker of the character on the monster, and the card face up on the player mat. If several cards could have put the marker there, the cube asks once for each monster.
- **Items** that change focus, conditions, push or pull count while they lie face up on the player mat.
- **Items with an effect until the end of the round** (Frosthaven) count from the moment you turn them sideways or face down. The chat tells what that means for the monsters.

In Frosthaven, some cards also work while a monster is on its way: they hurt it as it comes close, set off a trap or build a new one. If a character may act as soon as a monster stops next to them, the monster waits. For an item, the cube asks first whether you want to use it. The green button goes on.

If both halves of a card could stay on the table, the cube asks whether the effect applies. A "No" counts as long as the card lies there, a "Yes" for the round. If a marker only makes sense together with such a card and none lies open, the chat tells you.

## Traps with an effect of their own

The mods note an effect only on traps that they place themselves. For traps that you build, the cube adds entries to the context menu: right-click the trap and choose from the lines that begin with "Trap:". You can add and remove damage, enter the trap damage of the scenario level, switch conditions on and off, and clear everything. In Frosthaven you can add and remove healing in the same way, and Regenerate is among the conditions. The menu stays open, and the chat tells what the trap does now. If something is noted on a trap, exactly that happens. If nothing is noted, it deals the trap damage of the scenario level.

## If the bar above a monster takes no clicks

In Tabletop Simulator 2.0 the bar above a figure (hit points, conditions) seems to take no clicks while the figure stands at a slant, that is, turned to anything but a multiple of 90 degrees. Saved games point to that: a stuck figure stood at 120 degrees, and its bar worked again as soon as it stood straight. Older versions of the cube turned the whole figure towards its target.

Since version 2.5 every figure that the cube moves stands straight. Figures with moving limbs turn their body on the base instead, figures in one piece turn in quarter steps. If a figure with moving limbs has been turned to a slant, the cube straightens it after a moment, and the body keeps looking the same way.

At our table the bars have worked reliably since then. In case one is stuck at yours, the older remedies are still there: lift the monster, put it back on the same hex and enter the damage. The cube notices that and uses the next remedy from then on. "Health bar is stuck" in the context menu of the cube does the same at once. The remedies are:

1. The game sets every figure down once more after its turn.
2. The monsters are carried to their hexes instead of walking.
3. In addition, every monster gets a new body after its turn.

If none of them helps, the monsters walk again, and the context menu of every monster offers "Hit points -1" and "+1". The keys "Remove Health" and "Add Health" of the mods, which you can set under Game Keys, work at any time.

## Settings

| Setting | At the start | Meaning |
| --- | --- | --- |
| Autoplay | off | On: a group starts as soon as everyone before it is marked red in the initiative tracker, and the monsters move one after the other until one of them attacks. Off: one monster for every press of the green button |
| Summons act by themselves | off | On: summons and companions of the characters move and attack without you, right before their character. Off: you play them yourselves |
| AI sets conditions and healing | on | Off: the cube only announces them |
| Chance decides between equal options | off | On: the cube draws lots instead of asking you |
| Animated 3D figures | on | Off: the original figures come back |
| Replace cardboard standees only | off | On: whatever already has a 3D miniature in the mod keeps it, above all the characters. Off: figures with moving limbs replace these miniatures as well, if the cube has some for them |
| Animations | on | Figures walk, strike, flinch and collapse. Off: they are only carried |
| Idle movement | on | Figures with moving limbs breathe and look around while nothing happens. Off: they stand still until they act |

## Versions

- **3.3** (1 January 2027): The rules are the same as in 3.2, so there is no need to update. Nine figures of our own table have been revised. Like all figures, they are not part of this repository. Figures can move in two more ways: bolts shoot straight out of holes, and a body can beat like a heart.
- **3.2** (1 January 2027): The cube carries out nearly everything that it used to announce only. Pushed and pulled figures move by themselves, and traps on their way take effect. Damage without an attack is entered after a question whether somebody loses a card instead. Heals that depend on the damage dealt, monsters that hurt themselves or strike once more when they die, and mind control are played. If an attack has such an effect, the cube waits until you have resolved the attack and goes on with the next click. New: the special actions of all bosses of Gloomhaven and nearly all of Frosthaven, see [Limits](#limits). Fixed: the last strike of a dying monster hits enemies only, a boss that covers three hexes is found on the map, and a long text on one card of Frosthaven no longer aborts the turn.
- **3.1** (1 January 2027): Fixed: with "Replace cardboard standees only" switched off, the characters turned into stock figures of Tabletop Simulator. Now they get figures with moving limbs if the cube has some for them, and otherwise they keep the miniature of the mod. The switch is off at the start. When it is on, everything that already has a 3D miniature in the mod keeps it. A stock figure that somebody had chosen by hand with an older cube no longer counts where the cube has a figure with moving limbs. New: traps in Frosthaven can heal and give Regenerate. Many figures of our own table have a new form; like all figures, they are not part of this repository.
- **3.0** (31 December 2026): Summons and companions of the characters can take their turns by themselves, with a switch of its own that is off at the start. Allies of a scenario do so as well if their card says nothing but move and attack. "Choose figures" and the exchange of figures now also reach the figures that a scenario brings along. Our own table has new ones for them; like all figures, they are not part of this repository.
- **2.9** (31 December 2026): Monsters attack the allies that a scenario brings along, in both mods, and the objects that you have to protect in Frosthaven. The cube knows 20 more cards, 8 more items and 3 more summons that change a monster's turn, nearly all of them from Frosthaven. Bless and Curse for allied monsters go into the right deck. Fixed: in Frosthaven, monsters ignored allies whose figure is that of a monster.
- **2.8** (31 December 2026): Figures can move in three more ways: wheels turn while something drives, propellers keep spinning, and legs stretch out in a jump. The rules and the controls are the same as in 2.7. Our own table now has a figure for every monster, hero and helper of both mods; like all figures, they are not part of this repository.
- **2.7** (31 December 2026): The cube works exactly like 2.6, so there is no need to update. This version belongs to another set of figures for our own table: the bosses that only live in Frosthaven. Like all figures, they are not part of this repository.
- **2.6** (30 December 2026): The cube works exactly like 2.5, so there is no need to update. This version belongs to a new set of figures for our own table, the ordinary monsters that only live in Frosthaven. Like all figures, they are not part of this repository.
- **2.5** (30 December 2026): Every figure stands straight after its turn, because in Tabletop Simulator 2.0 the bar above a slanted figure seems to take no clicks. Figures with moving limbs turn their body on the base instead. Monsters lay the traps that their ability cards create, and in Frosthaven obstacles and water as well. In Gloomhaven, a separate line on an ability card (such as the trap of the Archers) now also counts when the attack before it does not happen. Players who join late see the limbs of all figures in the right place.
- **2.4** (30 December 2026): The cube works exactly like 2.3, so there is no need to update. This version belongs to a new set of figures for our own table, the character classes of Frosthaven. Like all figures, they are not part of this repository.
- **2.3** (30 December 2026): The rules are the same as in 2.2. The cube can now also replace miniatures that the mod delivers as sealed files, such as those of the six starting classes, with figures that move, on a base in the colour of the class. "Choose figures" brings the original back. Heavy figures swing their arms differently, and a figure may have more than two arms. The figures themselves were made for our own table and are not part of this repository, so without them nothing changes on the table.
- **2.2** (30 December 2026): One switch, "Autoplay", replaces "Start monsters automatically" and "Pause after each monster". It is off at the start, also after an update. Monsters summon monsters and oozes split without your help. The effect of traps you build can be set with a right-click. Attack bonuses are no longer shown above the figures. The fix of 2.1 for bars that take no clicks was not enough, so there are several remedies now, and the cube finds out which one helps.
- **2.1** (30 December 2026): In Tabletop Simulator 2.0 the bar above a monster (hit points, conditions) could stop taking clicks after the cube had moved the figure. Now the game itself sets every figure down once more after its turn. New: monsters take coins and loot tokens off the board when they loot, traps without a noted effect deal the trap damage of the scenario level, and shield, retaliate and attack bonuses are shown on the figure even without the extra tokens of the mod.
- **2.0** (27 December 2026): Traps and hazardous terrain take effect as soon as a monster enters them, before its attack. The cube deals their damage, sets their conditions and takes sprung traps off the board. Cards and items of the characters that change a monster's turn are taken into account. Long values in the header of the mod, such as "3+X", stay on one line. Support for new bases under the animated twins of the mod's miniatures, whose files are not part of this repository.
- **1.9** (27 December 2026): The green button is also in the "Enemy Interface" of both mods, and questions that cannot be answered on the map open a small window there. The cube can lie out of the way.
- **1.8** (27 December 2026): Works in Frosthaven Enhanced, too: map tiles, terrain, doors, ability cards, elements, new conditions and allied monsters. Checked with a saved game of Gloomhaven Enhanced 1.3.13. Figures with moving limbs can hang in the air if the monster flies.
- **1.7** (27 December 2026): The same cube again with a new number, for the second half of that set of figures (bosses and summons).
- **1.6** (27 December 2026): The same cube as 1.5 with a new number. It goes with a new set of figures for our own table, which is not part of this repository.
- **1.5** (26 December 2026): The cube keeps the summon marker (S) of summoned monsters in versions of the mod before 1.3.11, which lose it when a game is saved. Newly summoned monsters get it by themselves. Fixed: a summoned monster that had been exchanged for a 3D figure could drop a coin in spite of its marker, and a new monster could act in its first round if the game had given it the ID of a defeated one.
- **1.4** (26 December 2026): Figures with moving limbs no longer stand like statues: they breathe, shift their weight and look around, winged ones beat their wings a little. A new switch, "Idle movement", turns that off. Support for bright bases that show the colour of the mod: white for normal monsters, yellow for elites, red for bosses. Wings and spinning parts no longer flutter during attacks in long sessions.
- **1.3** (26 December 2026): Better poses for figures with moving limbs. Long weapons break when their owner is disarmed, fallen weapons lie flat, and hands rest on the ground instead of going through it. The rules of the monsters are the same as before.
- **1.2** (26 December 2026): Missiles of ranged attacks no longer knock figures over. A defeated figure is gone at once, so nothing pushes its coin away.
- **1.1**: Support for animated twins of the mod's own miniatures and for figures that walk when you drag them. The files of such figures are not part of this repository.
- **1.0** (25 December 2026): First public version.

## Limits

- The cube knows the monsters of Gloomhaven (first edition), Forgotten Circles and Frosthaven, but not those of Jaws of the Lion.
- It was built with Gloomhaven Enhanced 1.3.6, Frosthaven Enhanced 2.5.3 and Tabletop Simulator 2.0, and tried out with a saved game of Gloomhaven Enhanced 1.3.13. Later versions of the mods may change things it relies on.
- Animated figures: only monsters that also live in Gloomhaven are exchanged in Frosthaven Enhanced. All others keep their standees.
- The list of cards and items that change a monster's turn was put together from the data of Gloomhaven Secretariat. It may have gaps, above all for Frosthaven.
- Some actions stay with you, because they belong to a single scenario and need much more than a monster turn: in Frosthaven parts of scenarios 34, 83 and 109 and of one solo scenario. The last boss of Forgotten Circles, who plays two cards of its own in every round, is not supported either.
- Undo takes back everything a boss has done, except that a door it has opened stays open.
- Pieces that it does not know are reported in the chat and ignored.
- The stuck bar cannot be reproduced in the simulation. If it still happens, please report it, best with a saved game: the cube notes there which remedies it has tried and what the game says about the figure.

## Spoilers

This page contains none. The source code and Monster-AI.json do: they name monsters, bosses, summons, locked classes and their cards, and items of both games.

## Building it yourself

```
python3 tools/build.py
```

This writes Monster-AI.json from the files in `src` and `tools`. It needs Python 3.8 or newer and nothing else.

- `src` holds the script of the cube. Most comments are in German.
- `src/texts.lua` holds all texts. Its first lines explain how to add a language.
- `tools/panel_xml.py` draws the control panel.
- `src/frost.lua` holds what is different in Frosthaven Enhanced.
- `src/modbar.lua` puts the button into the interface of the mod.
- `src/special.lua` carries out special actions of bosses and everything that follows an attack, with the actions themselves in `src/data_boss.lua`.
- `src/traps.lua` springs traps and picks up loot, `src/laid.lua` knows the cards and items of the characters, `src/spawn.lua` lets monsters summon, `src/escort.lua` knows the allies and objects of a scenario, `src/crew.lua` plays the summons, `src/cure.lua` holds the remedies for stuck bars.
- `tools/gen_decks.py` creates `src/data_decks.lua` from a copy of Gloomhaven Secretariat, `tools/gen_fh.py` does the same for Frosthaven with `src/data_frost.lua`. The second one also needs data from a saved game of the mod, which are not included.

The tests are not included because they run on scripts of the mod.

## Credits and licence

- The code is free software under the [GNU Affero General Public License](LICENSE), version 3 or later. If you pass it on, changed or not, do so under the same licence and with the source code.
- The data of the monster ability cards comes from [Gloomhaven Secretariat](https://github.com/Lurkars/gloomhavensecretariat) by Lurkars and contributors (AGPL-3.0-or-later). It was converted in December 2026 and corrected in a few places, see `tools/gen_decks.py` and `tools/gen_fh.py`.
- The control panel shows the font, frames and icons of Gloomhaven Enhanced. They are loaded from the addresses of the mod and are not part of this repository.
- Gloomhaven, Frosthaven, their names and their contents belong to Cephalofair Games. The licence above does not cover them. This project is not affiliated with or endorsed by Cephalofair Games, the authors of the mods or the makers of Tabletop Simulator.
