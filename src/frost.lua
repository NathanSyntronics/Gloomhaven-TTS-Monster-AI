-- ============================================================================
-- FROSTHAVEN ENHANCED
-- ============================================================================
-- Dieser Mod ist mit Gloomhaven Enhanced verwandt: Figuren, Statuskarten und Initiative-Tracker arbeiten gleich. Kartenteile, Gelände, Monsterkarten,
-- Elemente und Vorräte sehen für ein Skript dagegen anders aus. Was dort anders ist, steht in diesem Teil; der übrige Würfel fragt nur FH.on().
do -- eigener Block: Lua erlaubt nur 200 lokale Namen auf einmal

local here, looked = false, nil
--- Liegt Frosthaven Enhanced auf dem Tisch? Matten für die Modifikatorkarten mit diesem Schlagwort gibt es nur dort
function FH.on()
  if not looked or Time.time - looked > 5 or Time.time < looked then
    looked = Time.time
    here = #getObjectsWithTag("Attack Modifier Mat") > 0
    TOP = here and 1.75 or 1.94
  end
  return here
end

local function decode(text)
  if type(text) ~= "string" or text == "" then return nil end
  local ok, t = pcall(function() return JSON.decode(text) end)
  return ok and type(t) == "table" and t or nil
end

-- ---------------------------------------------------------------- Notizen des Mods

local memory, taken = nil, -99
--- Was der Mod beim Speichern über die Partie notiert: { decks = Kartenstapel mit ihren Monstern, rooms = offene Räume, elements }.
--- fresh = jetzt nachsehen. Dabei schreibt der Mod auch den Zustand aller Geländeteile neu auf.
function FH.notes(fresh)
  if memory and not fresh and Time.time - taken < 2 and Time.time >= taken then return memory end
  local parts = {}
  pcall(function()
    -- "__ge_tts_save__", dann immer Länge, Name, Länge, Inhalt
    local text = Global.call("onSave")
    local at = text:sub(1, 15) == "__ge_tts_save__" and 16 or nil
    while at do
      local _, a, long = text:find("^(%d+) ", at)
      if not a then break end
      local b = a + tonumber(long)
      local _, c, size = text:find("^ (%d+) ", b + 1)
      if not c then break end
      parts[text:sub(a + 1, b)] = text:sub(c + 1, c + tonumber(size))
      at = c + tonumber(size) + 1
    end
  end)
  local scenario, rooms = decode(parts.Scenario), nil
  if scenario and type(scenario.openRooms) == "table" then
    rooms = {}
    for _, r in pairs(scenario.openRooms) do rooms[tostring(r)] = true end
  end
  memory, taken = { decks = decode(parts.monsterAbilityController), rooms = rooms, elements = (decode(parts["gloom.GameController"]) or {}).elements,
    scenario = scenario and type(scenario.scenarioId) == "string" and scenario.scenarioId or nil }, Time.time
  return memory
end

--- Aus welchem Stapel zieht diese Monsterart? Rückgabe: Name des Stapels, feste Karte { initiative, ability }; nil, wenn sie gar nicht handelt
function FH.deckOf(kind)
  local decks = FH.notes().decks
  if decks and next(decks) then
    for name, d in pairs(decks) do
      for _, user in pairs(type(d.users) == "table" and d.users or {}) do
        if user == kind then return name, d.type == "fixed" and type(d.ability) == "table" and d.ability or nil end
      end
    end
    return nil
  end
  return D.fh.deckOf[kind] or kind
end

-- ---------------------------------------------------------------- Figuren und Ziele des Szenarios

-- Begleiter und Ziele stellt der Mod wie Geländeteile auf: Sie haben kein eigenes Skript, ihre Trefferpunkte und Zustände führt er selbst. Lesen lassen
-- sie sich in dem Zustand, den er beim Speichern notiert (FH.notes(true)); ändert man den und lädt das Teil neu, übernimmt er ihn
local parsed = {} -- Kennung -> { Zustand als Text, gelesen }
local function stateOf(o)
  local guid, text = o.getGUID(), o.script_state or ""
  local p = parsed[guid]
  if not p or p[1] ~= text then
    p = { text, decode(text) or false }
    parsed[guid] = p
  end
  return p[2] or nil
end

--- Zustand einer Figur oder eines Ziels des Szenarios; nil = etwas anderes
function FH.piece(o)
  if not FH.on() or not hasTag(o, "Terrain") then return nil end
  local s = stateOf(o)
  return s and (s.type == "figure" or s.type == "objective") and s or nil
end

--- Buchstaben, mit denen das Szenario dieses Teil bezeichnet
function FH.letters(o)
  local s = FH.on() and hasTag(o, "Terrain") and stateOf(o) or nil
  return s and type(s.aid) == "table" and s.aid or {}
end

--- Derselbe Zustand in der Form, die auch Monster haben
function FH.likeMonster(s)
  local t, hp = { conditions = {} }, type(s.health) == "table" and s.health or {}
  if (tonumber(hp.maximum) or 0) > 0 then t.health = { value = tonumber(hp.value) or 0, max = tonumber(hp.maximum) } end
  for _, c in pairs(type(s.conditions) == "table" and s.conditions or {}) do
    if type(c) == "table" and type(c.name) == "string" then t.conditions[c.name] = { current = tonumber(c.value) or 1 } end
  end
  local stats = type(s.stats) == "table" and s.stats or {}
  t.movement, t.attack = { value = tonumber(stats.movement) or 0, type = stats.movementType }, type(stats.attack) == "table" and stats.attack or { value = tonumber(stats.attack) or 0 }
  return t
end

--- Trefferpunkte oder Zustände ändern: change verändert den Zustand (ein Zustand der Liste ist { name, value }). Rückgabe: das neu geladene Teil
function FH.edit(o, change)
  FH.notes(true)
  local s, guid = decode(o.script_state), o.getGUID()
  if not s then return o end
  s.conditions = type(s.conditions) == "table" and s.conditions or {}
  change(s)
  o.script_state = JSON.encode(s)
  local new = o.reload() or getObjectFromGUID(guid)
  if new ~= nil then F.relink(guid, new) end
  return new or o
end

--- Ist das eine Figur? In beiden Mods zählen auch die, die ein Szenario mitbringt
function FH.isFigure(o)
  if hasTag(o, "Enemy") or hasTag(o, "Character") or hasTag(o, "Summon") or hasTag(o, "Has Stats") then return true end
  local s = FH.piece(o)
  return s ~= nil and s.type == "figure"
end

--- Alle Figuren auf dem Tisch
function FH.figures()
  local list, known = {}, {}
  for _, tag in ipairs({ "Enemy", "Character", "Summon", FH.on() and "Terrain" or "Has Stats" }) do
    for _, o in ipairs(getObjectsWithTag(tag)) do
      local guid = o.getGUID()
      if not known[guid] and not isContainer(o) and FH.isFigure(o) then list[#list + 1], known[guid] = o, true end
    end
  end
  return list
end

--- Zustände in der Liste eines solchen Teils: name um n vermehren (n < 0: vermindern)
function FH.count(list, name, n)
  for i = #list, 1, -1 do
    if list[i].name == name then
      -- mehr als einmal gibt es dort keinen Zustand
      local left = n > 0 and 1 or (tonumber(list[i].value) or 1) + n
      if left > 0 then list[i].value = left else table.remove(list, i) end
      return
    end
  end
  if n > 0 then list[#list + 1] = { name = name, value = 1 } end
end

-- ---------------------------------------------------------------- Spielbrett

local KIND = { corridor = "conn", obstacle = "obst", ["difficult-terrain"] = "diff", ["hazardous-terrain"] = "hazard", ["icy-terrain"] = "ice", trap = "trap", door = "door",
  wall = "wall", treasure = "token", ["pressure-plate"] = "none", objective = "block", figure = "figure" }
--- Art eines Geländeteils; block = Ziel des Szenarios, es besetzt sein Feld, figure = Figur des Szenarios. nil = kein Geländeteil
function FH.terrain(o)
  if not hasTag(o, "Terrain") then return nil end
  if hasTag(o, "Start Area") then return "none" end
  if trim(o.getName()) == "Shadow" then return "shadow" end -- Schattenmarke eines Helden
  local s = stateOf(o)
  -- von Hand aus der Schachtel genommen: Der Mod hält das Teil dann für einen Durchgang, bis jemand seine Art einstellt
  if (not s or not s.type or s.type == "corridor") and o.getName():find("Trap$") then return "trap" end
  return s and KIND[s.type] or "none", o.getName():find("Water") ~= nil
end

--- Eine Tür ist zu, solange einer der Räume, die sie verbindet, noch nicht aufgedeckt ist
function FH.closed(o)
  local s, open = decode(o.script_state) or {}, FH.notes().rooms
  local list = type(s.action) == "table" and (s.action.type and { s.action } or s.action) or {}
  for _, a in pairs(list) do
    if type(a) == "table" and a.type == "door" then
      if open and type(a.rooms) == "table" then
        for _, r in pairs(a.rooms) do if not open[tostring(r)] then return true end end
        return false
      end
      return not (type(a.state) == "table" and a.state.done == true)
    end
  end
  return false
end

--- Felder eines Geländeteils: klein = 1, groß = 2, riesig = 3 (ein Dreieck). Gedreht wird im Uhrzeigersinn um das erste Feld
function FH.footprint(lat, o)
  local p, shape = o.getPosition(), (decode(o.memo) or {}).shape
  local list = { { 0, 0 } }
  if shape == "large" or shape == "huge" then list[2] = { -1, 0 } end
  if shape == "huge" then list[3] = { 0, -1 } end
  local q0, r0 = worldToHex(lat, p.x, p.z)
  for i, h in ipairs(list) do
    local q, r = h[1], h[2]
    for _ = 1, math.floor(o.getRotation().y / 60 + 0.5) % 6 do q, r = q + r, -q end
    list[i] = { q0 + q, r0 + r }
  end
  return list
end

-- ---------------------------------------------------------------- Karten

--- Ablagen der Monsterkarten: { x, z, deck }. Auf dem zweiten Einrastpunkt jeder Matte liegt die offene Karte
function FH.spots()
  local list = {}
  for _, mat in ipairs(getObjectsWithTag("Monster Ability Mat")) do
    pcall(function()
      local p = mat.positionToWorld(mat.getSnapPoints()[2].position)
      list[#list + 1] = { x = p.x, z = p.z, deck = mat.memo or "" }
    end)
  end
  return list
end

--- Prüfsumme eines Kartentexts. Daran erkennt der Würfel die Karte, denn manche haben dieselbe Initiative
function FH.sum(text)
  local n = 0
  for c in text:lower():gmatch("[a-z0-9%+%-]") do n = (n * 31 + string.byte(c)) % 1000003 end
  return n
end

-- ---------------------------------------------------------------- Elemente

--- Stärke eines Elements (0 bis 2) oder nil
function FH.element(name)
  local ok, t = pcall(function() return Global.call("api_scenario_getElements", {}) end)
  if not ok or type(t) ~= "table" then t = FH.notes(true).elements or {} end
  return tonumber(t[name])
end
function FH.setElement(name, value) pcall(function() Global.call("api_scenario_setElement", { name, value }) end) end

-- ---------------------------------------------------------------- Spieler und Vorräte

local SEATS = { "Red", "Orange", "Blue", "Green", "Teal" }
local function ownerOf(o)
  for _, t in ipairs(o.getTags and o.getTags() or {}) do
    local n = t:match("^Owner (%d+)$")
    if n then return tonumber(n) end
  end
end
local function seatOf(class)
  for _, o in ipairs(getObjectsWithTag("Character")) do if trim(o.getName()) == class then return ownerOf(o) end end
end
local function matOf(seat)
  for _, o in ipairs(getObjectsWithTag("Player Mat")) do if seat and ownerOf(o) == seat then return o end end
end

--- Klasse, der eine Spielermatte gehört
function FH.classAt(mat)
  local seat = ownerOf(mat)
  for _, o in ipairs(getObjectsWithTag("Character")) do if seat and ownerOf(o) == seat then return trim(o.getName()) end end
end

--- Sitzplatzfarbe einer Klasse
function FH.colorOf(class)
  local seat = seatOf(class)
  if seat and SEATS[seat] then return SEATS[seat], class end
end

--- Platz des Nachziehstapels der Modifikatorkarten. class = nil: der Stapel der Monster, side = "Ally": der ihrer Verbündeten
function FH.deckSpot(class, side)
  if class then
    local mat = matOf(seatOf(class))
    return mat and mat.positionToWorld({ -0.353, 0.1, -0.699 }) or nil
  end
  for _, mat in ipairs(getObjectsWithTag("Attack Modifier Mat")) do
    if mat.memo == (side or "Monster") then return mat.positionToWorld(mat.getSnapPoints()[1].position) end
  end
end

--- Eine Bless- oder Curse-Karte aus dem Vorrat in das Deck der Verbündeten mischen. Der Mod hat dafür nur die beiden Symbole auf der Matte; das hier ist
--- genau das, was sie tun
function FH.mix(bag, spot)
  local pile = pileAt(spot)
  local card = bag.takeObject({ smooth = false })
  if pile == nil then
    card.setPosition({ spot.x, spot.y + 0.3, spot.z })
    card.setRotation({ 0, 180, 180 })
    return
  end
  local deck = pile.putObject(card) or pile
  deck.shuffle()
end

--- Initiative der ausgespielten Karten, falls der Tracker leer ist (nach dem Laden): links auf der Matte liegt die führende Karte
function FH.played(names)
  local rank, value, cards = {}, {}, {}
  for _, o in ipairs(allObjects()) do if objType(o) == "Card" and not o.is_face_down and hasTag(o, "Ability Card") then cards[#cards + 1] = o end end
  for name in pairs(names) do
    local mat, found = matOf(seatOf(name)), {}
    for i, x in ipairs(mat and { 0.221, 0.03 } or {}) do
      local p = mat.positionToWorld({ x, 0.1, -0.758 })
      for _, o in ipairs(cards) do
        local q = o.getPosition()
        if (p.x - q.x) ^ 2 + (p.z - q.z) ^ 2 < 1 then found[i] = tonumber(o.getName():match("%((%d+)%)%s*$")) end
      end
    end
    if found[1] then rank[name], value[name] = found[1] + (found[2] or 99) / 1000, found[1] end
  end
  return rank, value
end

--- Schaden durch Fallen ("trap") oder gefährliches Gelände ("terrain") auf dieser Szenariostufe
function FH.damage(kind)
  local ok, t = pcall(function() return Global.call("api_scenario_getScenarioLevelSettings", {}) end)
  return ok and type(t) == "table" and tonumber(t[kind]) or nil
end

local function close(c, r, g, b) return math.abs(c.r - r) < 0.08 and math.abs(c.g - g) < 0.08 and math.abs(c.b - b) < 0.08 end
local ranks, asked = {}, -99 -- Art und Werte -> Elite?
--- Farben der Plättchen in diesem Mod: Elite ist dunkler gelb, Bosse sind heller rot; benannte Monster (violett) handeln vor der Elite
function FH.elite(c, o, s)
  if close(c, 1, 0.69, 0) or close(c, 1, 1, 0) then return true end
  -- Verbündete sind immer blau, benannte Monster immer violett. Ob sie Elite sind, verraten nur ihre Werte
  if not o or not (close(c, 0.09, 0.47, 1) or close(c, 0.23, 0.06, 0.34)) then return false end
  if Time.time - asked > 5 or Time.time < asked then ranks, asked = {}, Time.time end
  local max, attack, move = (s.health or {}).max, (s.attack or {}).value, (s.movement or {}).value
  local id = o.memo .. "/" .. tostring(max) .. "/" .. tostring(attack) .. "/" .. tostring(move)
  if ranks[id] == nil then
    local function alike(rank)
      local n = 0
      pcall(function()
        local t = Global.call("getCurrentStats", { o.memo, rank }).stats
        local function plain(v) return tonumber(type(v) == "table" and v.value or v) end
        if plain(t.health) == max then n = n + 2 end
        if plain(t.attack) == attack then n = n + 1 end
        if plain(t.movement) == move then n = n + 1 end
      end)
      return n
    end
    ranks[id] = alike("elite") > alike("normal")
  end
  return ranks[id]
end

--- Formwechsel eines Ice Wraith: Elite wird normal und umgekehrt, die Trefferpunkte bleiben, soweit die neue Form so viele haben kann. Das macht der
--- Mod genauso, wenn man eine Figur von Hand umstellt. Rückgabe: Funktion, die alles zurücknimmt
function FH.switch(o)
  local s, hp = readState(o), o.call("getHp")
  local elite = FH.elite(o.getColorTint(), o, s)
  local function turn(to)
    o.call("setTyp", { difficulty = to and "elite" or "normal", team = s.team })
    ranks = {}
  end
  turn(not elite)
  local new = o.call("getHp")
  if type(hp) == "table" and type(new) == "table" and hp.value < new.max then o.call("setHp", { value = hp.value, max = new.max }) end
  return function()
    if o == nil then return end
    turn(elite)
    if type(hp) == "table" then o.call("setHp", { value = hp.value, max = hp.max }) end
  end
end

function FH.first(c) return close(c, 0.94, 0, 0) or close(c, 0.88, 0.05, 0.04) or close(c, 0.23, 0.06, 0.34) end
local allied = {} -- Kennung -> { Farbe, Verbündeter? }
function FH.ally(o)
  local c, guid = o.getColorTint(), o.getGUID()
  local known, tint = allied[guid], math.floor(c.r * 100) .. "/" .. math.floor(c.g * 100) .. "/" .. math.floor(c.b * 100)
  if not known or known[1] ~= tint then
    known = { tint, close(c, 0.09, 0.47, 1) or hasTag(o, "Enemy") and readState(o).team == "Ally" }
    allied[guid] = known
  end
  return known[2]
end

end
