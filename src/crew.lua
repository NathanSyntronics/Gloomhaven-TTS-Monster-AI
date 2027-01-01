-- ============================================================================
-- BESCHWÖRUNGEN UND BEGLEITER DER HELDEN ZIEHEN SELBST
-- ============================================================================
-- Eigener Schalter, ab Werk aus. Beschwörungen folgen denselben Regeln wie Monster, nur auf der Seite der Helden: Sie handeln direkt vor ihrem Helden,
-- in der Reihenfolge, in der sie aufgetaucht sind, und nie in der Runde, in der sie beschworen wurden. Modifikatorkarte und Schaden bleiben bei den
-- Spielern. Was eine Beschwörung kann, steht an ihrer Figur; nur Besonderheiten aus dem Kleingedruckten ihrer Karte kennt der Würfel selbst.
-- Begleiter eines Szenarios ziehen mit, wenn auf ihrer Karte nichts anderes steht als Laufen und Angreifen.
do -- eigener Block: Lua erlaubt nur 200 lokale Namen auf einmal

--- Aktion, die nur Beschwörungen haben. run(world, fig) führt sie aus; Rückgabe: true, wenn die Spieler danach etwas abwickeln müssen
local function own(run_) return { t = "own", run = run_ } end

--- Lebende Figuren direkt neben dieser: alle, gleich von welcher Seite
local function around(world, fig)
  local near, list = E.rangeFrom(world.board, fig.k), {}
  for _, f in ipairs(world.board.figs) do if f ~= fig and not f.dead and not f.thing and near[f.k] == 1 then list[#list + 1] = f end end
  return list
end

--- Ward für die nächste Figur der eigenen Seite, die noch keins hat, sie selbst zuerst. Bei gleicher Entfernung für die, die früher dran ist
local function ward(world, fig)
  local dist, list = E.rangeFrom(world.board, fig.k), {}
  for _, f in ipairs(alliesNear(world, fig, 4, true)) do if not f.cond.Ward and not f.thing then list[#list + 1] = f end end
  if #list == 0 then return false end
  table.sort(list, function(a, b)
    if dist[a.k] ~= dist[b.k] then return dist[a.k] < dist[b.k] end
    return (a.ini or 999) < (b.ini or 999)
  end)
  local done = spread({ list[1] }, { "Ward" })
  say("   Ward: " .. list[1].name .. done, GREEN)
  return done == ""
end

--- Wound für alle daneben und für sie selbst
local function saw(world, fig)
  local list = around(world, fig)
  list[#list + 1] = fig
  local done = spread(list, { "Wound" })
  say("   Wound: " .. listNames(list) .. done, GREEN)
  return done == ""
end

--- Schaden für alle daneben
local function burn(world, fig) return ACT.harm(around(world, fig), 2, fig.name) end

--- Die Verbündeten daneben dürfen sich bewegen
local function lead(world, fig)
  local list = alliesNear(world, fig, 1, false)
  if #list > 0 then say(tx("crew_step", { name = fig.name, list = listNames(list) }), GOLD) end
  return #list > 0
end

-- half = greift mit der Hälfte ihrer Trefferpunkte an (aufgerundet), crowd = mit der Zahl der Figuren neben ihr, tokens = +1 für jede Marke auf ihrer
-- Karte, all = trifft alle angrenzenden Gegner, area = Flächenmuster, flank = +n, wenn neben dem Ziel noch ein Verbündeter steht, hobble = dazu
-- Disarm, wenn das Ziel schon einen schlechten Zustand hat, far = nimmt den Gegner aufs Korn, der am weitesten von ihrem Helden weg ist, smooth =
-- Vergeltung trifft sie nicht, late = handelt mit Initiative 99, still = die Spieler bewegen sie, ends = was am Ende ihres Zugs geschieht
local WAYS = {
  ["Rat King"] = { half = true }, ["Soul Leeches"] = { crowd = true }, ["Bone Horde"] = { tokens = true }, ["Wind Totem"] = { all = true }, ["Arcing Generator"] = { all = true },
  ["Bombardier"] = { area = "tt_t" }, ["Rage Hornets"] = { flank = 2 }, ["Rust Vermin"] = { hobble = true }, ["Leaper"] = { far = true }, ["Flesh Fiend"] = { smooth = true },
  ["Snow Fox"] = { late = true }, ["Reinforcement"] = { still = true },
  ["Healing Sprite"] = { ends = { H(2, { r = 2 }) } }, ["Repair Drone"] = { ends = { H(1, { r = 3 }) } }, ["Shield Spider"] = { ends = { own(ward) } },
  ["Sword Propeller"] = { ends = { own(saw) } }, ["Angry Wasps"] = { ends = { own(burn) } }, ["Creeping Beetles"] = { ends = { own(lead) } },
  ["Shaggy Lure"] = { ends = { X("Ziehen 2 (ein Gegner in Reichweite 3)") } }, ["Defense Grid"] = { ends = { X("Falle (2 Schaden)") } },
}
-- Der Bär steht wie ein Held auf dem Tisch, seine Werte zeigt der Mod nicht an
local BEAR, BEARS = "Bear Companion", { move = 3, atk = 2 }
-- So nennt der Mod die Elemente, die eine Beschwörung mit ihrem Angriff erzeugt
local MADE = { ["Generate Fire"] = "Feuer", ["Generate Ice"] = "Eis", ["Generate Air"] = "Luft", ["Generate Earth"] = "Erde", ["Generate Light"] = "Licht", ["Generate Dark"] = "Dunkelheit",
  ["Generate Any"] = "ein beliebiges Element", ["Generate Light or Dark"] = "Licht oder Dunkelheit" }
local BAD = { "Poison", "Wound", "Muddle", "Immobilize", "Disarm", "Stun", "Bane", "Brittle", "Impair" }

local function nameOf(o) return trim((o.getName():gsub("%s*%d+$", ""))) end
local function wayOf(fig) return WAYS[plainName(fig)] or {} end

-- ---------------------------------------------------------------- Wer steht auf dem Plan, und seit wann?

--- Liegt diese Stelle auf dem Kartenteil oder dicht daneben?
local function over(tile, x, z)
  local shape = D.shapes[tileLetter(tile) or ""]
  local pos, rot = tile.getPosition(), tile.getRotation()
  if not shape then
    for _, f in ipairs(snapFields(tile)) do if (f[1] - x) ^ 2 + (f[2] - z) ^ 2 < 6 then return true end end
    return false
  end
  local a, dx, dz = math.rad(rot.y), x - pos.x, z - pos.z
  local u, v = dx * math.cos(a) - dz * math.sin(a), dx * math.sin(a) + dz * math.cos(a)
  if flipped(rot) then u = -u end
  if shape[1] == "p" then u, v = v, u end
  for n = 2, #shape do
    local row = shape[n]
    if math.abs(u - row[1] * HEX_C) < 1.7 * HEX_C then
      for i = 2, #row, 2 do
        local shift = row[1] % 2 / 2
        if v > (row[i] + shift - 1.6) * HEX_W and v < (row[i + 1] + shift + 1.6) * HEX_W then return true end
      end
    end
  end
  return false
end

local spots = {} -- GUID -> { x, z, on }: letzter bekannter Platz und ob er zum Plan gehört
--- Steht die Figur auf dem Plan? Was noch neben der Spielermatte wartet, zählt nicht
local function onMap(o)
  local p, guid = o.getPosition(), o.getGUID()
  if p.y < MIN_Y then return false end
  local s = spots[guid]
  if s and (s.x - p.x) ^ 2 + (s.z - p.z) ^ 2 < 0.01 and Time.time - s.at < 20 and Time.time >= s.at then return s.on end
  local tiles, on = getObjectsWithTag("Map"), false
  for _, t in ipairs(tiles) do if not on and not isContainer(t) and over(t, p.x, p.z) then on = true end end
  if #tiles == 0 then on = true end -- ein Tisch ohne erkennbare Kartenteile: nichts ausschließen
  spots[guid] = { x = p.x, z = p.z, on = on, at = Time.time }
  return on
end

--- Merkt sich, in welcher Reihenfolge die Beschwörungen auf dem Plan aufgetaucht sind und welche davon in dieser Runde. Wer vom Plan genommen wird,
--- fängt beim nächsten Mal von vorn an
function CREW.note()
  local newest, new = 0, {}
  for _, n in pairs(state.age) do if n > newest then newest = n end end
  for _, o in ipairs(getObjectsWithTag("Summon")) do
    local guid = o.getGUID()
    if not isContainer(o) and not o.spawning and o.held_by_color == nil and not o.isSmoothMoving() and not (carried ~= nil and carried == o) then
      local on = onMap(o)
      if on and not state.age[guid] then new[#new + 1] = guid elseif not on and state.age[guid] and not busy then state.age[guid], state.young[guid] = nil, nil end
    end
  end
  for _, guid in ipairs(new) do
    state.age[guid] = newest + 1
    -- was schon dastand, als der Würfel dazukam, ist nicht neu
    if not state.fresh and not restored then state.young[guid] = true end
  end
end

--- Neue Runde: Was in der letzten beschworen wurde, darf jetzt mitmachen
function CREW.round() state.round, state.young = state.round + 1, {} end

--- Zeile der Werte, die der Mod an der Figur zeigt, dazu die Elemente und was die Spieler auf der Karte verbessert haben
local function valuesOf(o, name)
  local s = readState(o)
  local v = statsOf(s)
  v.made = {}
  for _, e in ipairs(s.effects or {}) do if MADE[e.name] then v.made[#v.made + 1] = MADE[e.name] end end
  if name == BEAR then v.move, v.atk = BEARS.move, BEARS.atk end
  local more = state.tuned[name] or {}
  if tonumber(v.move) and v.move > 0 then v.move = v.move + (more.move or 0) end
  if tonumber(v.atk) and tonumber(v.atk) > 0 then v.atk = tonumber(v.atk) + (more.atk or 0) end
  if v.range > 0 then v.range = v.range + (more.range or 0) end
  return v, s
end

local TICKS = { "Wound", "Bane", "Regenerate" }
local acting = {} -- GUID -> { o, at, yes }: hat diese Beschwörung in ihrem Zug überhaupt etwas zu tun?
local function acts(o, name)
  local guid, way = o.getGUID(), WAYS[name] or {}
  if way.still then return false end
  local a = acting[guid]
  if a and a.o == o and Time.time - a.at < 4 and Time.time >= a.at then return a.yes end
  local v, s = valuesOf(o, name)
  local yes = way.ends ~= nil or way.crowd or way.half or (tonumber(v.move) or 0) > 0 or (tonumber(v.atk) or 0) > 0
  -- ein Banner tut nichts, aber seine Zustände laufen trotzdem ab
  local cond = activeIn(s)
  for _, list in ipairs({ TICKS, END_OF_TURN }) do for _, c in ipairs(list) do if cond[c] then yes = true end end end
  local hp = s.health and tonumber(s.health.value)
  if hp and hp <= 0 then yes = false end
  acting[guid] = { o = o, at = Time.time, yes = yes or false }
  return acting[guid].yes
end

--- Beschwörungen auf dem Plan, dazu der Bär: { o, name, owner, young = darf in dieser Runde noch nicht handeln }
local function present()
  local list = {}
  local function add(o, name, young)
    if not isContainer(o) and not o.spawning and onMap(o) then list[#list + 1] = { o = o, name = name, owner = D.ownerOf(name), young = young } end
  end
  -- hat noch kein Alter, wer gerade erst in der Hand eines Spielers auf den Plan kommt
  for _, o in ipairs(getObjectsWithTag("Summon")) do add(o, nameOf(o), state.young[o.getGUID()] == true or not state.age[o.getGUID()]) end
  for _, o in ipairs(getObjectsWithTag("Character")) do if nameOf(o) == BEAR then add(o, BEAR) end end
  return list
end

-- ---------------------------------------------------------------- Begleiter eines Szenarios

--- Eine Zahl oder Formel wie "3", "+0" oder "L+1" und was dahinter steht. Rückgabe: Wert, mit Vorzeichen?, Rest
local function amount(text, vars)
  local sign, first, rest = text:match("^([%+%-]?)%s*([%dLC][%dLC%s%+%-xX%*]*)(.*)$")
  if not first then return nil end
  first = first:gsub("%s+$", "")
  if first:find("[%+%-xX%*]$") then return nil end
  return (sign == "-" and -1 or 1) * evalStat(first, vars), sign ~= "", trim(rest)
end

--- Aktionen einer festen Karte, wenn darauf nichts anderes steht als Laufen und Angreifen; sonst nil, dann ziehen die Spieler
local function planOf(text, vars)
  local list, attack = {}, false
  for part in ((text or ""):gsub("^%s*%d+%s*:", "") .. ";"):gmatch("([^;\n]*)[;\n]") do
    local s = trim(part)
    if s ~= "" then
      local what, tail = s:match("^{e%.(%a+)}%s*(.*)$")
      local n, relative, rest = nil, nil, nil
      if what == "Move" or what == "Attack" then n, relative, rest = amount(tail, vars) end
      if not n then return nil end
      local o = { exact = not relative or nil }
      while rest ~= "" do
        local c, after = rest:match("^,?%s*{c%.(%a+)}%s*(.*)$")
        local e, m, later = rest:match("^,?%s*{e%.(%a+)}%s*(%d+)%s*(.*)$")
        if c and IS_CONDITION[c] and what == "Attack" then
          o.cond = o.cond or {}
          o.cond[#o.cond + 1], rest = c, after
        elseif e == "Range" and what == "Attack" then o.r, rest = tonumber(m), later
        elseif e == "Target" and what == "Attack" then o.t, rest = tonumber(m), later
        elseif e == "Pierce" and what == "Attack" then o.pierce, rest = tonumber(m), later
        else return nil end
      end
      if what == "Move" then list[#list + 1] = M(n, o) else list[#list + 1], attack = A(n, o), true end
    end
  end
  return attack and list or nil
end

local plans = {} -- Kartentext -> { Aktionen oder false, Stufe }
--- Begleiter, deren Karte der Würfel ausführen kann: { o, name, row = Name im Tracker, ini, plan }
local function guests()
  local list, level, players = {}, nil, 1
  for _, o in ipairs(getObjectsWithTag(FH.on() and "Terrain" or "Has Initiative")) do
    local name, text, ini = nameOf(o), nil, nil
    if not isContainer(o) and not hasTag(o, "Enemy") and not hasTag(o, "Character") and not hasTag(o, "Summon") and o.getPosition().y > MIN_Y and (not FH.on() or (FH.piece(o) or {}).type == "figure") then
      if FH.on() then
        local deck, card = FH.deckOf(name)
        text, ini = card and card.ability, card and tonumber(card.initiative)
        if deck == "Boss" and not card and D.fh.boss[name] then
          -- handelt nach der offenen Bosskarte
          local open = cardFor(name, openCards(), {}, nil)
          local n = open and open.text:match("[Ss]pecial%s*(%d)")
          if n then text, ini = name .. " special " .. n, open.ini end
        end
      else
        ini, text = o.getDescription():match("^%s*(%d+)%s*:%s*(.*)$")
        ini = tonumber(ini)
      end
    end
    if type(text) == "string" and ini then
      if not level then
        pcall(function() level = tonumber(Global.call("api_scenario_getScenarioLevel", {})) end)
        pcall(function() players = tonumber(Global.call("api_scenario_getCharacterCount", {})) or 1 end)
        level = level or 0
      end
      local id = text .. "/" .. level .. "/" .. players
      if plans[id] == nil then
        local n = tonumber(text:match(" special (%d)$"))
        plans[id] = (n and ACT.special(name, n) or planOf(text, { L = level, C = players })) or false
      end
      local hp = readHp(o)
      if plans[id] and ALLY.side(o) == "P" and hp and hp > 0 then list[#list + 1] = { o = o, name = name, row = not FH.on() and o.memo or name, ini = ini, plan = plans[id] } end
    end
  end
  return list
end

-- ---------------------------------------------------------------- Gruppen

local learned = { at = -99 } -- Initiative der Helden, wenn der Tracker leer ist
--- Gruppen der Beschwörungen zwischen die Monstergruppen einordnen: Helden sind vor Monstern mit derselben Initiative dran. rows = Zeilen des
--- Trackers, falls sie schon gelesen sind
function CREW.join(groups, rows)
  -- gerade erst geladen: noch ist nicht geklärt, ob die Notizen zu diesem Tisch gehören
  if not state.helpers or restored or resting() then return groups end
  CREW.note()
  local by, mine, names = {}, {}, {}
  rows = rows or trackerRows()
  local function group(key, who)
    if not by[key] then
      by[key] = { key = "crew/" .. key, crew = who, count = 0, text = "", card = "round" .. state.round }
      mine[#mine + 1] = by[key]
    end
    by[key].count = by[key].count + 1
    return by[key]
  end
  for _, c in ipairs(present()) do
    if not c.young and acts(c.o, c.name) then
      local late = (WAYS[c.name] or {}).late
      local g = group((c.owner or "?") .. (late and "/99" or ""), c.owner or "?")
      g.only, g.late, names[g.crew] = c.name, late, true
    end
  end
  for _, c in ipairs(guests()) do
    local g = group("guest/" .. c.name, c.name)
    g.only, g.guests, g.row, g.ini, g.plan = c.name, true, c.row, c.ini, c.plan
  end
  if #mine == 0 then return groups end
  if #rows == 0 and next(names) and (Time.time - learned.at > 2.5 or Time.time < learned.at) then
    local ok, _, value = pcall(turnOrder, names)
    learned = { at = Time.time, value = ok and value or {} }
  end
  for _, g in ipairs(mine) do
    if g.late then g.ini, g.at = 99, 900
    elseif #rows == 0 then g.ini, g.at = g.ini or not g.guests and learned.value and learned.value[g.crew] or nil, 0
    else
      for i, r in ipairs(rows) do
        if not g.at and not r.monster and (g.guests and r.name == g.row and r.ini == g.ini or not g.guests and r.name == g.crew) then
          g.at, g.marked = i, r.marked
          if not r.hidden then g.ini = r.ini end
        end
      end
    end
    g.at = g.at or 800
    g.kind = g.count == 1 and g.only or g.guests and g.crew or g.crew == "?" and tx("crew_some") or tx("crew_of", { name = g.crew })
    g.face = g.count == 1 and g.only ~= BEAR and g.only or g.crew
    g.done = state.done[g.key] == g.card
  end
  table.sort(mine, function(a, b)
    if (a.ini or 999) ~= (b.ini or 999) then return (a.ini or 999) < (b.ini or 999) end
    if a.at ~= b.at then return a.at < b.at end
    return a.key < b.key
  end)
  local all, n = {}, 1
  for _, g in ipairs(groups) do
    while mine[n] and (mine[n].ini or 999) <= (g.ini or 999) and not (mine[n].late and (g.ini or 999) <= 99) do all[#all + 1], n = mine[n], n + 1 end
    all[#all + 1] = g
  end
  for i = n, #mine do all[#all + 1] = mine[i] end
  return all
end

--- Wer ist gerade an der Reihe, bevor der Held (oder der Begleiter) dieser Zeile dran ist? current = nil: alle Zeilen sind fertig
function CREW.waiting(current, rows)
  if not state.helpers or current and current.monster then return nil end
  for _, g in ipairs(CREW.join({}, rows)) do
    if not g.done and not auto.tried[g.key .. "/" .. g.card] then
      if g.late then
        if not current then return g end
      elseif current and (g.guests and current.name == g.row and current.ini == g.ini or not g.guests and current.name == g.crew) then return g end
    end
  end
end

--- Gehört diese Zeile des Trackers zu einem Begleiter, der gerade selbst gezogen hat?
function CREW.rowOf(group, row) return group.guests and row.name == group.row and row.ini == group.ini or false end

--- Die Figuren einer solchen Gruppe in ihrer Reihenfolge: der Bär zuerst, dann, wer am längsten dabei ist. Rückgabe: Figuren und die noch zu jungen
function CREW.members(world, group)
  local list, young = {}, {}
  for _, part in ipairs(world.parts) do
    for _, f in ipairs(part.board.figs) do
      local name, mine = plainName(f), false
      if group.guests then mine = f.helper and not f.thing and f.team == "P" and name == group.crew
      elseif f.summon or f.name == BEAR then mine = (D.ownerOf(name) or "?") == group.crew and (wayOf(f).late or false) == (group.late or false) end
      if mine and not f.dead then
        if state.young[f.guid] then young[#young + 1] = f elseif group.guests or acts(f.obj, name) then list[#list + 1] = f end
      end
    end
  end
  table.sort(list, function(a, b)
    if (a.name == BEAR) ~= (b.name == BEAR) then return a.name == BEAR end
    local x, y = state.age[a.guid] or 0, state.age[b.guid] or 0
    if x ~= y then return x < y end
    if a.number ~= b.number then return a.number < b.number end
    return a.guid < b.guid
  end)
  return list, young
end

--- Eine solche Gruppe beginnt
function CREW.start(group)
  group.use, group.create, group.paid = {}, {}, true
  broadcastToAll((group.ini and string.format("%02d", group.ini) .. " " or "") .. tx("crew_turn", { name = group.kind }), GOLD)
  return { group = group, index = 0, queue = {} }
end

-- ---------------------------------------------------------------- Der Zug einer Beschwörung

--- Eine Figur für ihren Zug ausstatten: Werte, und was sie der Reihe nach tut (group.actions, falls es nicht schon feststeht)
function CREW.outfit(world, fig, group)
  local name, way = plainName(fig), wayOf(fig)
  fig.crew, fig.hunts, fig.way = group.crew, true, group.guests and {} or way
  local v = valuesOf(fig.obj, name)
  if way.half and not group.guests then v.atk = math.ceil((fig.hp or 0) / 2) end
  fig.stats = v
  if group.actions then return end
  if group.plan then
    group.actions = group.plan
    return
  end
  local list = {}
  if way.far then list[1] = { t = "focus", v = "owner", o = {} } end
  if (tonumber(v.move) or 0) > 0 then list[#list + 1] = M(0) end
  if way.crowd or (tonumber(v.atk) or 0) > 0 then
    list[#list + 1] = A(0, { all = way.all and 1 or nil, area = way.area, flank = way.flank })
    for _, el in ipairs(v.made) do list[#list + 1] = X("Nach einem Angriff: Erzeugt " .. el) end
  end
  for _, a in ipairs(way.ends or {}) do list[#list + 1] = a end
  group.actions = list
end

--- Der Held, zu dem sie gehört, falls er auf demselben Teil des Plans steht
local function leaderOf(world, fig)
  for _, f in ipairs(world.board.figs) do if f.name == fig.crew and hasTag(f.obj, "Character") and not f.dead then return f end end
end

--- Fokusregel "am weitesten von ihrem Helden entfernt": Entfernung eines Gegners zu ihm
function CREW.farFrom(world, fig, enemy)
  local leader = leaderOf(world, fig)
  return leader and E.rangeFrom(world.board, leader.k)[enemy.k] or nil
end

--- Beginn ihres Zugs: Ein Banner in der Nähe heilt sie
function CREW.begins(world, fig)
  for _, f in ipairs(alliesNear(world, fig, 3, false)) do
    if f.summon and plainName(f) == "Banner of Hope" and (fig.cond.Wound or fig.cond.Poison or (fig.hp or 0) < (fig.hpMax or 0)) then
      if state.effects then say(tx("heal_done", { name = f.name, who = fig.name, n = 1, result = healFigure(fig, 1), tie = "" }), GREEN)
      else broadcastToAll(tx("heal_say", { name = f.name, who = fig.name, n = 1, more = "" }), GREEN) end
    end
  end
end

--- Kein Gegner in Sicht: In Frosthaven darf ihr Held sie dann zu sich rufen. Gefragt wird einmal für alle. Rückgabe: der Held oder nil
function CREW.follows(world, fig, group)
  if not FH.on() or group.guests or not run then return nil end
  local leader = leaderOf(world, fig)
  if not leader or (E.rangeFrom(world.board, fig.k)[leader.k] or 0) <= 1 then return nil end
  if run.follow == nil then
    local n = ask(tx("ask_follow", { name = fig.name, hero = leader.name }), { tx("yes"), tx("no") })
    if not n then return nil end -- abgebrochen
    local now = run
    now.follow = n == 1
    record(function() now.follow = nil end)
  end
  return run.follow and leader or nil
end

--- Angriffswert ohne Zuschläge
function CREW.power(world, fig, value) return fig.way.crowd and #around(world, fig) or value end

--- Zuschläge von anderen Beschwörungen in der Nähe, für das i-te Ziel: Liste { n, name }
function CREW.plus(world, fig, i)
  local list, near = {}, E.rangeFrom(world.board, fig.k)
  for _, f in ipairs(world.board.figs) do
    if f ~= fig and f.summon and f.team == fig.team and not f.dead then
      local name, d = plainName(f), near[f.k] or 99
      if name == "Spirit Banner" and d == 1 then list[#list + 1] = { n = 2, name = f.name }
      elseif name == "Lightning Moths" and d == 1 and fig.summon then list[#list + 1] = { n = 1, name = f.name }
      elseif name == "Banner of Strength" and d <= 2 and i == 1 then list[#list + 1] = { n = 1, name = f.name } end
    end
  end
  return list
end

--- Zustände, die von ihrem Ziel abhängen, zu denen des Angriffs dazuschreiben
function CREW.adds(fig, targets, conditions, shown)
  if not fig.way.hobble then return end
  for _, t in ipairs(targets) do
    for _, c in ipairs(BAD) do
      if t.cond[c] then
        conditions[#conditions + 1], shown[#shown + 1] = "Disarm", "Disarm"
        return
      end
    end
  end
end

local hits = {} -- GUID eines Monsters, das eine Beschwörung gerade getroffen hat -> seit wann die Spieler den Schaden eintragen (false: noch nicht)
--- Was die Spieler nach ihrem Angriff wissen müssen
function CREW.tells(world, fig, targets)
  hits = {}
  for _, t in ipairs(targets) do hits[t.guid] = false end
  if fig.way.tokens then say(tx("crew_tokens"), GREY) end
  local hero = not fig.helper and D.ownerOf(plainName(fig)) or nil
  say(hero and tx("crew_deck", { name = hero }) or tx(fig.helper and (FH.on() and "crew_deck_allies" or "crew_deck_foes") or "crew_deck_any"), GREY)
  if fig.way.smooth then return end
  local near = E.rangeFrom(world.board, fig.k)
  for _, t in ipairs(targets) do
    local n, reach = 0, 1
    for _, e in ipairs(readState(t.obj).effects or {}) do if e.name == "Retaliate" then n, reach = n + (tonumber(e.value) or 0), math.max(reach, tonumber(e.range) or 1) end end
    n = n + (t.cond[MARK.retaliate] or 0) + ((state.icons[t.guid] or {})[MARK.retaliate] or 0)
    if n > 0 and (near[t.k] or 99) <= reach then say(tx("crew_back", { target = t.name, n = n, name = fig.name }), GOLD) end
  end
end

--- Tragen die Spieler gerade den Schaden ein, den eine Beschwörung angerichtet hat? Dann führt nicht auch noch der Held einen Schlag vor
function CREW.struck(guid)
  local at = hits[guid]
  if at == nil then return false end
  if at and Time.time - at > 2.5 then
    hits[guid] = nil
    return false
  end
  hits[guid] = Time.time
  return true
end

-- ---------------------------------------------------------------- Ziele, die zerstört werden sollen

--- Hat es die Seite der Helden auf dieses Teil abgesehen? In Frosthaven gelten Ziele mit Trefferpunkten als Figuren, in Gloomhaven sind es Hindernisse
function CREW.prey(fig) return state.helpers and fig.team == "N" and (fig.hp or 0) > 0 and not state.spared[fig.guid] end

--- Dasselbe für ein Hindernis mit Trefferpunkten: als Ziel eintragen, das Feld bleibt ein Hindernis. Die Marke dafür trägt im Mod jedes Hindernis,
--- es kommt also darauf an, ob es wirklich welche hat
function CREW.target(board, o, k, sheets)
  if not state.helpers or not hasTag(o, "Has Health") or (readHp(o) or 0) <= 0 then return end
  local fig = readFigure(o, sheets)
  fig.k, fig.still, fig.body, fig.thing, fig.due, fig.prey = k, true, fig.guid, true, 99, CREW.prey(fig)
  if fig.prey then board.figs[#board.figs + 1] = fig end
end

-- ---------------------------------------------------------------- Kontextmenü

local menus, later = {}, {} -- GUID -> Teil, das die Einträge schon hat; GUID -> erst dann wieder nachsehen, ob es welche braucht
--- Eine Verbesserung auf der Karte eintragen; gilt für alle dieses Namens
local function tune(o, what)
  if o == nil then return end
  local name = nameOf(o)
  local t = state.tuned[name] or {}
  if what then t[what] = (t[what] or 0) + 1 else t = {} end
  state.tuned[name], acting = next(t) and t or nil, {}
  local v = valuesOf(o, name)
  say(tx("tuned_now", { name = name, move = v.move, atk = v.atk, range = v.range > 0 and v.range or "–" }), GOLD)
end
local function spare(o)
  if o == nil then return end
  local guid = o.getGUID()
  state.spared[guid] = not state.spared[guid] and true or nil
  say(tx(state.spared[guid] and "prey_off" or "prey_on", { name = o.getName() ~= "" and o.getName() or "?" }), GOLD)
end

--- Regelmäßig nachsehen, wem die Einträge noch fehlen. Ohne den Schalter bekommt sie niemand
function CREW.menus()
  if not state.helpers or resting() then return end
  local function each(tag, fits, items)
    for _, o in ipairs(getObjectsWithTag(tag)) do
      local guid = o.getGUID()
      if menus[guid] ~= o and Time.time >= (later[guid] or 0) and not o.spawning and not isContainer(o) and o.getPosition().y > MIN_Y then
        if fits(o) then
          menus[guid] = o
          pcall(function() for _, i in ipairs(items) do o.addContextMenuItem(tx(i[1]), function() try(i[2], o, i[3]) end, i[3] ~= nil) end end)
        else later[guid] = Time.time + 12 end
      end
    end
  end
  each("Summon", function() return true end, { { "tune_move", tune, "move" }, { "tune_atk", tune, "atk" }, { "tune_range", tune, "range" }, { "tune_reset", tune } })
  each(FH.on() and "Terrain" or "Has Health", function(o)
    if FH.on() then
      local s = FH.piece(o)
      return s ~= nil and s.type == "objective" and (readHp(o) or 0) > 0
    end
    return terrainOf(o) == "obst" and (readHp(o) or 0) > 0
  end, { { "prey_menu", spare } })
end

-- ---------------------------------------------------------------- Schalter

--- Schalter: Beschwörungen und Begleiter der Helden ziehen selbst
function kiHelpers()
  state.helpers = not state.helpers
  acting = {}
  if state.helpers then
    -- Wer gerade am Zug ist, hat seine Beschwörungen in dieser Runde schon selbst gezogen
    local now = auto.who
    for _, g in ipairs(CREW.join({})) do if now and (g.crew == now or g.row == now) then state.done[g.key] = g.card end end
  elseif run and run.group.crew and not busy then
    run, actionLines = nil, {}
    showLines()
  end
  say(tx(state.helpers and "helpers_now_on" or "helpers_now_off"), GOLD)
  state.shown = nil
  refresh()
  drawPanel()
end

end
