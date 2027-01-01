-- ============================================================================
-- ANBINDUNG AN TABLETOP SIMULATOR / GLOOMHAVEN ENHANCED UND FROSTHAVEN ENHANCED
-- ============================================================================
local VERSION = "@VERSION@"
local HEX_W = 1.75 * math.sqrt(3) / 2 -- Abstand benachbarter Hexfelder
local HEX_C = 1.75 * 0.75             -- Abstand der Reihen
local MIN_Y = 0.5                     -- Figuren, Karten und Geländeteile darunter liegen unter dem Tisch
local TOP = 1.94                      -- Höhe der Spielfläche auf den Kartenteilen (in Frosthaven Enhanced 1,75)

local WHITE, GREY, GOLD, RED, GREEN, YELLOW = { 1, 1, 1 }, { 0.75, 0.75, 0.75 }, { 1, 0.8, 0.35 }, { 1, 0.35, 0.3 }, { 0.5, 0.9, 0.5 }, { 1, 0.95, 0.2 }
-- so heißen die Elemente in den Kartendaten; angezeigt werden sie in der eingestellten Sprache
local ELEMENT = { fire = "Feuer", ice = "Eis", air = "Luft", earth = "Erde", light = "Licht", dark = "Dunkelheit" }
local EL_OF = {}
for el, name in pairs(ELEMENT) do EL_OF[name] = el end
-- Elementmarken: Name, Ruheplatz und Platz für "stark" auf der Elementleiste (Koordinaten wie im Mod)
local TOKEN = {
  fire = { "Fire", -3.22, 3.22, -21.66 }, ice = { "Ice", -1.94, 1.94, -22.44 }, air = { "Air", -3.22, 3.22, -23.44 },
  earth = { "Earth", -1.94, 1.94, -24.23 }, light = { "Light", -3.22, 3.22, -24.94 }, dark = { "Dark", -1.94, 1.94, -25.96 },
}
-- unsichtbare Zonen und Schriften sind nichts, worunter eine Markierung verschwinden könnte
local NO_SOLID = {}
for _, t in ipairs({ "Scripting", "Hand", "Fog", "FogOfWar", "Randomize", "Layout", "3D Text", "Surface" }) do NO_SOLID[t] = true end
local FH = {}       -- alles, was in Frosthaven Enhanced anders ist (frost.lua)
--- Klasse, zu der eine Beschwörung gehört
function D.ownerOf(name)
  if FH.on() then return D.fh.summonOf[name] end
  return name == "Bear Companion" and "Beast Tyrant" or D.summonOf[name]
end
--- Fähigkeitskarten des Spiels, das gerade auf dem Tisch liegt
function D.cards(deck) return FH.on() and D.fh.decks[deck] or D.decks[deck] end
local END_OF_TURN = { "Stun", "Immobilize", "Disarm", "Muddle", "Strengthen", "Invisible", "Impair" }

-- wird gespeichert: erledigte Gruppen, bekannte Figuren und Karten, Rundenmarken, Schalter
local state = { done = {}, seen = {}, before = {}, cards = {}, old = {}, age = {}, marks = {}, auto = false, effects = true, random = false, lang = "en",
  figures = true, flat = false, motion = true, limbs = true, idle = true, bar = true, down = {}, air2 = {}, looks = {}, own = {}, fit = {}, facts = {}, perched = {}, summons = {}, called = {}, dooms = {}, halves = {}, used = {}, using = {}, marked = {}, tend = { level = 0, fine = 0, fails = 0 }, icons = {}, boost = {}, face = {}, sides = {},
  helpers = false, young = {}, round = 0, tuned = {}, spared = {}, veil = {}, steps = {} }
local F, P, B = {}, {}, {} -- 3D-Figuren (figures.lua), Bedienfeld (panel.lua) und Knopf in der Oberfläche des Mods (modbar.lua)
-- Fallen (traps.lua), ausliegende Karten und Gegenstände der Spieler (laid.lua), Monster beschwören Monster (spawn.lua), Begleiter und Ziele (escort.lua),
-- Beschwörungen der Helden, die selbst ziehen (crew.lua), Wirkungen ohne Angriff und Spezialaktionen der Bosse (special.lua)
local TRAP, LAID, SPAWN, ALLY, CREW, ACT = {}, {}, {}, {}, {}, {}
local rival = nil   -- GUID eines zweiten Würfels auf dem Tisch
--- Solange ein zweiter Würfel daliegt, ruht dieser hier: sonst tauschen beide die Figuren um die Wette oder ziehen die Monster doppelt
local function resting() return rival ~= nil and getObjectFromGUID(rival) ~= nil end
local run, prompt, lastMove = nil, nil, nil                           -- laufende Gruppe, offene Frage, letzter Zug
local history = {}                                    -- alle Züge dieser Runde, der letzte ist lastMove
local busy, gridOn, cancelled = false, false, false
local carried = nil                                   -- Figur, die gerade durch die Luft getragen wird
local heart = 0                                       -- letztes Lebenszeichen der laufenden Coroutine
local turnover = false                                -- eine Monsterart hat eine neue Fähigkeitskarte
local groupsShown = {}

--- Text in einer Sprache; {name} usw. wird aus vars eingesetzt
local function textIn(lang, key, vars)
  local own = L[lang] or L.en
  local text = own[key] or L.en[key] or key
  return (text:gsub("{(%w+)}", function(k)
    local v = vars and vars[k]
    if v == nil and k == "ai" then v = own.ai or L.en.ai end
    return v ~= nil and tostring(v) or nil
  end))
end
--- Text in der eingestellten Sprache
local function tx(key, vars) return textIn(state.lang, key, vars) end

--- Kartentext in der eingestellten Sprache; die Kartendaten selbst sind deutsch, nach ihnen richtet sich der Ablauf
local function cardText(s, lang)
  lang = lang or state.lang
  local list = L[lang] and L[lang].cards
  s = s:gsub("(%(je nach Spielerzahl): [%a/]+%)", "%1)")
  if not list then return s end
  local function element(before, word, after) return before .. (EL_OF[word] and textIn(lang, EL_OF[word]) or word) .. (after or "") end
  s = s:gsub("(Verbraucht )(%S+)(:)", element):gsub("(%[mit )(%S+)(:)", element):gsub("(Erzeugt )(%S+)", element)
  for _, r in ipairs(list) do s = s:gsub(r[1], r[2]) end
  return s
end

local function say(text, color) printToAll(text, color or WHITE) end
local reported = {}
--- Fehler nicht verschlucken, aber jeden nur einmal melden
local function try(fn, ...)
  local ok, result = pcall(fn, ...)
  if ok then return result end
  local text = tostring(result)
  if not reported[text] then
    reported[text] = true
    say(tx("script_error", { text = text }), RED)
  end
end
local function round(x) return math.floor(x + 0.5) end
local function trim(s)
  local r = (s or ""):gsub("^%s+", ""):gsub("%s+$", "")
  return r
end
local function objType(o) return o.type or o.tag end
local function hasTag(o, t) return o.hasTag ~= nil and o.hasTag(t) end
local function allObjects() return getObjects and getObjects() or getAllObjects() end
local function isContainer(o) return objType(o) == "Bag" or objType(o) == "Infinite" end
local function isAlly(o)
  if FH.on() then return FH.ally(o) end
  local c = o.getColorTint()
  local function near(r, g, b, by) return math.abs(c.r - r) < by and math.abs(c.g - g) < by and math.abs(c.b - b) < by end
  return near(0.063, 0.247, 0.498, 0.08) or F.is3D(o) and near(0.09, 0.47, 1, 0.02) -- so kräftig ist es auf unseren Plättchen
end
-- Zufall in der Regel-Logik: nur bei Wegen und Musterlagen, die für die Spieler keinen Unterschied machen
E.random = function(n) return math.random(n) end
--- Attribut eines Oberflächenelements als Text ("" wenn es fehlt)
local function uiText(ui, id, attribute)
  local ok, v = pcall(function() return ui.getAttribute(id, attribute) end)
  return ok and v ~= nil and tostring(v) or ""
end
local function uiOn(ui, id) return uiText(ui, id, "active"):lower() == "true" end
local function pause()
  heart = Time.time
  coroutine.yield(0)
end

-- ---------------------------------------------------------------- Koordinaten

local function flipped(rot)
  return math.abs((rot.z + 180) % 360 - 180) > 90
end

local function localToWorld(pos, rot, x, z)
  if flipped(rot) then x = -x end
  local a = math.rad(rot.y)
  return pos.x + x * math.cos(a) + z * math.sin(a), pos.z - x * math.sin(a) + z * math.cos(a)
end

local function hexToWorld(lat, q, r)
  if lat.flat then return lat.ox + HEX_C * q, lat.oz + HEX_W * (r + q / 2) end
  return lat.ox + HEX_W * (q + r / 2), lat.oz + HEX_C * r
end

local function worldToHex(lat, x, z)
  local dx, dz, q, r = x - lat.ox, z - lat.oz, nil, nil
  if lat.flat then
    q = dx / HEX_C
    r = dz / HEX_W - q / 2
  else
    r = dz / HEX_C
    q = dx / HEX_W - r / 2
  end
  local s = -q - r
  local a, b, c = round(q), round(r), round(s)
  local da, db, dc = math.abs(a - q), math.abs(b - r), math.abs(c - s)
  if da > db and da > dc then a = -b - c elseif db > dc then b = -a - c end
  local wx, wz = hexToWorld(lat, a, b)
  return a, b, math.sqrt((wx - x) ^ 2 + (wz - z) ^ 2)
end

-- ---------------------------------------------------------------- Figuren lesen

local function evalStat(v, vars)
  if type(v) == "number" then return v end
  if type(v) == "table" then
    if v.value ~= nil then return evalStat(v.value, vars) end
    local a, b = evalStat(v[2], vars), evalStat(v[3], vars)
    if v[1] == "+" then return a + b elseif v[1] == "-" then return a - b
    elseif v[1] == "*" then return a * b elseif v[1] == "/" and b ~= 0 then return a / b end
    return a
  end
  local sum = 0
  for sign, term in ("+" .. tostring(v or 0):gsub("%s", "")):gmatch("([%+%-])([^%+%-]+)") do
    local value = tonumber(term) or vars[term]
    if not value then
      local a, b = term:match("^(%d+)[xX%*](%a)$")
      value = a and vars[b] and tonumber(a) * vars[b] or 0
    end
    sum = sum + (sign == "-" and -value or value)
  end
  return sum
end

-- Die Figuren von Gloomhaven Enhanced liefern ihren kompletten Zustand über onSave()
local function readState(o)
  local data, piece = nil, FH.piece(o)
  if piece then return FH.likeMonster(piece) end
  if hasTag(o, "Has Conditions") or hasTag(o, "Has Health") or hasTag(o, "Has Stats") then
    local ok, text = pcall(function() return o.call("onSave") end)
    if ok and type(text) == "string" and text ~= "" then
      local ok2, t = pcall(function() return JSON.decode(text) end)
      if ok2 and type(t) == "table" then data = t end
    end
  end
  if not data and o.script_state and o.script_state ~= "" then
    local ok, t = pcall(function() return JSON.decode(o.script_state) end)
    if ok and type(t) == "table" then data = t end
  end
  return data or {}
end

--- Aktive Zustände aus dem Zustand einer Figur: Name -> Anzahl
local function activeIn(data)
  local t = {}
  for c, v in pairs(data.conditions or {}) do
    local n = type(v) == "table" and tonumber(v.current) or (v == true and 1 or 0)
    if n and n > 0 then t[c] = n end
  end
  return t
end

local function near(c, r, g, b)
  return math.abs(c.r - r) < 0.08 and math.abs(c.g - g) < 0.08 and math.abs(c.b - b) < 0.08
end

local pileAt = nil
--@include frost.lua

--- Statuskarten der Monster: memo -> { name, x, z }
local function sheetInfo()
  local byMemo = {}
  -- in Frosthaven Enhanced steht die Art immer im Memo der Figur, und die Karten liegen nicht neben den Statuskarten
  if FH.on() then return byMemo end
  for _, sheet in ipairs(getObjectsWithTag("MonsterStatSheet")) do
    if sheet.memo and sheet.memo ~= "" then
      local p = sheet.getPosition()
      byMemo[sheet.memo] = { name = trim(sheet.getName():gsub(" Stat Sheet$", "")), x = p.x, z = p.z }
    end
  end
  return byMemo
end

--@include escort.lua

--- Monsterart einer Figur, ohne die laufende Nummer
local function kindOf(o, sheets)
  if FH.on() and o.memo and o.memo ~= "" then return o.memo end
  local sheet = o.memo and sheets[o.memo]
  return sheet and sheet.name or trim(o.getName():gsub("%s*%d+$", ""))
end

--- Werte einer Figur so, wie der Regelkern sie braucht. s = ihr Zustand
local function statsOf(s)
  local stats = {
    move = (s.movement or {}).value or 0, fly = (s.movement or {}).type == "Fly", jump = (s.movement or {}).type == "Jump",
    atk = (s.attack or {}).value or 0, range = tonumber(s.range) or 0, target = 1, cond = {}, extra = {},
  }
  for _, e in ipairs(s.effects or {}) do
    local n, v = e.name, tonumber(e.value)
    if n == "Target" then stats.target = v or 1
    elseif n == "Pierce" or n == "Push" or n == "Pull" then stats.extra[n] = v or 1
    elseif n == "Advantage" then stats.advantage = true
    elseif n == "Poison" or n == "Wound" or n == "Muddle" or n == "Immobilize" or n == "Disarm" or n == "Stun" or n == "Curse" or n == "Bane" or n == "Brittle" or n == "Impair" then
      stats.cond[#stats.cond + 1] = n
    end
  end
  if type(s.notes) == "string" and s.notes:find("Attacks gain Advantage") then stats.advantage = true end
  if stats.range < 1 then stats.range = 0 end
  return stats
end

local function readFigure(o, sheets)
  local name = trim(o.getName())
  local s = readState(o)
  local fig = { obj = o, guid = o.getGUID(), name = name, cond = activeIn(s), number = tonumber(name:match("(%d+)$")) or 0 }
  local hp = s.health or {}
  local value, max = o.getDescription():match("^(%-?%d+)%s*/%s*(%d+)$")
  fig.hp, fig.hpMax = tonumber(hp.value) or tonumber(value), tonumber(hp.max) or tonumber(max)
  fig.dead = fig.hp ~= nil and fig.hp <= 0
  fig.invisible = fig.cond.Invisible ~= nil

  if hasTag(o, "Enemy") then
    fig.monster = true
    fig.type = kindOf(o, sheets)
    fig.elite = near(o.getColorTint(), 1, 1, 0) or FH.on() and FH.elite(o.getColorTint(), o, s)
    fig.first = FH.on() and FH.first(o.getColorTint())
    fig.team = isAlly(o) and "P" or "M"
    fig.summoned = s.isSummon == true or uiOn(o.UI, "summonIcon") or F.summoned(fig.guid)
    fig.stats = statsOf(s)
    -- schwimmt: Wasser ist für dieses Monster normaler Boden, alles andere ein Hindernis
    fig.swims = FH.on() and fig.type == "Lightning Eel"
  elseif hasTag(o, "Character") or hasTag(o, "Summon") then
    fig.team = "P"
    fig.summon = hasTag(o, "Summon")
  else
    -- Begleiter und Ziele des Szenarios. due = Initiative, mit der sie für den Fokus zählen, thing = Gegenstand
    fig.helper = true
    fig.team, fig.due, fig.thing = ALLY.side(o)
  end
  return fig
end

-- ---------------------------------------------------------------- Spielbrett lesen

local function tileLetter(o)
  local name = trim(o.getName())
  if FH.on() then
    local number = hasTag(o, "Map") and name:match("^(%d%d)%-%a$")
    return number and D.shapes[number] and number or nil
  end
  local letter = name:match("^([A-N])%d[abAB]?$")
  if not letter and hasTag(o, "Map") then letter = (" " .. name .. " "):match("[^%a]([A-N])%d[abAB]?[^%w]") end
  return letter and D.shapes[letter] and letter or nil
end

-- Schlagwörter, falls ein Geländeteil unter anderem Namen auf dem Tisch liegt
local TAGGED = { { "Door", "door" }, { "Corridor", "conn" }, { "Obstacle", "obst" }, { "Trap", "trap" }, { "Hazardous Terrain", "hazard" }, { "Difficult Terrain", "diff" } }

--- Art eines Geländeteils: obst, trap, hazard, diff, conn, door, wall, none oder nil (kein Geländeteil); in Frosthaven auch ice, token, block.
--- Zweite Rückgabe: liegt dort Wasser?
local function terrainOf(o)
  if FH.on() then return FH.terrain(o) end
  if hasTag(o, "Tile - Start Area") then return "none" end
  local t = D.terrain[trim(o.getName())]
  if t then return t[1] end
  for _, p in ipairs(TAGGED) do if hasTag(o, p[1]) then return p[2] end end
end

local function footprint(lat, o)
  if FH.on() then return FH.footprint(lat, o) end
  local pos, rot, t = o.getPosition(), o.getRotation(), D.terrain[trim(o.getName())]
  local n = t and t[2]
  if not n then
    local ok, b = pcall(function() return o.getBoundsNormalized().size end)
    n = 1
    if ok and b then
      if b.x > 2.4 and b.z > 2.4 then n = 3 elseif b.x > 2.4 or b.z > 2.4 then n = 2 end
    end
  end
  local list = { { worldToHex(lat, pos.x, pos.z) } }
  if n >= 2 then list[2] = { worldToHex(lat, localToWorld(pos, rot, 0, HEX_W)) } end
  if n >= 3 then list[3] = { worldToHex(lat, localToWorld(pos, rot, HEX_W * math.sin(math.rad(60)), HEX_W * 0.5)) } end
  return list
end

--- Felder eines Kartenteils ohne bekannten Umriss: seine Einrastpunkte
local function snapFields(o)
  local ok, list = pcall(function()
    local fields = {}
    for i, s in ipairs(o.getSnapPoints() or {}) do
      local p = o.positionToWorld(s.position)
      fields[i] = { p.x, p.z }
    end
    return fields
  end)
  return ok and list or {}
end

local function isClosedDoor(o)
  if FH.on() then return FH.closed(o) end
  local b = o.getButtons()
  return b ~= nil and #b > 0
end

--- Liest Kartenteile, Gelände und Figuren und baut daraus das Spielbrett für die Regel-Logik.
local function scan()
  local tiles, extra, objects, unknown = {}, {}, {}, {}
  if FH.on() then FH.notes(true) end
  for _, o in ipairs(allObjects()) do
    if not isContainer(o) then
      -- Kartenteile ohne Höhenprüfung: der Nullpunkt von L1 bis L3 liegt weit unter oder über der Spielfläche
      local letter = tileLetter(o)
      if letter then
        tiles[#tiles + 1] = { o = o, letter = letter, pos = o.getPosition(), rot = o.getRotation() }
      elseif hasTag(o, "Map") then
        local fields = snapFields(o)
        if #fields > 0 then extra[#extra + 1] = fields else unknown[#unknown + 1] = "\"" .. o.getName() .. "\"" end
      elseif o.getPosition().y > MIN_Y then
        objects[#objects + 1] = o
      end
    end
  end
  if #tiles == 0 then
    return nil, #unknown > 0 and tx("bad_tiles", { list = table.concat(unknown, ", ") }) or tx("no_tiles")
  end

  -- Kartenteile nach der Ausrichtung ihrer Felder ordnen. Meist gibt es nur eine; in Szenario 100 ist das Mittelteil drehbar,
  -- und einzelne Räume liegen dauerhaft anders herum. Jede Ausrichtung ist ein eigenes Spielbrett
  local parts, warnings = {}, {}
  if #unknown > 0 then warnings[1] = tx("warn_tiles", { list = table.concat(unknown, ", ") }) end
  for i, t in ipairs(tiles) do
    local turn = t.rot.y % 60
    t.i, t.flat = i, (D.shapes[t.letter][1] == "f") == (turn < 15 or turn > 45)
    local part = nil
    for _, x in ipairs(parts) do if x.flat == t.flat then part = x end end
    if not part then
      part = { flat = t.flat, tiles = {}, board = E.newBoard() }
      parts[#parts + 1] = part
    end
    part.tiles[#part.tiles + 1] = t
    t.crooked = math.min(turn % 30, 30 - turn % 30) > 6
  end
  table.sort(parts, function(a, b) return #a.tiles > #b.tiles end)

  for _, part in ipairs(parts) do
    -- gemeinsames Raster: das Kartenteil als Ursprung nehmen, zu dem die meisten anderen passen
    local bestFit = -1
    for _, t in ipairs(part.tiles) do
      local l = { ox = t.pos.x, oz = t.pos.z, y = TOP, flat = part.flat }
      local fit = 0
      for _, u in ipairs(part.tiles) do
        local _, _, err = worldToHex(l, u.pos.x, u.pos.z)
        if err < 0.3 then fit = fit + 1 end
      end
      if fit > bestFit then part.lat, bestFit = l, fit end
    end
    for _, t in ipairs(part.tiles) do
      -- ein nur leicht verschobenes Teil rastet als Ganzes in die nächsten Felder ein
      local shape = D.shapes[t.letter]
      for n = 2, #shape do
        local row = shape[n]
        local a = row[1] * HEX_C
        for p = 2, #row, 2 do
          for j = row[p], row[p + 1] do
            local b = (j + (row[1] % 2) / 2) * HEX_W
            local x, z = a, b
            if shape[1] == "p" then x, z = b, a end
            local q, r = worldToHex(part.lat, localToWorld(t.pos, t.rot, x, z))
            E.addHex(part.board, q, r, t.i)
          end
        end
      end
    end
  end
  for i, fields in ipairs(extra) do
    for _, p in ipairs(fields) do
      for _, part in ipairs(parts) do
        local q, r, err = worldToHex(part.lat, p[1], p[2])
        if err < 0.45 then
          E.addHex(part.board, q, r, #tiles + i)
          break
        end
      end
    end
  end

  -- Türen und Korridore liegen auf oder direkt neben Kartenteilen; Teile im Vorrat am Tischrand zählen nicht
  local function touches(part, p)
    local q, r = worldToHex(part.lat, p.x, p.z)
    for dq = -1, 1 do
      for dr = -1, 1 do if part.board.hex[E.key(q + dq, r + dr)] then return true end end
    end
    return false
  end
  local function touchesMap(o)
    for _, part in ipairs(parts) do if touches(part, o.getPosition()) then return true end end
    return false
  end
  local function mark(o, fn)
    for _, part in ipairs(parts) do
      if touches(part, o.getPosition()) then
        for _, h in ipairs(footprint(part.lat, o)) do fn(part.board, h[1], h[2], part.board.hex[E.key(h[1], h[2])]) end
      end
    end
  end
  local stats = { tiles = #tiles + #extra, doors = 0, closed = 0 }
  local sheets, figures, others, known = sheetInfo(), {}, {}, {}
  for _, o in ipairs(objects) do
    local kind, wet = terrainOf(o)
    if wet and touchesMap(o) then mark(o, function(_, _, _, h) if h then h.water = true end end) end
    if hasTag(o, "Enemy") or hasTag(o, "Character") or hasTag(o, "Summon") or hasTag(o, "Figure") or kind == "figure" or (not kind and (hasTag(o, "Has Stats") or state.sides[o.getGUID()])) then
      figures[#figures + 1] = o
    elseif kind == "door" and touchesMap(o) then
      stats.doors = stats.doors + 1
      if isClosedDoor(o) then
        stats.closed = stats.closed + 1
        mark(o, function(_, _, _, h) if h then h.blocked = true end end)
      else
        mark(o, function(board, q, r) E.addHex(board, q, r, nil, { conn = true }) end)
      end
    elseif kind == "conn" and touchesMap(o) then
      mark(o, function(board, q, r) E.addHex(board, q, r, nil, { conn = true }) end)
    elseif kind == "shadow" then
      mark(o, function(_, _, _, h) if h then h.shadow = true end end)
    else
      others[#others + 1] = { o = o, kind = kind }
    end
  end
  -- In Frosthaven verbinden auch Treppen, Wasser und Geröll neben den Kartenteilen Räume miteinander: Was dort genau im Raster liegt, gehört zum Plan
  local grown = FH.on()
  while grown do
    grown = false
    for _, x in ipairs(others) do
      if not x.placed and x.kind and x.kind ~= "wall" and x.kind ~= "none" then
        local p = x.o.getPosition()
        for _, part in ipairs(parts) do
          local _, _, err = worldToHex(part.lat, p.x, p.z)
          if err < 0.12 and touches(part, p) then
            local list, on = footprint(part.lat, x.o), 0
            for _, h in ipairs(list) do if part.board.hex[E.key(h[1], h[2])] then on = on + 1 end end
            x.placed = true
            if on < #list and (on == 0 or x.kind ~= "obst") then
              for _, h in ipairs(list) do if not part.board.hex[E.key(h[1], h[2])] then E.addHex(part.board, h[1], h[2], nil, { conn = true }) end end
              grown = true
            end
          end
        end
      end
    end
  end
  local rocks = {} -- Hindernisse aus drei Feldern: { part, x, z = Mitte, seats }
  for _, x in ipairs(others) do
    local name = trim(x.o.getName())
    for _, part in ipairs(x.kind == "obst" and parts or {}) do
      local list = touches(part, x.o.getPosition()) and footprint(part.lat, x.o) or {}
      if #list == 3 then
        local rock = { part = part, x = 0, z = 0, seats = {} }
        for _, h in ipairs(list) do
          local a, b = hexToWorld(part.lat, h[1], h[2])
          rock.x, rock.z = rock.x + a / 3, rock.z + b / 3
          if part.board.hex[E.key(h[1], h[2])] then rock.seats[#rock.seats + 1] = E.key(h[1], h[2]) end
        end
        if #rock.seats == 3 then rocks[#rocks + 1] = rock end
      end
    end
    if x.kind == "wall" then
      mark(x.o, function(_, _, _, h) if h then h.blocked = true end end)
    elseif x.kind == "block" then
      -- ein Ziel des Szenarios: niemand kommt daran vorbei, und auf manche haben es die Monster abgesehen. Ist es größer als ein Feld, lässt es sich
      -- auf jedem davon treffen, bleibt aber ein einziges Ziel (body)
      mark(x.o, function(board, _, _, h)
        if h and not h.blocked and not board.occ[h.k] then
          local fig = readFigure(x.o, sheets)
          fig.k, fig.still, fig.body = h.k, true, fig.guid
          fig.prey = CREW.prey(fig)
          E.addFigure(board, fig)
        end
      end)
    elseif x.kind and x.kind ~= "none" then
      mark(x.o, function(board, _, _, h)
        if not h then return end
        h[x.kind] = true
        if x.kind == "obst" then CREW.target(board, x.o, h.k, sheets) end
        if x.kind == "trap" then
          h.pieces = h.pieces or {}
          h.pieces[#h.pieces + 1] = x.o
        end
      end)
    elseif name:find("^Coin") or name:find("^Treasure Chest") or TRAP.isLoot(x.o) then
      -- Beute und Schatztruhen: das Feld gilt beim Beschwören nicht als leer
      mark(x.o, function(_, _, _, h) if h then h.token = true end end)
    elseif not x.kind and #name > 2 and hasTag(x.o, "Has Health") and touchesMap(x.o) then
      known[name] = true
    end
  end
  for name in pairs(known) do warnings[#warnings + 1] = tx("warn_piece", { name = name }) end

  for _, o in ipairs(figures) do
    local pos, placed, close = o.getPosition(), false, 99
    for _, rock in ipairs(hasTag(o, "Enemy") and rocks or {}) do
      -- ein sehr großes Monster steht auf der Mitte seines Felsens, nicht auf einem der Felder
      if not placed and (rock.x - pos.x) ^ 2 + (rock.z - pos.z) ^ 2 < (kindOf(o, sheets) == "Elder Drake" and 1.2 or 0.25) then
        local fig = readFigure(o, sheets)
        fig.k, fig.seats, placed = rock.seats[1], rock.seats, true
        E.addFigure(rock.part.board, fig)
      end
    end
    for _, part in ipairs(placed and {} or parts) do
      local q, r, err = worldToHex(part.lat, pos.x, pos.z)
      local h = part.board.hex[E.key(q, r)]
      if h and not h.blocked and err < 0.8 then
        local fig = readFigure(o, sheets)
        fig.k, placed = h.k, true
        E.addFigure(part.board, fig)
        break
      end
    end
    -- steht sie zwischen den Feldern, sagt die KI es; wer neben dem Plan wartet (Verstärkung), zählt einfach nicht mit
    for _, part in ipairs(placed and {} or parts) do
      for k in pairs(part.board.hex) do
        local x, z = hexToWorld(part.lat, E.unkey(k))
        close = math.min(close, (x - pos.x) ^ 2 + (z - pos.z) ^ 2)
      end
    end
    if not placed and close < 1.3 ^ 2 then warnings[#warnings + 1] = tx("warn_between", { name = o.getName() }) end
  end
  for _, part in ipairs(parts) do
    E.finish(part.board)
    -- schief liegende Teile nur melden, wenn dort gespielt wird: Szenario 101 legt zwei unbenutzte Teile neben den Plan
    for _, t in ipairs(part.tiles) do
      if t.crooked then
        local played = false
        for _, f in ipairs(part.board.figs) do
          local p = f.obj.getPosition()
          if (p.x - t.pos.x) ^ 2 + (p.z - t.pos.z) ^ 2 < 36 then played = true end
        end
        if played then warnings[#warnings + 1] = tx("warn_grid", { name = t.o.getName() }) end
      end
    end
  end
  return { board = parts[1].board, lat = parts[1].lat, parts = parts, warnings = warnings, stats = stats }
end

-- ---------------------------------------------------------------- Fähigkeitskarten

local function M(v, o) return { t = "move", v = v, o = o or {} } end
local function A(v, o) return { t = "attack", v = v, o = o or {} } end
local function H(v, o) return { t = "heal", v = v, o = o or {} } end
local function X(s) return { t = "text", s = s } end

local CONDITIONS = { "Poison", "Wound", "Muddle", "Immobilize", "Disarm", "Stun", "Curse", "Bane", "Brittle", "Impair" }

--- Liest den Kartentext des Mods, z. B. "31: Move +0; Attack +0, Range 3" oder "{e.Move}+0; {e.Attack}-1 {area.ett_st}"
local function parseText(text)
  local list = {}
  text = text:gsub("{area%.([%a_]+)}", " area:%1 "):gsub("{[ec]%.([%w ]+)}", " %1 "):gsub("[{}%%]", " ")
  for part in (text .. ";"):gmatch("([^;]*);") do
    local raw = trim(part:gsub("%s+", " "))
    local s = raw:lower()
    local function value(word)
      local digits = (s:match(word .. "%s*([%+%-]?%s*%d+)") or ""):gsub("%s", "")
      return tonumber(digits)
    end
    -- "Move 2" ohne Vorzeichen steht nur auf den festen Karten mancher Szenarien und meint genau zwei Felder
    local function exact(word) return s:find(word .. "%s*%d") and true or nil end
    local mv, at, hl = value("move") or value("jump"), value("attack"), value("heal")
    if mv then list[#list + 1] = M(mv, { jump = s:find("jump") and true or nil, exact = exact("move") }) end
    if at then
      local o = { exact = exact("attack") }
      local sign, rg = s:match("range%s*([%+%-]?)%s*(%d+)")
      if rg and sign == "" then o.r = tonumber(rg) elseif rg then o.dr = tonumber(sign .. rg) end
      o.t, o.pierce, o.push, o.pull = value("target"), value("pierce"), value("push"), value("pull")
      o.area = s:match("area:([%a_]+)")
      if s:find("all adjacent") or s:find("adjacent enemies") then o.all = 1 end
      for _, c in ipairs(CONDITIONS) do
        if s:find(c:lower()) then
          o.cond = o.cond or {}
          o.cond[#o.cond + 1] = c
        end
      end
      list[#list + 1] = A(at, o)
    end
    if not mv and not at then
      if hl then list[#list + 1] = H(hl, { r = value("range"), self = s:find("self") and true or nil })
      elseif raw ~= "" then list[#list + 1] = X(raw) end
    end
  end
  return list
end

-- Kurzbeschreibung einer Karte (für Auswahl und Vergleich)
local describe = nil
function describe(actions, lang)
  lang = lang or state.lang
  local function part(key, vars) return textIn(lang, key, vars) end
  local t = {}
  for _, a in ipairs(actions) do
    local v = ((tonumber(a.v) or 0) >= 0 and "+" or "") .. tostring(a.v)
    if a.o and a.o.exact then v = tostring(a.v) end
    if a.t == "move" then t[#t + 1] = part("c_move", { v = v }) .. (a.o.jump and part("c_jump") or "")
    elseif a.t == "attack" then
      local s = part("c_attack", { v = a.o.herd and "X" or v })
      if a.o.r then s = s .. part("c_range", { n = a.o.r }) end
      if a.o.near then s = s .. part("c_near") end
      if a.o.rn then s = s .. part("c_range", { n = a.o.rn }) .. part("c_normal") end
      if a.o.t then s = s .. part("c_targets", { n = a.o.t }) end
      if a.o.dt then s = s .. part("c_targets", { n = (a.o.dt > 0 and "+" or "") .. a.o.dt }) end
      if a.o.area then
        local _, cells = a.o.area:gsub("t", "")
        s = s .. part("c_area", { n = cells })
      end
      if a.o.one then s = s .. part("c_one") end
      if a.o.all then s = s .. part(a.o.all == 1 and "c_adjacent" or "c_all") end
      if a.o.through then s = s .. part("c_through") end
      if a.o.adv then s = s .. " (" .. part("advantage") .. ")" end
      if a.o.herd then s = s .. part("c_herd", { kind = a.o.herd }) end
      if a.o.vs then s = s .. part(a.o.vs == "Wound" and "c_vs_wound" or "c_vs_water") end
      for _, n in ipairs({ "Pierce", "Push", "Pull" }) do if a.o[n:lower()] then s = s .. " " .. n .. " " .. a.o[n:lower()] end end
      if a.o.cond then s = s .. " " .. table.concat(a.o.cond, " ") end
      if a.o.only then s = s .. part(a.o.only == "elite" and "c_elite" or "c_normal") end
      t[#t + 1] = s
    elseif a.t == "heal" then t[#t + 1] = part("c_heal", { v = a.v })
    elseif a.t == "special" then t[#t + 1] = part("c_special", { v = a.v })
    elseif a.t == "focus" then t[#t + 1] = part("c_focus", { rule = part("focus_" .. a.v) .. (a.o.r and part("c_range", { n = a.o.r }) or "") }) .. (a.o.only and part("c_elite") or "")
    elseif a.t == "grant" then t[#t + 1] = part(a.o.all and "c_grants" or "c_grant", { kind = a.v, n = a.o.r, list = describe(a.list, lang) })
    elseif a.t == "teleport" then t[#t + 1] = part("c_teleport")
    elseif a.t == "boss" then t[#t + 1] = part("b_" .. a.v, a.v == "mix" and { el = part(a.o.el), s = cardText(a.o.s, lang) } or a.o)
    else t[#t + 1] = cardText(a.s, lang) end
  end
  return table.concat(t, " | ")
end

-- eindeutige Kennung, um inhaltsgleiche Karten eines Decks zusammenzufassen
local function signature(v)
  if type(v) ~= "table" then return tostring(v) end
  local keys, t = {}, {}
  for k in pairs(v) do keys[#keys + 1] = k end
  table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
  for i, k in ipairs(keys) do t[i] = tostring(k) .. "=" .. signature(v[k]) end
  return "{" .. table.concat(t, ",") .. "}"
end

local function similarity(actions, text)
  local words = { shield = "Schild", retaliate = "Vergeltung", heal = "Heilung", curse = "Curse", poison = "Poison", wound = "Wound",
    disarm = "Disarm", immobilize = "Immobilize", muddle = "Muddle", stun = "Stun", strengthen = "Strengthen", jump = "Sprung", area = "Fläche",
    target = "Ziele", summon = "Beschwören", range = "Rw%.", loot = "Plündern", push = "Stoßen", invisible = "Invisible",
    ["one enemy"] = "ein Ziel", fire = "Feuer", ice = "Eis", air = "Luft", earth = "Erde", ["light"] = "Licht", ["dark"] = "Dunkelheit",
    ["flame demon"] = "Flame Demon", ["earth demon"] = "Earth Demon", ["frost demon"] = "Frost Demon", ["wind demon"] = "Wind Demon" }
  local mine, theirs, score = describe(actions, "de"), text:lower(), 0
  for _, a in ipairs(actions) do for _, u in ipairs(a.o and a.o.use or {}) do mine = mine .. " " .. (ELEMENT[u.el] or "") end end
  for en, de in pairs(words) do
    local a, b = mine:find(de) ~= nil, theirs:find(en) ~= nil
    if a == b then score = score + 1 else score = score - 1 end
  end
  -- Flächenangriffe an der Zahl der Zielfelder unterscheiden
  local shape = theirs:match("area%.([%a_]+)")
  for _, a in ipairs(actions) do
    if shape and a.t == "attack" and a.o.area then
      local _, x = shape:gsub("t", "")
      local _, y = a.o.area:gsub("t", "")
      score = score + (x == y and 5 or -5)
    end
  end
  local parsed, i = parseText(text), 1
  for _, a in ipairs(actions) do
    if a.t == "move" or a.t == "attack" then
      while parsed[i] and parsed[i].t ~= "move" and parsed[i].t ~= "attack" do i = i + 1 end
      if parsed[i] then score = score + ((parsed[i].t == a.t and parsed[i].v == a.v) and 3 or -3) end
      i = i + 1
    end
  end
  return score
end

local function deckName(kind)
  if FH.on() then return FH.deckOf(kind) or kind end
  return D.deckOf[kind] or kind
end

-- Schreibweisen des Mods, die von den Kartendaten abweichen
local ALIAS = { ["Ancient Artilery"] = "Ancient Artillery" }

--- Alle offen liegenden Fähigkeitskarten: { name, ini, text, shuffle, guid, count, rank, x, z }
--- Von einem offenen Stapel kommen beide Enden in Frage, cardFor() entscheidet, welches die neue Karte ist.
local function openCards()
  local list, spots = {}, FH.on() and FH.spots()
  local function add(o, name, nick, desc, gm, tags, guid, count, rank)
    if spots then
      -- in Frosthaven trägt jede Karte einen eigenen Titel, zu welchem Stapel sie gehört, sagt die Matte
      local p, deck = o.getPosition(), nil
      for _, m in ipairs(spots) do if (p.x - m.x) ^ 2 + (p.z - m.z) ^ 2 < 1.5 then deck = m.deck end end
      if not deck then return end
      name, nick = deck, nil
    end
    -- in Stapeln steht der Kartenname je nach Spielversion unter name oder nickname
    local found = nil
    for _, n in ipairs({ name or "", nick or "" }) do
      n = trim(n)
      n = ALIAS[n] or n
      if n ~= "" and (not found or not D.cards(found)) then found = n end
    end
    name = found or ""
    -- in den Notizen steht der Kartentext mit Symbolnamen, die Beschreibung ist der Text für die Spieler
    local text = gm ~= nil and gm:match("^%s*%d+") and gm or desc or ""
    local ini, isAbility = tonumber(text:match("^%s*(%d+)")), D.cards(name) ~= nil or spots ~= nil and spots ~= false
    for _, t in ipairs(tags or {}) do if t == "Monster Ability Card" then isAbility = true end end
    if ini and isAbility then
      local p = o.getPosition()
      list[#list + 1] = { name = name, ini = ini, text = text, shuffle = text:lower():find("shuffle") ~= nil, guid = guid, count = count, rank = rank, x = p.x, z = p.z }
    end
  end
  for _, o in ipairs(allObjects()) do
    local kind = objType(o)
    if (kind == "Card" or kind == "Deck") and not o.is_face_down and o.getPosition().y > MIN_Y then
      if kind == "Card" then
        add(o, o.getName(), nil, o.getDescription(), o.getGMNotes(), o.getTags and o.getTags() or {}, o.getGUID(), 1, 4)
      else
        local cards = o.getObjects()
        for i, end_ in ipairs({ cards[#cards] or false, #cards > 1 and cards[1] or false }) do
          if end_ then
            add(o, end_.name, end_.nickname, end_.description or "", end_.gm_notes, end_.tags, tostring(end_.guid), i == 1 and #cards or 0, i == 1 and 2 or 1)
          end
        end
      end
    end
  end
  return list
end

--- Karte einer Monsterart: die offene Karte neben ihrer Statuskarte, sonst eine mit passendem Decknamen.
--- (Zwei Monsterarten können dasselbe Deck benutzen, jede hat aber ihre eigene Karte.)
--- shown = Initiativen dieser Monsterart im Tracker. Rückgabe: Karte mit id, die für eine Runde gleich bleibt
local function cardFor(kind, cards, sheets, shown)
  local list, total = {}, 0
  if FH.on() then
    local deck, fixed = FH.deckOf(kind)
    if fixed and tonumber(fixed.initiative) then
      -- manche Szenarien geben einem Monster statt eines Stapels immer dieselbe Aktion
      return { name = kind, ini = tonumber(fixed.initiative), text = fixed.initiative .. ": " .. tostring(fixed.ability or ""), shuffle = false, count = 1, rank = 4, id = "fixed-" .. kind .. "/1" }
    end
    if not deck then return nil end
  end
  for _, sheet in pairs(sheets) do
    if sheet.name == kind then
      for _, c in ipairs(cards) do
        if (c.x - sheet.x) ^ 2 + (c.z - sheet.z) ^ 2 < 6.6 ^ 2 then list[#list + 1] = c end
      end
    end
  end
  if #list == 0 then
    local deck = deckName(kind)
    for _, c in ipairs(cards) do if c.name == deck or c.name == kind then list[#list + 1] = c end end
  end
  for _, c in ipairs(list) do total = total + c.count end
  local last, count = (state.cards[kind] or ""):match("^(.*)/(%d+)$")
  local best, most = nil, -1
  for _, c in ipairs(list) do
    -- schon in einer früheren Runde gezogen? Dann ist inzwischen eine Karte dazugekommen
    local old = (state.old[kind] or {})[c.guid] or (c.guid == last and total > tonumber(count))
    -- am sichersten ist die Initiative im Tracker, dann "neu", dann einzelne Karte vor Stapel
    local score = c.rank + (old and 0 or 10) + (shown and shown[c.ini] and 100 or 0)
    if score > most then best, most = c, score end
  end
  if not best then return nil end
  local card = {}
  for k, v in pairs(best) do card[k] = v end
  card.id = best.guid .. "/" .. total
  return card
end

--- Kartentext in Initiative-Einträge zerlegen (manche Karten handeln mehrmals pro Runde)
local function entriesOf(card)
  local list = {}
  for line in (card.text .. "\n"):gmatch("([^\r\n]*)[\r\n]") do
    local ini, rest = line:match("^%s*(%d+)[^:]*:?(.*)$")
    if ini then
      list[#list + 1] = { ini = tonumber(ini), text = trim(rest) }
    elseif #list > 0 and trim(line) ~= "" then
      list[#list].text = list[#list].text .. "; " .. trim(line)
    end
  end
  if #list == 0 then list[1] = { ini = card.ini, text = "" } end
  return list
end

local function firstValue(actions, kind)
  for _, a in ipairs(actions) do if a.t == kind then return a.v end end
end

--- Aktionen zu einer Karte. Rückgabe: actions oder nil, mögliche Karten
local function resolveCard(deck, ini, text, shuffle, sum)
  local options, seen, exact = {}, {}, false
  -- am sichersten ist der genaue Text der Karte
  for _, c in ipairs(sum and D.cards(deck) or {}) do for _, n in ipairs(c.sums or {}) do if n == sum then return c.actions end end end
  -- das Mischsymbol unterscheidet manche Karten mit gleicher Initiative
  for _, c in ipairs(D.cards(deck) or {}) do if c.ini == ini and c.shuffle == shuffle then exact = true end end
  for _, c in ipairs(D.cards(deck) or {}) do
    if c.ini == ini and (not exact or c.shuffle == shuffle) and not seen[signature(c.actions)] then
      seen[signature(c.actions)] = true
      options[#options + 1] = c.actions
    end
  end
  if #options == 0 then
    local parsed = text ~= "" and parseText(text) or {}
    if #parsed > 0 then return parsed end
    return nil, {}
  end
  if #options > 1 then
    if text == "" then return nil, options end
    table.sort(options, function(a, b) return similarity(a, text) > similarity(b, text) end)
    if similarity(options[1], text) == similarity(options[2], text) then return nil, options end
  end
  -- weicht der Text des Mods in den Grundwerten ab (angepasstes Deck), gilt der Mod
  if text ~= "" then
    local parsed = parseText(text)
    for _, kind in ipairs({ "move", "attack" }) do
      local mine, theirs = firstValue(options[1], kind), firstValue(parsed, kind)
      if theirs and mine ~= theirs then return parsed end
    end
  end
  return options[1]
end

-- ---------------------------------------------------------------- Initiative-Tracker des Mods

local function modUI()
  local ok, ui = pcall(function() return Global.UI end)
  if ok and ui ~= nil then return ui end
  return UI
end

--- Zeilen des Trackers von oben nach unten: { row, id, name, ini, monster, rest, hidden, marked }
local function trackerRows()
  local rows, ui = {}, modUI()
  if ui == nil or not uiOn(ui, "Initiative_1") then return rows end
  -- Szenario-Figuren mit eigener Initiative stehen wie Monster im Tracker, ihre Züge führen aber die Spieler aus
  local own = ALLY.names()
  for k = 1, 30 do
    if not uiOn(ui, "Initiative_" .. k) then break end
    local button = "InitiativeButton_" .. k
    local ini, name = uiText(ui, button, "text"):match("^%s*(%d+)%s*%-%s*(.-)%s*$")
    local who = name or trim(uiText(ui, button, "value"))
    local rester = who:match("^(.-)%s*%-%s*Long Rest$")
    rows[k] = { row = k, id = who .. "/" .. tostring(ini), name = rester or who, ini = tonumber(ini), rest = rester ~= nil, hidden = ini == nil,
      monster = uiOn(ui, "MonsterAbilityCard_" .. k) and not own[who], marked = uiText(ui, button, "color"):find("rgba%(0%.6") ~= nil }
  end
  return rows
end

local rowMarks = {} -- zuletzt gewünschte Markierung je Zeile

--- Zeile rot markieren oder wieder freigeben (dasselbe wie ein Klick auf die Zeile)
local function markRow(row, red)
  local button = "InitiativeButton_" .. row.row
  rowMarks[button] = red
  pcall(function() Global.executeScript('MarkInitiative(nil, nil, "' .. button .. '")') end)
  Wait.frames(function()
    local ui = modUI()
    if rowMarks[button] ~= red then return end -- inzwischen gilt schon wieder etwas anderes
    if (uiText(ui, button, "color"):find("rgba%(0%.6") ~= nil) ~= red then
      pcall(function()
        ui.setAttribute(button, "color", red and "rgba(0.6, 0, 0, 0.95)" or "rgba(0, 0, 0, 0.95)")
        ui.setAttribute(button, "textColor", "rgba(1, 1, 1, 1)")
      end)
    end
  end, 5)
end

--- Initiativen der Monster laut Tracker: Name -> { [Initiative] = true }
local function shownInitiatives()
  local t = {}
  for _, r in ipairs(trackerRows()) do
    if r.monster and r.ini then
      t[r.name] = t[r.name] or {}
      t[r.name][r.ini] = true
    end
  end
  return t
end

-- ---------------------------------------------------------------- Monstergruppen

local luck = {} -- Los für Gruppen mit gleicher Initiative

--- Gehört die Zeile des Trackers zu dieser Gruppe?
local function belongs(group, row)
  return row.monster and group.ini == row.ini and (group.kind == row.name or group.memo == row.name)
end

local function collectGroups()
  local cards, sheets, shown, groups, byKey = openCards(), sheetInfo(), shownInitiatives(), {}, {}
  for _, o in ipairs(getObjectsWithTag("Enemy")) do
    -- manche Szenarien in Frosthaven stellen Monster auf den Plan, die nicht handeln: Zu ihnen gehört kein Kartenstapel
    if o.getPosition().y > MIN_Y and not isContainer(o) and (not FH.on() or FH.deckOf(kindOf(o, sheets))) then
      local kind, ally = kindOf(o, sheets), isAlly(o)
      local card = cardFor(kind, cards, sheets, shown[kind] or shown[o.memo or ""])
      for i, entry in ipairs(card and entriesOf(card) or { {} }) do
        local key = kind .. (ally and "/ally" or "") .. "/" .. i
        local g = byKey[key]
        if not g then
          g = { key = key, kind = kind, memo = o.memo or kind, ally = ally, deck = card and D.cards(card.name) and card.name or deckName(kind), ini = entry.ini, text = entry.text or "",
            card = card and card.id, count = 0, shuffle = card and card.shuffle, sum = card and card.text and FH.on() and FH.sum(card.text) or nil }
          local id = key .. tostring(g.card)
          luck[id] = luck[id] or math.random()
          g.luck = luck[id]
          byKey[key] = g
          groups[#groups + 1] = g
        end
        g.count = g.count + 1
      end
    end
  end
  for _, g in ipairs(groups) do
    -- keine Karte offen = Deck wurde gemischt: dieselbe Karte darf danach wiederkommen
    if not g.card then
      local prefix = g.kind .. (g.ally and "/ally" or "") .. "/"
      for key in pairs(state.done) do if key:sub(1, #prefix) == prefix then state.done[key] = nil end end
    end
    g.done = g.card ~= nil and state.done[g.key] == g.card
  end
  -- bei gleicher Initiative entscheidet das Los
  table.sort(groups, function(a, b)
    if (a.ini or 999) ~= (b.ini or 999) then return (a.ini or 999) < (b.ini or 999) end
    -- in Frosthaven handeln Verbündete vor Gegnern derselben Art
    if FH.on() and a.kind == b.kind and a.ally ~= b.ally then return a.ally end
    if a.luck ~= b.luck then return a.luck < b.luck end
    return a.key < b.key
  end)
  return groups
end

local restored = false -- Zustand gerade aus einem Spielstand übernommen, passt er zu diesem Tisch?

--- Kommt der Würfel aus den gespeicherten Objekten, stammen seine Notizen von einem anderen Tisch: nur die Schalter gelten
local function dropOldTable()
  if next(state.seen) == nil then return end
  for guid in pairs(state.seen) do if getObjectFromGUID(guid) ~= nil then return end end
  for _, k in ipairs({ "done", "seen", "before", "cards", "old", "age", "marks", "icons", "boost", "perched", "summons", "called", "face", "sides", "young", "spared", "veil", "steps" }) do state[k] = {} end
  state.fresh, state.shown = true, nil
end

--- Merkt sich, bei welcher ausliegenden Karte ein Monster zum ersten Mal auf dem Feld stand (frisch beschworene Monster
--- setzen die laufende Runde aus), und in welcher Reihenfolge die Beschwörungen der Spieler aufgetaucht sind.
local function noteFigures()
  if restored then
    restored = false
    dropOldTable()
  end
  local cards, sheets, shown, byKind = openCards(), sheetInfo(), shownInitiatives(), {}
  for _, o in ipairs(getObjectsWithTag("Enemy")) do
    local guid = o.getGUID()
    if o.getPosition().y > MIN_Y and not isContainer(o) then
      local kind = kindOf(o, sheets)
      if byKind[kind] == nil then
        local card = cardFor(kind, cards, sheets, shown[kind] or shown[o.memo or ""])
        byKind[kind] = card and card.id or "keine"
        -- Karten früherer Runden merken; liegen weniger Karten offen als zuvor, wurde das Deck gemischt
        local last, count = (state.cards[kind] or ""):match("^(.*)/(%d+)$")
        local guid, total = byKind[kind]:match("^(.*)/(%d+)$")
        if not guid or (count and tonumber(total) < tonumber(count)) then
          state.old[kind] = nil
        elseif last and last ~= guid then
          state.old[kind] = state.old[kind] or {}
          state.old[kind][last] = true
          turnover = true
        end
      end
      local id = byKind[kind]
      if not state.seen[guid] then state.seen[guid] = state.fresh and "alt" or id end
      -- neue Karte = neue Runde: gemerkte Initiative-Antworten gelten nicht mehr
      if state.cards[kind] and state.cards[kind] ~= id then state.before = {} end
      state.cards[kind] = id
    end
  end
  CREW.note()
  state.fresh = nil
end

--- Reihenfolge der Figuren in dieser Runde: Name -> Rang (kleiner = früher), Name -> Initiative; dazu, ob Tracker oder Karten der Spieler etwas verraten
local function turnOrder(names)
  local rank, value = {}, {}
  -- ist der Tracker leer, zählen die Karten: die der Spieler und die der Monster (die handeln bei gleicher Initiative nach den Spielern)
  local function withMonsters()
    local ordered = next(rank) ~= nil
    for _, g in ipairs(collectGroups()) do if g.ini and not rank[g.kind] then rank[g.kind], value[g.kind] = g.ini + 0.5, g.ini end end
    return rank, value, ordered
  end
  -- 1. Tracker: seine Zeilen sind schon nach erster und zweiter Karte sortiert
  for i, r in ipairs(trackerRows()) do
    if r.name ~= "" and not r.hidden and not rank[r.name] then rank[r.name], value[r.name] = i, r.ini end
  end
  for name in pairs(names) do if rank[name] then return rank, value, true end end
  if FH.on() then
    rank, value = FH.played(names)
    return withMonsters()
  end
  -- 2. ausgespielte Karten auf der Play Area: "Name (Initiative)", links liegt die führende Karte
  pcall(function()
    local area = nil
    for _, o in ipairs(allObjects()) do if trim(o.getName()) == "Play Area" then area = o end end
    if not area then return end
    local c, size, cards = area.getPosition(), area.getBounds().size, {}
    for _, o in ipairs(allObjects()) do
      if objType(o) == "Card" and not o.is_face_down then
        local p, ini, class, owner = o.getPosition(), tonumber(o.getName():match("%((%d+)[^%)]*%)%s*$")), trim(o.getDescription()), nil
        -- auf der Karte steht Volk und Klasse, z. B. "Valrath Sunkeeper"
        for name in pairs(names) do if class:sub(-#name) == name then owner = name end end
        if ini and owner and math.abs(p.x - c.x) <= size.x / 2 and math.abs(p.z - c.z) <= size.z / 2 then
          cards[owner] = cards[owner] or {}
          table.insert(cards[owner], { x = p.x, ini = ini })
        end
      end
    end
    if next(cards) then
      for name in pairs(names) do
        local l = cards[name] or { { x = 0, ini = 99 } }
        table.sort(l, function(a, b) return a.x < b.x end)
        rank[name], value[name] = l[1].ini + (l[2] and l[2].ini or 99) / 1000, l[1].ini
      end
    end
  end)
  return withMonsters()
end

--- Rang jeder Figur eintragen. Beschwörungen handeln direkt vor ihrer Klasse, in der Reihenfolge ihres Erscheinens.
local function applyOrder(figs, rank, value)
  for _, f in ipairs(figs) do
    local plain = trim(f.name:gsub("%s*%d+$", ""))
    local r, v = rank[f.name] or rank[f.type or plain] or rank[plain], value[f.name] or value[f.type or plain] or value[plain]
    if not r then
      local owner = (f.summon or f.name == "Bear Companion") and D.ownerOf(plain)
      if owner and rank[owner] then r, v = rank[owner] - 0.5 + (f.summon and (state.age[f.guid] or 0) / 10000 or -0.1), value[owner] end
    end
    local due = f.due or FH.on() and f.monster and not FH.deckOf(f.type) and D.fh.still[f.type]
    if not r and due then
      -- handelt nicht, hat für den Fokus seiner Gegner aber eine Initiative: hinter allen, die davor dran sind
      r, v = 0, due
      for name, n in pairs(value) do if n <= v and rank[name] > r then r = rank[name] end end
      r = r + 0.5
    end
    -- innerhalb einer Gruppe handelt die Elite zuerst, dann geht es nach der Nummer
    if r and f.monster then r = r + (f.first and 0 or f.elite and 0.05 or 0.1) + math.min(f.number, 40) / 1000 end
    if r and not f.monster and not f.summon and f.name ~= "Bear Companion" and LAID.wears(f.name, "last") then r, v = math.max(r, 99.5), 99 end
    if r and f.summon and plain == "Snow Fox" then r, v = math.max(r, 99.5), 99 end
    local rod = LAID.using("first")
    if rod and rod.on == f.name then r, v = -1, 1 end
    f.ini, f.shown = r, v
    -- völlig gleichrangige Figuren: der Zufall legt für diesen Zug eine Reihenfolge fest, sonst werden die Spieler gefragt
    if r and state.random then f.ini = r + math.random() / 1000000 end
  end
end

-- ---------------------------------------------------------------- Linien auf dem Spielfeld

local gridLines, actionLines, fieldLines = {}, {}, {}

local function showLines()
  local all = {}
  if gridOn then for _, l in ipairs(gridLines) do all[#all + 1] = l end end
  for _, l in ipairs(actionLines) do all[#all + 1] = l end
  for _, l in ipairs(fieldLines) do all[#all + 1] = l end
  self.setVectorLines(all)
end

--- Umrisse aller Teile, die höher sind als die Spielfläche (Felsen, Schränke, Truhen …): { x0, x1, z0, z1, top }. Figuren zählen nicht
local function solids()
  local list = {}
  for _, o in ipairs(allObjects()) do
    local y = o.getPosition().y
    if y > MIN_Y and y < TOP + 2 and not isContainer(o) and not NO_SOLID[objType(o)] and o.getGUID() ~= self.getGUID()
      and not FH.isFigure(o) then
      pcall(function()
        local b, top = o.getBounds(), nil
        local c, w = b.center, b.size
        top = c.y + w.y / 2
        pcall(function()
          -- manche Teile sind höher als ihr Kollisionskörper
          local v = o.getVisualBoundsNormalized()
          if v.size.x < w.x + 1.5 and v.size.z < w.z + 1.5 then top = math.max(top, v.center.y + v.size.y / 2) end
        end)
        if top > TOP + 0.1 and w.x < 9 and w.z < 9 then
          list[#list + 1] = { x0 = c.x - w.x / 2, x1 = c.x + w.x / 2, z0 = c.z - w.z / 2, z1 = c.z + w.z / 2, top = math.min(top, TOP + 4) }
        end
      end)
    end
  end
  return list
end

--- Höhe, in der eine Markierung auf einem Feld zu sehen ist, auch wenn dort ein Felsen oder Schrank steht
local function clearOf(list, x, z, y)
  for _, b in ipairs(list or {}) do if x >= b.x0 and x <= b.x1 and z >= b.z0 and z <= b.z1 then y = math.max(y, b.top) end end
  return y
end

local function hexOutline(lat, k, color, size, thickness, above)
  local x, z = hexToWorld(lat, E.unkey(k))
  local pts, y = {}, clearOf(above, x, z, lat.y) + 0.12
  for i = 0, 6 do
    local a = math.rad(60 * i + (lat.flat and 0 or 30))
    pts[#pts + 1] = self.positionToLocal({ x + size * math.cos(a), y, z + size * math.sin(a) })
  end
  return { points = pts, color = color, thickness = thickness or 0.05, rotation = { 0, 0, 0 } }
end

local function lineBetween(lat, list, color, thickness)
  local pts = {}
  for _, k in ipairs(list) do
    local x, z = hexToWorld(lat, E.unkey(k))
    pts[#pts + 1] = self.positionToLocal({ x, lat.y + 0.3, z })
  end
  return { points = pts, color = color, thickness = thickness or 0.12, rotation = { 0, 0, 0 } }
end

-- ---------------------------------------------------------------- Bedienfeld

local drawPanel = nil

local function nextGroup()
  for _, g in ipairs(groupsShown) do if not g.done and not g.marked and g.ini then return g end end
end

local auto = { tried = {}, status = "", rows = "" } -- Automatik: wer laut Tracker am Zug ist

local ANSWERS = 30 -- so viele Antwortknöpfe gibt es höchstens

--@include panel.lua
--@include modbar.lua

--- Monstergruppen, wie sie gerade ausliegen; im Tracker schon rot markierte gelten als erledigt
local function readGroups()
  local groups = CREW.join(collectGroups())
  for _, r in ipairs(trackerRows()) do
    for _, g in ipairs(groups) do if r.monster and r.marked and belongs(g, r) then g.marked = true end end
  end
  return groups
end

local function refresh()
  if busy and Time.time - heart > 8 then
    -- die Coroutine ist mit einem Fehler abgebrochen: Bedienfeld wieder freigeben
    busy, prompt, run = false, nil, nil
    if carried ~= nil then carried.use_gravity = true end
    fieldLines = {}
    carried, state.air = nil, nil
    lastMove = history[#history]
    broadcastToAll(tx("went_wrong"), RED)
    drawPanel()
  end
  if busy or prompt then return end
  try(noteFigures)
  if run then return end
  local groups = try(readGroups)
  if not groups then return end
  local parts = { auto.status }
  for _, g in ipairs(groups) do parts[#parts + 1] = g.key .. ":" .. tostring(g.ini) .. ":" .. g.count .. ":" .. tostring(g.done or g.marked) end
  local id = table.concat(parts, ";")
  groupsShown = groups
  if id ~= state.shown then
    state.shown = id
    drawPanel()
  end
end

--- Fragt die Spieler über Knöpfe am Bedienfeld; wartet innerhalb der Coroutine auf die Antwort.
--- fields: zu jeder Antwort eine Stelle { x, y, z, name } auf dem Tisch, die dort auch anklickbar ist
local function ask(text, options, fields)
  prompt = { text = text, options = options, fields = fields }
  broadcastToAll(tx("ai") .. ": " .. text, GOLD)
  -- auf dem Spielplan bekommt jedes Feld einen Ring; steht dort etwas Hohes, führt ein Strich hinunter zum Feld
  for i, f in ipairs(fields or {}) do
    if f.ring and i <= ANSWERS then
      fieldLines[#fieldLines + 1] = f.ring
      if f.y - f.ground > 0.5 then
        fieldLines[#fieldLines + 1] = { points = { self.positionToLocal({ f.x, f.ground, f.z }), self.positionToLocal({ f.x, f.y, f.z }) }, color = GREEN, thickness = 0.06, rotation = { 0, 0, 0 } }
      end
    end
  end
  showLines()
  drawPanel()
  while not prompt.answer do pause() end
  local answer = prompt.answer
  prompt, fieldLines = nil, {}
  showLines()
  drawPanel()
  return answer > 0 and answer or nil
end

--- Eine von mehreren gleichwertigen Möglichkeiten: je nach Schalter lost die KI oder die Spieler wählen.
--- Rückgabe: Nummer in der Liste; nil, wenn die Frage abgebrochen wurde
local function decide(list, text, options, fields)
  if #list < 2 then return 1 end
  if state.random then return math.random(#list) end
  return ask(text, options, fields)
end

--- Stellen über Figuren, damit die Spieler eine von ihnen anklicken können
local function overHeads(figs)
  local names, fields = {}, {}
  for i, f in ipairs(figs) do
    local p, top = f.obj.getPosition(), nil
    pcall(function()
      local b = f.obj.getBounds()
      top = b.center.y + b.size.y / 2
    end)
    names[i] = i .. ": " .. f.name
    fields[i] = { x = p.x, y = (top or p.y + 2) + 0.3, z = p.z, name = f.name }
  end
  return names, fields
end

--- Stellen auf Feldern des Spielplans, über allem, was dort steht
local function onHexes(lat, keys)
  local numbers, fields, above = {}, {}, solids()
  for i, k in ipairs(keys) do
    local x, z = hexToWorld(lat, E.unkey(k))
    numbers[i], fields[i] = tostring(i), { x = x, y = clearOf(above, x, z, lat.y) + 0.14, z = z, ground = lat.y, ring = hexOutline(lat, k, GREEN, 0.7, 0.07, above) }
  end
  return numbers, fields
end

-- ---------------------------------------------------------------- Protokoll für "Rückgängig"

-- Was der laufende Zug verändert hat. Einträge für Figuren: { fig, name, n } Zustand, { fig, hp } Trefferpunkte,
-- { fig, deck, ... } Karte im Modifikatordeck; alles andere: { undo = Funktion } und gilt für die ganze Gruppe
local journal = {}

--- Merkt sich, wie sich eine Änderung zurücknehmen lässt. "Anderes Feld" lässt solche Änderungen stehen
local function record(undo) journal[#journal + 1] = { undo = undo } end

-- ---------------------------------------------------------------- Elemente

--- Elementmarke auf der Leiste. Rückgabe: Marke, true wenn stark oder schwindend
local function elementToken(el)
  if FH.on() then
    local n = FH.element(TOKEN[el][1])
    if n then return true, n > 0 end
    return nil
  end
  for _, o in ipairs(allObjects()) do
    if trim(o.getName()) == TOKEN[el][1] and not isContainer(o) then
      local p = o.getPosition()
      if p.y > MIN_Y and math.abs(p.x) < 5 and math.abs(p.z + 23.7) < 4 then return o, p.x > -1.3 end
    end
  end
end

local function setElement(el, strong)
  if FH.on() then
    local name = TOKEN[el][1]
    local before = FH.element(name)
    if not before then return end
    FH.setElement(name, strong and 2 or 0)
    return record(function() FH.setElement(name, before) end)
  end
  local o, t = elementToken(el), TOKEN[el]
  if not o then return end
  local before = o.getPosition()
  o.setPosition({ strong and t[3] or t[2], 2.07, t[4] })
  record(function()
    local now = elementToken(el)
    if now then now.setPosition({ before.x, before.y, before.z }) end
  end)
end

--- Die Karte verbraucht ihre Elemente, sobald das erste Monster der Gruppe handelt
local function payElements(group)
  if group.paid then return end
  group.paid = true
  record(function() group.paid = false end)
  if group.any then group.use[group.any] = true end
  if group.damp then setElement(group.damp, false) end
  for el, used in pairs(group.use) do
    if used and TOKEN[el] then
      setElement(el, false)
      say(tx("el_used", { el = tx(el) }), GREEN)
    end
  end
end

--- Zusatztext der Karte auflösen; nil, wenn das nötige Element fehlt
local function resolveText(s, group)
  local rest = s:match("^Verbraucht ein beliebiges Element: (.*)$")
  if rest then
    if not group.any then return nil end
    s = rest
  end
  local word, inner = s:match("^Verbraucht (%S+): (.*)$")
  if word and EL_OF[word] then
    if not group.use[EL_OF[word]] then return nil end
    s = inner
  end
  s = trim((s:gsub("%s*%[mit (%S+): (.-)%]", function(w, t)
    if EL_OF[w] and not group.use[EL_OF[w]] then return "" end
    return " [mit " .. w .. ": " .. t .. "]"
  end)))
  -- "Eis oder Erde", "ein beliebiges Element": eines davon, das ist Sache der Spieler oder des Zufalls
  local one, two = s:match("^Erzeugt (%S+) oder (%S+)$")
  local list = one and { EL_OF[one], EL_OF[two] } or s == "Erzeugt ein beliebiges Element" and { "fire", "ice", "air", "earth", "light", "dark" }
  if list then
    if not group.made then
      local names = {}
      for i, el in ipairs(list) do names[i] = tx(el) end
      local question, pick = tx("ask_create", { kind = group.kind }), nil
      -- das Element, das eine Beschwörung der Helden erzeugt, sucht sich ihr Spieler aus
      if group.crew then pick = ask(question, names) else pick = decide(list, question, names) end
      group.made = list[pick or 1]
    end
    s = "Erzeugt " .. ELEMENT[group.made]
  end
  local made = s:match("^Erzeugt (%S+)$")
  if made and EL_OF[made] then group.create[EL_OF[made]] = true end
  return s
end

-- ---------------------------------------------------------------- Zustände und Trefferpunkte

-- Was als Zustand auf Karten steht; Curse und Bless sind im Mod Karten für das Modifikatordeck
local IS_CONDITION = {}
for _, c in ipairs({ "Poison", "Wound", "Muddle", "Immobilize", "Disarm", "Stun", "Strengthen", "Invisible", "Regenerate", "Curse", "Bless", "Bane", "Brittle", "Impair", "Ward" }) do IS_CONDITION[c] = true end
-- Marken des Mods für Werte, die nur in dieser Runde gelten
local MARK = { shield = "Xtra Shield", retaliate = "Xtra Retaliate", attack = "Xtra Attack" }

local owed = {}     -- Curse/Bless-Karten, die bei "Anderes Feld" schon im Deck liegen
local pending = nil -- Zustände, die mit dem Zug des zuletzt gezogenen Monsters auslaufen

local function activeOn(o) return activeIn(readState(o)) end
local function plainName(f) return trim((f.name:gsub("%s*%d+$", ""))) end
local function listNames(figs)
  local t = {}
  for i, f in ipairs(figs) do t[i] = f.name end
  return table.concat(t, ", ")
end

--- Zustand über das Skript der Figur setzen (dieselbe Funktion wie im Kontextmenü des Mods).
--- Rückgabe: "neu" und Anzahl, "schon", "immun" oder nil, wenn es nicht geklappt hat
local function give(f, name, n, quiet)
  local o = f.obj
  if o == nil then return nil end
  if f.thing then return "immun" end
  local before = activeOn(o)[name] or 0
  if FH.piece(o) then
    if before == 0 then o = FH.edit(o, function(s) FH.count(s.conditions, name, 1) end) end
    f.obj = o
  else pcall(function() for _ = 1, n or 1 do o.call("addCondition", name) end end) end
  local now = activeOn(o)[name] or 0
  f.renewed = f.renewed or {}
  f.renewed[name] = true
  if now > 0 then f.cond[name] = now end
  if now > before then
    if not quiet then journal[#journal + 1] = { fig = f, name = name, n = now - before } end
    return "neu", now - before
  end
  if before > 0 then return "schon" end
  local ok, immune = pcall(function() return hasTag(o, "Has Immunities") and o.call("isImmuneTo", name) end)
  return ok and immune and "immun" or nil
end

--- Zustände entfernen: list = Name -> Anzahl. Der Mod kann von außen nur alles löschen, die übrigen kommen deshalb gleich wieder drauf.
--- Rückgabe: Namen der entfernten Zustände
local function take(f, list, quiet)
  local o, gone = f.obj, {}
  if o == nil then return gone end
  local before, change = activeOn(o), false
  for name in pairs(list) do if before[name] then change = true end end
  if not change then return gone end
  if FH.piece(o) then
    o = FH.edit(o, function(s) for name, n in pairs(list) do FH.count(s.conditions, name, -n) end end)
    f.obj = o
  else
    pcall(function()
      o.call("clearConditions")
      for name, n in pairs(before) do for _ = 1, n - (list[name] or 0) do o.call("addCondition", name) end end
    end)
  end
  local now = activeOn(o)
  for name in pairs(list) do
    local n = (before[name] or 0) - (now[name] or 0)
    if n > 0 then
      gone[#gone + 1] = name
      if not quiet then journal[#journal + 1] = { fig = f, name = name, n = -n } end
    end
    f.cond[name] = now[name]
  end
  table.sort(gone)
  return gone
end

local function readHp(o)
  if FH.piece(o) then
    local hp = readState(o).health
    if hp then return hp.value, hp.max end
    return nil
  end
  local ok, hp = pcall(function() return o.call("getHp") end)
  if ok and type(hp) == "table" and tonumber(hp.value) then return tonumber(hp.value), tonumber(hp.max) or tonumber(hp.value) end
end

--- Trefferpunkte eintragen
local function putHp(f, value, max)
  local o = f.obj
  if FH.piece(o) then f.obj = FH.edit(o, function(s) s.health = { value = value, maximum = max } end)
  else pcall(function() o.call("setHp", { value = value, max = max }) end) end
end

--- Trefferpunkte ändern (positiv = Heilung), nie unter 0 oder über das Maximum. Rückgabe: tatsächliche Änderung oder nil
local function hitPoints(f, n)
  local o = f.obj
  if o == nil then return nil end
  if FH.piece(o) then FH.notes(true) end
  local value, max = readHp(o)
  if not value then return nil end
  n = math.max(-value, math.min(max - value, n))
  if n == 0 then return 0 end
  if FH.piece(o) then putHp(f, value + n, max) else pcall(function() for _ = 1, math.abs(n) do o.call(n > 0 and "add" or "sub") end end) end
  local now = readHp(f.obj) or value
  if now ~= value then journal[#journal + 1] = { fig = f, hp = now - value } end
  f.hp = now
  if now <= 0 then f.dead = true end
  return now ~= value and now - value or nil
end

-- ---------------------------------------------------------------- Modifikatordecks

local function waitFor(seconds)
  local t = Time.time + seconds
  while Time.time < t do pause() end
end

--- Sitzplatzfarbe zu einer Klasse, wie der Mod sie kennt
local function colorOf(class)
  if FH.on() then return FH.colorOf(class) end
  for _, color in ipairs({ "Red", "White", "Blue", "Green" }) do
    local ok, name = pcall(function() return Global.call("getClassFromColor", color) end)
    if ok and type(name) == "string" and name ~= "" and class:find(name, 1, true) then return color, name end
  end
end

--- Platz des Nachziehstapels, wie der Mod ihn sucht: die Monster haben einen festen, die Spieler einen auf ihrer Matte
local function deckSpot(class)
  if FH.on() then return FH.deckSpot(class) end
  if not class then return { x = -2.04, z = -16.05 } end
  local home, best, near = nil, nil, 9
  for _, o in ipairs(allObjects()) do
    if trim(o.getName()) == "Character Mat" and trim(o.getDescription()) == trim(class) then home = o.getPosition() end
  end
  if not home then return nil end
  for _, o in ipairs(allObjects()) do
    if trim(o.getName()) == "Player Mat" then
      local p = o.getPosition()
      local d = (p.x - home.x) ^ 2 + (p.z - home.z) ^ 2
      if d < near ^ 2 and (not best or d < best.d) then best = { d = d, o = o } end
    end
  end
  if not best then return nil end
  local p = best.o.positionToWorld({ 0.62, 1, -0.4 })
  return { x = p.x, z = p.z }
end

--- Oberster Stapel (oder einzelne Karte) an einem Platz
function pileAt(spot)
  local top = nil
  for _, o in ipairs(allObjects()) do
    local kind = objType(o)
    if kind == "Deck" or kind == "Card" then
      local p = o.getPosition()
      if p.y > MIN_Y and (p.x - spot.x) ^ 2 + (p.z - spot.z) ^ 2 < 1 and (not top or p.y > top.getPosition().y) then top = o end
    end
  end
  return top
end

--- Karten eines Stapels in ihrer Reihenfolge, als Daten
local function cardsIn(pile)
  if pile == nil then return {} end
  local data = pile.getData()
  return objType(pile) == "Deck" and data.ContainedObjects or { data }
end

local function indexOf(cards)
  local t = {}
  for i, c in ipairs(cards) do t[c.GUID] = i end
  return t
end

--- Vorrat des Mods, in den eine Curse- oder Bless-Karte gehört
local function supplyFor(name)
  if FH.on() then return getObjectFromGUID(name:find("Bless") and "am.bless" or name:find("Monster") and "am.curse.monster" or "am.curse.player") end
  return getObjectFromGUID(name:find("Bless") and "f96829" or name:find("Monster") and "670e89" or "1802d6")
end

--- Curse oder Bless in das Modifikatordeck mischen: Monster haben ein gemeinsames Deck, Beschwörungen nutzen das ihrer Klasse.
--- Der Zustand vor dem Mischen wird gemerkt, damit "Rückgängig" ihn wiederherstellen kann.
local function deckCard(f, name, n)
  for i, j in ipairs(owed) do
    if j.fig.guid == f.guid and j.deck == name then
      table.remove(owed, i)
      journal[#journal + 1] = j
      return "schon"
    end
  end
  local color, class = nil, nil
  -- Verbündete Monster und Begleiter haben in Frosthaven ein gemeinsames eigenes Deck
  local ally = FH.on() and f.team == "P" and (f.monster or f.helper) or false
  if not f.monster and not ally then
    color, class = colorOf((f.summon or f.name == "Bear Companion") and D.ownerOf(plainName(f)) or f.name)
    if not color then return nil end
  end
  local spot, before, empty = nil, nil, false
  local supply = supplyFor(name == "Curse" and (f.monster or ally) and "Monster Curse" or name)
  pcall(function() empty = #supply.getObjects() == 0 end)
  if empty then return "leer" end
  pcall(function()
    if ally then spot = FH.deckSpot(nil, "Ally") else spot = deckSpot(class) end
    if spot then before = cardsIn(pileAt(spot)) end
  end)
  local ok = pcall(function()
    for _ = 1, n or 1 do
      if ally then FH.mix(supply, spot)
      elseif color then Global.call(name == "Curse" and "addCurse" or "addBless", { color = color })
      else Global.call(name == "Curse" and "addCurseEnemy" or "addBlessEnemy") end
    end
  end)
  if not ok then return nil end
  local entry = { fig = f, deck = name }
  journal[#journal + 1] = entry
  if before and #before > 0 then
    -- welche Karte ist dazugekommen? Der Mod mischt sie sofort ein, sichtbar ist sie erst nach ein paar Bildern
    local old, added, limit = indexOf(before), {}, Time.time + 1
    while #added < (n or 1) and Time.time < limit do
      pause()
      added = {}
      pcall(function() for _, c in ipairs(cardsIn(pileAt(spot))) do if not old[c.GUID] then added[#added + 1] = { guid = c.GUID, name = c.Nickname or "" } end end end)
    end
    if #added == 0 then
      journal[#journal] = nil
      return nil
    end
    entry.spot, entry.before, entry.added = spot, before, added
  end
  return "neu"
end

--- Eine hinzugefügte Karte wiederfinden (im Stapel, auf der Ablage, irgendwo auf dem Tisch) und in den Vorrat zurücklegen
local function takeOut(entry, card)
  local bag = supplyFor(card.name)
  if bag == nil then return false end
  for _, c in ipairs(bag.getObjects()) do if c.guid == card.guid then return true end end -- der Mod war schneller
  local loose = getObjectFromGUID(card.guid)
  if loose ~= nil and objType(loose) == "Card" then
    bag.putObject(loose)
    return true
  end
  for _, o in ipairs(allObjects()) do
    if objType(o) == "Deck" and o.getPosition().y > MIN_Y then
      for _, c in ipairs(o.getObjects()) do
        if c.guid == card.guid then
          local p = o.getPosition()
          bag.putObject(o.takeObject({ guid = card.guid, position = { p.x, p.y + 3, p.z }, smooth = false }))
          return true
        end
      end
    end
  end
  return false
end

--- Den Nachziehstapel wieder in die Reihenfolge von vorher bringen. Karten, die die Spieler inzwischen gezogen haben, bleiben gezogen.
--- Ein Stapel lässt sich nicht umsortieren: darüber entsteht ein neuer, und erst wenn er vollständig da ist, verschwindet der alte.
local function sortBack(entry)
  local pile = pileAt(entry.spot)
  local now = cardsIn(pile)
  if #now < 2 then return true end
  local order, sorted, extra = indexOf(entry.before), {}, {}
  for _, c in ipairs(now) do
    if order[c.GUID] then sorted[#sorted + 1] = c
    elseif (c.Nickname or ""):find("Bless") or (c.Nickname or ""):find("Curse") then extra[#extra + 1] = c
    else return false end -- Karten von der Ablage: der Mod hat neu gemischt, die alte Reihenfolge gibt es nicht mehr
  end
  table.sort(sorted, function(a, b) return order[a.GUID] < order[b.GUID] end)
  -- Curse und Bless, die die Spieler selbst dazugemischt haben, bleiben an zufälliger Stelle darin
  for _, c in ipairs(extra) do table.insert(sorted, math.random(#sorted + 1), c) end
  local data, p, r, new = pile.getData(), pile.getPosition(), pile.getRotation(), nil
  data.ContainedObjects, data.DeckIDs = sorted, {}
  for i, c in ipairs(sorted) do data.DeckIDs[i] = c.CardID end
  local locked = data.Locked == true
  data.Locked = true
  local ok = pcall(function()
    new = spawnObjectData({ data = data, position = { p.x, p.y + 4, p.z }, rotation = { r.x, r.y, r.z }, sound = false })
  end)
  if not ok or new == nil then return false end
  local limit = Time.time + 4
  pause()
  while new ~= nil and new.spawning and Time.time < limit do pause() end
  if new == nil then return false end
  if new.spawning or objType(new) ~= "Deck" or #new.getObjects() ~= #sorted then
    destroyObject(new)
    return false
  end
  destroyObject(pile)
  pause()
  pause()
  new.setPosition({ p.x, p.y, p.z })
  new.setRotation({ r.x, r.y, r.z })
  new.setLock(locked)
  return true
end

--- Curse- oder Bless-Karte eines Zugs zurücknehmen
local function undoCard(entry)
  local card, name = entry.deck, entry.fig.name
  local out, sorted = entry.added ~= nil, false
  for _, c in ipairs(entry.added or {}) do
    local ok, found = pcall(takeOut, entry, c)
    if not (ok and found) then out = false end
  end
  if not out then return say(tx("deck_hand", { card = card, name = name }), GOLD) end
  waitFor(0.2) -- der Stapel ist erst im nächsten Bild wieder vollständig
  sorted = sortBack(entry)
  say(tx(sorted and "deck_back" or "deck_mixed", { card = card, name = name }), sorted and GREY or GOLD)
end

--- Zustände auf Figuren verteilen. Rückgabe: Anhang für die Chatzeile, true wenn es etwas Neues zu melden gibt
local function spread(figs, names, times)
  if not state.effects or #names == 0 or #figs == 0 then return "", false end
  local failed, immune, none, fresh, had = {}, {}, {}, false, false
  for _, f in ipairs(figs) do
    for _, c in ipairs(names) do
      local result, real, by = nil, LAID.filter(f, c)
      if real and by then say(tx("swapped", { name = f.name, old = c, new = real, by = by }), GREY) end
      if not real then result = "immun"
      elseif real == "Curse" or real == "Bless" then result = deckCard(f, real, times)
      else result = give(f, real) end
      if result == "immun" and by then c = c .. " (" .. by .. ")" end
      if result == "neu" then fresh = true
      elseif result == "schon" then had = true
      elseif result == "immun" then immune[#immune + 1] = tx("immune_to", { name = f.name, what = c })
      elseif result == "leer" then none[#none + 1] = tx("at", { name = f.name, what = c })
      else failed[#failed + 1] = tx("at", { name = f.name, what = c }) end
    end
  end
  if #failed > 0 then broadcastToAll(tx("by_hand", { list = table.concat(failed, ", ") }), GOLD) end
  if #none > 0 then say(tx("none_left", { list = table.concat(none, ", ") }), GREY) end
  local parts = {}
  if fresh then parts[1] = tx("set") elseif had then parts[1] = tx("had") end
  if #immune > 0 then parts[#parts + 1] = tx("immune", { list = table.concat(immune, ", ") }) end
  return #parts > 0 and " – " .. table.concat(parts, "; ") or "", fresh or #immune > 0
end

--- Schild oder Vergeltung für diese Runde als Marke auf die Figuren legen. Über den Monstern steht nur, was die Helden für ihre eigenen Angriffe wissen
--- müssen: Einen Angriffsbonus merkt sich der Würfel und rechnet ihn mit
local function mark(figs, name, n)
  if not state.effects then return "" end
  if name == MARK.attack then
    for _, f in ipairs(figs) do
      state.boost[f.guid] = (state.boost[f.guid] or 0) + n
      journal[#journal + 1] = { fig = f, boost = n }
    end
    return tx("boost_done")
  end
  local failed = {}
  for _, f in ipairs(figs) do
    local result, gained = give(f, name, n)
    if result == "neu" then
      journal[#journal].mark = true
      state.marks[f.guid] = state.marks[f.guid] or {}
      state.marks[f.guid][name] = (state.marks[f.guid][name] or 0) + gained
    elseif B.icon(f.obj, name, n) then
      -- ohne die Erweiterung des Mods gibt es diese Marke nicht: dann steht sie bei den Werten der Figur
      journal[#journal + 1] = { fig = f, icon = name, n = n }
    else
      failed[#failed + 1] = f.name
    end
  end
  if #failed > 0 then say(tx("mark_hand", { list = table.concat(failed, ", ") }), GOLD) end
  return #failed < #figs and tx("mark_done") or ""
end

local outdated = false -- die Runde ist zu Ende gegangen, während noch ein Monster zog

--- "Rückgängig" beginnt von vorn
local function forget() history, lastMove, journal, outdated = {}, nil, {}, false end

--- Die Runde ist vorbei: Marken wieder wegnehmen, die Züge lassen sich nicht mehr zurücknehmen.
--- idle = der laufende Auftrag hat noch nichts getan, sein Zug gehört schon zur neuen Runde
local function endRound(idle)
  if busy and not idle then outdated = true else forget() end
  local marks = state.marks
  state.marks, state.called, state.boost, state.veil = {}, {}, {}, {}
  LAID.round()
  CREW.round()
  ACT.round()
  local any = false
  for guid, list in pairs(marks) do
    local o = getObjectFromGUID(guid)
    if o ~= nil and #take({ obj = o, guid = guid, name = o.getName(), cond = {} }, list, true) > 0 then any = true end
  end
  if B.clear() then any = true end
  if any then say(tx("round_end"), GREY) end
end

--- Heilung nach den Regeln: Wound (in Frosthaven auch Bane und Brittle) fällt weg; bei Poison entfernt sie nur die Zustände. Rückgabe: Beschreibung
local function healFigure(f, n)
  local cure, text = {}, ""
  for _, c in ipairs({ "Poison", "Wound", "Bane", "Brittle" }) do if f.cond[c] then cure[c] = f.cond[c] end end
  local poisoned, gone = cure.Poison ~= nil, take(f, cure)
  if #gone > 0 then text = tx("removed", { list = table.concat(gone, tx("and")) }) end
  if poisoned then return tx("poisoned") .. text end
  local got = hitPoints(f, n)
  if not got then return tx("enter_hand") .. text end
  return tx("healed", { n = got, hp = f.hp, max = f.hpMax or "?" }) .. text
end

--- Schaden, den ein Monster ohne Angriff erleidet (Wound, eigene Karte)
local function hurt(f, n, why)
  -- Frosthaven: Ward halbiert den nächsten Schaden, Brittle verdoppelt ihn, beide zusammen heben sich auf
  if state.effects and (f.cond.Ward or f.cond.Brittle) then
    if not f.cond.Brittle then n = math.floor(n / 2) elseif not f.cond.Ward then n = 2 * n end
    say(tx("removed_from", { name = f.name, list = table.concat(take(f, { Ward = f.cond.Ward, Brittle = f.cond.Brittle }), ", ") }), GREY)
    if n == 0 then return end
  end
  local lost = state.effects and hitPoints(f, -n)
  if lost then
    say(tx("hurt", { name = f.name, n = n, why = why, hp = f.hp, max = f.hpMax or "?" }), GREY)
  else
    say(tx("hurt_hand", { name = f.name, n = n, why = why }), GOLD)
    -- die Spieler ziehen es selbst ab; stirbt das Monster daran, ist sein Zug trotzdem zu Ende
    if f.hp and f.hp <= n then f.dead = true end
  end
  if f.dead then broadcastToAll(tx(hasTag(f.obj, "Character") and "hero_down" or "killed", { name = f.name, why = why }), GOLD) end
  LAID.remind(f, f.dead and "fall" or "pain")
end

--- Zug zu Ende: Zustände entfernen, die er schon mitgebracht hat
local function settle()
  local p = pending
  pending = nil
  if not p or p.fig.obj == nil then return end
  journal = p.journal
  if p.bane then
    take(p.fig, { Bane = 1 })
    hurt(p.fig, 10, "Bane")
    if p.fig.dead then return end
  end
  local gone = take(p.fig, p.list)
  if #gone > 0 then say(tx("expires", { name = p.fig.name, list = table.concat(gone, ", ") }), GREY) end
end

--- Änderungen eines Zugs zurücknehmen. keep = Liste für die Wiederholung mit einem anderen Feld:
--- dorthin kommen Curse/Bless-Karten und alles, was für die ganze Gruppe gilt.
--- Rückgabe: was erst folgen darf, wenn die Figur ihr Feld verlassen hat (ausgelöste Fallen kommen zurück)
local function revert(list, keep)
  local late = {}
  for i = #list, 1, -1 do
    local j = list[i]
    list[i] = nil
    if j.own then late[#late + 1] = j.undo
    elseif keep and not j.again and (j.deck or j.undo) then table.insert(keep, 1, j)
    elseif j.undo then try(j.undo)
    elseif j.deck then undoCard(j)
    elseif j.boost then
      local left = (state.boost[j.fig.guid] or 0) - j.boost
      state.boost[j.fig.guid] = left > 0 and left or nil
    elseif j.fig.obj ~= nil then
      if j.icon then B.icon(j.fig.obj, j.icon, -j.n)
      elseif j.hp then
        -- nur die eigene Änderung zurücknehmen; was die Spieler inzwischen eingetragen haben, bleibt
        local value, max = readHp(j.fig.obj)
        if value then putHp(j.fig, math.max(0, math.min(max, value - j.hp)), max) end
      elseif j.n > 0 then take(j.fig, { [j.name] = j.n }, true)
      else give(j.fig, j.name, -j.n, true) end
      local m = j.mark and state.marks[j.fig.guid]
      if m then m[j.name] = (m[j.name] or 0) > j.n and m[j.name] - j.n or nil end
    end
  end
  return late
end

-- ---------------------------------------------------------------- Figuren bewegen

local function glide(o, pos)
  if o == nil then return end
  o.setPositionSmooth(pos, false, true)
  pause()
  pause()
  local limit = Time.time + 3
  while o ~= nil and o.isSmoothMoving() and Time.time < limit do pause() end
end

--- Figur loslassen: sie steht dann wieder normal auf dem Spielfeld. (Frisch aufgebaute Figuren hält der Mod bis zum
--- ersten Anfassen ohne Schwerkraft fest, das bleibt so.)
local carry, takeTurn = nil, nil
local reread = nil -- liest das Spielfeld neu und findet eine Figur darin wieder
do -- eigener Block: Lua erlaubt nur 200 lokale Namen auf einmal

local function release()
  local o, soft = carried, state.air and state.air.soft
  carried, state.air = nil, nil
  if o == nil then return end
  o.use_gravity = not soft
  if F.gentle() then return end
  pcall(function()
    o.setVelocity({ 0, 0, 0 })
    o.setAngularVelocity({ 0, 0, 0 })
  end)
end

local function tilt(o)
  local r = o.getRotation()
  local function off(a) return math.abs((a + 180) % 360 - 180) end
  return math.max(off(r.x), off(r.z))
end

--- Höhe des Untergrunds an einer Stelle: Kartenteil oder ein Plättchen darauf, aber keine Figur. y = Standhöhe der Figur bisher
local function groundAt(o, x, z, y)
  local ok, hits = pcall(function()
    return Physics.cast({ origin = { x, y + 1.5, z }, direction = { 0, -1, 0 }, type = 3, size = { 0.9, 0.05, 0.9 }, max_distance = 3 })
  end)
  local best = nil
  for _, h in ipairs(ok and hits or {}) do
    local other = h.hit_object
    if other ~= nil and other.getGUID() ~= o.getGUID() and h.point and math.abs(h.point.y - y) < 0.7 and (not best or h.point.y > best)
      and not FH.isFigure(other) then
      best = h.point.y
    end
  end
  return best
end

--- Ragt mitten auf einem Feld etwas auf (Felsen, Schrank, Baum)? Dann die Höhe seiner Oberseite: Fliegende landen obendrauf
local function peakAt(o, x, z, y)
  local best = nil
  pcall(function()
    for _, h in ipairs(Physics.cast({ origin = { x, y + 7, z }, direction = { 0, -1, 0 }, type = 1, max_distance = 8 })) do
      local other = h.hit_object
      if other ~= nil and other.getGUID() ~= o.getGUID() and other.getGUID() ~= self.getGUID() and not NO_SOLID[objType(other)] and h.point.y > y + 0.6 and h.point.y < y + 5 and (not best or h.point.y > best)
        and not FH.isFigure(other) then
        best = h.point.y
      end
    end
  end)
  return best
end

--- So hoch muss eine Figur steigen, damit sie auf dem Weg von a nach (x, z) über allen anderen Figuren bleibt
local function flightHeight(o, a, x, z)
  local high, dx, dz = a.y + 2.5, x - a.x, z - a.z
  local length = dx * dx + dz * dz
  for _, f in ipairs(FH.figures()) do
    if f.getGUID() ~= o.getGUID() then
      local p = f.getPosition()
      local t = length > 0 and math.max(0, math.min(1, ((p.x - a.x) * dx + (p.z - a.z) * dz) / length)) or 0
      if (a.x + t * dx - p.x) ^ 2 + (a.z + t * dz - p.z) ^ 2 < 9 then
        local ok, b = pcall(function() return f.getBounds() end)
        if ok and b then high = math.max(high, b.center.y + b.size.y / 2 + 0.5) end
      end
    end
  end
  return math.min(high, a.y + 10)
end

--- Hebt eine Figur senkrecht über alle anderen, trägt sie zum Ziel und setzt sie dort senkrecht ab. onTop: auf dem Zielfeld steht ein Hindernis,
--- Fliegende landen obendrauf
function carry(o, x, z, onTop)
  local guid = o.getGUID()
  F.grabbed(o)
  local p, facing, fallen, perch = o.getPosition(), o.getRotation().y, tilt(o) > 5, state.perched[guid]
  local high = flightHeight(o, p, x, z)
  -- übliche Standhöhe, auch wenn die Figur gerade auf einem Felsen steht; am Ziel steht sie genauso hoch über dem Untergrund wie am Start
  local y = perch and perch.y or p.y > TOP + 0.6 and TOP or p.y
  local from, to = groundAt(o, p.x, p.z, y), groundAt(o, x, z, y)
  local rise = from and not fallen and math.abs(y - from) < 0.3 and y - from or 0
  local peak = onTop and peakAt(o, x, z, y) or nil
  local floor = (peak or to) and (peak or to) + rise or y
  floor = floor + 0.02

  if peak then high = math.max(high, peak + 1) end
  local soft = o.use_gravity == false
  if perch then soft = perch.soft end
  carried, state.air = o, { guid = guid, x = p.x, y = p.y, z = p.z, soft = soft }
  o.use_gravity = false
  glide(o, { p.x, high, p.z })
  if o ~= nil and fallen then
    o.setRotationSmooth({ 0, facing, 0 }, false, true)
    waitFor(0.3)
  end
  if F.is3D(o) then
    F.faceTo(o, x, z)
    waitFor(0.3)
  end
  glide(o, { x, high, z })
  glide(o, { x, floor, z })
  release()
  if o ~= nil then
    -- auf einem Felsen fände sie keinen Halt: dort schwebt sie wie eine frisch aufgebaute Figur des Mods, bis jemand sie anfasst
    if peak then
      state.perched[guid] = { y = y, soft = soft }
      o.use_gravity = false
      if not soft then o.addTag("Soft-Lock") end
    elseif perch then
      state.perched[guid] = nil
      if not soft then o.removeTag("Soft-Lock") end
    end
  end
  -- steht sie danach nicht ruhig auf ihrem Feld, noch einmal gerade hinstellen
  waitFor(0.2)
  if o ~= nil then
    local q = o.getPosition()
    if F.is3D(o) then facing = o.getRotation().y end
    if tilt(o) > 5 or (q.x - x) ^ 2 + (q.z - z) ^ 2 > 0.04 then
      o.setRotationSmooth({ 0, facing, 0 }, false, true)
      glide(o, { x, floor, z })
    end
    F.shifted(o)
  end
end

local function carryTo(world, fig, k)
  local x, z = hexToWorld(world.lat, E.unkey(k))
  carry(fig.obj, x, z, world.board.hex[k] and world.board.hex[k].obst)
end

--- Mit Animation: Feld für Feld laufen, springen oder fliegen. Wo das nicht geht (auf einen Felsen, von dort herunter, umgekippt), wird getragen
local function walkTo(world, fig, path, mode)
  local o, goal, hex = fig.obj, path[#path], world.board.hex
  local guid = o.getGUID()
  if not state.motion or F.gentle() or #path == 0 or state.perched[guid] or hex[goal] and hex[goal].obst or tilt(o) > 5 or state.down[guid] then return carryTo(world, fig, goal) end
  local limit = Time.time + 2
  while o ~= nil and F.playing(o) and Time.time < limit do pause() end
  if o == nil then return end
  local p = o.getPosition()
  local y = p.y > TOP + 0.6 and TOP or p.y
  local from = groundAt(o, p.x, p.z, y)
  local rise = from and math.abs(y - from) < 0.3 and y - from or 0
  local stops = {}
  for i, k in ipairs(path) do
    local x, z = hexToWorld(world.lat, E.unkey(k))
    local to = groundAt(o, x, z, y)
    stops[i] = { x = x, z = z, y = (to and to + rise or y) + 0.02, over = i < #path and (world.board.occ[k] or hex[k] and hex[k].obst) and true or nil }
  end
  local soft = o.use_gravity == false
  carried, state.air = o, { guid = guid, x = p.x, y = p.y, z = p.z, soft = soft }
  o.use_gravity = false
  local free = F.walk(o, stops, mode)
  if not free and o ~= nil then
    -- ein Spieler hat zugegriffen: er stellt sie selbst hin
    carried, state.air = nil, nil
    o.use_gravity = not soft
    return
  end
  release()
  waitFor(0.15)
  if o ~= nil and o.held_by_color == nil then
    local q, last = o.getPosition(), stops[#stops]
    if tilt(o) > 5 or (q.x - last.x) ^ 2 + (q.z - last.z) ^ 2 > 0.04 then
      o.setRotation({ 0, o.getRotation().y, 0 })
      o.setPosition({ last.x, last.y, last.z })
      F.shifted(o)
    end
  end
end

-- ---------------------------------------------------------------- Zug eines Monsters

local function applyUse(o, use, heroes)
  local r = {}
  for k, v in pairs(o) do r[k] = v end
  r.cond = {}
  for _, c in ipairs(o.cond or {}) do r.cond[#r.cond + 1] = c end
  r.bonus = 0
  for _, u in ipairs(o.use or {}) do
    if use[u.el] then
      r.bonus = r.bonus + (u.atk == "C" and heroes or tonumber(u.atk) or 0)
      if u.dr then if r.r then r.r = math.max(1, r.r + u.dr) else r.dr = (r.dr or 0) + u.dr end end
      for _, f in ipairs({ "t", "area", "push", "pull", "pierce", "all" }) do if u[f] then r[f] = u[f] end end
      for _, c in ipairs(u.cond or {}) do r.cond[#r.cond + 1] = c end
      if u.note then r.note = (r.note and r.note .. "; " or "") .. u.note end
    end
  end
  return r
end

--- Aus Karte und Monsterwerten den konkreten Angriff bilden (Reichweite, Ziele, Fläche)
local function attackSpec(fig, action, use, world)
  local o = applyUse(action.o, use, world and world.players or 2)
  local base = fig.stats.range
  if o.rn and not fig.elite then o.r = o.rn end
  local range = o.r or (base > 0 and math.max(1, base + (o.dr or 0))) or 1
  local ranged = o.r ~= nil or base > 0
  local spec = { target = math.max(evalStat(o.t or 1, { C = world and world.players or 2 }), fig.stats.target), area = o.area, o = o }
  if o.dt then spec.target = math.max(1, fig.stats.target + o.dt) end
  if o.herd then
    -- Wert und Reichweite richten sich danach, wie viele Tiere dieser Art auf dem Plan sind
    spec.herd = 0
    for _, f in ipairs(world and world.board.figs or {}) do if f.type == o.herd and not f.dead then spec.herd = spec.herd + 1 end end
    range, ranged = spec.herd + 1, true
  end
  -- "ein Gegner mit allen Angriffen": nur der Fokus zählt, dafür mehrfach
  if o.one then spec.times, spec.target = spec.target, 1 end
  if o.all then
    spec.all = true
    if o.all > 0 then
      range = o.all
      ranged = o.all > 1
    end
  end
  spec.seats = fig.seats
  if o.near or o.area and E.pattern(o.area).melee then ranged = false end
  if fig.less and ranged then range = math.max(1, range - fig.less) end
  if ranged and LAID.using("mist") then range = math.max(1, range - 1) end
  spec.range, spec.ranged = range, ranged
  return spec
end

local function usable(fig, action)
  local only = action.o and action.o.only
  return not only or (only == "elite") == fig.elite
end

--- Stoßen/Ziehen: eines der regelgerechten Endfelder auslosen und gelb einzeichnen, oder alle zeigen und die Spieler wählen lassen
local function suggestForced(world, fig, targets, n, pull)
  local verb, above = tx(pull and "pull" or "push", { n = n }), solids()
  LAID.firmly(world.board.figs, targets)
  for _, t in ipairs(targets) do
    local firm = not t.monster and not t.helper and LAID.wears(t.name, "firm")
    local ends = (firm or t.thing) and {} or E.forced(world.board, fig.k, t, n, pull)
    if firm then
      say(tx("forced_firm", { verb = verb, name = t.name, card = firm.name }), GREY)
    elseif #ends == 0 then
      say(tx("forced_none", { verb = verb, name = t.name }), GREY)
    elseif #ends > 1 and (fig.crew or not state.random) then
      -- wohin eine Beschwörung der Helden jemanden schiebt, entscheiden immer die Spieler
      for _, e in ipairs(ends) do actionLines[#actionLines + 1] = hexOutline(world.lat, e.k, YELLOW, 0.75, 0.1, above) end
      say(tx("forced_choose", { verb = verb, name = t.name, n = #ends }), GREEN)
    else
      local e, line = ends[math.random(#ends)], { t.k }
      for _, k in ipairs(e.path) do line[#line + 1] = k end
      actionLines[#actionLines + 1] = lineBetween(world.lat, line, YELLOW, 0.1)
      say(tx("forced_to", { verb = verb, name = t.name, tie = #ends > 1 and tx("tie", { n = #ends }) or "" }), GREEN)
    end
  end
  showLines()
end

--- Feld für eine Beschwörung oder gelegte Falle auslosen und grün umranden, oder alle möglichen Felder zeigen
--@include summons.lua

--@include laid.lua
--@include traps.lua
--@include spawn.lua

local function suggestPlace(world, fig, text, target)
  local list = E.emptyNear(world.board, fig, text:find("an das Ziel angrenzend") and target and target.k or nil)
  if #list == 0 then return say(tx("place_none"), GREY) end
  local above = solids()
  if #list > 1 and not state.random then
    for _, k in ipairs(list) do actionLines[#actionLines + 1] = hexOutline(world.lat, k, GREEN, 0.75, 0.1, above) end
    say(tx("place_choose", { n = #list }), GREEN)
  else
    local k = list[math.random(#list)]
    world.board.hex[k].token = true
    actionLines[#actionLines + 1] = hexOutline(world.lat, k, GREEN, 0.75, 0.1, above)
    say(tx("place_at", { tie = #list > 1 and tx("tie", { n = #list }) or "" }), GREEN)
  end
  showLines()
end

--- Angriff ansagen; Modifikatorkarte und Schaden bleiben bei den Spielern. Wen er trifft, steht danach in lastMove.hits
local function announceAttack(world, fig, action, spec, focus, option, moved)
  local vars = { C = world.players, X = moved or 0, L = 0 }
  local marker = (fig.cond["Xtra Attack"] or 0) + (state.boost[fig.guid] or 0)
  local base = action.o.exact and 0 or evalStat(fig.stats.atk, vars)
  if fig.crew and not action.o.exact then base = CREW.power(world, fig, base) end
  local value = math.max(0, (spec.herd or base + action.v) + (spec.o.bonus or 0) + marker - (fig.less or 0))
  local targets, laid = { focus }, nil
  for _, e in ipairs(option.extras) do targets[#targets + 1] = e end
  targets, laid = LAID.attack(world, fig, targets, spec.ranged)
  if cancelled then return end
  local dist = E.rangeFrom(world.board, fig.k)
  local parts = {}
  for i, t in ipairs(targets) do
    local notes, plus, bad, good = {}, 0, fig.cond.Muddle ~= nil, fig.cond.Strengthen ~= nil or fig.stats.advantage or spec.o.adv
    if spec.ranged and dist[t.k] == 1 then bad = true end
    if t.cond.Poison then
      plus = plus + 1
      notes[#notes + 1] = "+1 Poison"
    end
    if spec.o.vs == "Wound" and t.cond.Wound then
      plus = plus + 2
      notes[#notes + 1] = "+2 Wound"
    elseif spec.o.vs == "Wasser" and world.board.hex[t.k] and world.board.hex[t.k].water then
      plus = plus + 1
      notes[#notes + 1] = tx("in_water")
    end
    if spec.o.flank then
      local around = E.rangeFrom(world.board, t.k)
      for _, f in ipairs(world.board.figs) do
        if f ~= fig and f.team == fig.team and not f.dead and around[f.k] == 1 then
          plus = plus + spec.o.flank
          notes[#notes + 1] = tx("flank", { n = spec.o.flank })
          break
        end
      end
    end
    for _, x in ipairs(fig.crew and CREW.plus(world, fig, i) or {}) do
      plus = plus + x.n
      notes[#notes + 1] = "+" .. x.n .. " " .. x.name
    end
    if laid[i].plus then
      plus = plus + laid[i].plus
      notes[#notes + 1] = (laid[i].plus < 0 and "" or "+") .. laid[i].plus .. " " .. laid[i].by
    end
    if laid[i].bad or state.veil[t.guid] then bad = true end
    if good and not bad then notes[#notes + 1] = tx("advantage")
    elseif bad and not good then notes[#notes + 1] = tx("disadvantage") .. (laid[i].bad and " " .. laid[i].bad or "") end
    parts[#parts + 1] = tx("hit", { name = t.name, n = math.max(0, value + plus) }) .. (#notes > 0 and " (" .. table.concat(notes, ", ") .. ")" or "")
    t.obj.highlightOn(RED, 10)
  end
  -- Zustände des Angriffs: von der Statuskarte und von der Fähigkeitskarte
  local extra, conditions, known = {}, {}, {}
  for _, list in ipairs({ fig.stats.cond, spec.o.cond }) do
    for _, c in ipairs(list) do
      if not known[c] then conditions[#conditions + 1], extra[#extra + 1], known[c] = c, c, true end
    end
  end
  if fig.crew then CREW.adds(fig, targets, conditions, extra) end
  for _, n in ipairs({ "Pierce", "Push", "Pull" }) do
    local v = math.max(fig.stats.extra[n] or 0, spec.o[n:lower()] or 0)
    if v > 0 then extra[#extra + 1] = n .. " " .. v end
  end
  local text = tx("attacks", { name = fig.name, list = table.concat(parts, " | ") })
  if #extra > 0 then text = text .. "  ·  " .. table.concat(extra, ", ") end
  broadcastToAll(text, { 1, 0.6, 0.5 })
  if (spec.times or 1) > 1 then say(tx("times", { n = spec.times }), GREY) end
  if marker > 0 then say(tx("marker", { n = marker }), GREY) end
  if fig.crew then CREW.tells(world, fig, targets) end
  local done, news = spread(targets, conditions, spec.times)
  if news then say(tx("on", { what = table.concat(conditions, ", "), list = listNames(targets), done = done }), GREEN) end
  LAID.after(world, fig, targets, conditions)

  for _, t in ipairs(targets) do actionLines[#actionLines + 1] = lineBetween(world.lat, { fig.k, t.k }, RED) end
  local above = option.cells and solids()
  for _, k in ipairs(option.cells or {}) do
    if world.board.hex[k] then actionLines[#actionLines + 1] = hexOutline(world.lat, k, RED, 0.8, 0.08, above) end
  end
  for _, n in ipairs(state.effects and {} or { "Push", "Pull" }) do
    local v = math.max(fig.stats.extra[n] or 0, spec.o[n:lower()] or 0)
    if v > 0 then suggestForced(world, fig, targets, v, n == "Pull") end
  end
  showLines()
  lastMove.hits = targets
  local figures = {}
  -- eine Fläche trifft alle auf einmal, einzelne Ziele nacheinander
  for i, t in ipairs(targets) do if i == 1 or not spec.area then figures[#figures + 1] = t.obj end end
  F.strike(fig.obj, figures, spec.times)
end

--- Figuren der eigenen Seite im Umkreis (mit Sichtlinie)
local function alliesNear(world, fig, reach, withSelf)
  local dist, list = E.rangeFrom(world.board, fig.k), {}
  for _, f in ipairs(world.board.figs) do
    if f == fig then
      if withSelf then list[#list + 1] = f end
    elseif f.team == fig.team and not f.dead and (reach == nil or dist[f.k] and dist[f.k] <= reach and E.los(world.board, fig.k, f.k)) then
      list[#list + 1] = f
    end
  end
  return list
end

--- Heilung: Selbstheilung, alle in einem Kreis oder die am stärksten verletzten Figuren in Reichweite.
--- Rückgabe: true, wenn die Spieler etwas eintragen müssen
local function doHeal(world, fig, action, group)
  local o, value = action.o, action.v
  local note = o.note and resolveText(o.note, group) or ""
  value = value + (tonumber(note:match("%[mit %S+: Heilung (%d+)%]")) or 0)
  local scope = o.who or note:match("selbst und alle Verbündeten in Reichweite %d+") or note:match("alle Verbündeten in Reichweite %d+") or ""
  local list, drawn = {}, 0
  if o.self then
    list = { fig }
  elseif scope ~= "" then
    list = alliesNear(world, fig, scope:find("angrenzend") and 1 or tonumber(scope:match("Reichweite (%d+)")), scope:find("selbst") ~= nil)
  else
    -- wer in Reichweite am meisten Trefferpunkte verloren hat; bei Gleichstand entscheiden der Zufall oder die Spieler
    local want, open = tonumber(note:match("Ziele (%d+)")) or evalStat(o.t or 1, { C = world.players }), {}
    for _, f in ipairs(alliesNear(world, fig, o.r or 1, true)) do
      if f.hp and f.hpMax and f.hp < f.hpMax then open[#open + 1] = f end
    end
    while #list < want and #open > 0 do
      local worst, same = 0, {}
      for _, f in ipairs(open) do worst = math.max(worst, f.hpMax - f.hp) end
      for _, f in ipairs(open) do if f.hpMax - f.hp == worst then same[#same + 1] = f end end
      local pick = 1
      if #same > want - #list then
        drawn = math.max(drawn, #same)
        local names, fields = overHeads(same)
        pick = decide(same, tx("ask_heal", { name = fig.name, n = value }), names, fields)
        if not pick then return false end -- abgebrochen
      end
      list[#list + 1] = same[pick]
      for i, f in ipairs(open) do
        if f == same[pick] then
          table.remove(open, i)
          break
        end
      end
    end
    if #list == 0 and (fig.cond.Wound or fig.cond.Poison) then list = { fig } end
  end
  if #list == 0 then
    say(tx("heal_nobody", { name = fig.name, n = value }), GREY)
    return false
  end
  local tie = drawn > 0 and state.random and tx("tie", { n = drawn }) or ""
  if not state.effects then
    for _, f in ipairs(list) do
      local more = (f.hp and " (" .. f.hp .. "/" .. (f.hpMax or "?") .. ")" or "") .. (note ~= "" and " " .. cardText(note) or "") .. tie
      broadcastToAll(tx("heal_say", { name = fig.name, who = f.name, n = value, more = more }), GREEN)
    end
    return true
  end
  for _, f in ipairs(list) do
    say(tx("heal_done", { name = fig.name, who = f.name, n = value, result = healFigure(f, value), tie = tie }), GREEN)
  end
  for c in note:gmatch("%+ (%a+)") do if IS_CONDITION[c] then say("   " .. c .. ": " .. listNames(list) .. spread(list, { c }), GREEN) end end
  return false
end

--- Fokus nach der eigenen Regel einer Karte; nil, wenn sie sich nicht anwenden lässt. here = das Monster bleibt stehen, also zählt nur, wen es von hier trifft
local function specialFocus(fig, ctx, action, here)
  local best, list, names, rule = nil, {}, {}, action.v
  for i, e in ipairs(ctx.enemies) do
    names[i] = e.name
    local value = nil
    if rule == "ini" then value = e.ini
    elseif rule == "gap" or rule == "next" then
      -- für einen Teleport: der am weitesten entfernte oder der nächste Gegner, neben dem noch ein Feld frei ist
      local dist = E.rangeFrom(ctx.board, fig.k)[e.k]
      if dist and #E.beside(ctx.board, fig, e) > 0 then value = rule == "gap" and dist or -dist end
    elseif rule == "owner" then value = E.reachable(ctx, e) and CREW.farFrom({ board = ctx.board }, fig, e) or nil
    elseif rule == "far" then
      -- der am weitesten entfernte Gegner, manchmal nur bis zu einer bestimmten Reichweite. Wer sich bewegt, misst den Weg bis zu einem sicheren
      -- Feld, von dem aus er angreifen kann, und erst bei gleich langem Weg die Entfernung
      local cost, dist = ctx.rank[e].cost, ctx.rank[e].dist
      if E.reachable(ctx, e) and dist <= (action.o.r or 99) and (not here or E.option(ctx, fig.k, e, true)) then value = here and dist or (cost < 1000 and 1000000 or 0) + cost % 1000 * 1000 + dist end
    elseif e.hp and E.reachable(ctx, e) then value = rule == "low" and -e.hp or e.hp end
    if value and (not best or value > best) then best, list = value, { e } elseif value and value == best then list[#list + 1] = e end
  end
  if #list == 0 then
    if rule ~= "ini" or #ctx.enemies < 2 then return nil end
    return ctx.enemies[ask(tx("ask_ini"), names) or 0]
  end
  -- Gleichstand: übliche Reihenfolge (Weg, Entfernung, Initiative), zuletzt der Zufall oder die Spieler
  local first = {}
  for _, e in ipairs(list) do
    if #first == 0 or E.rankLess(ctx.rank[e], ctx.rank[first[1]]) then first = { e }
    elseif not E.rankLess(ctx.rank[first[1]], ctx.rank[e]) then first[#first + 1] = e end
  end
  local options, fields = overHeads(first)
  local pick = decide(first, tx("ask_focus", { name = fig.name }), options, fields)
  if not pick then return nil end -- abgebrochen
  say(tx("focus_rule", { name = fig.name, focus = first[pick].name, rule = tx("focus_" .. rule) }), GREY)
  return first[pick]
end

-- War erst die Initiative ausschlaggebend für den Fokus?
local function focusByInitiative(ctx)
  if not ctx.focus or not ctx.focus.ini then return false end
  local a = ctx.rank[ctx.focus]
  for _, e in ipairs(ctx.enemies) do
    if e ~= ctx.focus and ctx.rank[e].cost == a.cost and ctx.rank[e].dist == a.dist then return true end
  end
  return false
end

--@include special.lua
--@include crew.lua

-- Zusatztexte, bei denen die Spieler etwas abwickeln müssen, bevor das nächste Monster zieht
local HANDS_ON = { "^Beschw", "^Falle", "Schaden", "Gegner", "Stoßen", "Ziehen", "Statuskarte", "siehe", "Sondertext", "Plündern", "Teleport", "Karte", "Gegenstand", "Schleim" }

--- Ein Monster komplett ausführen. Rückgabe: true, wenn die Spieler danach etwas abwickeln müssen.
--- force wiederholt einen Zug mit festem Zielfeld: { pos, focus = GUID, picks = { [Nummer der Aktion] = Feld } }
function takeTurn(world, fig, group, force)
  if group.crew then CREW.outfit(world, fig, group) end
  local board, actions = world.board, group.actions
  actionLines, journal = {}, {}
  showLines()
  fig.obj.highlightOn(GOLD, 6)
  lastMove = { fig = fig, pos = force and force.pos or fig.obj.getPosition(), start = fig.k, alternatives = {}, picks = {}, group = group, lat = world.lat, journal = journal,
    facing = force and force.facing or F.heading(fig.obj), onTop = board.hex[fig.k] and board.hex[fig.k].obst }
  if fig.enters then ACT.enter(world, fig) end
  if group.outfit then group.outfit(fig) end
  if not group.guest then ACT.begins(fig) end
  if fig.crew and state.steps.mind == fig.crew then
    -- ihr Held steht unter Gedankenkontrolle, und sie mit ihm
    fig.team = "M"
    say(tx("mind_crew", { name = fig.name, hero = fig.crew }), GOLD)
  end

  -- brought = diese Zustände laufen mit dem Ende dieses Zugs aus. guest = handelt nur im Zug eines anderen Monsters mit, oder hier geht ein
  -- unterbrochener Zug weiter; dann steht in group, was er bisher ergeben hat
  local brought, guest = {}, group.guest
  for _, c in ipairs(END_OF_TURN) do if fig.cond[c] and not guest then brought[c] = fig.cond[c] end end
  brought.Bane = not guest and fig.cond.Bane or nil
  if group.brought then brought = group.brought end
  local function finish(result)
    local list, names, bane = {}, {}, brought.Bane ~= nil and fig.cond.Bane ~= nil and not (fig.renewed or {}).Bane
    for _, c in ipairs(END_OF_TURN) do
      if brought[c] and not (fig.renewed or {})[c] then list[c], names[#names + 1] = brought[c], c end
    end
    if (#names > 0 or bane) and state.effects then pending = { fig = fig, list = list, journal = journal, since = Time.time, bane = bane }
    elseif #names > 0 then say(tx("end_remove", { list = table.concat(names, ", ") }), GREY) end
    if bane and not state.effects then say(tx("hurt_hand", { name = fig.name, n = 10, why = "Bane" }), GOLD) end
    return result
  end

  if fig.cond.Regenerate and not guest then
    if state.effects then say(tx("regenerates", { name = fig.name, result = healFigure(fig, 1) }), GREEN) else say(tx("regenerate_hand", { name = fig.name }), GREY) end
  end
  if fig.crew and not guest then CREW.begins(world, fig) end
  if fig.cond.Wound and not guest then
    hurt(fig, 1, "Wound")
    lastMove.skipped = fig.dead
    if fig.dead then return true end
  end
  -- Karten der Spieler, die auf diesem Monster liegen
  local laid = LAID.on(fig, guest, not guest and board)
  if cancelled then return false end
  for _, h in ipairs(guest and {} or laid.hurt) do
    hurt(fig, h.n, h.name)
    lastMove.skipped = fig.dead
    if fig.dead then return true end
  end
  if fig.cond.Stun then
    lastMove.skipped = true
    say(tx("stunned", { name = fig.name }), GREY)
    return finish(false)
  end
  if laid.control and laid.control.hand then
    if guest then return finish(false) end
    broadcastToAll(tx("control_hand", { name = fig.name, class = laid.control.class, card = laid.control.name }), GOLD)
    lastMove.extra, lastMove.hold = {}, true
    return finish(true)
  end
  for _, a in ipairs(guest and {} or actions) do
    if a.t == "text" and a.s:find("^Formwechsel") then
      if fig.first then
        -- ein benanntes Monster hat eigene Werte, die nur der Mod kennt
        broadcastToAll(tx("form_hand", { name = fig.name }), GOLD)
      else
        -- jede Figur wechselt zu Beginn ihres eigenen Zugs, die Reihenfolge der Gruppe bleibt. Alles Weitere macht sie schon in der neuen Form
        local o = fig.obj
        local back = FH.switch(o)
        journal[#journal + 1] = { own = true, undo = back }
        waitFor(0.5)
        local now, part = reread(fig.guid)
        if now then
          fig, world, board = now, part, part.board
          lastMove.fig, lastMove.lat, lastMove.start = fig, world.lat, fig.k
        end
        say(tx(fig.elite and "form_elite" or "form_normal", { name = fig.name }), GREEN)
      end
    end
  end

  -- erst jetzt: ein Formwechsel hat die Figur neu gelesen
  fig.less = laid.less
  if laid.less and not guest then say(tx("less_now", { name = fig.name, card = laid.lessBy, n = laid.less }), GREY) end
  if laid.ground then
    fig.stats.fly = false
    if not guest then say(tx("grounded", { name = fig.name, card = laid.ground }), GREY) end
  end
  if laid.control then
    fig.team = fig.team == "M" and "P" or "M"
    if not guest or group.brought then say(tx("control_ai", { name = fig.name, card = laid.control.name }), GREEN) end
  end
  local hasAttack, moveMode = false, nil
  if fig.swims then
    local water = false
    for _, h in pairs(board.hex) do if h.water then water = true end end
    if water then for _, h in pairs(board.hex) do h.obst, h.diff = h.obst or not h.water, not h.water and h.diff or nil end end
  end
  for _, a in ipairs(actions) do
    if a.t == "attack" and usable(fig, a) then hasAttack = true end
    if a.t == "move" and not moveMode then
      local jump = a.o.jump or fig.stats.jump
      for _, u in ipairs(a.o.use or {}) do if u.jump and group.use[u.el] then jump = true end end
      moveMode = fig.stats.fly and "fly" or jump and "jump" or "walk"
    end
  end
  moveMode = moveMode or (fig.stats.fly and "fly" or "walk")
  local disarmed = fig.cond.Disarm ~= nil
  if disarmed and hasAttack then say(tx("disarmed", { name = fig.name }), GREY) end

  local function nextAttack(from)
    if fig.cond.Disarm then return nil end
    for i = from, #actions do
      local a = actions[i]
      if a.t == "attack" and usable(fig, a) and (not a.o.needs or group.use[a.o.needs]) then return attackSpec(fig, a, group.use, world) end
    end
  end

  -- Karten und Gegenstände der Helden, die seinen Weg und seinen Fokus ändern
  local lured = LAID.lured(world, fig)
  E.careless, E.snares = lured ~= nil, LAID.has(board.figs, "traps") ~= nil
  if cancelled then return false end

  -- Fokus einmal zu Beginn des Zugs
  if fig.seats then ACT.sit(board, fig, moveMode, nextAttack(1)) end
  local first = nextAttack(1)
  local ctx = E.focus(board, fig, moveMode, first)
  pause()
  local rule, special, mobile = nil, nil, false
  for _, a in ipairs(actions) do if a.t == "move" and usable(fig, a) and not fig.cond.Immobilize and (a.o.exact or evalStat(fig.stats.move, {}) > 0) then mobile = true end end
  for _, a in ipairs(actions) do
    -- steht die Regel erst hinter der Bewegung, gilt sie auch erst danach
    if a.t == "move" or a.t == "attack" then break end
    if a.t == "focus" and usable(fig, a) then rule = a end
  end
  local kept = force and force.focus or group.focus
  for _, f in ipairs(ctx.enemies) do if kept and f.guid == kept then special = f end end
  if not special and lured and ctx.rank[lured] and E.reachable(ctx, lured) then special = lured end
  if not special and rule then special = specialFocus(fig, ctx, rule, not mobile) end
  if cancelled then return false end
  if special then
    ctx = E.focus(board, fig, moveMode, first, special)
    ctx.focus = special
  elseif #ctx.ties > 1 then
    local names, choice, unknown = {}, nil, false
    for i, t in ipairs(ctx.ties) do
      names[i] = t.name
      if not t.ini and hasTag(t.obj, "Character") then unknown = true end
      local known = true
      for _, u in ipairs(ctx.ties) do if u ~= t and not state.before[t.name .. ">" .. u.name] then known = false end end
      if known then choice = t end
    end
    if not choice and unknown and not world.ordered then
      -- weder Tracker noch ausgespielte Karten verraten die Initiative, und danach richtet sich hier der Fokus
      local pick = ask(tx("ask_first"), names)
      if not pick then return false end -- abgebrochen
      choice = ctx.ties[pick]
      for _, u in ipairs(ctx.ties) do if u ~= choice then state.before[choice.name .. ">" .. u.name] = true end end
    elseif not choice then
      local options, fields = overHeads(ctx.ties)
      local pick = decide(ctx.ties, tx("ask_focus", { name = fig.name }), options, fields)
      if not pick then return false end -- abgebrochen
      choice = ctx.ties[pick]
      if state.random then say(tx("tie_random", { name = fig.name, list = table.concat(names, tx("and")), focus = choice.name }), GREY) end
    end
    ctx = E.focus(board, fig, moveMode, first, choice)
  elseif focusByInitiative(ctx) then
    say(tx("tie_ini", { name = fig.name, focus = ctx.focus.name, ini = ctx.focus.shown and tx("ini", { n = ctx.focus.shown }) or "" }), GREY)
  end
  local focus, led = ctx.focus, nil
  if not focus and fig.crew and mobile then
    -- kein Gegner in Sicht: Ihr Held darf sie zu sich rufen
    led = CREW.follows(world, fig, group)
    if cancelled then return false end
    if led then
      ctx = E.focus(board, fig, moveMode, nil, led, led)
      focus = ctx.focus
    end
  end
  lastMove.focus = focus

  -- Felder als Tischkoordinaten und zurück: nach einer Unterbrechung kann das Raster einen anderen Ursprung haben
  local function places(list)
    local t = {}
    for i, k in ipairs(list) do t[i] = { hexToWorld(world.lat, E.unkey(k)) } end
    return t
  end
  local function fields(list)
    local t = {}
    for i, p in ipairs(list or {}) do
      local q, r = worldToHex(world.lat, p[1], p[2])
      t[i] = E.key(q, r)
    end
    return t
  end
  local handsOn, moved, silent, rank, victim, struck, walked = false, group.moved or 0, led ~= nil, ctx.rank, nil, group.struck == true, fields(group.walked)
  local laid, poured = nil, false -- Feld des eben gelegten Hindernisses (false = kein Platz dafür); das Wasser liegt schon oder findet keinen Platz
  -- hits = Ziele des letzten Angriffs { guid, name, hp }; fresh = er ist gerade erst angesagt, die Spieler haben ihn noch nicht abgewickelt;
  -- later = was danach noch folgt
  local hits, fresh, later = group.hits or {}, false, {}
  --- Diese Wirkung ausführen. Folgt sie auf einen Angriff, der noch nicht abgewickelt ist, wird sie vorgemerkt. from = Platz des Monsters, falls es
  --- den Angriff nicht überlebt
  local function put(name, t)
    t.t, t.v, t.from, t.crew = "later", name, { hexToWorld(world.lat, E.unkey(fig.k)) }, fig.crew
    if fresh then later[#later + 1] = t elseif ACT.later(world, fig, t) then handsOn = true end
  end
  --- Hier sind erst die Spieler dran. Der Rest des Zugs folgt auf Knopfdruck, mit frisch gelesenem Spielfeld. rest = was noch vor Aktion i + 1 kommt
  local function hold(rest, i)
    for n = i + 1, #actions do rest[#rest + 1] = actions[n] end
    lastMove.hold = true
    if #rest == 0 then
      lastMove.extra = lastMove.extra or {}
      return finish(true)
    end
    local left, quick = {}, true
    for c, n in pairs(brought) do if not (fig.renewed or {})[c] then left[c] = n end end
    -- läuft und greift es nicht noch einmal an, zieht danach gleich das nächste Monster
    for _, a in ipairs(rest) do if a.t ~= "later" and a.t ~= "text" and a.t ~= "heal" then quick = false end end
    lastMove.extra = lastMove.extra or {}
    table.insert(lastMove.extra, 1, { guid = fig.guid, name = fig.name, elite = fig.elite, actions = rest, focus = focus and focus.guid, moved = moved, walked = places(walked), struck = struck, brought = left,
      hits = hits, quick = quick, full = group.full })
    return true
  end

  --- Von gleichwertigen Feldern eines auslosen, die Spieler wählen lassen oder das vorgegebene nehmen; merkt sich die Auswahl
  --- für "Anderes Feld". Rückgabe: Feld oder nil bei Abbruch
  local function choose(i, list)
    local pick = nil
    if force and force.picks[i] then for n, k in ipairs(list) do if k == force.picks[i] then pick = n end end end
    if not pick then
      local options, fields = onHexes(world.lat, list)
      if focus and #list > 1 and not state.random then focus.obj.highlightOn(RED, 8) end
      pick = decide(list, tx("ask_hex", { name = fig.name, focus = focus and focus.name or "-" }), options, fields)
      if not pick then return nil end
    end
    lastMove.picks[i], lastMove.alternatives, lastMove.at, lastMove.action = list[pick], list, pick, i
    return list[pick]
  end
  local function tieText(list) return #list > 1 and state.random and tx("tie_hexes", { n = #list }) or "" end

  --- Wen trifft ein Zusatztext? Liste der Figuren oder nil, wenn er keinen Kreis nennt
  local function affected(text)
    if text:find("%(selbst%)") then return { fig } end
    local list = {}
    if text:find("neben dem neuen Hindernis") then
      if laid == nil then return nil end
      local dist = laid and E.rangeFrom(board, laid) or {}
      for _, f in ipairs(board.figs) do
        if f.team ~= fig.team and f.team ~= "N" and not f.invisible and not f.dead and dist[f.k] == 1 then list[#list + 1] = f end
      end
      return list
    end
    if text:find("an das Ziel angrenzen,") then
      if not victim then return nil end
      local dist = E.rangeFrom(board, victim.k)
      for _, f in ipairs(board.figs) do
        if f ~= victim and not f.dead and f.team ~= "N" and dist[f.k] == 1 and (f.team ~= fig.team or text:find("^Alle Figuren")) then list[#list + 1] = f end
      end
      return list
    end
    -- "(alle Piranha Pig in Reichweite 3)": eine bestimmte Art der eigenen Seite
    local kind, far = text:match("%(alle (%u[%a ]-) in Reichweite (%d+)%)")
    if kind and kind ~= "Gegner" and kind ~= "Verbündeten" then
      for _, f in ipairs(alliesNear(world, fig, tonumber(far), true)) do if f.type == kind then list[#list + 1] = f end end
      return list
    end
    -- "(ein Gegner in Reichweite 2)", "(3 Gegner in Reichweite 2)"
    local count, within = text:match("%((%w+) Gegner in Reichweite (%d+)%)")
    count = count == "ein" and 1 or tonumber(count)
    local reach = text:find("angrenzende[nr] Gegner") and 1 or tonumber(text:match("[Aa]lle Gegner in Reichweite (%d+)") or count and within)
      or text:find("[Aa]lle Gegner in Reichweite") and math.max(1, fig.stats.range) or text:find("[Aa]lle Gegner") and 99
    if reach then
      local dist = E.rangeFrom(board, fig.k)
      for _, f in ipairs(board.figs) do
        if f.team ~= fig.team and f.team ~= "N" and not f.invisible and not f.dead and (reach == 99 or dist[f.k] and dist[f.k] <= reach and E.los(board, fig.k, f.k)) then
          list[#list + 1] = f
        end
      end
    end
    local near = tonumber(text:match("alle Verbündeten in Reichweite (%d+)")) or text:find("angrenzenden Verbündeten") and 1 or text:find("Gegner und Verbündeten") and reach
    if near or text:find("^Alle Verbündeten") then
      for _, f in ipairs(alliesNear(world, fig, near or nil, text:find("selbst und") ~= nil)) do list[#list + 1] = f end
    elseif not reach then
      return nil
    end
    -- ein Ziel auf mehreren Feldern zählt nur einmal
    local once = {}
    for i = #list, 1, -1 do if list[i].body then if once[list[i].body] then table.remove(list, i) end once[list[i].body or ""] = true end end
    if text:find("ein angrenzender Gegner") then count = 1 end
    if count and #list > count then
      -- nicht alle: zuerst der Fokus, dann nach der üblichen Reihenfolge
      table.sort(list, function(x, y)
        if x == focus or y == focus then return x == focus and y ~= focus end
        return rank[x] ~= nil and rank[y] ~= nil and E.rankLess(rank[x], rank[y])
      end)
      while #list > count do list[#list] = nil end
    end
    return list
  end

  --- Zustände, die ein Zusatztext verteilt, z. B. "Muddle + Immobilize (ein angrenzender Gegner)"
  local function conditionsIn(text)
    -- (ohne "^(.-)%s*%(": daran scheitert das Lua des Spiels bei langen Texten ohne Klammer)
    local list, cut = {}, text:find("(", 1, true)
    for part in ((cut and trim(text:sub(1, cut - 1)) or text) .. " + "):gmatch("(.-) %+ ") do
      if IS_CONDITION[part] then list[#list + 1] = part elseif not part:find("^Stoßen %d+$") and not part:find("^Ziehen %d+$") then return {} end
    end
    return list
  end

  --- Zusatztext der Karte ausführen: Zustände, Marken und Heilung setzt die KI, den Rest sagt sie an.
  --- Wo die Spieler sonst wählen dürften, lost sie ein Feld aus.
  local function tell(text)
    -- manches gilt nur, wenn das Monster vorher wirklich angegriffen oder sich bewegt hat
    local after = text:match("^Nach einem Angriff: (.+)$") or text:match("^Nach einer Bewegung: (.+)$")
    if after then
      if text:find("^Nach einem Angriff") and not struck or text:find("^Nach einer Bewegung") and moved == 0 then return end
      text = after
    end
    text = resolveText(text, group)
    if not text or text == "" or text:find("^Formwechsel") then return end
    if FH.on() then
      -- Schaden nach der Szenariostufe ausrechnen
      for phrase, k in pairs({ ["Schaden wie durch gefährliches Gelände"] = "terrain", ["Schaden wie durch eine Falle"] = "trap" }) do
        if text:find(phrase, 1, true) then
          local n = FH.damage(k)
          if n then text = text:gsub(phrase, n .. " Schaden") end
        end
      end
    end
    local places = 1
    if text:find("Anzahl = Trefferpunkte / 5", 1, true) then
      places = math.min(3, math.floor((fig.hp or 0) / 5))
      if places == 0 then return end
      text = text:gsub("^Beschwören: (.-), Anzahl.*$", "Beschwören: " .. places .. " x %1")
    end
    if text:find("je nach Spielerzahl", 1, true) then text, places = SPAWN.ranks(text, world.players) end
    -- Zusätze, die ein verbrauchtes Element freischaltet, stehen in eckigen Klammern
    local extras, main = {}, text
    main = trim((text:gsub("%s*%[mit %S+: (.-)%]", function(t)
      extras[#extras + 1] = t
      return ""
    end)))
    local value, name, parts = nil, nil, { main }
    for _, t in ipairs(extras) do parts[#parts + 1] = t end
    for _, part in ipairs(parts) do
      if part:find("^Schild %d") then value, name = tonumber(part:match("%d+")), MARK.shield end
      if part:find("^Vergeltung %d") then value, name = tonumber(part:match("%d+")), MARK.retaliate end
      if part:find("^Alle Verbündeten: %+%d+ Angriff") then value, name = tonumber(part:match("%d+")), MARK.attack end
    end
    local reach = tonumber(main:match("^Plündern (%d+)"))
    if reach then
      if TRAP.loot(world, fig, reach) then handsOn = true end
      return
    end
    local list = affected(main)
    if name then
      list = list or { fig }
      return say("   " .. cardText(text) .. (#list == 1 and list[1] == fig and "" or ": " .. listNames(list)) .. mark(list, name, value), GREEN)
    end
    local healing, wounds = tonumber(main:match("^Heilung (%d+) %(selbst%)$")), tonumber(main:match("^Erleidet selbst (%d+) Schaden$"))
    local each = tonumber(main:match("^Heilung (%d+) %(selbst%) für jedes getroffene Ziel$"))
    if each and #hits > 0 then
      -- es zählt, wer wirklich Schaden nimmt: erst muss der Angriff abgewickelt sein
      local who, hp = {}, {}
      for i, h in ipairs(hits) do who[i], hp[i] = h.guid, h.hp or false end
      say("   " .. cardText(text), GREEN)
      return put("mend", { who = who, hp = hp, n = each })
    end
    if healing then return doHeal(world, fig, { v = healing, o = { self = true } }, group) end
    if wounds then return hurt(fig, wounds, tx("own_card")) end
    if main == "Alle Angriffe auf dieses Monster haben diese Runde Nachteil" then
      say("   " .. cardText(text), GREEN)
      return state.effects and ACT.veil(fig)
    end
    if state.effects and #hits > 0 then
      -- das hängt daran, wie der Angriff ausgeht
      local who = {}
      for i, h in ipairs(hits) do who[i] = h.guid end
      local held = main:find("in Höhe des Schadens, den das Ziel", 1, true) and { "drain", { who = { who[1] }, hp = hits[1].hp, name = hits[1].name } }
        or main:find("in Höhe seines Schildwerts", 1, true) and { "smash", { who = who, times = #extras > 0 and 2 or 1 } }
        or main:find("(Gedankenkontrolle)", 1, true) and { "turncoat", { who = who, n = tonumber(main:match("Angriff (%d+)")) or 0 } }
      if held then
        say("   " .. cardText(text), GREEN)
        return put(held[1], held[2])
      end
    end

    if list and #list == 0 then return say(tx("nobody", { text = cardText(text) }), GREY) end
    local own = list and #list == 1 and list[1] == fig
    say("   " .. cardText(text) .. (list and not own and ": " .. listNames(list) or "") .. (list and spread(list, conditionsIn(main)) or ""), GREEN)
    for _, t in ipairs(extras) do
      local more = affected(t)
      local done = more and spread(more, conditionsIn(t)) or ""
      if done ~= "" then say("   " .. cardText(t) .. ": " .. listNames(more) .. done, GREEN) end
    end
    local pain = tonumber(main:match("erleidet?n? (%d+) Schaden"))
    if state.effects and list and pain then
      put("harm", { who = ACT.names(list), n = pain, why = fig.name })
      if main:find("danach ist dieses Monster besiegt", 1, true) then put("die", {}) end
      return
    end
    local spot, byHand = TRAP.lay(world, fig, main, victim)
    if spot ~= nil then
      if main:find("^Hindernis") then laid = spot elseif main:find("^Wasser") then poured = not byHand end
      if byHand then handsOn = true end
      return
    end
    local called = SPAWN.call(world, fig, main, victim)
    if called == "hand" then
      handsOn = true
      return F.calls(world, fig, main, victim)
    end
    if called then return end
    local n = tonumber(main:match("^Stoßen (%d+)") or main:match("%+ Stoßen (%d+)") or main:match("Stoßen (%d+) %+"))
    for _, t in ipairs(extras) do n = tonumber(t:match("^Stoßen (%d+)")) or n end
    local pulled = tonumber(main:match("^Ziehen (%d+)"))
    if state.effects and list and (n or pulled) then return put("force", { who = ACT.names(list), n = n or pulled, pull = not n }) end
    for _, w in ipairs(HANDS_ON) do if main:find(w) and not own and (not state.effects or #conditionsIn(main) == 0 or main:find("Stoßen")) then handsOn = true end end
    if (main:find("^Beschw") or main:find("^Falle") or main:find("^Hindernis") or main:find("^Wasser")) and not main:find("mit Wasser") then
      for _ = 1, places do suggestPlace(world, fig, main, victim) end
    end
    F.calls(world, fig, main, victim)
    if n and list then suggestForced(world, fig, list, n, false) end
    if pulled and list then suggestForced(world, fig, list, pulled, true) end
  end

  --- Ein anderes Monster handelt mit (Abael Herder): Es kommt gleich nach diesem Zug an die Reihe, mit den Aktionen der Karte und seinen eigenen Werten
  local function grant(a)
    local near, best = {}, 99
    local dist = E.rangeFrom(board, fig.k)
    for _, f in ipairs(alliesNear(world, fig, a.o.r, false)) do
      if f.type == a.v then
        if a.o.all then near[#near + 1] = f
        elseif dist[f.k] < best then near, best = { f }, dist[f.k]
        elseif dist[f.k] == best then near[#near + 1] = f end
      end
    end
    if #near == 0 then
      say(tx("grant_none", { name = fig.name, kind = a.v }), GREY)
      if a.o.none then tell(a.o.none) end
      return
    end
    if #near > 1 and not a.o.all then
      local names, fields = overHeads(near)
      local pick = decide(near, tx("ask_grant", { name = fig.name, kind = a.v }), names, fields)
      if not pick then return end -- abgebrochen
      near = { near[pick] }
    end
    lastMove.extra = lastMove.extra or {}
    for _, f in ipairs(near) do table.insert(lastMove.extra, { guid = f.guid, name = f.name, elite = f.elite, actions = a.list }) end
    say(tx("grant_to", { name = fig.name, list = listNames(near) }), GREEN)
  end

  --- Der Boss steht jetzt woanders, oder ein Raum ist dazugekommen: Fokus für die Aktionen ab Nummer i neu bestimmen
  local function refocus(i)
    if fig.seats then ACT.sit(board, fig, moveMode, nextAttack(i)) end
    local now = E.focus(board, fig, moveMode, nextAttack(i))
    rank, focus = now.rank, now.focus
    if #now.ties > 1 then
      local options, places_ = overHeads(now.ties)
      focus = now.ties[decide(now.ties, tx("ask_focus", { name = fig.name }), options, places_) or 1]
    end
    lastMove.focus = focus
  end

  for i, a in ipairs(actions) do
    if fig.dead or fig.gone then break end -- an der eigenen Karte oder in einer Falle gestorben, oder er hat den Plan verlassen
    if fig.cond.Stun then
      say(tx("stunned_now", { name = fig.name }), GREY)
      break
    end
    if a.t == "text" and a.s == "Sondertext der Statuskarte beachten" and actions[i + 1] then
      say("   " .. cardText(a.s) .. tx("then_go_on"), GOLD)
      return hold({}, i)
    elseif a.t == "focus" and a ~= rule and usable(fig, a) then
      local now = E.focus(board, fig, moveMode, nextAttack(i))
      local other = specialFocus(fig, now, a, true)
      if cancelled then return false end
      if other then
        focus, rank = other, now.rank
        lastMove.focus = focus
      end
    elseif a.t == "grant" then
      grant(a)
    elseif a.t == "move" and usable(fig, a) then
      local points = a.o.exact and a.v or math.max(0, evalStat(fig.stats.move, { C = world.players, L = 0, X = 0 }) + a.v)
      if evalStat(fig.stats.move, {}) == 0 and not a.o.exact then points = 0 end
      for _, u in ipairs(points > 0 and a.o.use or {}) do if group.use[u.el] then points = points + (u.mv or 0) end end
      if fig.less and not a.o.goal then points = math.max(0, points - fig.less) end
      if fig.cond.Immobilize then
        points = 0
        say(tx("immobile", { name = fig.name }), GREY)
      end
      if focus and points > 0 then
        local now = E.focus(board, fig, moveMode, not led and nextAttack(i) or nil, focus, led)
        rank = now.rank
        local plan = E.plan(now, points)
        local goal = a.o.goal and fields({ a.o.goal })[1]
        if goal and board.hex[goal] and (not board.occ[goal] or board.occ[goal] == fig) then
          -- der Zug war an einer Falle unterbrochen: weiter zum Feld von vorhin
          plan = { k = goal, path = goal == fig.k and {} or E.route(now, goal), alternatives = { goal } }
        elseif #plan.alternatives > 1 then
          -- gleichwertige Felder: der Zufall oder die Spieler entscheiden
          local k = choose(i, plan.alternatives)
          if not k then return false end -- abgebrochen
          plan.k = k
          plan.path = E.route(now, k)
        end
        local blow = nextAttack(i)
        if blow and blow.o.through and #plan.path > 0 then plan.path = E.quiet(now, plan.k) end
        if #plan.path > 0 then
          local line = { fig.k }
          for _, k in ipairs(plan.path) do line[#line + 1] = k end
          actionLines[#actionLines + 1] = lineBetween(world.lat, line, GOLD, 0.08)
          showLines()
          if not a.o.goal then walked = {} end
          local part, entered, bitten, last = {}, {}, {}, fig.k
          --- So viele Fallen liegen noch auf dem Rest des Wegs
          local function ahead(n)
            local count = 0
            for m = n + 1, #plan.path do if TRAP.on(board, plan.path, m, moveMode) then count = count + 1 end end
            return count
          end
          for n, k in ipairs(plan.path) do
            part[#part + 1], walked[#walked + 1] = k, k
            if TRAP.on(board, plan.path, n, moveMode) then entered[#entered + 1] = k end
            for _, b in ipairs(LAID.bites(board, fig, last, k)) do bitten[#bitten + 1] = b end
            last = k
            -- bis zum Ziel oder bis zur nächsten Falle: Sie wirkt, bevor irgendetwas anderes geschieht. Wo schon jemand steht, bleibt niemand stehen
            if n == #plan.path or #entered + #bitten > 0 and not board.occ[k] then
              walkTo(world, fig, part, moveMode)
              E.moveFigure(board, fig, k)
              moved = moved + #part
              say(tx(#part == 1 and "move_1" or "move_n", { name = fig.name, n = #part, focus = focus.name, tie = tieText(plan.alternatives) }), GREY)
              local before = ahead(n)
              local wait = #entered > 0 and TRAP.spring(world, fig, entered)
              if cancelled then return false end
              LAID.bite(fig, bitten)
              -- eine Falle ist dabei mitten auf dem Rest des Wegs entstanden: den Weg neu suchen
              local anew = not fig.dead and ahead(n) > before
              if anew then wait = true end
              part, entered, bitten = {}, {}, {}
              if wait then
                local rest = {}
                if n < #plan.path then rest[1] = { t = "move", v = points - moved, o = { exact = true, jump = a.o.jump, goal = not anew and places({ plan.k })[1] or nil } }
                elseif not fig.dead and LAID.waits(board.figs) then rest[1] = { t = "landed" } end
                return hold(rest, i)
              end
              if fig.dead or fig.cond.Stun or fig.cond.Immobilize then
                if n < #plan.path and fig.cond.Immobilize and not fig.dead then say(tx("immobile", { name = fig.name }), GREY) end
                break
              end
            end
          end
          if LAID.landed(world, fig) then return hold({}, i) end
        else
          say(tx("stays", { name = fig.name, focus = focus.name }), GREY)
        end
      elseif not focus then
        if not silent then say(tx("no_enemy", { name = fig.name }), GREY) end
        silent = true
      end
    elseif a.t == "teleport" and focus then
      local spots = E.beside(board, fig, focus)
      if #spots == 0 then
        say(tx("tele_none", { name = fig.name, focus = focus.name }), GREY)
      elseif spots[1] == fig.k then
        say(tx("tele_there", { name = fig.name, focus = focus.name }), GREY)
      else
        local k = choose(i, spots)
        if not k then return false end -- abgebrochen
        local from = fig.k
        actionLines[#actionLines + 1] = lineBetween(world.lat, { from, k }, GOLD, 0.08)
        showLines()
        carryTo(world, fig, k)
        E.moveFigure(board, fig, k)
        say(tx("tele", { name = fig.name, focus = focus.name, tie = tieText(spots) }), GREY)
        if TRAP.on(board, { k }, 1, moveMode) and TRAP.spring(world, fig, { k }) then return hold({}, i) end
        LAID.bite(fig, LAID.bites(board, fig, from, k))
        if LAID.landed(world, fig, true) then return hold({}, i) end
      end
    elseif a.t == "landed" then
      if LAID.landed(world, fig) then return hold({}, i) end
    elseif a.t == "attack" and usable(fig, a) and fig.cond.Disarm and not disarmed then
      -- eben erst entwaffnet, durch eine Falle
      disarmed = true
      say(tx("disarmed", { name = fig.name }), GREY)
    elseif a.t == "attack" and usable(fig, a) and not fig.cond.Disarm and (not a.o.needs or group.use[a.o.needs]) then
      local spec = attackSpec(fig, a, group.use, world)
      local target, option = nil, nil
      if a.o.through then target, option = E.passed(board, fig, walked, focus, rank) else target, option = E.targets(board, fig, spec, focus, rank) end
      if target and focus and not led then
        victim, struck, fresh = target, true, true
        announceAttack(world, fig, a, spec, target, option, moved)
        handsOn, hits = true, {}
        for n, t in ipairs(lastMove.hits or {}) do hits[n] = { guid = t.guid, name = t.name, hp = t.hp } end
        for _, n in ipairs(state.effects and { "Push", "Pull" } or {}) do
          local far = math.max(fig.stats.extra[n] or 0, spec.o[n:lower()] or 0)
          if far > 0 then put("force", { who = ACT.names(lastMove.hits), n = far, pull = n == "Pull" }) end
        end
        if spec.o.note then tell(spec.o.note) end
        ACT.marks(fig, target, focus)
        if not spec.ranged and ACT.leaves(fig) then put("leave", {}) end
      elseif not silent then
        say(tx(focus and "no_target" or "no_attack", { name = fig.name }), GREY)
        silent = true
      end
    elseif a.t == "heal" and usable(fig, a) then
      if doHeal(world, fig, a, group) then handsOn = true end
    elseif a.t == "own" then
      if a.run(world, fig) then handsOn = true end
    elseif a.t == "later" then
      if ACT.later(world, fig, a) then handsOn = true end
    elseif a.t == "boss" then
      local env = { world = world, fig = fig, group = group, a = a, tell = tell, put = put, fresh = fresh }
      if ACT.run(env) or env.hands then handsOn = true end
      if cancelled then return false end
      if env.world ~= world then
        -- der Plan ist gewachsen, sein Raster kann jetzt einen anderen Ursprung haben
        local x, z = hexToWorld(world.lat, E.unkey(lastMove.start))
        fig, world, board = env.fig, env.world, env.world.board
        local q, r = worldToHex(world.lat, x, z)
        lastMove.fig, lastMove.lat, lastMove.start, env.moved = fig, world.lat, E.key(q, r), true
      end
      if env.stop then break end
      if env.moved then
        refocus(i + 1)
        if cancelled then return false end
      end
    elseif a.t == "text" then
      tell(a.s)
      -- das Wasser muss erst liegen, bevor darin etwas erscheinen kann
      local after = actions[i + 1]
      if a.s:find("^Wasser") and after and after.t == "text" and after.s:find("mit Wasser", 1, true) and not poured and not cancelled then
        say(tx("water_first"), GOLD)
        return hold({}, i)
      end
    end
    if cancelled then return false end
    if #later > 0 then
      -- erst wickeln die Spieler den Angriff ab
      say(tx("settle_first", { name = fig.name }), GOLD)
      return hold(later, i)
    end
  end
  -- wer nicht zugeschlagen hat, behält wenigstens seinen Fokus im Blick
  if focus and not struck and not fig.dead and F.is3D(fig.obj) and focus.obj ~= nil then
    local p = focus.obj.getPosition()
    F.faceTo(fig.obj, p.x, p.z)
  end
  return finish(handsOn)
end

local turn = takeTurn
--- Solange ein Monster am Zug ist, setzt der Würfel es nicht zwischendurch ab. Danach auch dann, wenn es sich nur gedreht hat
function takeTurn(world, fig, group, force)
  local o = fig.obj
  local yaw = o ~= nil and o.getRotation().y or 0
  F.actor(fig.guid)
  local handsOn = turn(world, fig, group, force)
  F.actor(nil)
  E.careless, E.snares = false, false
  if o ~= nil and math.abs((o.getRotation().y - yaw + 540) % 360 - 180) > 1 then F.shifted(o, true) end
  return handsOn
end

end

-- ---------------------------------------------------------------- Ablauf einer Gruppe

local function sortedMembers(world, group)
  local list = {}
  for _, part in ipairs(world.parts) do
    for _, f in ipairs(part.board.figs) do
      if f.monster and f.type == group.kind and (f.team == "P") == group.ally and not f.dead then list[#list + 1] = f end
    end
  end
  table.sort(list, function(a, b)
    if a.first ~= b.first then return a.first end -- benannte Monster in Frosthaven
    if a.elite ~= b.elite then return a.elite end
    if a.number ~= b.number then return a.number < b.number end
    return a.guid < b.guid
  end)
  return list
end

local function prepareActions(group)
  local actions, options = resolveCard(group.deck, group.ini or -1, group.text or "", group.shuffle == true, group.sum)
  if not actions then
    -- Karte nicht eindeutig oder nicht gefunden: die Spieler wählen
    local all = options and #options > 0
    local cards, labels, seen = {}, {}, {}
    if all then
      for i, o in ipairs(options) do
        cards[i] = o
        labels[i] = describe(o)
      end
    else
      for _, c in ipairs(D.cards(group.deck) or {}) do
        local label = string.format("%02d", c.ini) .. ": " .. describe(c.actions)
        if not seen[label] then
          seen[label] = true
          cards[#cards + 1] = c.actions
          labels[#labels + 1] = label
        end
      end
    end
    if #cards == 0 then
      broadcastToAll(tx("no_deck", { kind = group.kind }), RED)
      return nil
    end
    for i, l in ipairs(labels) do if #l > 90 then labels[i] = l:sub(1, 88) .. "…" end end
    local pick = ask(tx("ask_card", { kind = group.kind }), labels)
    if not pick then return nil end
    actions = cards[pick]
  end
  -- Boss-Spezialaktionen einsetzen
  local list = {}
  for _, a in ipairs(actions) do
    if a.t == "special" then
      local sp = ACT.special(group.kind, a.v)
      say(tx("special_now", { kind = group.kind, n = a.v }), GOLD)
      for _, x in ipairs(sp or { X("Spezialaktion " .. a.v .. " laut Statuskarte bitte von Hand ausführen") }) do list[#list + 1] = x end
    else
      list[#list + 1] = a
    end
  end
  return list
end

local function startGroup(group)
  local actions = prepareActions(group)
  if not actions then return nil end
  group.actions, group.use, group.create, group.any, group.paid, group.damp = actions, {}, {}, nil, false, nil
  -- Welche Elemente möchte die Karte verbrauchen? Monster tun das immer, wenn sie können.
  local wants, any = {}, false
  local function note(s)
    for word in s:gmatch("Verbraucht (%S+):") do wants[#wants + 1] = EL_OF[word] end
    for word in s:gmatch("%[mit (%S+):") do wants[#wants + 1] = EL_OF[word] end
    if s:gsub("Erzeugt ein beliebiges Element", ""):find("ein beliebiges Element") then any = true end
  end
  for _, a in ipairs(actions) do
    local o = a.o or {}
    if a.s then note(a.s) end
    if o.note then note(o.note) end
    if o.needs then wants[#wants + 1] = o.needs end
    for _, u in ipairs(o.use or {}) do if u.el == "wild" then any = true else wants[#wants + 1] = u.el end end
  end
  broadcastToAll((group.ini and string.format("%02d", group.ini) .. " " or "") .. group.kind .. ": " .. describe(actions), GOLD)
  local stone, stoneBy = LAID.stone()
  if cancelled then return nil end
  for _, el in ipairs(wants) do
    if group.use[el] == nil then
      local token, charged = elementToken(el)
      if token then
        if charged and el == stone then
          charged = false
          say(tx("stone_el", { card = stoneBy, el = tx(el) }), GREEN)
        end
        group.use[el] = charged
        if not charged then say(tx("el_missing", { el = tx(el) }), GREY) end
        local ring = charged and not group.damp and LAID.ring()
        if ring and ask(tx("ask_ring", { card = ring, kind = group.kind, el = tx(el) }), { tx("yes"), tx("no") }) == 1 then
          group.use[el], group.damp = false, el
          say(tx("ring_used", { card = ring, el = tx(el) }), GREEN)
        end
        if cancelled then return nil end
      else
        group.use[el] = ask(tx("ask_el", { el = tx(el) }), { tx("yes_use"), tx("no") }) == 1
        if cancelled then return nil end
      end
    end
  end
  if any then
    local list = {}
    for _, el in ipairs({ "fire", "ice", "air", "earth", "light", "dark" }) do
      local token, charged = elementToken(el)
      if token and charged and not group.use[el] and group.damp ~= el and el ~= stone then list[#list + 1] = el end
    end
    if #list > 0 then
      local names = {}
      for i, el in ipairs(list) do names[i] = tx(el) end
      local pick = decide(list, tx("ask_element", { kind = group.kind }), names)
      if not pick then return nil end -- abgebrochen
      group.any = list[pick]
      group.use.wild = true
    else
      say(tx("el_none"), GREY)
    end
  end
  ACT.pay(group)
  if cancelled then return nil end
  return { group = group, index = 0, queue = {} }
end

ACT.members, ACT.start = sortedMembers, startGroup

local function worldNow()
  local ok, world, err = pcall(scan)
  if not ok then
    broadcastToAll(tx("read_error", { text = tostring(world) }), RED)
    return nil
  end
  if not world then
    broadcastToAll(tx("ai") .. ": " .. err, RED)
    return nil
  end
  local players, names = 0, {}
  for _, part in ipairs(world.parts) do
    for _, f in ipairs(part.board.figs) do
      -- der Bär hat keine eigene Initiative, er handelt direkt vor dem Beast Tyrant
      if hasTag(f.obj, "Character") and f.name ~= "Bear Companion" then
        players = players + 1
        names[f.name] = true
      end
    end
  end
  -- der Mod kennt die Zahl der Charaktere auch dann noch, wenn einer erschöpft ist
  local known, count = pcall(function() return Global.call("api_scenario_getCharacterCount", {}) end)
  if known and tonumber(count) and tonumber(count) > 0 then players = tonumber(count) end
  local rank, value, ordered = nil, nil, nil
  if run then rank, value, ordered = turnOrder(names) end
  for _, part in ipairs(world.parts) do
    part.players = players
    if rank then
      part.ordered = ordered
      applyOrder(part.board.figs, rank, value)
    end
  end
  return world
end

--- Zeile der fertigen Gruppe im Tracker rot markieren
local function closeRow(group)
  for _, r in ipairs(trackerRows()) do
    if (belongs(group, r) or CREW.rowOf(group, r)) and not r.marked then
      -- Gegner und Verbündete derselben Art teilen sich eine Zeile
      for _, g in ipairs(group.crew and {} or collectGroups()) do if belongs(g, r) and not g.done then return end end
      markRow(r, true)
      return record(function()
        for _, now in ipairs(trackerRows()) do if now.id == r.id and now.marked then markRow(now, false) end end
      end)
    end
  end
end

local wanted, begin = nil, nil -- zu startende Gruppe { group, auto = true wenn der Tracker sie gestartet hat }, Start der Coroutine

--- Figur in einem frisch gelesenen Spielfeld. Rückgabe: Figur und der Teil des Plans, auf dem sie steht
local function findFigure(world, guid)
  for _, part in ipairs(world and world.parts or {}) do
    for _, f in ipairs(part.board.figs) do if f.guid == guid then return f, part end end
  end
end
reread = function(guid) return findFigure(worldNow(), guid) end

--- Figur an den Anfang ihres Zugs zurückstellen. quiet = ohne Meldung, der Zug wird gleich wiederholt
local function goBack(m, quiet)
  local loud = say
  local function say(...) if not quiet then loud(...) end end
  if m.fig.obj == nil then return say(tx("undo_gone", { name = m.fig.name }), GOLD) end
  local p = m.fig.obj.getPosition()
  local function lookBack()
    if F.is3D(m.fig.obj) and m.facing then
      F.face(m.fig.obj, m.facing)
      F.shifted(m.fig.obj)
    end
  end
  if (p.x - m.pos.x) ^ 2 + (p.z - m.pos.z) ^ 2 < 0.04 then
    lookBack()
    return say(tx("undone_stay", { name = m.fig.name }), GREY)
  end
  for _, o in ipairs(FH.figures()) do
    local q = o.getPosition()
    if o.getGUID() ~= m.fig.guid and q.y > MIN_Y and (q.x - m.pos.x) ^ 2 + (q.z - m.pos.z) ^ 2 < 0.8 then
      return say(tx("undo_blocked", { name = m.fig.name }), GOLD)
    end
  end
  carry(m.fig.obj, m.pos.x, m.pos.z, m.onTop)
  lookBack()
  say(tx("undone", { name = m.fig.name }), GREY)
end

--- Einen Zug zurücknehmen: alles, was er verändert hat, die Figur selbst und zuletzt, was auf ihrem Feld lag
local function takeBack(m)
  pending, actionLines = nil, {}
  showLines()
  local late = revert(m.journal)
  goBack(m)
  for _, undo in ipairs(late) do try(undo) end
end

--- "Rückgängig": den letzten Zug zurücknehmen; jeder weitere Druck geht einen Zug weiter zurück, bis zum Beginn der Runde
local function undoTurn()
  local m = table.remove(history)
  if not m then return end
  takeBack(m)
  lastMove = history[#history]
  journal = lastMove and lastMove.journal or {}
  -- beim nächsten Klick ist dieses Monster wieder an der Reihe
  run = m.run
  run.index = m.slot - 1
  auto.turn, auto.due, auto.hold = nil, nil, false
end

--- Was ein Zug nach sich zieht, kommt gleich hinter ihm an die Reihe
local function enqueue(m, queue, at)
  local extra = m.extra or {}
  if #extra == 0 then return end
  for i, e in ipairs(extra) do table.insert(queue, at + i, e) end
  record(function()
    for i = #queue, 1, -1 do for _, e in ipairs(extra) do if queue[i] == e then table.remove(queue, i) break end end end
  end)
  journal[#journal].again = true -- "Anderes Feld" reiht es neu ein
end

--- "Anderes Feld": denselben Zug mit dem nächsten gleichwertigen Feld wiederholen
local function repeatTurn()
  local m = lastMove
  if not m or m.fig.obj == nil then return end
  if #m.alternatives < 2 then return say(tx("no_other"), GREY) end
  local kept, lasting = {}, {}
  pending, owed = nil, {}
  local late = revert(m.journal, kept)
  if #late > 0 then
    -- ausgelöste Fallen und ein Formwechsel gehören wieder an den Anfang, die Figur steht dort nicht mehr im Weg
    goBack(m, true)
    for _, undo in ipairs(late) do try(undo) end
    waitFor(0.5)
  end
  for _, j in ipairs(kept) do table.insert(j.deck and owed or lasting, j) end
  local fig, world = findFigure(worldNow(), m.fig.guid)
  if not fig then
    -- die Figur steht nicht mehr auf dem Plan: was noch gilt, bleibt für "Rückgängig" vermerkt
    owed = {}
    for _, j in ipairs(kept) do m.journal[#m.journal + 1] = j end
    return say(tx("no_other"), GREY)
  end
  -- das Raster kann seinen Ursprung gewechselt haben: Felder über Tischkoordinaten umrechnen
  local function same(k)
    local q, r = worldToHex(world.lat, hexToWorld(m.lat, E.unkey(k)))
    return E.key(q, r)
  end
  local at, picks = m.at % #m.alternatives + 1, {}
  for i, k in pairs(m.picks) do picks[i] = same(k) end
  picks[m.action] = same(m.alternatives[at])
  E.moveFigure(world.board, fig, same(m.start))
  say(tx("hex_of", { name = m.fig.name, i = at, n = #m.alternatives }), GREY)
  takeTurn(world, fig, m.group, { pos = m.pos, facing = m.facing, picks = picks, focus = m.focus and m.focus.guid })
  -- die ursprüngliche Reihenfolge der Felder behalten, damit der Knopf alle der Reihe nach zeigt
  local new = lastMove
  new.run, new.slot, new.at, new.action = m.run, m.slot, at, new.action or m.action
  for i, k in ipairs(m.alternatives) do new.alternatives[i] = same(k) end
  history[#history] = new
  if m.run then enqueue(new, m.run.queue, m.slot) end
  -- Karten, die der neue Zug nicht mehr verteilt, wieder aus den Decks nehmen
  local left = owed
  owed = {}
  for _, j in ipairs(left) do undoCard(j) end
  -- was für die ganze Gruppe gilt (Elemente, Zeile im Tracker), gehört weiter zu diesem Zug
  for _, j in ipairs(lasting) do new.journal[#new.journal + 1] = j end
  if cancelled then undoTurn() end
end

local job = nil -- Auftrag eines Knopfs für die Coroutine

--- Ohne Tracker verrät erst eine neue Fähigkeitskarte, dass eine neue Runde begonnen hat
local function checkTurnover(idle)
  local new = turnover and not auto.playing
  turnover = false
  if new then endRound(idle) end
end

--- Welche Gruppe zieht als nächste? Haben mehrere dieselbe Initiative, entscheidet das Los oder die Spieler
local function pickGroup()
  local start = wanted
  wanted = nil
  local group = start and start.group or nextGroup()
  if not group and groupsShown[1] and groupsShown[1].ini == nil then group = groupsShown[1] end
  if not group or not group.ini or state.random or group.crew or (start and not start.auto) then return group end
  local same, names = {}, {}
  for _, g in ipairs(groupsShown) do
    if g.ini == group.ini and not g.crew and not g.done and not g.marked then
      same[#same + 1], names[#names + 1] = g, g.kind .. (g.ally and tx("ally") or "")
    end
  end
  if #same < 2 then return group end
  local pick = ask(tx("ask_group", { ini = string.format("%02d", group.ini) }), names)
  if not pick then return nil end -- abgebrochen
  if start then
    -- die Automatik soll die anderen Gruppen danach noch starten
    auto.tried[start.group.key .. "/" .. tostring(start.group.card)] = nil
    auto.tried[same[pick].key .. "/" .. tostring(same[pick].card)] = true
  end
  return same[pick]
end

--- Eine Monstergruppe ziehen lassen, bis die Spieler wieder klicken sollen
local function playGroup()
  noteFigures()
  checkTurnover(true)
  if not run then
    groupsShown = readGroups()
    local group = pickGroup()
    if cancelled then return end
    if group then
      if group.crew then run = CREW.start(group) else run = startGroup(group) end
      if cancelled then run = nil end
    elseif #groupsShown == 0 then
      say(tx("no_monsters"), GOLD)
    else
      say(tx("all_done"), GOLD)
    end
    if run then
      local id = group.key .. "/" .. tostring(group.card)
      record(function() auto.tried[id] = nil end)
      local world = worldNow()
      if world then
        for _, w in ipairs(world.warnings) do say(tx("ai") .. ": " .. w, GOLD) end
        local members, young = nil, {}
        if group.crew then members, young = CREW.members(world, group) else members = sortedMembers(world, group) end
        for _, f in ipairs(members) do
          if f.summoned and group.card and state.seen[f.guid] == group.card then
            say(tx("just_summoned", { name = f.name }), GREY)
          else
            run.queue[#run.queue + 1] = { guid = f.guid, name = f.name, elite = f.elite }
          end
        end
        for _, f in ipairs(young) do say(tx("just_summoned", { name = f.name }), GREY) end
        if not group.crew then ACT.join(run.queue, group, world) end
      else
        run = nil
      end
    end
  end

  while run do
    run.index = run.index + 1
    local entry = run.queue[run.index]
    if not entry then
      local group = run.group
      if group.card then
        local before = state.done[group.key]
        state.done[group.key] = group.card
        record(function() state.done[group.key] = before end)
      end
      local stone, stoneBy = nil, nil
      if not group.crew then stone, stoneBy = LAID.stone() end -- verwehrt nur den Monstern ein Element
      for el in pairs(group.create) do
        if el == stone then say(tx("stone_el", { card = stoneBy, el = tx(el) }), GREEN)
        else
          setElement(el, true)
          say(tx("el_strong", { el = tx(el) }), GREEN)
        end
      end
      say(tx("group_done", { kind = group.kind }), GREY)
      -- folgt gleich die nächste Monstergruppe, wartet sie, falls ein Held noch auf dieses Monster reagieren kann
      auto.hold = run.tense
      run = nil
      try(closeRow, group)
      break
    end
    if entry.actions then
      local now = worldNow()
      local there = findFigure(now, entry.guid)
      if now and (not there or there.dead) and ACT.legacy(now, entry) then
        if cancelled then
          for _, undo in ipairs(revert(journal)) do try(undo) end
          run, lastMove = nil, history[#history]
          journal = lastMove and lastMove.journal or {}
          break
        end
        lastMove.run, lastMove.slot = run, run.index
        history[#history + 1] = lastMove
      end
    end
    if getObjectFromGUID(entry.guid) ~= nil then
      local fig, world = findFigure(worldNow(), entry.guid)
      if not fig and entry.enter then
        fig, world = ACT.appear(worldNow(), getObjectFromGUID(entry.guid))
        if not fig then say(tx("enter_hand", { name = entry.name }), GOLD) end
      end
      if fig and not fig.dead then
        local group = run.group
        if group.crew then
          -- jede Beschwörung hat ihre eigenen Werte und Aktionen
          group = {}
          for k, v in pairs(run.group) do group[k] = v end
          group.kind = fig.name
        end
        if entry.actions then
          -- handelt im Zug eines anderen mit, oder hier geht ein unterbrochener Zug weiter
          group = {}
          for k, v in pairs(entry.group or run.group) do group[k] = v end
          group.outfit = entry.outfit and ACT.outfits[entry.outfit]
          group.actions, group.guest = entry.actions, not entry.full or entry.brought ~= nil
          group.focus, group.moved, group.walked, group.struck, group.brought, group.hits, group.full = entry.focus, entry.moved, entry.walked, entry.struck, entry.brought, entry.hits, entry.full
        end
        local handsOn = takeTurn(world, fig, group)
        if cancelled then
          takeBack(lastMove)
          run, lastMove = nil, history[#history]
          journal = lastMove and lastMove.journal or {}
          break
        end
        if not lastMove.skipped and not entry.outfit then payElements(entry.group or run.group) end
        run.acted, lastMove.run, lastMove.slot = true, run, run.index
        history[#history + 1] = lastMove
        try(F.anew, entry.guid)
        if lastMove.extra then
          enqueue(lastMove, run.queue, run.index)
          if lastMove.hold then break end
        end
        -- Ohne Autozug geht es nach jeder Figur erst auf Knopfdruck weiter. Mit Autozug nur dann, wenn die Helden jetzt etwas tun könnten: Wer
        -- angegriffen wird, darf einen Schild einsetzen oder ausscheiden, und das ändert, was die nächsten Monster tun
        run.tense = handsOn
        if run.queue[run.index + 1] and (handsOn or not state.auto and not entry.quick) then break end
        waitFor(handsOn and 1.5 or 0.8)
        if state.auto and not handsOn then settle() end
      end
    end
  end
end

--- Wird als Coroutine gestartet (ein Klick = ein Monster bzw. ein Auftrag)
function kiCoroutine()
  busy, cancelled, heart = true, false, Time.time
  drawPanel()
  local task = job
  job = nil
  if task then
    task()
  else
    settle()
    playGroup()
  end
  busy = false
  if outdated then forget() end
  state.shown = nil
  refresh()
  drawPanel()
  return 1
end

begin = function(task)
  if prompt then return broadcastToAll(tx("answer_first"), GOLD) end
  if busy then return end
  busy, heart, job = true, Time.time, task
  startLuaCoroutine(self, "kiCoroutine")
end

--@include figures.lua

-- ---------------------------------------------------------------- Automatik

--- Muss diese Zeile noch handeln?
local function isOpen(row)
  if row.marked or row.hidden then return false end
  if not row.monster then return true end
  local present, match = false, false
  for _, g in ipairs(groupsShown) do
    if g.kind == row.name or g.memo == row.name then
      present = true
      if g.ini == row.ini then
        match = true
        if not g.done then return true end
      end
    end
  end
  return present and not match -- alle besiegt oder fertig: die Zeile hält niemanden auf
end

--- Wer begonnen hat, bleibt am Zug, auch wenn beim Öffnen einer Tür Monster mit kleinerer Initiative dazukommen.
local function currentRow(rows)
  for _, r in ipairs(rows) do if r.id == auto.turn and isOpen(r) then return r end end
  for _, r in ipairs(rows) do if isOpen(r) then return r end end
end

--- Startet die Gruppe der aktuellen Zeile. Bei gleicher Initiative gilt die ausgeloste Reihenfolge.
local function autoStart(rows, current)
  groupsShown = CREW.join(collectGroups())
  local now, found = currentRow(rows), false
  if not now or now.id ~= current.id then
    auto.due = nil
    return
  end
  for _, g in ipairs(groupsShown) do
    for _, r in ipairs(rows) do
      if r.ini == current.ini and belongs(g, r) and isOpen(r) and g.card and not g.done then
        found = true
        local id = g.key .. "/" .. g.card
        if not auto.tried[id] then
          auto.tried[id], auto.due, wanted = true, nil, { group = g, auto = true }
          return begin()
        end
      end
    end
  end
  if not found and Time.time - auto.since > 8 and auto.hint ~= current.id then
    auto.hint = current.id
    broadcastToAll(tx("card_missing", { name = current.name }), GOLD)
  end
end

--- Verfolgt den Initiative-Tracker: Wer ist am Zug? Ist es eine Monstergruppe, startet sie nach kurzer Wartezeit.
--- Spieler melden ihr Zugende, indem sie wie gewohnt ihre Zeile anklicken (sie wird rot).
local function autoStep()
  local rows, status, playing = trackerRows(), "", false
  -- eine lange Rast steht schon im Tracker, bevor die Karten aufgedeckt sind
  for _, r in ipairs(rows) do if not r.rest then playing = true end end
  if not playing then
    if auto.playing then endRound() end -- der Tracker ist gerade geleert worden: Rundenende
    auto.turn, auto.who, auto.due, auto.playing, auto.rows = nil, nil, nil, false, ""
    if state.auto then
      -- der Mod speichert seinen Tracker nicht: nach dem Laden eines Spielstands ist er bis zur nächsten Runde leer
      status = tx(not auto.rounds and nextGroup() and "tracker_empty" or "wait_round")
    end
  else
    if not auto.playing then
      -- neue Runde: eine liegen gebliebene Gruppe der letzten Runde hält sie nicht auf
      auto.playing, auto.rounds, auto.turn, auto.hint, auto.hold, auto.tried = true, true, nil, nil, false, {}
      state.done, state.before = {}, {}
      endRound()
      if run and not busy then
        run, actionLines = nil, {}
        showLines()
        drawPanel()
      end
    end
    local ids = {}
    for i, r in ipairs(rows) do ids[i] = r.id end
    ids = table.concat(ids, ";")
    if ids ~= auto.rows and not busy and not run then groupsShown = CREW.join(collectGroups()) end
    auto.rows = ids

    local current = currentRow(rows)
    auto.turn = current and not current.rest and current.id or nil
    auto.who = current and not current.monster and current.name or nil
    status = current and tx("turn_of", { ini = current.ini, name = current.name }) or tx("round_done")
    -- vor einem Helden sind seine Beschwörungen dran, wenn sie selbst ziehen
    local crew = nil
    if state.auto and state.helpers and not busy and not run then crew = CREW.waiting(current, rows) end
    local helper = state.auto and (crew or run and run.group.crew and run.group) or nil
    if helper then status = tx("turn_of", { ini = helper.ini or "--", name = helper.kind }) end
    local due = current and current.monster and current.id or crew and crew.key .. "/" .. crew.card or nil
    if not busy and not run and not due then auto.hold = false end
    if not due or not state.auto or busy or run or prompt or resting() then
      auto.due = nil
    elseif auto.hold then
      auto.due, status = nil, status .. tx("go_on")
    elseif auto.due ~= due then
      auto.due, auto.since = due, Time.time
    elseif Time.time - auto.since >= 2 then
      if crew then
        auto.tried[due], auto.due, wanted = true, nil, { group = crew, auto = true }
        begin()
      else autoStart(rows, current) end
    end
  end
  if status ~= auto.status then
    auto.status = status
    if not busy then drawPanel() end
  end
end

local beat = 0
local function tick()
  beat = beat + 1
  if beat % 3 == 0 then refresh() end
  if turnover and not busy then try(checkTurnover) end
  -- nach dem letzten Monster einer Gruppe klickt niemand mehr weiter: sein Zug endet von allein
  if pending and not busy and not run and Time.time - pending.since > 6 then try(settle) end
  try(autoStep)
  try(F.signs)
  try(F.step)
  try(B.tick)
  if beat % 3 == 1 then
    try(B.headers)
    try(B.icons)
  end
  if beat % 3 == 2 then
    try(TRAP.menus)
    try(ALLY.menus)
    try(CREW.menus)
    try(LAID.watch)
    try(F.helpers)
  end
  if state.unused and not resting() and #getObjectsWithTag("Character") + #getObjectsWithTag("Enemy") > 0 then state.unused = false end
end

-- ---------------------------------------------------------------- Knöpfe

function kiAuto()
  state.auto = not state.auto
  auto.due, auto.tried = nil, {}
  say(tx(state.auto and "auto_now_on" or "auto_now_off"), GOLD)
  drawPanel()
end

function kiNext() begin() end

local function chooseGroup(i)
  if run or busy or prompt then return end
  if not groupsShown[i] then return end
  wanted = { group = groupsShown[i] }
  begin()
end

local function answer(i)
  if prompt and prompt.options[i] then prompt.answer = i end
end

for i = 1, 8 do _G["kiGroup" .. i] = function() chooseGroup(i) end end
for i = 1, ANSWERS do _G["kiAnswer" .. i] = function() answer(i) end end

function kiUndo()
  if #history > 0 and not prompt then begin(undoTurn) end
end

function kiAlternative()
  if lastMove and not prompt then begin(repeatTurn) end
end

--- Schalter: Zustände, Heilung und Marken setzt die KI selbst oder sie sagt sie nur an
function kiEffects()
  state.effects = not state.effects
  say(tx(state.effects and "effects_now_ai" or "effects_now_hand"), GOLD)
  drawPanel()
end

--- Schalter: Gleichwertige Möglichkeiten auslosen oder die Spieler fragen
function kiRandom()
  state.random = not state.random
  say(tx(state.random and "random_now_on" or "random_now_off"), GOLD)
  drawPanel()
end

--- Name, Beschreibung und Rechtsklick-Menü des Würfels in der eingestellten Sprache
local function nameCube()
  self.setName(tx("ai"))
  self.setDescription(tx("about"))
  -- das Wichtigste auch per Rechtsklick, falls das Fenster einmal nicht erscheint
  pcall(function()
    self.clearContextMenu()
    for _, m in ipairs({ { "p_monsters", "kiNext" }, { "undo", "kiUndo" }, { "s_figures", "kiFigures" }, { "straighten", "kiStraighten" }, { "renew", "kiRenew" }, { "cure_menu", "kiCure" }, { "bar_menu", "kiBar" }, { "language", "kiLanguage" } }) do
      local name = m[2]
      self.addContextMenuItem(tx(m[1]), function() _G[name]() end)
    end
  end)
end

--- Nächste Sprache
function kiLanguage()
  local at = 1
  for i, l in ipairs(LANGUAGES) do if l == state.lang then at = i end end
  state.lang = LANGUAGES[at % #LANGUAGES + 1]
  nameCube()
  try(autoStep) -- die Statuszeile steht noch in der alten Sprache da
  say(tx("language_now"), GOLD)
  drawPanel()
end

--- Rechtsklick: verrutschte und umgefallene Figuren gerade auf die Mitte ihres Feldes stellen
function kiStraighten()
  if busy or prompt then return end
  begin(function()
    local world, n, bad, nearest = worldNow(), 0, {}, {}
    if not world then return end
    for i, part in ipairs(world.parts) do
      local own = {}
      for _, f in ipairs(part.board.figs) do if not f.still then own[#own + 1] = f end end
      for _, f in ipairs(own) do
        local p, id = f.obj.getPosition(), i .. "/" .. f.k
        local x, z = hexToWorld(part.lat, E.unkey(f.k))
        f.x, f.z, f.off, f.obst = x, z, math.sqrt((p.x - x) ^ 2 + (p.z - z) ^ 2), part.board.hex[f.k].obst
        -- zwei auf einem Feld: die nähere darf bleiben
        local other = nearest[id]
        if not other or f.off < other.off then nearest[id] = f else other = f end
        if other then bad[#bad + 1] = other.obj.getName() end
      end
    end
    for _, f in pairs(nearest) do
      local r = f.obj.getRotation()
      local crooked = math.abs((r.x + 180) % 360 - 180) > 3 or math.abs((r.z + 180) % 360 - 180) > 3
      if f.off > 0.12 or crooked then
        carry(f.obj, f.x, f.z, f.obst)
        n = n + 1
      end
    end
    for _, w in ipairs(world.warnings) do say(tx("ai") .. ": " .. w, GOLD) end
    if #bad > 0 then say(tx("straight_bad", { list = table.concat(bad, ", ") }), GOLD) end
    say(tx(n == 0 and "straight_none" or "straight_done", { n = n }), GREY)
  end)
end

--- Rechtsklick: alle Figuren einmal neu aufbauen
function kiRenew()
  if busy or prompt then return end
  F.renew()
  say(tx("renew_now"), GREY)
end

--- Rechtsklick: Die Leiste über den Monstern klemmt noch, also das nächste Mittel
function kiCure() F.nextCure() end

--- Schalter: Standees durch 3D-Figuren ersetzen oder wieder zurücktauschen
function kiFigures()
  state.figures = not state.figures
  say(tx(state.figures and "figures_now_on" or "figures_now_off"), GOLD)
  drawPanel()
end

--- Schalter: Animationen mit beweglichen Gliedern, nur als ganze Figur (das sehen bestimmt alle Mitspieler) oder gar nicht
function kiMotion()
  local whole = state.motion and state.limbs and F.movable() > 0
  try(F.freeze)
  if whole then state.limbs = false else state.motion, state.limbs = not state.motion, true end
  F.again()
  say(tx(whole and "motion_now_whole" or state.motion and "motion_now_on" or "motion_now_off"), GOLD)
  drawPanel()
end

--- Schalter: Figuren mit beweglichen Gliedern regen sich auch, wenn sie nur dastehen
function kiCalm()
  state.idle = not state.idle
  try(F.calm)
  say(tx(state.idle and "calm_now_on" or "calm_now_off"), GOLD)
  drawPanel()
end

--- Schalter: nur Pappaufsteller ersetzen und die Miniaturen des Mods stehen lassen, so wie sie sind. Bis 3.0 hieß er im Spielstand "paper" und
--- bedeutete ausgeschaltet, dass die Spielfiguren des Tabletop Simulators die Miniaturen ersetzen; das gibt es nicht mehr
function kiPaper()
  state.flat = not state.flat
  say(tx(state.flat and "paper_now_on" or "paper_now_off"), GOLD)
  drawPanel()
end

function kiGrid()
  if busy then return end
  gridOn = not gridOn
  gridLines = {}
  if gridOn then
    local world, above = worldNow(), solids()
    if world then
      local m, p, n = 0, 0, 0
      for _, part in ipairs(world.parts) do
        n = n + #part.board.keys
        for _, k in ipairs(part.board.keys) do
          local h = part.board.hex[k]
          local c = { 0.8, 0.8, 0.8 }
          if h.blocked then c = { 0.2, 0.2, 0.2 } elseif h.obst then c = { 0.2, 0.8, 0.2 } elseif h.trap then c = { 1, 0.2, 0.2 }
          elseif h.hazard then c = { 1, 0.5, 0.1 } elseif h.ice then c = { 0.5, 1, 1 } elseif h.diff then c = { 0.6, 0.3, 0.8 } elseif h.conn then c = { 0.3, 0.6, 1 } end
          gridLines[#gridLines + 1] = hexOutline(part.lat, k, c, 0.72, nil, above)
        end
        for _, f in ipairs(part.board.figs) do
          if f.team == "M" then m = m + 1 elseif f.team == "P" then p = p + 1 end
          gridLines[#gridLines + 1] = hexOutline(part.lat, f.k, f.team == "M" and RED or f.team == "P" and { 0.3, 0.6, 1 } or WHITE, 0.4, 0.09)
        end
      end
      local function many(n, one, more) return tx(n == 1 and one or more, { n = n }) end
      say(tx("sees", { tiles = many(world.stats.tiles, "tile", "tiles"), n = n, doors = many(world.stats.doors, "door", "doors"),
        closed = world.stats.closed, m = m, players = many(p, "player", "players") }), GOLD)
      say(tx("legend"), GREY)
      for _, w in ipairs(world.warnings) do say(w, GOLD) end
      for _, g in ipairs(collectGroups()) do say(tx(g.ini and "group_ini" or "group_nocard", { kind = g.kind, n = g.ini }), GREY) end
      local rows = trackerRows()
      local current = currentRow(rows)
      say(tx(#rows == 0 and "tracker_none" or current and "tracker_at" or "tracker_done", { n = #rows, ini = current and current.ini, name = current and current.name }), GREY)
    else
      gridOn = false
    end
  end
  showLines()
  drawPanel()
end

function kiNewRound()
  if prompt then
    -- offene Frage abbrechen
    cancelled, prompt.answer = true, 0
    say(tx("cancelled"), GOLD)
    return
  end
  if busy then return end
  settle()
  endRound()
  state.done, state.before, run, state.shown = {}, {}, nil, nil
  auto.due = nil
  actionLines = {}
  showLines()
  refresh()
  drawPanel()
end

-- Die Linien hängen am Würfel und würden mit ihm verrutschen
function onPickUp()
  gridOn, gridLines, actionLines = false, {}, {}
  showLines()
  drawPanel()
end

-- von Hand gezogene 3D-Figuren drehen sich in ihre Laufrichtung
function onObjectPickUp(_, o)
  if o == nil then return end
  state.perched[o.getGUID()] = nil
  try(F.pickedUp, o)
end
function onObjectDrop(_, o) if o ~= nil then try(F.dropped, o) end end
--- Wer dazukommt oder sich an einen Platz setzt, soll die Figuren in ihrer jetzigen Haltung sehen
function onPlayerConnect() try(F.joined) end
function onPlayerChangeColor() try(F.joined) end
--- Vom Tisch genommen oder besiegt: nichts mehr über die Figur merken
function onObjectDestroy(o)
  if o == nil or o == self then return end
  try(F.vanish, o)
  try(F.left, o)
end

-- ---------------------------------------------------------------- Laden und Speichern

local timers = {}

function onDestroy()
  for _, t in ipairs(timers) do Wait.stop(t) end
  try(F.quiet)
  try(F.freeze)
  try(B.stop)
end

function onSave()
  local t = { v = VERSION }
  for _, k in ipairs({ "done", "seen", "before", "cards", "old", "age", "marks", "air", "effects", "random", "lang", "figures", "flat", "motion", "limbs", "idle", "bar", "tend", "down", "air2", "mirror", "demo", "looks", "fit", "facts", "perched", "summons", "called", "dooms", "halves", "used", "using", "marked", "icons", "boost", "veil", "steps", "face", "sides", "helpers", "young", "round", "tuned", "spared", "unused" }) do t[k] = state[k] end
  t.own, t.pack = F.keep()
  t.flow = state.auto
  t.ready = F.ready() or nil
  t.pins = F.pins()
  return JSON.encode(t)
end

--- Eigene Figuren aus einem gespeicherten Zustand: Art -> Eintrag
local function ownIn(t)
  local list = {}
  if type(t.pack) == "string" then F.learn(t.pack, list) end
  for kind, own in pairs(type(t.own) == "table" and t.own or {}) do if type(own) == "table" then list[kind] = own end end
  return list
end

--- Gespeicherten Zustand übernehmen: erst die Schalter, dann, was zur laufenden Partie gehört
local function restore(t)
  -- bis 2.1 gab es dafür zwei Schalter mit anderer Bedeutung, die zählen nicht mehr
  state.auto, state.effects, state.random = t.flow == true, t.effects ~= false, t.random == true
  if type(t.lang) == "string" and L[t.lang] then state.lang = t.lang end
  state.figures, state.flat, state.motion, state.limbs, state.idle, state.bar = t.figures ~= false, t.flat == true, t.motion ~= false, t.limbs ~= false, t.idle ~= false, t.bar ~= false
  for _, k in ipairs({ "done", "seen", "before", "cards", "old", "age", "marks", "looks", "fit", "facts", "perched", "down", "mirror", "summons", "called", "dooms", "halves", "used", "using", "marked", "icons", "boost", "veil", "steps", "face", "sides", "young", "tuned", "spared" }) do if type(t[k]) == "table" then state[k] = t[k] end end
  state.helpers, state.round = t.helpers == true, tonumber(t.round) or 0
  for k in pairs(state.tend) do state.tend[k] = type(t.tend) == "table" and tonumber(t.tend[k]) or 0 end
  for kind, own in pairs(ownIn(t)) do state.own[kind] = own end
  -- ein Würfel, der bisher nur auf einem leeren Tisch Figuren gesammelt hat, ist in einer Partie wie neu
  state.unused, state.demo = t.unused == true, t.demo == true
  state.fresh, restored = next(state.seen) == nil, not state.unused
  -- mitten in einem Zug gespeichert: die Figur schwebt noch, also zurück auf ihr Feld
  local air = type(t.air) == "table" and t.air or nil
  if air then
    Wait.time(function()
      local o = getObjectFromGUID(air.guid)
      if o == nil then return end
      o.use_gravity = not (air.soft or state.perched[air.guid])
      o.setPosition({ air.x, air.y, air.z })
    end, 1)
  end
  -- mitten in einer Animation gespeichert: festgehaltene Figuren loslassen
  if type(t.pins) == "table" and next(t.pins) or type(t.air2) == "table" and next(t.air2) then Wait.time(function() try(F.thaw, t.pins, t.air2) end, 1.2) end
end

--- Ein neuer Würfel übernimmt die Einstellungen des alten, der noch daliegt. Rückgabe: hat es geklappt?
local function inherit(old)
  local ok, t = pcall(function() return JSON.decode(old.call("onSave")) end)
  if not ok or type(t) ~= "table" then return false end
  for _, k in ipairs({ "effects", "random", "figures", "flat", "motion", "limbs", "idle", "bar", "helpers" }) do if type(t[k]) == "boolean" then state[k] = t[k] end end
  state.auto = t.flow == true
  if type(t.lang) == "string" and L[t.lang] then state.lang = t.lang end
  -- eigene Figuren, die nur der alte kennt, von Hand gebaute und überarbeitete
  local theirs = ownIn(t)
  for kind, own in pairs(theirs) do
    local mine = state.own[kind]
    own = F.modern(kind, own)
    if own and (not mine or own.data or (own.ed or 1) >= (mine.ed or 1)) then state.own[kind] = own end
  end
  for kind, look in pairs(type(t.looks) == "table" and t.looks or {}) do
    -- hat eine Art jetzt zum ersten Mal eine eigene Figur, gilt nicht mehr, was für die Figur des Spiels eingestellt war
    local stale = state.own[kind] and not theirs[kind] and not t.ready and type(look) == "table" and look.model ~= "standee"
    if type(look) == "table" and not stale and (look.model ~= "own" or state.own[kind]) then
      -- vor 0.6 zählte die Größe anders
      if not t.v then look.size = nil end
      state.looks[kind] = look
    end
  end
  -- wohin die Körper auf ihren Plättchen gerade schauen
  if type(t.face) == "table" then state.face = t.face end
  if type(t.tuned) == "table" then state.tuned = t.tuned end
  nameCube()
  drawPanel()
  return true
end

function onLoad(saved)
  state.fresh = true
  if saved and saved ~= "" then
    local ok, t = pcall(function() return JSON.decode(saved) end)
    if ok and type(t) == "table" then restore(t) end
  end
  nameCube()
  P.start()
  local new = not saved or saved == ""
  if new then
    state.unused = true
    say(tx("hello", { v = VERSION }), GOLD)
  end
  new = new or state.unused
  local function look()
    if rival then return end
    for _, o in ipairs(allObjects()) do
      local name = trim(o.getName())
      local twin = false
      for _, l in pairs(L) do if name == l.ai then twin = true end end
      if twin and o.getGUID() ~= self.getGUID() and not isContainer(o) then
        rival = o.getGUID()
        broadcastToAll(tx(new and inherit(o) and "inherited" or "second_cube"), RED)
        break
      end
    end
  end
  Wait.time(look, 0.5)
  Wait.time(look, 3)
  addHotkey(tx("hotkey"), function() begin() end)
  timers[1] = Wait.time(tick, 1, -1)
  timers[2] = Wait.time(function()
    try(F.watch)
    try(F.remind)
  end, 0.5, -1)
  if state.demo then
    -- Vorführung: der Würfel steht mit ein paar Figuren auf einem leeren Tisch
    local told, tries = false, 0
    timers[3] = Wait.time(function()
      local cast = try(F.show, 16)
      if cast and not told then
        tries = tries + 1
        if cast.n > 0 or tries > 8 then
          told = true
          say(tx(cast.n == 0 and "demo_off" or cast.groups > 1 and "demo_groups" or "demo_on", { n = cast.n }), cast.n > 0 and GREEN or RED)
        end
      end
    end, 1.5, -1)
  end
end
