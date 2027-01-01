-- ============================================================================
-- 3D-FIGUREN
--
-- Tauscht Standees gegen die animierten Figuren, die der Tabletop Simulator selbst mitbringt. Skript, Werte, Zustände
-- und Anzeige der Figur ziehen dabei in den neuen Körper um, genau wie beim "Reload" des Mods. Was zum Zurücktauschen
-- nötig ist, steht in den GM-Notizen der Figur, der Rückweg klappt also auch mit einem neuen Würfel.
-- ============================================================================

-- in dieser Reihenfolge blättert das Bedienfeld sie durch
local MODELS = { "THIEF", "RANGER", "WARRIOR", "KNIGHT", "MAGE", "SKELETON_KNIGHT", "GHOUL", "MUMMY", "GOBLIN", "KOBOLD", "ORC", "OGRE", "TROLL", "CYCLOP",
  "DARKNESS_WARLORD", "LIZARD_WARRIOR", "DRAGONIDE", "CENTAUR", "VAMPIRE", "WEREWOLF", "WOLF", "BARGHEST", "CERBERUS", "BEAR", "RAT", "GIANT_VIPER", "HYDRA",
  "BASILISK", "WYVERN", "BLACK_DRAGON", "GRIFFON", "CHIMERA", "MANTICORA", "CRASC", "EVIL_WATCHER", "GOLEM", "TREE_ENT" }
-- Färbungen: Faktoren für die Farben der Figur. Das Spiel schneidet Werte über 1 ab, Farben können also nur abdunkeln; deshalb bekommen
-- Eis, Feuer und Co. möglichst Figuren mit heller Haut. gloss = Glanz, glow = Leuchten (wenn die Figur es kann).
-- Das Plättchen behält immer die Farbe des Mods (gelb = Elite)
local COLORS = { "plain", "leather", "bone", "ice", "red", "fire", "gold", "green", "stone", "wind", "violet", "night" }
local RGB = {
  plain = { 1, 1, 1 }, leather = { 1, 0.93, 0.8 }, bone = { 1, 0.98, 0.82 }, ice = { 0.4, 0.76, 1, gloss = 0.85, glow = { 0.02, 0.09, 0.18 } }, red = { 1, 0.45, 0.4 },
  fire = { 1, 0.48, 0.16, glow = { 0.28, 0.07, 0 } }, gold = { 1, 0.8, 0.36, gloss = 0.7 }, green = { 0.65, 1, 0.5 }, stone = { 0.82, 0.87, 0.95 },
  wind = { 0.75, 0.95, 1, glow = { 0.05, 0.08, 0.1 } }, violet = { 0.75, 0.5, 1 }, night = { 0.36, 0.34, 0.5 },
}
-- Welche Figur für wen: { Figur, Färbung, Größe in %, Namen ... }. Gilt von Anfang an; im Bedienfeld lässt sich jede ändern oder zurücktauschen.
-- Wer hier fehlt, hat kein Gegenstück (Schleime, Geschütze, Insekten, die kleinen Quatryl, Harrower-Klassen ...) und behält seine Figur.
-- Eigene Figuren aus dem Paket (siehe unten) gehen vor
local SUGGEST = {}
for _, list in ipairs({
  { "THIEF", "leather", 100, "Bandit Guard" }, { "THIEF", "night", 100, "Scoundrel", "Infiltrator" }, { "THIEF", "violet", 100, "Aesther Ashblade", "Nightshroud" }, { "THIEF", "bone", 100, "Sawbones" },
  { "RANGER", "leather", 100, "Bandit Archer" }, { "RANGER", "stone", 100, "City Archer" }, { "RANGER", "green", 100, "Doomstalker" }, { "RANGER", "violet", 100, "Aesther Scout" },
  { "KNIGHT", "gold", 100, "Sunkeeper" }, { "KNIGHT", "stone", 100, "City Guard" }, { "KNIGHT", "red", 100, "Red Guard" }, { "KNIGHT", "leather", 100, "Quartermaster" },
  { "KNIGHT", "violet", 100, "Twilight Archon" }, { "WARRIOR", "leather", 110, "Bandit Commander" }, { "WARRIOR", "gold", 110, "Captain of the Guard" }, { "WARRIOR", "red", 110, "Human Commander" },
  { "MAGE", "night", 100, "Cultist", "Voidwarden" }, { "MAGE", "violet", 100, "Summoner", "The Betrayer" }, { "MAGE", "ice", 100, "Spellweaver", "Mystic Ally" }, { "MAGE", "gold", 100, "Diviner" }, { "MAGE", "night", 115, "Jekserah" },
  { "MAGE", "stone", 100, "The Colorless" },
  { "SKELETON_KNIGHT", "bone", 100, "Living Bones" }, { "GHOUL", "plain", 100, "Living Corpse" }, { "GHOUL", "green", 100, "Harrower Infester" }, { "MUMMY", "ice", 100, "Living Spirit" }, { "MUMMY", "fire", 100, "Flame Demon", "Burning Avatar" }, { "MUMMY", "fire", 120, "High Flame" },
  { "DARKNESS_WARLORD", "plain", 100, "Inox Guard" }, { "ORC", "leather", 100, "Inox Archer", "Hatchet" }, { "TROLL", "violet", 100, "Inox Shaman" }, { "ORC", "red", 100, "Berserker" }, { "ORC", "night", 110, "Inox Necromancer" },
  { "DARKNESS_WARLORD", "leather", 100, "Brute" }, { "DARKNESS_WARLORD", "plain", 110, "Inox Bodyguard" }, { "DARKNESS_WARLORD", "night", 110, "Merciless Overseer" }, { "DARKNESS_WARLORD", "fire", 120, "Prime Demon" },
  { "GOBLIN", "leather", 90, "Vermling Scout" }, { "KOBOLD", "violet", 100, "Vermling Shaman" }, { "KOBOLD", "leather", 110, "Beast Tyrant" }, { "KOBOLD", "night", 110, "Mindthief" },
  { "GOBLIN", "green", 75, "Forest Imp" }, { "GOBLIN", "night", 75, "Black Imp" },
  { "LIZARD_WARRIOR", "red", 100, "Valrath Tracker" }, { "LIZARD_WARRIOR", "green", 100, "Rending Drake" }, { "DRAGONIDE", "red", 100, "Valrath Savage" }, { "DRAGONIDE", "red", 115, "Valrath Commander" },
  { "GOLEM", "plain", 100, "Earth Demon" }, { "GOLEM", "stone", 100, "Stone Golem", "Cragheart" }, { "GOLEM", "stone", 110, "Rock Colossus" }, { "GOLEM", "fire", 100, "Lava Golem" }, { "GOLEM", "violet", 100, "Elementalist", "Doppelganger", "Arcane Golem" },
  { "GOLEM", "stone", 65, "Battle Bot" }, { "GOLEM", "red", 65, "Kill Bot" },
  { "VAMPIRE", "ice", 100, "Frost Demon" }, { "DRAGONIDE", "gold", 100, "Sun Demon" }, { "CRASC", "wind", 100, "Wind Demon" },
  { "WEREWOLF", "night", 100, "Night Demon" }, { "OGRE", "ice", 100, "Savvas Icestorm", "Icestorm Guardian" }, { "CYCLOP", "fire", 100, "Savvas Lavaflow", "Lavaflow Guardian" },
  { "WYVERN", "red", 100, "Spitting Drake" }, { "BLACK_DRAGON", "fire", 110, "Elder Drake" }, { "MANTICORA", "night", 110, "Winged Horror" }, { "CHIMERA", "plain", 110, "Wolf Viper Abomination" }, { "CHIMERA", "leather", 110, "Bear Drake Abomination" },
  { "GRIFFON", "plain", 65, "War Hawk" }, { "GRIFFON", "red", 65, "Red Falcon" }, { "GRIFFON", "ice", 65, "Ghost Falcon" }, { "HYDRA", "violet", 100, "Deep Terror" }, { "CRASC", "plain", 100, "Lurker" }, { "CRASC", "red", 125, "Lurker King" },
  { "CERBERUS", "night", 120, "The Gloom" }, { "CENTAUR", "night", 110, "Dark Rider" }, { "EVIL_WATCHER", "plain", 120, "The Sightless Eye" },
  { "BEAR", "plain", 100, "Cave Bear", "Bear Companion" }, { "BARGHEST", "plain", 100, "Hound" }, { "BARGHEST", "leather", 85, "Battle Boar" }, { "BARGHEST", "stone", 100, "Iron Beast" },
  { "WOLF", "plain", 100, "Tattered Wolf" }, { "WOLF", "night", 100, "Shadow Wolf" }, { "WOLF", "leather", 85, "Vicious Jackal" }, { "WOLF", "ice", 120, "Ghost Wolf" },
  { "GIANT_VIPER", "plain", 100, "Giant Viper", "Spitting Cobra" }, { "GIANT_VIPER", "green", 100, "Green Adder" }, { "RAT", "plain", 100, "Rat Swarm", "Monstrous Rat" }, { "RAT", "leather", 130, "Rat King" },
  { "TREE_ENT", "green", 100, "Thorn Shooter" }, { "SKELETON_KNIGHT", "bone", 100, "Skeleton" }, { "SKELETON_KNIGHT", "green", 100, "Shambling Skeleton" }, { "MAGE", "bone", 100, "Skeleton Sorcerer" }, { "GHOUL", "red", 100, "Raging Corpse" },
  { "RANGER", "gold", 100, "Longbowman" }, { "WARRIOR", "stone", 100, "Reinforcement" }, { "BARGHEST", "night", 100, "Shadow Beast" }, { "THIEF", "fire", 100, "Torch Bearer" }, { "KNIGHT", "ice", 100, "Warrior Spirit" }, { "GOLEM", "night", 100, "Steel Construct" },
}) do for i = 4, #list do SUGGEST[list[i]] = { model = list[1], color = list[2], size = list[3] } end end
local MARKER = "KI3D"      -- so beginnen die GM-Notizen einer getauschten Figur
local PACK = "Monster-KI-Figur"      -- dieses Kennzeichen tragen die Vorlagen des Figurenpakets, in ihren GM-Notizen steht "Art|Höhe"
local SHOW = "Monster-KI-Show"       -- und dieses die Figuren einer Vorführung: Sie sind fertig, zu lernen gibt es daran nichts
local PRIVATE = "monster-ki.invalid" -- steckt in den Adressen, solange die Dateien nur auf dem eigenen Rechner liegen
local PACKED = { model = "own", color = "plain", size = 100 }
local DISC = 1.3           -- so breit ist jedes Plättchen auf dem Tisch (Nachbarfelder sind 1,52 entfernt)
local TALL = 2.3           -- höher soll eine Figur bei Größe 100 % nicht aufragen
local METHOD = 3           -- Verfahren der Vermessung: Werte eines älteren gelten nicht mehr
local GROW = 20            -- so stark wird das Plättchen einer Probefigur zum Messen aufgeblasen
-- Durchmesser der Plättchen in Größe 1, auf Bildern vom echten Tisch nachgemessen: jedes Modell bringt sein eigenes mit
local PLATE = { TEMPLATE = 2.266, KOBOLD = 1, SKELETON_KNIGHT = 0.94, THIEF = 1.25, MAGE = 1.35, KNIGHT = 1.54, VAMPIRE = 2.2, BEAR = 2.26, TREE_ENT = 3.44, WYVERN = 7.13 }
-- Netze des Mods, die richtige Miniaturen sind (die Klassen und der Bär der Tierbändigerin); alles andere sind flache Aufsteller.
-- Klassen aus Zusatzinhalten gelten als Miniatur, die Klingenschwarm-Klasse hat aber nur einen Aufsteller
local SCULPTED, CARDBOARD = { "168489795120", "102394688242" }, { "968723247317940648" }
-- Einige dieser Miniaturen kennt der Würfel auch in Einzelteilen, unter der Nummer aus ihrer Adresse
local PIECES = "mod:"
-- Alle beweglichen Figuren des Pakets stehen auf demselben hellen Plättchen: So ist die Farbe, die der Mod ihnen gibt, auf einen Blick zu sehen
-- (weiß = normal, gelb = Elite, Beschwörungen in der Farbe ihrer Klasse). "+" und eine Art = was bei ihr fest auf dem Boden steht, zum Beispiel ein Nest
local PLATES, GROUND = "+disc", "+"
-- Helden aus dem Paket (die sechs Startklassen und die von Frosthaven) stehen auf einem Plättchen mit einem Band in der Farbe ihrer Klasse.
-- Der Mod liefert ihre Miniaturen als geschlossene Dateien, die lassen sich nicht zerlegen; deshalb nehmen eigene Figuren ihren Platz ein. Wer
-- lieber die Miniaturen des Mods sieht, ersetzt nur die Pappaufsteller oder stellt einzelne bei den Figuren wieder ein
local HERO = "+plate:"
-- Das Rot des Mods für Bosse ist so dunkel, dass es auf dem Tisch fast schwarz wirkt
local BOSS, MOD_BOSS = { 0.88, 0.05, 0.04 }, { 0.525, 0.118, 0.122 }
-- In Frosthaven Enhanced ist das Gelb der Elite fast orange, auf dem hellen Plättchen wird daraus dasselbe kräftige Gelb wie in Gloomhaven
local ELITE, MOD_ELITE = { 1, 1, 0 }, { 1, 0.69, 0 }
-- Umgekehrt ist das Blau der Verbündeten in Gloomhaven Enhanced sehr dunkel, da gilt das kräftige aus Frosthaven Enhanced
local BLUE, MOD_BLUE = { 0.09, 0.47, 1 }, { 0.063, 0.247, 0.498 }
local BAR = 1.075 * 0.2    -- Maßstab der Anzeige über den Standees
-- diese Angaben gehören zur Figur des Mods und ziehen mit um, der Rest beschreibt den Körper
local OWN = {}
for _, k in ipairs({ "GUID", "Nickname", "Description", "Memo", "Tags", "ColorDiffuse", "LuaScript", "LuaScriptState", "XmlUI", "CustomUIAssets", "Locked", "Grid", "Snap",
  "IgnoreFoW", "MeasureMovement", "DragSelectable", "Autoraise", "Sticky", "Tooltip", "GridProjection", "HideWhenFaceDown", "Hands", "Value", "LayoutGroupSortIndex",
  "AltLookAngle", "Rigidbody", "States" }) do OWN[k] = true end

local Limbs = {}                           -- bewegliche Figuren aus Einzelteilen (limbs.lua)
local dressed, turned, failed = {}, {}, {} -- je GUID: angewandtes Aussehen, Drehung der Vorderseite, Tausch misslungen
local gone = {}                            -- GUID -> Teile, die wir an dieser Figur ausgeblendet haben
local bodies = {}                          -- GUID -> Objekt, das wir angezogen haben: der Mod lädt seine Figuren manchmal neu
local tints, skins = {}, {}                -- je Modell: die Farbe, die gerade gilt, und der ursprüngliche Glanz der Teile
local slipped = {}                         -- GUID -> wie oft das Spiel die Größe des Plättchens zurückgestellt hat
local real = {}                            -- GUID -> { Objekt, ist das Original eine richtige Miniatur? }
local minis = {}                           -- GUID -> { Objekt, Nummer der Miniatur des Mods oder false, Maßstab }
local touched = {}                         -- Figuren, die seit Beginn des Tauschens jemand in der Hand hatte
local waiting = {}                         -- GUID -> seit wann die Figur auf ihren Tausch wartet
local lifted = {}                          -- GUID -> Platz, an dem ein Spieler sie hochgehoben hat
local struckAt = -99                       -- wann zuletzt ein Monster zugeschlagen hat
local points, struck, struckIn = {}, {}, nil -- zuletzt gesehene Trefferpunkte; Beschwörungen, die in diesem Zug schon zugeschlagen haben

local function notesOf(o)
  local text = o.getGMNotes() or ""
  if text:sub(1, #MARKER) ~= MARKER then return nil end
  local ok, t = pcall(function() return JSON.decode(text:sub(#MARKER + 1)) end)
  return ok and type(t) == "table" and t or nil
end

function F.is3D(o) return o ~= nil and (o.getGMNotes() or ""):sub(1, #MARKER) == MARKER end

-- Einige Szenarien geben einem Begleiter die Gestalt eines Monsters
local LIKE = { ["Faye"] = "Algox Snowspeaker", ["Emissary Gurndel"] = "Algox Snowspeaker", ["Emissary Barduu"] = "Algox Icespeaker", ["Militia"] = "City Guard", ["Human Captive"] = "City Guard",
  ["Helper"] = "City Guard", ["Spectral Helper"] = "Living Spirit", ["Zu"] = "Harrower Infester", ["Rune Worker"] = "Algox Priest" }

--- Wofür das Aussehen gilt: Monsterart, Klasse oder Name der Beschwörung oder des Begleiters
local function kindFor(o, sheets)
  if hasTag(o, "Enemy") then return kindOf(o, sheets or sheetInfo()) end
  local name = trim((o.getName():gsub("%s*%d+$", "")))
  return FH.on() and LIKE[name] and FH.piece(o) and LIKE[name] or name
end

--- Vorschlag für eine Art. Sonderfassungen des Mods ("Bandit Guard Music Note Solo") sehen aus wie das Original
local function suggestion(kind)
  if SUGGEST[kind] then return SUGGEST[kind] end
  for name, s in pairs(SUGGEST) do if kind:sub(1, #name + 1) == name .. " " then return s end end
end

-- Was der Würfel über die Figuren des Pakets weiß, als Text: eine Zeile je Art. Ein fertig verpackter Würfel bringt ihn hier im Skript mit, dann
-- muss er nichts davon speichern. Das Spiel lässt alle paar Sekunden speichern, und hundert Figuren jedes Mal in JSON zu verwandeln, würde ruckeln
local KNOWN = [==[@KNOWN@]==]
do
  local FRONT = "https://monster-ki.invalid/"
  local lines, given = {}, {} -- Eintrag -> seine Zeile; Zeilen, die im Skript stehen
  local function short(url) return url and url:sub(1, #FRONT) == FRONT and "~" .. url:sub(#FRONT + 1) or url or "" end
  local function long(url) return url:sub(1, 1) == "~" and FRONT .. url:sub(2) or url end

  local function lineOf(kind, own)
    local t = { kind, own.id, short(own.mesh), short(own.image), short(own.solid), tostring(own.tall or ""), tostring(own.ed or 1), short(own.speck), own.rig or "" }
    for _, p in ipairs(own.parts or {}) do t[#t + 1] = type(p) == "table" and short(p[1]) .. ">" .. short(p[2]) or short(p) end
    return table.concat(t, "|")
  end

  --- Zeilen in eine Tabelle von Arten übernehmen
  function F.learn(text, into)
    for line in text:gmatch("[^\n]+") do
      local f = {}
      for x in (line .. "|"):gmatch("([^|]*)|") do f[#f + 1] = x end
      if #f >= 9 then
        local parts, ed = nil, tonumber(f[7]) or 1
        for i = 10, #f do
          local mesh, image = f[i]:match("^(.-)>(.*)$")
          parts = parts or {}
          parts[#parts + 1] = mesh and { long(mesh), long(image) } or long(f[i])
        end
        local own = { id = f[2], mesh = long(f[3]), image = long(f[4]), solid = long(f[5]), tall = tonumber(f[6]), ed = ed > 1 and ed or nil, speck = f[8] ~= "" and long(f[8]) or nil, rig = f[9] ~= "" and f[9] or nil, parts = parts }
        into[f[1]], lines[own] = own, line
      end
    end
  end

  --- Für den Spielstand: von Hand übernommene Figuren als Tabelle, die des Pakets als Text, soweit er nicht schon im Skript steht
  function F.keep()
    local byHand, list = {}, {}
    for kind, own in pairs(state.own) do
      if not own.mesh then byHand[kind] = own
      else
        lines[own] = lines[own] or lineOf(kind, own)
        if not given[lines[own]] then list[#list + 1] = lines[own] end
      end
    end
    table.sort(list)
    return byHand, #list > 0 and table.concat(list, "\n") or nil
  end

  local built = {} -- Art -> Eintrag aus diesem Skript
  if KNOWN:sub(1, 1) ~= "@" then
    F.learn(KNOWN, state.own)
    for _, line in pairs(lines) do given[line] = true end
    for kind, own in pairs(state.own) do built[kind] = own end
  end
  function F.ready() return next(given) ~= nil end

  --- Dieselben Modelle unter anderen Adressen, also hochgeladen oder aus einem älteren Würfel: Skelett und Höhe aus diesem Skript sind neuer.
  --- Rückgabe: der Eintrag; nil, wenn der Würfel dieses Teil nicht mehr braucht (Fliegende haben keinen Felsen mehr unter sich)
  function F.modern(kind, own)
    local mine = built[kind]
    if kind:sub(1, 1) == "+" then return (mine or not built[kind:sub(2)]) and own or nil end
    if own and mine and mine.rig and own.rig and mine.rig ~= own.rig and #(mine.parts or {}) == #(own.parts or {}) and (mine.ed or 1) == (own.ed or 1) then
      own.rig, own.tall, own.id = mine.rig, mine.tall, own.id .. "." .. mine.id
    end
    return own
  end
end

--- Eigene Figur einer Art, von Hand übernommen (data) oder aus dem Paket (mesh), und unter welchem Namen sie geführt wird. Auch hier gilt eine
--- Vorlage für alle Sonderfassungen
local function ownOf(kind)
  if state.own[kind] then return state.own[kind], kind end
  if SUGGEST[kind] then return nil end
  for name, own in pairs(state.own) do if own.mesh and kind:sub(1, #name + 1) == name .. " " then return own, name end end
end

--- Das gemeinsame Plättchen, wenn diese Figur darauf stehen kann. Helden haben ihr eigenes
local function plateOf(own, name) return own and own.mesh and own.rig and own.parts and (name and state.own[HERO .. name] or state.own[PLATES]) or nil end

--- Rot, wie der Mod es Bossen gibt (auf dem Tisch oder noch im Vorrat)?
local function bossRed(c) return c ~= nil and c.r > 0.3 and c.r < 0.62 and c.g < 0.15 and c.b < 0.15 end
local function near3(c, d) return c ~= nil and math.abs(c.r - d[1]) + math.abs(c.g - d[2]) + math.abs(c.b - d[3]) < 0.03 end

--- Eine Spielfigur des Tabletop Simulators? Mit älteren Würfeln konnte man sie für jede Art aussuchen. Wo es eine bewegliche Figur gibt, zählt das nicht mehr
local function stock(model) return model ~= nil and model ~= "own" and model ~= "standee" and model ~= "live" end

--- Eingestelltes Aussehen einer Art, auch wenn der Tausch gerade abgeschaltet ist; model = nil heißt: die Figur des Mods bleibt
local function chosen(kind)
  local own, name = ownOf(kind)
  local look, idea, set = {}, own and own.mesh and PACKED or suggestion(kind), state.looks[kind] or {}
  if own and own.mesh and stock(set.model) then set = {} end
  for k, v in pairs(idea or {}) do look[k] = v end
  for k, v in pairs(set) do look[k] = v end
  if look.model == "own" and not own then look.model = idea and idea.model end
  -- "standee" = das Original, "live" = die Miniatur des Mods in Einzelteilen, wo der Würfel sie kennt. Vor 1.1 gab es die noch nicht: Dass
  -- jemand eine Miniatur ausdrücklich still haben will, steht deshalb eigens dabei (still)
  look.lively = set.model == "live" or nil
  if look.model == "standee" or look.model == "live" then look.model = nil end
  look.color, look.size, look.turn, look.sized = look.color or "plain", look.size or 100, look.turn or 0, set.size ~= nil
  -- vertauscht das Spiel beim Einlesen vorn und hinten, stehen alle Figuren des Pakets verkehrt herum
  if look.model == "own" and own.mesh and state.mirror and state.mirror.z < 0 then look.turn = (look.turn + 180) % 360 end
  -- eine neu übernommene eigene Figur ist ein anderer Körper als die vorige
  -- das gehört auch zum Körper: Figuren, die noch auf ihrem alten dunklen Plättchen stehen, tauschen sich dadurch von selbst aus
  local plate = look.model == "own" and plateOf(own, name)
  -- das Plättchen eines Helden aus dem Paket trägt die Farbe der Klasse schon
  if plate and plate == state.own[HERO .. name] then look.hero, look.plate = true, plate end
  look.body = look.model == "own" and "own" .. own.id .. (plate and "+" .. plate.id or "") or look.model
  return look
end

--- Ist die Figur des Mods schon eine richtige Miniatur? Eine getauschte Figur trägt ihr Original in den Notizen
local function sculpted(o, notes)
  local guid = o.getGUID()
  if real[guid] and real[guid][1] == o then return real[guid][2] end
  local name, url = o.name or "", ""
  if notes then
    name, url = notes.rest and notes.rest.Name or "", notes.rest and notes.rest.CustomMesh and notes.rest.CustomMesh.MeshURL or ""
  else
    pcall(function() url = o.getCustomObject().mesh or "" end)
  end
  local yes = hasTag(o, "Character") or name:sub(1, 4) == "rpg_"
  for _, id in ipairs(CARDBOARD) do if url:find("/" .. id, 1, true) then yes = false end end
  if name:sub(1, 8) == "Figurine" then yes = false end
  for _, id in ipairs(SCULPTED) do if url:find("/" .. id, 1, true) then yes = true end end
  real[guid] = { o, yes }
  return yes
end

--- Kennt der Würfel die Miniatur, mit der diese Figur vom Mod kam, in Einzelteilen? Rückgabe: Eintrag, Maßstab und das Plättchen, das er für sie hat
local function piecesOf(o, notes)
  local guid = o.getGUID()
  local m = minis[guid]
  if not m or m[1] ~= o then
    local url, scale = nil, notes and notes.scale or nil
    if notes then url = notes.rest and notes.rest.CustomMesh and notes.rest.CustomMesh.MeshURL
    else pcall(function() url, scale = o.getCustomObject().mesh, o.getScale().x end) end
    m = { o, type(url) == "string" and url:match("/ugc/(%d+)/") or false, scale or 1 }
    minis[guid] = m
  end
  return m[2] and state.own[PIECES .. m[2]] or nil, m[3], m[2] and state.own[GROUND .. PIECES .. m[2]] or nil
end

--- Das Aussehen, das eine Figur auf dem Tisch haben soll; nil = das Original
local function wanted(o, kind, notes)
  if not state.figures then return nil end
  local look = chosen(kind)
  -- nur Helden stehen auf dem Plättchen ihrer Klasse. Ein Monster gleichen Namens zeigt auf dem gemeinsamen Plättchen die Farbe seines Rangs
  if look.hero and not hasTag(o, "Character") then
    local own, plate = ownOf(kind), state.own[PLATES]
    look.hero, look.plate, look.common = nil, nil, true
    look.body = "own" .. own.id .. (plate and "+" .. plate.id or "")
  end
  if look.anyway and stock(look.model) and piecesOf(o, notes) then look.anyway, look.model = nil, nil end
  -- Eine richtige Miniatur des Mods weicht nur einer Figur aus dem Paket (oder dem, was jemand ausdrücklich ausgesucht hat), nie von selbst einer
  -- Spielfigur des Tabletop Simulators: Die sieht schlechter aus. Und wer nur Pappaufsteller ersetzt haben will, behält sie ganz so, wie sie ist
  if not look.anyway and sculpted(o, notes) then
    if state.flat and not look.lively then return nil end
    if look.model ~= "own" then look.model = nil end
  end
  if look.model then return look end
  -- Die Miniatur des Mods bleibt. Kennt der Würfel sie in Einzelteilen, nimmt ein Zwilling ihren Platz ein, der genauso aussieht, sich aber
  -- bewegen kann und auf einem schöneren Plättchen steht. In ihren Dateien schauen diese Miniaturen nach -z
  local own, scale, plate = piecesOf(o, notes)
  if look.still or not own or not state.motion or not state.limbs or Limbs.stiff() then return nil end
  return { model = "own", twin = own, plate = plate, body = "own" .. own.id .. (plate and "+" .. plate.id or ""), color = "plain", size = 100, turn = state.mirror and state.mirror.z < 0 and 0 or 180, scale = scale }
end

-- ---------------------------------------------------------------- Aufbau einer Figur untersuchen

--- Alle Teile eines Objekts: { go, parent, depth, skin = bewegt sich mit, rigid = starres Teil }
local function partsOf(o)
  local list = {}
  local function add(go, parent, depth)
    if #list >= 400 or depth > 14 then return end
    local part = { go = go, parent = parent, depth = depth, name = tostring(go.name) }
    part.skin, part.rigid = go.getComponent("SkinnedMeshRenderer"), go.getComponent("MeshRenderer")
    list[#list + 1] = part
    for _, child in ipairs(go.getChildren() or {}) do add(child, part, depth + 1) end
  end
  for _, child in ipairs(o.getChildren() or {}) do add(child, nil, 1) end
  return list
end

--- Starre Köpfe und Gesichter neben den beweglichen Teilen machen die Bewegungen nicht mit und sind dann doppelt zu sehen
local function strayIn(parts)
  local moving, list = {}, {}
  for _, p in ipairs(parts) do if p.skin then moving[p.parent or 0] = true end end
  for _, p in ipairs(parts) do
    local name = p.name:lower()
    if p.rigid and not p.skin and moving[p.parent or 0] and (name:find("face") or name:find("head") or name:find("eye") or name:find("mask")) then list[#list + 1] = p end
  end
  return list
end

--- Alle sichtbaren Teile, wie die Figurenauswahl sie nennt: "s:Name" bewegt sich mit, "m:Name" ist starr
local function visibleIn(parts)
  local list, known = {}, {}
  for _, p in ipairs(parts) do
    local id = (p.skin and "s:" or "m:") .. p.name
    if (p.skin or p.rigid) and p.name ~= "!Base" and not known[id] and #list < 24 then list[#list + 1], known[id] = id, true end
  end
  return list
end

--- Das Plättchen ist bei den eingebauten Figuren ein eigenes Teil namens "!Base"
local function plateIn(o)
  for _, child in ipairs(o.getChildren() or {}) do if tostring(child.name):lower():find("base", 1, true) then return child end end
end

--- Lesen und Setzen von Lage und Größe einzelner Teile klappt nur, wenn das Objekt ein Skript hat (Fehler des Spiels); die Probefiguren
--- bekommen deshalb ein leeres
local function sizeOf(go)
  local ok, p = pcall(function()
    local v = go.getComponent("Transform").get("localScale")
    return { x = v.x + 0, y = v.y + 0, z = v.z + 0 }
  end)
  return ok and p or nil
end

--- Ein Teil auf das f-fache seiner ursprünglichen Größe bringen. Rückgabe: hat es geklappt?
local function resize(go, unit, f)
  local x, y, z = unit.x * f, unit.y * f, unit.z * f
  -- in welcher Form das Spiel die drei Zahlen annimmt, sagt seine Anleitung nicht: probieren, bis die Größe stimmt
  for _, size in ipairs({ Vector(x, y, z), { x, y, z }, { x = x, y = y, z = z } }) do
    pcall(function() go.getComponent("Transform").set("localScale", size) end)
    local now = sizeOf(go)
    if now and math.abs(now.x - x) < 0.02 * math.abs(x) then return true end
  end
  return false
end

--- Steckbrief für die Fehlersuche: Maße, sichtbare Teile und Materialien. Steht nur im Spielstand
local function describeParts(o, parts, numbers)
  local names, t, fields = {}, {}, nil
  for i, c in ipairs(o.getComponents() or {}) do names[i] = tostring(c.name) end
  t[1], t[2] = numbers, table.concat(names, "+")
  for _, p in ipairs(parts) do
    if p.skin or p.rigid then
      local text = p.depth .. (p.skin and "s " or "m ") .. (p.parent and p.parent.name .. "/" or "") .. p.name
      pcall(function()
        for _, m in ipairs(p.go.getMaterials() or {}) do
          local c = m.get("_BaseColor") or m.get("_Color")
          text = text .. " [" .. tostring(m.shader) .. (c and string.format(" %.2f %.2f %.2f", c.r, c.g, c.b) or "") .. "]"
          if p.skin and not fields then
            fields = {}
            for name in pairs(m.getVars() or {}) do fields[#fields + 1] = tostring(name) end
            table.sort(fields)
          end
        end
      end)
      t[#t + 1] = text
    end
  end
  if fields then t[#t + 1] = "fields " .. table.concat(fields, " ") end
  return table.concat(t, "; "):sub(1, 1500)
end

--- Eine Probefigur in Größe 1 tief unter den Tisch stellen, wo auch der Mod seine Vorräte aufhebt: fest, unsichtbar und mit leerem Skript
local function probeOf(model)
  local p, probe = self.getPosition(), nil
  local ok = pcall(function()
    probe = spawnObjectData({ data = { Name = "rpg_" .. model, Nickname = "", Description = "", GMNotes = "", LuaScript = "--", LuaScriptState = "", XmlUI = "", Locked = true, ColorDiffuse = { r = 1, g = 1, b = 1 },
      Transform = { posX = p.x, posY = p.y - 17, posZ = p.z, rotX = 0, rotY = 0, rotZ = 0, scaleX = 1, scaleY = 1, scaleZ = 1 } }, position = { p.x, p.y - 17, p.z }, rotation = { 0, 0, 0 } })
  end)
  if not ok or probe == nil then return nil end
  local limit = Time.time + 8
  pause()
  while probe ~= nil and probe.spawning and Time.time < limit do pause() end
  if probe == nil then return nil end
  pcall(function() probe.setLock(true) end)
  waitFor(0.5)
  return probe
end

local function boundsOf(o, visible)
  local ok, b = pcall(function()
    local b = visible and o.getVisualBoundsNormalized() or not visible and o.getBoundsNormalized()
    return { x = b.size.x + 0, y = b.size.y + 0, z = b.size.z + 0, low = b.center.y - b.size.y / 2 }
  end)
  return ok and b or { x = 0, y = 0, z = 0 }
end

--- Eine Figur vermessen, alles bezogen auf Größe 1: disc = Durchmesser des Plättchens, tall/wide = Kollisionskörper, sole = Drehpunkt über dem
--- Boden, unit = Größe des Plättchen-Teils, loose = es lässt sich unabhängig vom Körper vergrößern. "TEMPLATE" ist das nackte Plättchen
local function measure(model)
  local known = state.fit[model]
  if known and known.method == METHOD then return known end
  local bare = nil
  if model ~= "TEMPLATE" then bare = measure("TEMPLATE") end
  local probe = probeOf(model)
  if not probe then return nil end
  local at, solid, seen = probe.getPosition(), boundsOf(probe), boundsOf(probe, true)
  local fit = { method = METHOD, wide = math.max(solid.x, solid.z), tall = solid.y }
  if solid.y > 0.01 and solid.low and math.abs(at.y - solid.low) < 2 then fit.sole = at.y - solid.low end
  local parts, plate, set, grown = {}, nil, false, nil
  -- Riesig aufgeblasen ist das Plättchen breiter als jeder Flügelschlag, die sichtbare Hülle verrät dann seinen Durchmesser.
  -- Noch im selben Bild geht es zurück, zu sehen ist davon nichts
  pcall(function()
    parts = partsOf(probe)
    fit.parts = visibleIn(parts)
    for _, p in ipairs(strayIn(parts)) do
      fit.stray = fit.stray or {}
      fit.stray[#fit.stray + 1] = "m:" .. p.name
    end
    plate = plateIn(probe)
    fit.unit = plate and sizeOf(plate) or nil
    if fit.unit and math.abs(fit.unit.x) > 0.0001 then
      set = resize(plate, fit.unit, GROW)
      grown = set and boundsOf(probe, true) or nil
      resize(plate, fit.unit, 1)
    end
  end)
  local function widthIn(b) return b and b.x > 1.2 * math.max(seen.x, seen.z) and math.abs(b.x - b.z) < 0.06 * b.x and b.x / GROW or nil end
  local found = widthIn(grown)
  if set and not found then
    -- manche Hüllen rechnet das Spiel erst mit dem nächsten Bild neu aus
    pcall(resize, plate, fit.unit, GROW)
    waitFor(0.15) -- nicht innerhalb von pcall: das kann der Interpreter des Spiels nicht
    if probe == nil then return nil end
    pcall(function()
      grown = boundsOf(probe, true)
      resize(plate, fit.unit, 1)
    end)
    found = widthIn(grown)
  end
  fit.loose = set and found ~= nil or nil
  -- glaubhaft ist nur ein Maß, das zum Kollisionskörper und zu den Bildern vom Tisch passt
  local pictured = PLATE[model]
  local ratio = bare and bare.unit and fit.unit and math.abs(bare.unit.x) > 0.0001 and bare.disc * math.abs(fit.unit.x / bare.unit.x) or nil
  -- genau so groß wie das nackte Plättchen, aber ein ganz anderer Körper? Dann sagt der Vergleich nichts aus
  if ratio and math.abs(ratio / bare.disc - 1) < 0.02 and math.abs(fit.wide / bare.wide - 1) > 0.12 then ratio = nil end
  local function fits(d) return d and d > 0.55 * fit.wide and d < 2 * fit.wide and (not pictured or math.abs(d / pictured - 1) < 0.1) end
  if model == "TEMPLATE" then
    fit.disc = seen.x > 0.4 and seen.x < 6 and seen.x or found or PLATE.TEMPLATE
  else
    fit.disc = fits(found) and found or fits(ratio) and ratio or pictured or (model == "GOLEM" and 0.72 or 1.1) * fit.wide
  end
  if fit.disc < 0.3 or fit.disc > 15 then fit.disc = DISC end
  local function num(x) return x and string.format("%.3f", x) or "-" end
  pcall(function()
    state.facts[model] = describeParts(probe, parts, "disc " .. num(fit.disc) .. ", grown " .. num(found) .. " of " .. num(grown and grown.x) .. ", ratio " .. num(ratio) .. ", pictured " .. num(pictured) .. ", base "
      .. (fit.unit and num(fit.unit.x) .. " " .. num(fit.unit.y) .. " " .. num(fit.unit.z) or "-") .. ", set " .. tostring(set) .. ", sole " .. num(fit.sole)
      .. string.format(", solid %.2f %.2f %.2f, seen %.2f %.2f %.2f", solid.x, solid.y, solid.z, seen.x, seen.y, seen.z))
  end)
  destroyObject(probe)
  state.fit[model] = fit
  return fit
end

local function fitOf(kind, look)
  if look.model == "own" then
    local own = look.twin or ownOf(kind)
    -- die Figuren des Pakets sind alle nach demselben Maß gebaut, ein Zwilling ist so groß wie sein Original
    return own.fit or { disc = DISC, wide = DISC, tall = own.tall or 1.5, scale = look.scale or 1 }
  end
  return state.fit[look.model] or { disc = DISC, tall = 1.5 * DISC, wide = DISC }
end

--- Maßstab der Figur und ihres Plättchens. Das Plättchen ist auf dem Tisch immer gleich groß; wo es sich nicht einzeln verstellen lässt,
--- gelten nur Größen, die die Spieler selbst eingestellt haben
local function scaleOf(look, fit)
  local size = look.size / 100
  if fit.scale then return fit.scale * size, 1 end -- eigenes Modell: so groß, wie es auf dem Würfel stand
  local s = DISC / fit.disc
  if not look.sized then size = math.min(fit.loose and size or 1, 1.45 / (fit.wide * s)) end -- niemand soll in die Nachbarfelder ragen
  if fit.loose then size = size * math.min(1, TALL / (fit.tall * s)) end                     -- schmale Plättchen machen sonst Riesen
  return s * size, fit.loose and 1 / size or 1
end

--- Anzeige über dem Kopf: Höhe in Einheiten der Oberfläche und Maßstab, passend zur Größe der Figur
local function barOf(fit, s) return math.floor(math.max(0.9, (fit.tall - (fit.sole or 0)) * s + 0.15) / s * 100 + 0.5), string.format("%.4f", BAR / s) end

-- ---------------------------------------------------------------- Aussehen anwenden

--- Alle Figuren eines Modells teilen sich im Spiel dieselben Materialien: eine Farbe gilt immer für alle. Stehen zwei Arten mit demselben
--- Modell auf dem Tisch, bestimmt deshalb eine von beiden, zuerst Monster
local function mixTints(list)
  local order, owner = { Enemy = 1, Summon = 2, Character = 3 }, {}
  for _, f in ipairs(list) do
    if f.look and f.look.model ~= "own" then
      local rank, first = (order[f.tag] or 9) .. f.kind, owner[f.look.model]
      if not first or rank < first.rank then owner[f.look.model] = { rank = rank, color = f.look.color } end
    end
  end
  for model, o in pairs(owner) do tints[model] = o.color end
end

local function tintOf(look) return look.model ~= "own" and tints[look.model] or look.color end

--- Figur einfärben, ohne das Plättchen. Die Namen der Farbfelder hängen von der Grafik-Version des Spiels ab, deshalb mehrere
local function paint(o, body, color)
  local rgb = RGB[color] or RGB.plain
  skins[body] = skins[body] or {}
  local function set(m, field, value) pcall(function() m.set(field, value) end) end
  for _, kind in ipairs({ "SkinnedMeshRenderer", "MeshRenderer" }) do
    for i, c in ipairs(o.getComponentsInChildren(kind) or {}) do
      if not tostring(c.game_object.name):lower():find("base", 1, true) then
        for j, m in ipairs(c.game_object.getMaterials() or {}) do
          for _, field in ipairs({ "_BaseColor", "_Color" }) do set(m, field, Color(rgb[1], rgb[2], rgb[3], 1)) end
          -- Glanz und Leuchten: die ursprünglichen Werte merken, damit eine andere Färbung sie zurückbekommt
          local id = kind .. i .. "/" .. j
          local was = skins[body][id]
          if not was and (rgb.gloss or rgb.glow) then
            was = {}
            pcall(function() was._Smoothness = m.get("_Smoothness") + 0 end)
            for _, field in ipairs({ "_EmissionColor", "_GlowColor" }) do
              pcall(function()
                local e = m.get(field)
                was[field] = { e.r + 0, e.g + 0, e.b + 0 }
              end)
            end
            skins[body][id] = was
          end
          for field, value in pairs(was or {}) do
            if field == "_Smoothness" then set(m, field, rgb.gloss or value) else
              -- das eine Feld lässt die ganze Haut schimmern, das andere nur Augen und andere helle Stellen
              local glow = not rgb.glow and value or field == "_GlowColor" and rgb or rgb.glow
              set(m, field, Color(glow[1], glow[2], glow[3], 1))
            end
          end
        end
      end
    end
  end
end

--- Überzählige Teile ausblenden: ein doppeltes Gesicht und was die Spieler abgewählt haben
local function hide(o, list)
  local guid, off = o.getGUID(), {}
  for _, id in ipairs(list) do off[id] = true end
  local before = gone[guid] or {}
  if next(off) == nil and next(before) == nil then return end
  for prefix, kind in pairs({ ["s:"] = "SkinnedMeshRenderer", ["m:"] = "MeshRenderer" }) do
    for _, c in ipairs(o.getComponentsInChildren(kind) or {}) do
      local id = prefix .. tostring(c.game_object.name)
      -- nur wieder einblenden, was wir selbst ausgeblendet haben: Waffen für andere Haltungen verwaltet das Spiel
      if off[id] or before[id] then pcall(function() c.set("enabled", not off[id]) end) end
    end
  end
  gone[guid] = off
end

--- Was das Bedienfeld einstellt, in einer Zeichenkette: daran ist zu sehen, ob eine Figur schon richtig angezogen ist
local function styleOf(look, fit) return table.concat({ look.body, tintOf(look), look.size, look.turn, tostring(look.mode), look.hide or "", fit.loose and "frei" or "" }, "/") end

--- Hat das Spiel die Größe des Plättchens wieder verstellt?
local function slippedOf(o, look, fit)
  local _, wider = scaleOf(look, fit)
  if not fit.loose or wider == 1 then return false end
  local plate = plateIn(o)
  local now = plate and sizeOf(plate)
  return now ~= nil and math.abs(now.x - fit.unit.x * wider) > 0.05 * math.abs(fit.unit.x)
end

--- Unterkante einer Figur
local function bottom(o)
  local notes = notesOf(o)
  local fit = notes and state.fit[notes.model or ""]
  if fit and fit.sole then return o.getPosition().y - fit.sole * o.getScale().x end
  local b = o.getBounds()
  return b.center.y - b.size.y / 2
end

--- Neigung in Grad: 0 = steht gerade
local function leaning(o)
  local r = o.getRotation()
  local function off(a) return math.abs((a + 180) % 360 - 180) end
  return math.max(off(r.x), off(r.z))
end

--- Gerade und ohne Schwung hinstellen
local function stand(o, x, y, z)
  if leaning(o) > 1 then o.setRotation({ 0, o.getRotation().y, 0 }) end
  o.setPosition({ x, y, z })
  pcall(function()
    o.setVelocity({ 0, 0, 0 })
    o.setAngularVelocity({ 0, 0, 0 })
  end)
end

--- Für die Fehlersuche im Spielstand festhalten, was aus einer eingekleideten Figur geworden ist
local function remember(o, look, s, wider)
  Wait.time(function()
    if o == nil then return end
    pcall(function()
      local list, n = state.facts.table or {}, 0
      for _ in pairs(list) do n = n + 1 end
      if n > 40 then list = {} end
      state.facts.table = list
      local plate, solid, seen, r = plateIn(o), boundsOf(o), boundsOf(o, true), o.getRotation()
      local now = plate and sizeOf(plate)
      list[o.getGUID()] = string.format("%s %.3f x%.2f, base %s, solid %.2f %.2f, seen %.2f %.2f, y %.2f, lean %.0f %.0f", tostring(look.body), s, wider, now and string.format("%.3f", now.x) or "-", solid.x, solid.y, seen.x, seen.y, o.getPosition().y, r.x, r.z)
    end)
  end, 2)
end

--- Größe, Farbe, Anzeige und Vorderseite einer getauschten Figur einstellen
local function dress(o, kind, look)
  local guid, fit = o.getGUID(), fitOf(kind, look)
  if bodies[guid] ~= o then gone[guid], dressed[guid], bodies[guid] = nil, nil, o end
  if look.twin then
    -- steht schon genauso da wie die Miniatur des Mods; der Würfel muss nur wissen, wohin sie schaut
    turned[guid], dressed[guid] = look.turn, styleOf(look, fit)
    return remember(o, look, look.scale, 1)
  end
  local s, wider = scaleOf(look, fit)
  if fit.loose and (wider ~= 1 or dressed[guid]) then
    local plate = plateIn(o)
    if not plate or not resize(plate, fit.unit, wider) then
      -- hier klappt es doch nicht: dann eben die ganze Figur
      fit.loose = nil
      s, wider = scaleOf(look, fit)
    end
  end
  local height, bar = barOf(fit, s)
  -- falsche Größe oder von einer zu großen Nachbarin umgestoßen: gerade hinstellen
  if math.abs(o.getScale().x - s) > 0.005 or not dressed[guid] and leaning(o) > 2 then
    local p, floor = o.getPosition(), bottom(o)
    o.setScale({ s, s, s })
    stand(o, p.x, floor + (fit.sole or 0) * s + 0.02, p.z)
  end
  if not FH.piece(o) then
    pcall(function()
      o.UI.setAttribute("Frame", "scale", bar .. " " .. bar)
      o.UI.setAttribute("Frame", "position", "0 0 -" .. height)
    end)
  end
  if look.model ~= "own" or look.color ~= "plain" then
    pcall(paint, o, look.body, tintOf(look)) -- auch "plain": vielleicht ist von einem früheren Würfel noch eine Farbe übrig
  end
  if look.model == "own" and (look.color ~= "plain" or dressed[guid]) then
    -- das Plättchen einer eigenen Figur zeigt die Farbe des Mods (gelb = Elite), die darf hier niemand übermalen
    pcall(function() o.setColorTint(o.getColorTint()) end)
  end
  local off = {}
  for i, id in ipairs(fit.stray or {}) do off[i] = id end
  off[#off + 1] = look.hide
  pcall(hide, o, off)
  if turned[guid] and turned[guid] ~= look.turn then F.face(o, F.heading(o), look.turn) end
  local notes = notesOf(o)
  if notes and (notes.mode == true) ~= (look.mode == true) and o.RPGFigurine then
    pcall(function() o.RPGFigurine.changeMode() end)
    notes.mode = look.mode == true
    o.setGMNotes(MARKER .. JSON.encode(notes))
  end
  turned[guid], dressed[guid] = look.turn, styleOf(look, fit)
  remember(o, look, s, wider)
end

--- In welche Richtung schaut die Figur? (Grad, 0 = vom Spieler weg)
function F.heading(o)
  local guid, body = o.getGUID(), Limbs.body(o)
  return (o.getRotation().y + (body and body.aim or state.face[guid] or 0) - (turned[guid] or 0)) % 360
end

--- Anzeige der Figur zu den Spielern drehen; der Mod richtet sie nur nach, wenn ein Spieler die Figur dreht. y = Drehung des Gegenstands
local function facePlayers(o, y)
  if FH.piece(o) then return end -- das besorgt in Frosthaven der Mod
  pcall(function() o.UI.setAttribute("Frame", "rotation", (y - 90) .. " 270 90") end)
  Wait.time(function() if o ~= nil then pcall(function() o.call("onRotate") end) end end, 0.6)
end

--- Nächste gerade Stellung: Auf der Leiste eines schräg gedrehten Gegenstands kommen in Tabletop Simulator 2.0 keine Klicks an
local function straight(y) return math.floor(y / 90 + 0.5) * 90 % 360 end

--- Den Gegenstand selbst gerade rücken. Kann sich sein Körper auf dem Plättchen drehen, schaut er danach in dieselbe Richtung wie vorher.
--- Rückgabe: war das nötig?
function F.square(o)
  local y, body = o.getRotation().y, Limbs.body(o)
  local goal = straight(y)
  local off = (y - goal + 540) % 360 - 180
  if math.abs(off) < 0.4 then return false end
  if body then
    Limbs.aim(body, body.aim + off)
    o.setRotation({ 0, goal, 0 })
  else o.setRotationSmooth({ 0, goal, 0 }, false, true) end
  facePlayers(o, goal)
  return true
end

--- Vorderseite in eine Richtung drehen (Grad, 0 = vom Spieler weg). Wer aus einem Stück ist, schafft das nur ungefähr
function F.face(o, angle, turn)
  turn = turn or turned[o.getGUID()] or 0
  local body = Limbs.body(o)
  if body then
    F.square(o)
    return Limbs.turn(body, angle + turn - o.getRotation().y)
  end
  local y = straight(angle + turn)
  o.setRotationSmooth({ 0, y, 0 }, false, true)
  facePlayers(o, y)
end

local function angleTo(p, x, z) return math.deg(math.atan2(x - p.x, z - p.z)) end

function F.faceTo(o, x, z)
  local p = o.getPosition()
  if (p.x - x) ^ 2 + (p.z - z) ^ 2 > 0.1 then F.face(o, angleTo(p, x, z)) end
end

--- Richtung, in die eine frisch getauschte Figur schaut: zum nächsten Gegner, sonst zu den Spielern
local function firstLook(o, p)
  local best, angle = 12 ^ 2, 180
  for _, tag in ipairs(hasTag(o, "Enemy") and { "Character", "Summon" } or { "Enemy" }) do
    for _, f in ipairs(getObjectsWithTag(tag)) do
      local q = f.getPosition()
      local d = (q.x - p.x) ^ 2 + (q.z - p.z) ^ 2
      if d < best and d > 0.5 and q.y > MIN_Y and not isContainer(f) then best, angle = d, angleTo(p, q.x, q.z) end
    end
  end
  return angle
end

-- ---------------------------------------------------------------- Tauschen

--- Alle Merker auf den neuen Körper umstellen
local function relink(guid, new)
  local now = new.getGUID()
  local function fix(f)
    if f and f.guid == guid then f.obj, f.guid = new, now end
  end
  for _, m in ipairs(history) do
    fix(m.fig)
    fix(m.focus)
    for _, j in ipairs(m.journal) do fix(j.fig) end
  end
  if pending then fix(pending.fig) end
  F.stayed(guid)
  if now == guid then return end
  for _, m in ipairs(history) do for _, e in ipairs(m.run and m.run.queue or {}) do if e.guid == guid then e.guid = now end end end
  for _, e in ipairs(run and run.queue or {}) do if e.guid == guid then e.guid = now end end
  for _, t in ipairs({ state.seen, state.age, state.marks, state.icons, state.boost, state.perched, state.summons, state.face, state.young, state.spared, state.veil, state.steps }) do t[now], t[guid] = t[guid], nil end
  for _, c in ipairs(state.called) do c.old[now] = c.old[guid] end
end

F.relink = relink

--- Hat der Mod diese Figur fertig eingerichtet? Begleiter eines Szenarios verraten es nicht: In Frosthaven haben sie gar kein Skript, in Gloomhaven
--- ein anderes
local function furnished(o)
  if o.spawning or o.loading_custom then return false end
  if not hasTag(o, "Enemy") and not hasTag(o, "Character") and not hasTag(o, "Summon") then return true end
  local ok, loaded = pcall(function() return o.call("isOnLoadFinished") end)
  return ok and loaded == true
end

--- Körper aus Daten entstehen lassen und warten, bis das Skript des Mods darin läuft. Rückgabe: Objekt oder nil
local function build(data, pos, angle)
  local new = nil
  local ok = pcall(function() new = spawnObjectData({ data = data, position = pos, rotation = { 0, angle, 0 } }) end)
  if not ok or new == nil then return nil end
  local limit = Time.time + 6
  pause()
  while new ~= nil and Time.time < limit do
    if furnished(new) then break end
    pause()
  end
  return new
end

--- Körper einer eigenen Figur. name = unter diesem Namen kennt der Würfel sie; common = auf dem gemeinsamen Plättchen, auch wenn es eins der Klasse gibt.
--- aim = so weit ist der Körper gegen den Gegenstand gedreht
local function bodyOf(own, name, common, aim)
  if own.data then return JSON.decode(own.data) end
  local plate, parts = plateOf(own, not common and name or nil), Limbs.children(own, nil, nil, aim)
  if plate and state.own[GROUND .. name] then parts[#parts + 1] = Limbs.ground(state.own[GROUND .. name], own, aim) end
  return { Name = "Custom_Model", CustomMesh = { MeshURL = plate and plate.mesh or own.mesh, DiffuseURL = plate and plate.image or own.image, NormalURL = "", ColliderURL = own.solid, Convex = true, MaterialIndex = 1, TypeIndex = 1,
    CustomShader = { SpecularColor = { r = 1, g = 1, b = 1 }, SpecularIntensity = 0, SpecularSharpness = 2, FresnelStrength = 0 }, CastShadows = true }, ChildObjects = parts }
end

--- Körper eines Zwillings: alles vom Original, nur besteht das Netz aus Einzelteilen. plate = statt der grauen Scheibe des Mods steht er auf diesem
--- Plättchen; Felsen oder Kristalle, die bei der Miniatur auf dem Boden liegen, kommen als eigenes Teil dazu
local function twinOf(own, was, tint, plate, aim)
  local body = {}
  for k, v in pairs(was) do body[k] = v end
  body.CustomMesh = {}
  for k, v in pairs(was.CustomMesh or {}) do body.CustomMesh[k] = v end
  body.CustomMesh.MeshURL = own.mesh
  body.ChildObjects = Limbs.children(own, was.CustomMesh or {}, tint, aim)
  if plate then
    body.CustomMesh.MeshURL, body.CustomMesh.DiffuseURL, body.CustomMesh.NormalURL = plate.mesh, plate.image, ""
    body.CustomMesh.CustomShader = { SpecularColor = { r = 1, g = 1, b = 1 }, SpecularIntensity = 0, SpecularSharpness = 2, FresnelStrength = 0 }
    for _, mesh in ipairs(plate.parts or {}) do table.insert(body.ChildObjects, Limbs.relic(mesh, own, was.CustomMesh or {}, tint, aim)) end
  end
  return body
end

--- Eine Figur zieht in einen anderen Körper um (look = nil: zurück zum Original). again = sie bekommt denselben noch einmal, frisch aufgebaut,
--- "soft": und der neue bleibt danach unberührt
--- Rückgabe: true, wenn es geklappt hat
local function exchange(o, kind, look, again)
  local fit = nil
  if look then
    if look.model == "own" then fit = fitOf(kind, look) else fit = measure(look.model) end
    if not fit then return false end
    if o == nil then return true end
  end
  local guid, p, notes = o.getGUID(), o.getPosition(), notesOf(o)
  -- ein Begleiter in Frosthaven: Was der Mod über ihn weiß, steht erst danach in seinem Zustand
  local piece = FH.piece(o) ~= nil
  if piece then FH.notes(true) end
  if o == nil then return true end
  local limb = Limbs.of(o)
  local old, floor = o.getData(), limb and p.y - limb.foot or bottom(o)
  -- zwischen einem Original und seinem Zwilling (oder dessen neuer Fassung) ändern sich weder Lage noch Anzeige, und auch nicht, wenn ein Original nur
  -- neu aufgestellt wird
  local yaw, same = o.getRotation().y, look and look.twin and (not notes or notes.twin) or not look and (notes and notes.twin or not notes and again)
  local ok, saved = pcall(function() return not piece and o.call("onSave") end)
  if piece then old.LuaScriptState = o.script_state elseif ok and type(saved) == "string" and saved ~= "" then old.LuaScriptState = saved end

  -- neuer Körper. renew = die Figur war schon eine aus dem Paket und bekommt nur ihre neue Fassung
  local new, s, y, own, name = {}, 1, p.y, nil, nil
  if look and look.model == "own" and not look.twin then own, name = ownOf(kind) end
  local renew = again or own and notes ~= nil and not notes.twin and tostring(notes.model):sub(1, 3) == "own"
  -- Wohin schaut sie danach? Besteht sie aus Einzelteilen, dreht sich ihr Körper auf dem Plättchen und der Gegenstand steht gerade
  local limbed = look and (look.twin or own and own.rig and own.parts) and not Limbs.stiff()
  local body = Limbs.body(o)
  local model, was = yaw, body and body.aim or state.face[guid] or 0
  if same or renew then model = yaw + was elseif look then model = (look.twin and F.heading(o) or firstLook(o, p)) + look.turn end
  local angle = look and straight(limbed and yaw or model) or same and (notes and straight(model) or yaw) or notes and notes.angle or 180
  local aim = limbed and (model - angle + 540) % 360 - 180 or 0
  -- Ob das Spiel Modelle spiegelt, ist nur an einer Figur zu messen, deren Körper noch gerade auf dem Plättchen steht. Gedreht wird er dann gleich danach
  local first = state.mirror and aim or 0
  if look then
    if look.twin then new = twinOf(look.twin, notes and notes.rest or old, notes and notes.tint or old.ColorDiffuse, look.plate, first)
    elseif own then for k, v in pairs(bodyOf(own, name, look.common, first)) do new[k] = v end
    else new.Name = "rpg_" .. look.model end
    s = scaleOf(look, fit)
    if fit.sole then y = floor + fit.sole * s + 0.02 end
    new.Transform = { posX = p.x, posY = y, posZ = p.z, rotX = 0, rotY = 0, rotZ = 0, scaleX = s, scaleY = s, scaleZ = s }
  elseif again and not notes then
    for k, v in pairs(old) do new[k] = v end
  elseif notes then
    for k, v in pairs(notes.rest) do new[k] = v end
    new.Transform = { posX = p.x, posY = y, posZ = p.z, rotX = 0, rotY = 0, rotZ = 0, scaleX = notes.scale, scaleY = notes.scale, scaleZ = notes.scale }
  else
    return false
  end
  for k in pairs(OWN) do new[k] = old[k] end
  -- die Lage von Einzelteilen gibt das Spiel nur bei Gegenständen mit einem Skript her: Begleiter in Frosthaven haben keins und bekommen ein leeres
  if piece then new.LuaScript = look and "--" or "" end
  if not look and notes and notes.rest.States and not new.States then new.States = notes.rest.States end -- von einem älteren Würfel getauscht
  -- ein Boss bekommt sein kräftiges Rot nur auf dem hellen Plättchen, und die Figur des Mods wieder dessen Farbe
  local bright = look and look.model == "own" and not look.twin and plateOf(ownOf(kind)) ~= nil
  local red = bright and bossRed(old.ColorDiffuse) and BOSS or not bright and near3(old.ColorDiffuse, BOSS) and MOD_BOSS
  if FH.on() then red = red or bright and near3(old.ColorDiffuse, MOD_ELITE) and ELITE or not bright and near3(old.ColorDiffuse, ELITE) and MOD_ELITE
  else red = red or bright and near3(old.ColorDiffuse, MOD_BLUE) and BLUE or not bright and near3(old.ColorDiffuse, BLUE) and MOD_BLUE end
  if red then new.ColorDiffuse = { r = red[1], g = red[2], b = red[3] } end
  -- bis sie fertig ist, steht die neue Figur fest an ihrem Platz: so fällt sie auf niemanden
  local soft = again == "soft"
  new.Locked = not soft or old.Locked == true

  -- Notizen für den Rückweg
  if look and not notes then
    notes = { rest = {}, scale = old.Transform.scaleX, angle = o.getRotation().y, gm = old.GMNotes, memo = piece and old.Memo or nil }
    for k, v in pairs(old) do if not OWN[k] and k ~= "Transform" and k ~= "GMNotes" then notes.rest[k] = v end end
  end
  if look then
    notes.model, notes.mode, notes.twin = look.body, false, look.twin and true or nil
    -- das Plättchen eines Helden zeigt seine eigenen Farben. Der Grauton des Mods gehört zur Miniatur und wartet in den Notizen
    if look.plate then notes.tint, new.ColorDiffuse = notes.tint or old.ColorDiffuse, { r = 1, g = 1, b = 1 }
    elseif notes.tint then new.ColorDiffuse, notes.tint = notes.tint, nil end
  elseif notes and notes.tint then
    new.ColorDiffuse = notes.tint
  end
  new.GMNotes = look and MARKER .. JSON.encode(notes) or notes and notes.gm or not notes and old.GMNotes or ""

  -- Anzeige des Mods an die neue Größe anpassen
  local bar, extra = "0.2", ""
  if look and not look.twin then
    local height, width = barOf(fit, s)
    bar = width
    -- der Mod rechnet sich selbst eine Höhe aus; was fehlt, kommt als Zuschlag dazu. Bei den Helden steht sie fest im Skript
    local fixed = (look.hero or not hasTag(o, "Enemy") and not hasTag(o, "Summon")) and tonumber((new.LuaScript or ""):match("\nFrameOffset%s*=%s*(%d+)"))
    extra = "\"frameAdjust\":" .. (fixed and height - fixed or math.max(1, height - math.floor(math.max(fit.tall * s * s * 120, 120)))) .. ","
  end
  if piece then
    -- die Höhe der Anzeige steht im Memo, die Anzeige selbst baut der Mod neu
    local ok_, memo = pcall(function() return JSON.decode(old.Memo or "") end)
    memo = ok_ and type(memo) == "table" and memo or {}
    if look then memo.frameOffset = barOf(fit, s) end
    new.Memo, new.XmlUI = look and JSON.encode(memo) or notes and notes.memo or old.Memo, ""
  elseif not same then
    new.LuaScriptState = (new.LuaScriptState or ""):gsub("\"frameAdjust\":%-?[%d%.]+,?", ""):gsub("^%s*{", function(a) return a .. extra end, 1):gsub(",%s*}$", "}")
    new.XmlUI = (new.XmlUI or ""):gsub("(id=\"Frame\" scale=\")[^\"]*", function(a) return a .. bar .. " " .. bar end, 1)
  end
  local summoned = uiOn(o.UI, "summonIcon") or F.summoned(guid)
  if summoned then new.XmlUI = new.XmlUI:gsub("(id=\"summonIcon\" active=\")%a*", function(a) return a .. "true" end, 1) end

  local hovering = hasTag(o, "Soft-Lock")
  Limbs.forget(guid)
  destroyObject(o)
  -- die Kennung wird erst frei, wenn der alte Körper wirklich weg ist
  local limit = Time.time + 2
  repeat pause() until getObjectFromGUID(guid) == nil or Time.time > limit
  pause()
  state.face[guid] = aim ~= 0 and aim or nil
  local made = build(new, { p.x, y, p.z }, angle)
  local good = made ~= nil
  Limbs.forget(guid)
  if not good then
    -- lieber wieder der alte Körper als gar keiner
    old.GMNotes, state.face[guid] = old.GMNotes or "", was ~= 0 and was or nil
    made = build(old, { p.x, p.y, p.z }, notes and notes.angle or 180)
    if made == nil then
      broadcastToAll(tx("fig_lost", { name = old.Nickname }), RED)
      return false
    end
  end
  relink(guid, made)
  dressed[guid], turned[guid], gone[guid], bodies[guid], real[guid], minis[guid] = nil, nil, nil, nil, nil, nil
  if summoned then F.signed(made) end
  if good and look then dress(made, kind, look) end
  if not soft then stand(made, p.x, made.getPosition().y + floor - bottom(made) + 0.02, p.z) end
  if hovering then made.use_gravity = false end
  if not soft then made.setLock(old.Locked == true) end
  if not good then failed[made.getGUID()] = look and look.body or "standee" end
  if good and look and (look.twin or look.hero) then
    -- fehlen die Dateien der Einzelteile auf diesem Rechner, wäre nur das Plättchen zu sehen: dann lieber wieder das Original
    local wait = Time.time + 4
    while made ~= nil and boundsOf(made, true).y < 0.25 and Time.time < wait do pause() end
    if made ~= nil and boundsOf(made, true).y < 0.25 and exchange(made, kind, nil) then
      failed[guid] = look.body
      if not minis.missing then say(tx("mini_missing"), GOLD) end
      minis.missing = true
    end
  end
  return good
end

--- Steht die Figur ruhig auf dem Tisch?
local function settled(o)
  return o.getPosition().y > MIN_Y and not isContainer(o) and o.held_by_color == nil and not o.spawning and not o.isSmoothMoving()
end

local guests, asked = {}, -99
--- Figuren, die ein Szenario mitbringt und für die der Würfel einen eigenen Körper hat
local function guestsHere()
  if Time.time - asked > 2.5 or Time.time < asked then
    guests, asked = {}, Time.time
    for _, o in ipairs(resting() and {} or getObjectsWithTag(FH.on() and "Terrain" or "Has Stats")) do
      if not isContainer(o) and not hasTag(o, "Enemy") and not hasTag(o, "Character") and not hasTag(o, "Summon") and (not FH.on() or (FH.piece(o) or {}).type == "figure") then
        local own = ownOf(kindFor(o))
        if own and own.mesh then guests[#guests + 1] = o end
      end
    end
  end
  for i = #guests, 1, -1 do if guests[i] == nil then table.remove(guests, i) end end
  return guests
end

--- Alle Figuren des Mods, die auf dem Tisch stehen: { o, kind, tag, notes, look = Aussehen, das sie haben sollen }
local function figuresOnTable()
  local list, sheets, known = {}, sheetInfo(), {}
  for _, tag in ipairs({ "Enemy", "Character", "Summon", "Guest" }) do
    for _, o in ipairs(tag == "Guest" and guestsHere() or getObjectsWithTag(tag)) do
      if not known[o.getGUID()] and settled(o) and not F.playing(o) and not state.down[o.getGUID()] then
        known[o.getGUID()] = true
        local kind, notes = kindFor(o, sheets), notesOf(o)
        list[#list + 1] = { o = o, kind = kind, tag = tag, notes = notes, look = wanted(o, kind, notes) }
      end
    end
  end
  return list
end

--- Merken, wo die Figuren stehen, bevor getauscht wird. Wer da schon schief oder halb auf dem Nachbarfeld steht, zählt nicht ...
local function placesOf(list)
  local places = {}
  for _, f in ipairs(list) do
    local p, proper = f.o.getPosition(), leaning(f.o) < 3
    for _, g in ipairs(list) do
      local q = g.o.getPosition()
      if g ~= f and (p.x - q.x) ^ 2 + (p.z - q.z) ^ 2 < 1.3 ^ 2 then proper = false end
    end
    if proper then places[f.o.getGUID()] = { x = p.x, z = p.z, floor = bottom(f.o) } end
  end
  return places
end

--- ... und zurückstellen, was dabei verrutscht oder umgefallen ist. Was ein Spieler inzwischen in der Hand hatte, bleibt, wo es ist
local function tidy(places)
  for guid, was in pairs(places) do
    local o = not touched[guid] and getObjectFromGUID(guid)
    if o and o.held_by_color == nil and not o.spawning and not isContainer(o) then
      local p = o.getPosition()
      if (p.x - was.x) ^ 2 + (p.z - was.z) ^ 2 > 0.12 ^ 2 or leaning(o) > 5 then
        o.setRotation({ 0, o.getRotation().y, 0 })
        stand(o, was.x, p.y + was.floor - bottom(o) + 0.02, was.z)
      end
    end
  end
end

-- ---------------------------------------------------------------- Figurenpaket

local pack = { since = {}, news = nil } -- seit wann eine Vorlage schon ohne sichtbaren Körper dasteht; Zeitpunkt der letzten Neuigkeit

--- Kurze Kennung aus den Adressen: gleiche Figur, gleiche Kennung, auch in einem anderen Würfel
local function idOf(text)
  local h = 5381
  for i = 1, #text do h = (h * 33 + text:byte(i)) % 16777213 end
  return "p" .. string.format("%.0f", h)
end

--- Die Adressen eines eigenen Modells. Version 2 des Spiels hat den Import umgebaut: sollten die gewohnten Angaben einmal fehlen,
--- stehen sie noch in den gespeicherten Daten
local function addresses(o)
  local c = {}
  pcall(function() c = o.getCustomObject() or {} end)
  if type(c) ~= "table" or (c.mesh or "") == "" then
    c = {}
    pcall(function() local d = o.getData().CustomMesh c = { mesh = d.MeshURL, diffuse = d.DiffuseURL, collider = d.ColliderURL } end)
  end
  return c
end

--- Ausgabe des Pakets, aus dem eine Vorlage stammt: das Kennzeichen endet ab der zweiten auf "-2", "-3" ...
local function edition(o)
  for e = 19, 2, -1 do if hasTag(o, PACK .. "-" .. e) then return e end end
  return 1
end

--- Die Vorlagen auf dem Tisch, eine je Art: { kind, o, tall, ed }. Von den Figuren gibt es mehrere Ausgaben; stehen verschiedene da,
--- gilt die neueste. Bei doppelten bleibt es bei der, die der Würfel schon kennt
local function templates(tag)
  local best, list = {}, {}
  for _, o in ipairs(getObjectsWithTag(tag)) do
    local kind, tall, rig = (o.getGMNotes() or ""):match("^([^|]*)|([%d%.]+)|?(.*)$")
    if kind and not isContainer(o) and not o.spawning then
      local ed, b, known = edition(o), best[kind], false
      local own = state.own[kind]
      if b and ed == b.ed and own and own.mesh then known = addresses(o).mesh == own.mesh end
      if not b then
        b = { kind = kind }
        best[kind], list[#list + 1] = b, b
      end
      if not b.o or ed > b.ed or known then b.o, b.tall, b.ed, b.rig = o, tonumber(tall), ed, rig ~= "" and rig or nil end
    end
  end
  return list
end

--- Vorlagen des Figurenpakets, die auf dem Tisch stehen, in den Würfel übernehmen. Nach dem Hochladen in die Steam Cloud haben sie
--- neue Adressen, dann gelten die
local function adopt()
  local list, broken, private = templates(PACK), 0, 0
  if #list == 0 and not pack.news then return end
  local total = 0
  for _, t in ipairs(list) do
    local kind, guid = t.kind, t.o.getGUID()
    if not F.modern(kind, {}) then
      -- gehört zu einer Fassung, die dieses Teil noch brauchte
    elseif boundsOf(t.o, true).y < (kind:sub(1, 1) == GROUND and 0.01 or t.rig and 0.05 or 0.25) then -- bei beweglichen Figuren zählt vielleicht nur das Plättchen
      -- lädt noch, oder die Dateien fehlen
      pack.since[guid] = pack.since[guid] or Time.time
      if Time.time - pack.since[guid] > 12 then broken = broken + 1 end
    else
      pack.since[guid] = nil
      local c = addresses(t.o)
      local mesh, image, solid, own = c.mesh or "", c.diffuse or "", c.collider or "", state.own[kind]
      if mesh ~= "" and image ~= "" and not (own and (own.data or (own.ed or 1) > t.ed)) then
        total = total + 1
        if (mesh .. image .. solid):find(PRIVATE, 1, true) or not (mesh:find("^https?://") and image:find("^https?://")) then private = private + 1 end
        if not own or own.mesh ~= mesh or own.image ~= image or own.solid ~= solid then
          -- was für die Figur des Spiels eingestellt war (Größe, Farbe, Drehung), passt nicht zu einem neuen Körper
          if not own and state.looks[kind] and state.looks[kind].model ~= "standee" then state.looks[kind] = nil end
          local parts, speck = nil, nil
          if t.rig then parts, speck = Limbs.read(t.o, t.rig) end
          state.own[kind] = F.modern(kind, { id = idOf(mesh .. image), mesh = mesh, image = image, solid = solid, tall = t.tall, ed = t.ed > 1 and t.ed or nil, rig = parts and t.rig or nil, parts = parts, speck = speck })
          pack.news = Time.time
        end
      end
    end
  end
  if broken > 0 and broken ~= pack.broken then pack.news = Time.time end
  pack.broken = broken
  if pack.news and Time.time - pack.news > 3 then
    pack.news = nil
    if broken > 0 then say(tx("pack_broken", { n = broken }), RED) end
    if total > 0 then say(tx(private > 0 and "pack_private" or "pack_done", { n = total, m = private }), private > 0 and GOLD or GREEN) end
  end
end

--- Bewegliche Figuren an die Hand nehmen, sobald ihre Teile da sind
function F.join(list)
  for _, o in ipairs(list) do
    if not Limbs.body(o) and F.is3D(o) and not o.spawning then
      local notes = notesOf(o)
      local id = notes and tostring(notes.model):match("^own([^+]+)")
      if id then for _, own in pairs(state.own) do if own.id == id then Limbs.attach(o, own.rig) break end end end
    end
  end
end

--- Vorführung auf einem leeren Tisch: Die Vorlagen zeigen alle Bewegungen, immer wieder. Stehen mehr da, als sich auf einmal bewegen sollen, kommen sie
--- gruppenweise an die Reihe, die nächsten am Würfel zuerst. Rückgabe: { n = Figuren auf dem Tisch, groups = Gruppen }, n = 0: keine lässt sich bewegen
local showing, turns = false, 0
function F.show(most)
  if showing or not state.motion then return end
  showing = true
  local c, near = self.getPosition(), {}
  for _, tag in ipairs({ SHOW, PACK }) do
    for _, t in ipairs(templates(tag)) do
      if t.rig then
        local p = t.o.getPosition()
        near[#near + 1] = { t = t, d = math.floor((p.x - c.x) ^ 2 + (p.z - c.z) ^ 2 + 0.5), id = t.o.getGUID() }
      end
    end
  end
  table.sort(near, function(a, b) if a.d ~= b.d then return a.d < b.d end return a.id < b.id end)
  local cast, long, size = {}, 0, most or 12
  local groups = math.max(1, math.ceil(#near / size))
  local first = (turns % groups) * size
  for i = first + 1, math.min(first + size, #near) do
    local f = Limbs.attach(near[i].t.o, near[i].t.rig)
    if f then cast[#cast + 1] = f end
  end
  for i, f in ipairs(cast) do Wait.time(function() if Limbs.of(f.o) == f then long = math.max(long, Limbs.show(f, 7)) end end, 0.3 * i) end
  Wait.time(function() showing = false end, #cast > 0 and 34 or 1.5)
  if #cast > 0 or turns > 0 then turns = turns + 1 end
  return { n = #cast > 0 and #near or 0, groups = groups }
end
function F.movable() return Limbs.count(), Limbs.stiff() end
function F.again() Limbs.again() end
function F.calm() Limbs.calm() end
--- Die Haltung der Figuren für Mitspieler noch einmal senden; schneller, wenn gerade jemand dazugekommen ist
function F.remind() Limbs.remind() end
function F.joined() Limbs.hurry() end

local askew = {} -- GUID -> Drehung des Gegenstands beim letzten Hinsehen
local fresh = {} -- GUIDs, die noch einmal neu entstehen sollen, obwohl sie richtig aussehen
--- Rechtsklick: alle Figuren einmal neu aufbauen, falls das Spiel an einer etwas verschluckt hat
function F.renew() for _, f in ipairs(figuresOnTable()) do fresh[f.o.getGUID()] = true end end

--- Regelmäßiger Blick auf den Tisch: neue Figuren tauschen, umgestellte neu einkleiden
function F.step()
  if busy or prompt or resting() then return end
  try(adopt)
  local jobs, now, unmeasured, list = {}, {}, {}, figuresOnTable()
  mixTints(list)
  for _, f in ipairs(list) do
    local guid, look = f.o.getGUID(), f.look
    local want = look and look.body or "standee"
    if want ~= (f.notes and f.notes.model or "standee") then
      -- frisch aufgestellte Figuren erst vom Mod fertig einrichten lassen
      now[guid] = waiting[guid] or Time.time
      if failed[guid] ~= want and Time.time - now[guid] >= 1.5 and furnished(f.o) and (f.tag == "Guest" or f.o.getDescription() ~= "") then jobs[#jobs + 1] = { guid = guid, kind = f.kind } end
    elseif fresh[guid] then jobs[#jobs + 1] = { guid = guid, kind = f.kind, again = true }
    elseif look then
      local fit = fitOf(f.kind, look)
      if look.model ~= "own" and fit.method ~= METHOD then
        unmeasured[look.model] = true -- von einem älteren Würfel getauscht
      elseif dressed[guid] ~= styleOf(look, fit) or bodies[guid] ~= f.o then
        try(dress, f.o, f.kind, look)
      elseif (slipped[guid] or 0) < 5 and slippedOf(f.o, look, fit) then
        slipped[guid] = (slipped[guid] or 0) + 1
        try(dress, f.o, f.kind, look)
      end
      -- der Mod hat einem Boss wieder sein dunkles Rot gegeben, zum Beispiel beim Laden
      if look.model == "own" and not look.twin and plateOf(ownOf(f.kind)) then
        local tint = f.o.getColorTint()
        if bossRed(tint) then f.o.setColorTint(BOSS) elseif near3(tint, FH.on() and MOD_ELITE or MOD_BLUE) then f.o.setColorTint(FH.on() and ELITE or BLUE) end
      end
      -- hat ein Spieler den Gegenstand schräg gedreht oder kommt er so von einem älteren Würfel: gerade rücken, ihr Körper schaut weiter in dieselbe
      -- Richtung. Zweimal hinsehen, vielleicht dreht er sich gerade noch
      if Limbs.body(f.o) and not F.unsettled(f.o) then
        local y = f.o.getRotation().y
        if askew[guid] and math.abs((askew[guid] - y + 540) % 360 - 180) < 0.2 then F.square(f.o) end
        askew[guid] = y
      end
    end
  end
  waiting = now
  if next(unmeasured) then
    return begin(function()
      for model in pairs(unmeasured) do if not measure(model) then state.fit[model] = { method = METHOD, disc = PLATE[model] or DISC, tall = 1.5 * (PLATE[model] or DISC), wide = PLATE[model] or DISC } end end
    end)
  end
  if #jobs == 0 then return end
  begin(function()
    local done, bad = 0, {}
    touched = {}
    local places = placesOf(list)
    if #jobs > 3 then say(tx("fig_start", { n = #jobs }), GREY) end
    for _, j in ipairs(jobs) do
      tidy(places)
      local o = getObjectFromGUID(j.guid)
      if o ~= nil and settled(o) then
        local name, look = o.getName(), wanted(o, j.kind, notesOf(o))
        fresh[j.guid] = nil
        if exchange(o, j.kind, look, j.again) then done = done + 1 else
          bad[#bad + 1] = name
          failed[j.guid] = look and look.body or "standee"
        end
      end
    end
    -- einmal zur Ruhe kommen lassen und nachsehen
    waitFor(0.6)
    tidy(places)
    if done > 0 then say(tx(done == 1 and "fig_one" or "fig_many", { n = done }), GREY) end
    if #bad > 0 then say(tx("fig_bad", { list = table.concat(bad, ", ") }), GOLD) end
  end)
end

--@include limbs.lua
--@include motion.lua
--@include cure.lua

-- ---------------------------------------------------------------- Angriff und Bewegung

--- Angriff vorführen: eingebaute Figuren haben eine Animation, eigene Modelle vielleicht, sonst ein kurzer Ausfallschritt
local function swing(o, x, z)
  if o.RPGFigurine then return pcall(function() o.RPGFigurine.attack() end) end
  local played = false
  pcall(function()
    for _, e in ipairs(o.AssetBundle.getTriggerEffects() or {}) do
      if not played and e.name:lower():find("attack") then
        o.AssetBundle.playTriggerEffect(e.index)
        played = true
      end
    end
  end)
  if played then return end
  local p = o.getPosition()
  local d = math.max(0.1, math.sqrt((x - p.x) ^ 2 + (z - p.z) ^ 2))
  o.setPositionSmooth({ p.x + (x - p.x) / d * 0.45, p.y + 0.15, p.z + (z - p.z) / d * 0.45 }, false, true)
  Wait.time(function()
    if o == nil then return end
    o.setPositionSmooth({ p.x, p.y, p.z }, false, true)
    F.shifted(o)
  end, 0.35)
end

--- Zum Ziel drehen und zuschlagen (nur innerhalb der Coroutine)
function F.strike(o, targets, times)
  if not F.is3D(o) and not state.motion then return end
  local n = 0
  for _, t in ipairs(targets) do
    for _ = 1, times or 1 do
      n = n + 1
      if n > 4 or o == nil or t == nil then return end
      local q = t.getPosition()
      if state.motion then
        local limit = Time.time + 1.5
        while o ~= nil and not F.lively(o) and Time.time < limit do pause() end
        if o == nil or not F.swing(o, q.x, q.z) then return end
        struckAt = Time.time
        F.ended(o)
        waitFor(0.25)
      else
        F.faceTo(o, q.x, q.z)
        waitFor(0.45)
        if o == nil then return end
        swing(o, q.x, q.z)
        waitFor(1.2)
      end
    end
  end
end

--- Greift gerade ein Spieler an? Dann führt seine Figur den Schlag vor. Beschwörungen handeln vor ihrer Klasse,
--- der erste Treffer in ihrer Reichweite gehört deshalb ihnen. after wird im Augenblick des Treffers gerufen. Rückgabe: schlägt jemand zu?
local function answer(who, victim, after)
  if struckIn ~= auto.turn then struck, struckIn = {}, auto.turn end
  local hitter, helper, q = nil, nil, victim.getPosition()
  for _, tag in ipairs({ "Character", "Summon" }) do
    for _, o in ipairs(getObjectsWithTag(tag)) do
      if (F.is3D(o) or state.motion) and settled(o) then
        local name = kindFor(o)
        if name == who then hitter = o
        elseif not state.helpers and D.ownerOf(name) == who and not struck[o.getGUID()] then
          local p = o.getPosition()
          local far = round(math.sqrt((q.x - p.x) ^ 2 + (q.z - p.z) ^ 2) / HEX_W)
          if far <= math.max(1, tonumber(readState(o).range) or 1) then helper = o end
        end
      end
    end
  end
  hitter = helper or hitter
  if not hitter then return false end
  if state.motion then
    local p = hitter.getPosition()
    if not F.swing(hitter, q.x, q.z, function() after(p.x, p.z) end) then return false end
    struck[hitter.getGUID()] = true
    return true
  end
  struck[hitter.getGUID()] = true
  F.faceTo(hitter, q.x, q.z)
  Wait.time(function() if hitter ~= nil then swing(hitter, q.x, q.z) end end, 0.45)
end

--- Trefferpunkte beobachten: Spieler schlagen zu, Getroffene zucken zurück, und wer keine Punkte mehr hat, fällt um
local hurtAt, swungAt = {}, {} -- je GUID: wann zuletzt getroffen, wann zuletzt jemand nach ihr geschlagen hat
function F.watch()
  local now, victim, changes, list = {}, nil, {}, {}
  for _, tag in ipairs({ "Enemy", "Character", "Summon", "Guest" }) do
    for _, o in ipairs(tag == "Guest" and guestsHere() or getObjectsWithTag(tag)) do
      local guid = o.getGUID()
      local here = not isContainer(o) and o.getPosition().y > MIN_Y
      local hp = here and readHp(o) or nil
      if here then list[#list + 1] = o end
      local last = points[guid]
      if hp and last and hp ~= last then
        if tag == "Enemy" and hp < last and not victim then victim = o end
        if (hp <= 0) ~= (last <= 0) and o.RPGFigurine and (F.is3D(o) or state.motion) then pcall(function() o.RPGFigurine.die() end) end
        changes[#changes + 1] = { o = o, guid = guid, enemy = tag == "Enemy", late = tag == "Guest" and FH.on(), less = hp < last, dead = hp <= 0, risen = last <= 0 }
      end
      now[guid] = hp
    end
  end
  points = now
  for _, c in ipairs(changes) do if c.enemy and c.less and c.dead and c.o ~= nil then try(ACT.fallen, c.o) end end
  if not state.figures and not state.motion then return end
  local striker = victim and auto.who and not busy and auto.who or nil
  if striker and Time.time - (swungAt[victim.getGUID()] or -9) < 1.6 then striker = nil end -- mehrere Klicks sind ein Schlag
  if striker and CREW.struck(victim.getGUID()) then striker = nil end -- den Schlag hat schon eine Beschwörung vorgeführt
  if not state.motion then
    F.join(list)
    if striker then try(answer, striker, victim) end
    return
  end
  for _, c in ipairs(changes) do
    if c.enemy and not busy and c.o ~= nil then try(F.counted, c.o) end
    local x, z = nil, nil
    if not c.enemy and lastMove and lastMove.fig and lastMove.fig.obj ~= nil and Time.time - struckAt < 60 then
      -- wer zuletzt zugeschlagen hat, hat wohl auch getroffen
      local p = lastMove.fig.obj.getPosition()
      x, z = p.x, p.z
    end
    local function react(hx, hz)
      if c.o == nil then return end
      if c.dead then F.fall(c.o, hx or x, hz or z)
      elseif Time.time - (hurtAt[c.guid] or -9) > 0.9 then
        hurtAt[c.guid] = Time.time
        F.hit(c.o, hx or x, hz or z)
      end
    end
    if c.late then
      -- den Stand eines Begleiters in Frosthaven erfährt der Würfel erst mit Verspätung: Da zählt nur noch, ob er liegt oder steht
      if c.dead then F.fall(c.o) elseif c.risen then F.rise(c.o) end
    elseif c.less then
      local swung = false
      if striker and c.o == victim then
        swungAt[c.guid] = Time.time
        swung = try(answer, striker, victim, react)
      end
      if not swung then react() end
    elseif c.risen then F.rise(c.o)
    else F.cheer(c.o) end
  end
  F.moods(list)
end

--- Von Hand bewegte Figuren schauen danach in ihre Laufrichtung, außer der Spieler hat sie selbst gedreht. Bewegliche laufen schon unterwegs
function F.pickedUp(o)
  touched[o.getGUID()] = true
  F.grabbed(o)
  F.raisedBy(o)
  if busy or not F.is3D(o) then return end
  local limb = Limbs.of(o)
  if limb then try(Limbs.carry, limb, turned[o.getGUID()] or 0) end
  local p = o.getPosition()
  lifted[o.getGUID()] = { x = p.x, z = p.z, y = o.getRotation().y }
end
function F.dropped(o)
  local from, limb = F.is3D(o) and lifted[o.getGUID()], Limbs.of(o)
  F.byHand(o)
  F.putBack(o)
  --- Richtung, in die sie danach schaut; nil = sie bleibt, wie sie ist
  local function heading()
    if not from then return nil end
    local p = o.getPosition()
    local off = math.abs((o.getRotation().y - from.y + 180) % 360 - 180)
    return (p.x - from.x) ^ 2 + (p.z - from.z) ^ 2 > 0.8 and off < 5 and angleTo(from, p.x, p.z) or nil
  end
  if limb then try(Limbs.release, limb, heading()) end
  if not from then return end
  lifted[o.getGUID()] = nil
  Wait.time(function()
    if o == nil or o.held_by_color ~= nil then return end
    local yaw = heading()
    if limb and Limbs.of(o) == limb then try(Limbs.release, limb, yaw) end
    if yaw then F.face(o, yaw) end
  end, 0.5)
end

-- ---------------------------------------------------------------- Auswahl im Bedienfeld

--- Was für eine Art gerade wirklich gilt, so wie es das Bedienfeld zeigt; kept = die Miniatur des Mods bleibt stehen
local function current(kind, list)
  local look = chosen(kind)
  for _, f in ipairs(list or figuresOnTable()) do
    if f.kind == kind and look.anyway and stock(look.model) and piecesOf(f.o, f.notes) then look.anyway = nil end
    if f.kind == kind and sculpted(f.o, f.notes) then
      look.mini = true
      if look.model and not look.anyway and (state.flat or look.model ~= "own") then look.model, look.body, look.kept = nil, nil, true end
    end
    if f.kind == kind and piecesOf(f.o, f.notes) then look.pieces, look.live = true, f.look ~= nil and f.look.twin ~= nil end
  end
  if look.model then look.color = tintOf(look) end
  return look
end
F.chosen = current

--- Arten auf dem Tisch für die Liste im Bedienfeld: { kind, tag, look }
function F.kinds()
  local list, known, all = {}, {}, figuresOnTable()
  for _, f in ipairs(all) do
    if not known[f.kind] then
      known[f.kind] = true
      list[#list + 1] = { kind = f.kind, tag = f.tag, look = current(f.kind, all) }
    end
  end
  local order = { Enemy = 1, Character = 2, Summon = 3 }
  table.sort(list, function(a, b)
    local x, y = order[a.tag] or 9, order[b.tag] or 9
    if x ~= y then return x < y end
    return a.kind < b.kind
  end)
  return list
end

--- Name des ausgeblendeten Teils
function F.partName(look) return look.hide and look.hide:sub(3) or tx("part_none") end
function F.modelName(kind, look)
  if look.live then return tx("m_live") end
  if look.kept then return tx("m_kept") end
  if look.model == "own" then
    local name = ownOf(kind).name
    return name and name ~= "" and name or tx("m_own")
  end
  return tx("m_" .. (look.model or "standee"))
end

local function step(list, now, by)
  local at = 1
  for i, x in ipairs(list) do if x == now then at = i end end
  return list[(at - 1 + by) % #list + 1]
end

--- Figur auf dem Würfel (oder dicht daneben) als eigenes Aussehen übernehmen
local function takeOwn(kind)
  local c, best, near = self.getPosition(), nil, 1.6 ^ 2
  for _, o in ipairs(allObjects()) do
    local p = o.getPosition()
    local d = (p.x - c.x) ^ 2 + (p.z - c.z) ^ 2
    if o.getGUID() ~= self.getGUID() and d < near and p.y > c.y - 0.6 and not isContainer(o) and not hasTag(o, "Enemy") and not hasTag(o, "Character") and not hasTag(o, "Summon") then best, near = o, d end
  end
  if not best then return say(tx("own_none"), GOLD) end
  local data, size, s = best.getData(), best.getBoundsNormalized().size, best.getScale().x
  pcall(function() size = { x = size.x, y = math.max(size.y, best.getVisualBoundsNormalized().size.y), z = size.z } end)
  data.LuaScript, data.LuaScriptState, data.XmlUI, data.Tags = "", "", "", nil
  local before = state.own[kind]
  state.own[kind] = { id = (before and before.data and before.id or 0) + 1, name = trim(best.getName()), data = JSON.encode(data), fit = { disc = math.max(size.x, size.z) / s, wide = math.max(size.x, size.z) / s, tall = size.y / s, scale = s, parts = visibleIn(partsOf(best)) } }
  state.looks[kind] = { model = "own", color = "plain", anyway = true }
  say(tx("own_taken", { kind = kind, name = trim(best.getName()) }), GREEN)
end

--- Knöpfe der Figurenauswahl
function F.change(kind, what)
  local look, set = current(kind), state.looks[kind] or {}
  if stock(set.model) and (look.pieces or (ownOf(kind) or {}).mesh) then set = {} end
  if not look.model and not (what == "attack" and look.live) and not what:find("^figure") and what ~= "own" and what ~= "reset" then return end
  state.looks[kind] = set
  local by = what:sub(-1) == "-" and -1 or 1
  if what == "attack" then
    for _, f in ipairs(figuresOnTable()) do
      if f.kind == kind and F.is3D(f.o) then
        local a, p = math.rad(F.heading(f.o)), f.o.getPosition()
        if not state.motion or not F.swing(f.o, p.x + math.sin(a), p.z + math.cos(a)) then swing(f.o, p.x + math.sin(a), p.z + math.cos(a)) end
      end
    end
    return
  elseif what:find("^figure") then
    local list, idea = { "standee" }, suggestion(kind)
    if look.pieces then list = { "live", "standee" } end
    local own = ownOf(kind)
    local packed = own ~= nil and own.mesh ~= nil
    if own then list[#list + 1] = "own" end
    -- Wo der Würfel eine bewegliche Figur kennt, hat man die Wahl zwischen ihr und dem Original. Die Spielfiguren des Tabletop Simulators gibt es nur
    -- noch für Arten, zu denen er keine hat
    if not packed and not look.pieces then
      if idea then list[#list + 1] = idea.model end
      for _, m in ipairs(MODELS) do if not idea or m ~= idea.model then list[#list + 1] = m end end
    end
    set.model, set.hide = step(list, look.live and "live" or look.model or "standee", by), nil
    -- wer für eine Miniatur des Mods selbst eine Figur aussucht, bekommt sie auch
    set.anyway = (look.mini or look.hero or set.anyway) and set.model ~= "standee" and set.model ~= "live" or nil
    set.still = set.model == "standee" or nil
    -- wer zu dem zurückkehrt, was ohnehin gilt, hat nichts Besonderes eingestellt: Dann folgt die Figur wieder dem Schalter
    local usual = state.flat and look.mini and "standee" or packed and "own" or look.pieces and "live" or nil
    if set.model == usual then set.model, set.anyway, set.still = nil, nil, nil end
    -- die vorgeschlagene Färbung gehört nur zur vorgeschlagenen Figur
    if idea and set.model == idea.model then set.color = idea.color
    elseif idea and look.model == idea.model and look.color == idea.color then set.color = "plain" end
  elseif what:find("^color") then
    set.color = step(COLORS, look.color, by)
    -- die Farbe gilt für alle Figuren dieses Modells
    if look.model then tints[look.model] = set.color end
    for _, f in ipairs(figuresOnTable()) do
      if f.kind ~= kind and f.look and f.look.model == look.model and look.model ~= "own" then
        state.looks[f.kind] = state.looks[f.kind] or {}
        state.looks[f.kind].color = set.color
      end
    end
  elseif what:find("^size") then set.size = math.max(40, math.min(250, look.size + 10 * by))
  elseif what:find("^part") then
    local list = { "" }
    for _, id in ipairs(look.model and fitOf(kind, look).parts or {}) do list[#list + 1] = id end
    set.hide = step(list, look.hide or "", by)
    if set.hide == "" then set.hide = nil end
  elseif what == "turn" then set.turn = (look.turn + 90) % 360
  elseif what == "mode" then set.mode = not look.mode
  elseif what == "own" then takeOwn(kind)
  elseif what == "reset" then
    state.looks[kind] = nil
  end
  -- wer die Figuren verstellt, möchte sie auch sehen
  if what ~= "own" and what ~= "reset" and not state.figures then state.figures = true end
  failed, waiting = {}, {}
  for _, f in ipairs(figuresOnTable()) do if f.kind == kind then waiting[f.o.getGUID()] = 0 end end
  F.step()
end
