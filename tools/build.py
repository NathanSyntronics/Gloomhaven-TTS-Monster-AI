"""Builds Monster-AI.json, the saved object for Tabletop Simulator.

    python3 tools/build.py

Needs Python 3.8 or newer and nothing else. The cube consists of one script (all modules of src/ in a
single file), the control panel (panel_xml.py) and a list of pictures. The pictures belong to the mod:
panel_assets.json only holds their names and addresses."""
import json, os, re, subprocess, sys
import xml.etree.ElementTree as ET
sys.dont_write_bytecode = True
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, 'tools'))
import panel_xml

VERSION = '3.2'

HEAD = '''-- ============================================================================
-- MONSTER AI for "Gloomhaven Enhanced" and "Frosthaven Enhanced" on Tabletop Simulator (version ''' + VERSION + ''')
--
-- Source code, manual and licence:
--   https://github.com/NathanSyntronics/Gloomhaven-TTS-Monster-AI
--
-- An extra object: put it on the table, the mod itself stays unchanged.
-- Determines focus, path, destination and targets by the rules of Gloomhaven
-- (first edition and FAQ) and Frosthaven, moves the figures and sets conditions. Modifier
-- cards and the damage of attacks stay with the players. English and German, see "TEXTS".
--
-- Free software under the GNU Affero General Public License, version 3 or later
-- (SPDX: AGPL-3.0-or-later), without any warranty. Whoever passes this script on, changed
-- or not, has to do so under the same licence. The ability card data comes from Gloomhaven
-- Secretariat (https://github.com/Lurkars/gloomhavensecretariat, same licence).
--
-- Unofficial fan project. Gloomhaven and Frosthaven are games by Cephalofair Games, all rights
-- to their names and contents belong to them.
-- ============================================================================

'''

# what the card data in data_decks.lua, data_frost.lua and data_boss.lua is written in
CARDS = '''  -- Bausteine der Kartendaten: C = Karte, M = Bewegung, A = Angriff, H = Heilung, X = Text, SP = Boss-Spezialaktion,
  -- F = eigene Fokusregel, T = Teleport neben den Fokus
  local function C(ini, shuffle, ...) return { ini = ini, shuffle = shuffle, actions = { ... } } end
  local function M(v, o) return { t = "move", v = v, o = o or {} } end
  local function A(v, o) return { t = "attack", v = v, o = o or {} } end
  local function H(v, o) return { t = "heal", v = v, o = o or {} } end
  local function X(s) return { t = "text", s = s } end
  local function SP(n) return { t = "special", v = n, o = {} } end
  local function F(rule, o) return { t = "focus", v = rule, o = o or {} } end
  local function T() return { t = "teleport", v = 0, o = {} } end
  -- S = Aktion eines Bosses aus special.lua, N = dieselbe Aktion mit einem Wert, der von Stufe und Heldenzahl abhängt (im Text steht dafür #)
  local function S(name, o) return { t = "boss", v = name, o = o or {} } end
  local function N(a, fn)
    a.n = fn
    return a
  end
  -- Frosthaven: K = Karte mit den Prüfsummen ihrer Texte im Mod, G = ein anderes Monster handelt mit
  local function K(ini, shuffle, sums, ...) return { ini = ini, shuffle = shuffle, sums = sums, actions = { ... } } end
  local function G(kind, o, ...) return { t = "grant", v = kind, o = o, list = { ... } } end

'''


def read(name):
    with open(os.path.join(ROOT, 'src', name), encoding='utf-8') as f:
        return f.read().rstrip() + '\n'


def script():
    """All modules in one file. The larger ones get a function of their own: Lua allows only 200 local names per function."""
    table = read('tts.lua')
    for name in ('frost.lua', 'escort.lua', 'panel.lua', 'modbar.lua', 'summons.lua', 'laid.lua', 'traps.lua', 'spawn.lua', 'special.lua', 'crew.lua', 'figures.lua', 'limbs.lua', 'motion.lua', 'cure.lua'):
        mark = '--@include ' + name
        assert table.count(mark) == 1, mark
        table = table.replace(mark, 'do local module = function()\n' + read(name) + 'end module() end')
    assert table.count('--@include rig.lua') == 1
    table = table.replace('--@include rig.lua', read('rig.lua').rstrip())
    text = HEAD + 'local D = {}\ndo\n' + CARDS + read('data_shapes.lua') + '\n' + read('data_decks.lua') + '\n' + read('data_frost.lua') + '\n' + read('data_boss.lua') + 'end\n\n'
    text += 'local E = (function()\n' + read('engine.lua') + 'return E\nend)()\n\n' + read('texts.lua') + '\n' + table
    assert text.count('@VERSION@') == 1
    return text.replace('@VERSION@', VERSION)


def saved_object(lua, xml, pictures):
    # name and description as the script sets them in its default language
    english = lua[lua.index('L.en = {'):lua.index('L.de = {')]
    name = re.search(r'\n  ai = "([^"]*)"', english).group(1)
    about = re.search(r'\n  about = (.*?),\n  script_error', english, re.S).group(1)
    about = ''.join(json.loads('"' + part + '"') for part in re.findall(r'"((?:[^"\\]|\\.)*)"', about))
    cube = {
        'GUID': 'a1b0c7', 'Name': 'BlockSquare',
        'Transform': {'posX': 0.0, 'posY': 3.0, 'posZ': 0.0, 'rotX': 0.0, 'rotY': 180.0, 'rotZ': 0.0, 'scaleX': 1.0, 'scaleY': 1.0, 'scaleZ': 1.0},
        'Nickname': name, 'Description': about, 'GMNotes': '', 'AltLookAngle': {'x': 0.0, 'y': 0.0, 'z': 0.0},
        'ColorDiffuse': {'r': 0.12, 'g': 0.095, 'b': 0.08}, 'LayoutGroupSortIndex': 0, 'Value': 0, 'Locked': False, 'Grid': False, 'Snap': False,
        'IgnoreFoW': False, 'MeasureMovement': False, 'DragSelectable': True, 'Autoraise': True, 'Sticky': True, 'Tooltip': True, 'GridProjection': False,
        'HideWhenFaceDown': False, 'Hands': False, 'LuaScript': lua, 'LuaScriptState': '', 'XmlUI': xml, 'CustomUIAssets': pictures}
    return {
        'SaveName': '', 'Date': '', 'VersionNumber': '', 'GameMode': '', 'GameType': '', 'GameComplexity': '', 'Tags': [], 'Gravity': 0.5, 'PlayArea': 0.5,
        'Table': '', 'Sky': '', 'Note': '', 'TabStates': {}, 'LuaScript': '', 'LuaScriptState': '', 'XmlUI': '', 'ObjectStates': [cube]}


def main():
    # the game's Lua interpreter leaves old values in "local x" without a start value, so none is allowed
    names = [os.path.join(ROOT, 'src', n) for n in sorted(os.listdir(os.path.join(ROOT, 'src')))]
    found = subprocess.run([sys.executable, os.path.join(ROOT, 'tools', 'uninit.py')] + names, capture_output=True, text=True).stdout.strip()
    assert found == '0 found', found
    lua = script()
    xml, _ = panel_xml.build()
    ET.fromstring('<r>' + xml + '</r>')
    with open(os.path.join(ROOT, 'tools', 'panel_assets.json'), encoding='utf-8') as f:
        pictures = json.load(f)
    path = os.path.join(ROOT, 'Monster-AI.json')
    with open(path, 'w', encoding='ascii', newline='\n') as f:
        f.write(json.dumps(saved_object(lua, xml, pictures), ensure_ascii=True, indent=2) + '\n')
    print(os.path.relpath(path), os.path.getsize(path), 'bytes, version', VERSION)


if __name__ == '__main__':
    main()
