-- ============================================================================
-- FALLEN, GEFÄHRLICHES GELÄNDE UND BEUTE
-- ============================================================================
-- Betritt ein Monster ein solches Feld, wirkt es zuerst. Erst danach geht der Zug weiter, falls das Monster dann noch kann.
-- Manche Karten lassen ein Monster selbst eine Falle legen, in Frosthaven auch ein Hindernis oder Wasser.
do -- eigener Block: Lua erlaubt nur 200 lokale Namen auf einmal

-- In dieser Reihenfolge wirkt eine Falle: erst Schaden, dann Heilung, danach die Zustände. So nimmt eine Heilung nichts weg, was dieselbe Falle bringt
local FIRST = { Damage = 1, Heal = 2 }

--- Wirkung einer Falle, wie der Mod sie auf ihr vermerkt: Liste aus { name, n }, der Schaden zuerst. Leer: die Falle verrät nichts
local function effectsOf(o)
  local list = {}
  for k, v in pairs(readState(o).conditions or {}) do
    local name, n = k, 0
    if type(v) == "table" then
      -- Gloomhaven Enhanced: Name -> { current, max }, Frosthaven Enhanced: Liste aus { name, value }
      if type(v.name) == "string" then name, n = v.name, tonumber(v.value) or 0 else n = tonumber(v.current) or 0 end
    elseif v == true then n = 1 end
    if n > 0 and type(name) == "string" and not name:find("^Tracker") then list[#list + 1] = { name = name, n = n } end
  end
  table.sort(list, function(a, b)
    local x, y = FIRST[a.name] or 9, FIRST[b.name] or 9
    if x ~= y then return x < y end
    return a.name < b.name
  end)
  return list
end

--- Schaden durch gefährliches Gelände auf dieser Szenariostufe: in Gloomhaven die Hälfte einer Falle
local function hazard()
  if FH.on() then return FH.damage("terrain") end
  local n = FH.damage("trap")
  return n and math.floor(n / 2) or nil
end

--- Steht hier jemand? Dann erst anheben, bevor unter ihm wieder etwas entsteht
local function lift(p)
  for _, f in ipairs(FH.figures()) do
    local q = f.getPosition()
    if f.held_by_color == nil and math.abs(q.y - p.posY) < 1 and (q.x - p.posX) ^ 2 + (q.z - p.posZ) ^ 2 < 0.75 ^ 2 then
      f.setPosition({ q.x, q.y + 0.2, q.z })
      F.shifted(f)
    end
  end
end

--- Eine ausgelöste Falle oder Beute kommt vom Plan, "Rückgängig" legt sie wieder hin. Die Figur stand darauf und sinkt um ihre Dicke ab
local function remove(o, stands)
  local p = stands.getPosition()
  local before = groundAt(stands, p.x, p.z, p.y)
  local data = o.getData()
  local ok, text = pcall(function() return o.call("onSave") end)
  if ok and type(text) == "string" and text ~= "" then data.LuaScriptState = text end
  destroyObject(o)
  journal[#journal + 1] = { own = true, undo = function()
    if data.Transform then lift(data.Transform) end
    local new = spawnObjectData({ data = data })
    local limit = Time.time + 2
    pause()
    while new ~= nil and new.spawning and Time.time < limit do pause() end
  end }
  pause()
  pause()
  local after = stands ~= nil and groundAt(stands, p.x, p.z, p.y)
  if before and after and before - after > 0.01 then
    local q = stands.getPosition()
    if q.y > p.y - (before - after) / 2 then stands.setPosition({ q.x, p.y - (before - after), q.z }) end
  end
end

--- Gefährliche Felder auf einem Weg: Wer geht, spürt jedes, wer springt nur das letzte, wer fliegt keines. Eine Karte kann Fallen für alle gefährlich machen
function TRAP.on(board, path, i, mode)
  local h = board.hex[path[i]]
  if h and h.trap and E.snares then return true end
  return h ~= nil and (h.trap or h.hazard) and (mode == "walk" or mode == "jump" and i == #path) or false
end

local put = nil
--- Eine ausgelöste Falle entsteht auf dem nächsten leeren Feld noch einmal, mit halbem Schaden. Rückgabe: true, wenn die Spieler sie hinlegen müssen
local function again(world, k, kind, effects, card)
  local want = {}
  for _, e in ipairs(effects) do want[e.name] = e.name == "Damage" and math.floor(e.n / 2) or e.n end
  if (want.Damage or 0) < 1 then return false end
  local free = E.emptyAround(world.board, k)
  if #free == 0 then return false end
  local what = tx("lay_trap", { list = TRAP.listOf(want) })
  local options, fields = onHexes(world.lat, free)
  local pick = decide(free, tx("ask_lay", { name = card, what = what }), options, fields)
  if not pick then return false end -- abgebrochen
  local spot = free[pick]
  actionLines[#actionLines + 1] = hexOutline(world.lat, spot, GREEN, 0.75, 0.1, solids())
  showLines()
  local new = put(world, spot, "trap", kind, want)
  local h = world.board.hex[spot]
  h.trap, h.pieces = true, new and { new } or nil
  if new then say(tx("laid", { name = card, what = what, tie = "" }), GREEN) else say(tx("lay_hand", { what = what }), GOLD) end
  return not new
end

--- Das Monster hat gerade diese Felder betreten. Rückgabe: true, wenn die Spieler die Wirkung erst eintragen müssen
function TRAP.spring(world, fig, list)
  local wait, board = false, world.board
  for _, k in ipairs(list) do
    local h = board.hex[k]
    if h.hazard and not fig.dead then
      local n = hazard()
      local spared = n ~= 0 and fig.team == "M" and LAID.has(board.figs, "spare", true)
      if spared then say(tx("hazard_spared", { name = fig.name, card = spared }), GOLD)
      elseif n and state.effects then
        if n > 0 then ACT.harm({ fig }, n, tx("hazard_why")) end
        if cancelled then return false end
      else
        broadcastToAll(tx("hazard_hand", { name = fig.name, list = n and tx("damage_n", { n = n }) or "?" }), GOLD)
        wait = true
      end
    end
    if h.trap and not fig.dead then
      local pieces, any = h.pieces or {}, false
      for _, o in ipairs(pieces) do
        if o ~= nil and not fig.dead then
          local effects, names, odd = effectsOf(o), {}, false
          local bare = #effects == 0
          if bare then
            -- von den Spielern gebaut, niemand hat eine Wirkung eingetragen: dann gilt der Fallenschaden der Szenariostufe
            local n = FH.damage("trap")
            if n and n > 0 then effects = { { name = "Damage", n = n } } end
          end
          for i, e in ipairs(effects) do
            names[i] = e.name == "Damage" and tx("damage_n", { n = e.n }) or e.name == "Heal" and tx("heal_n", { n = e.n }) or e.name .. (e.n > 1 and " x" .. e.n or "")
            if not FIRST[e.name] and not IS_CONDITION[e.name] then odd = true end
          end
          any = any or #effects > 0
          if #effects > 0 and state.effects and not odd then
            broadcastToAll(tx(bare and "trap_level" or "trap_on", { name = fig.name, list = table.concat(names, ", ") }), GOLD)
            local kind = trim(o.getName())
            h.trap, h.pieces = nil, nil
            remove(o, fig.obj)
            for _, e in ipairs(effects) do
              if fig.dead then break end
              if e.name == "Damage" then
                ACT.harm({ fig }, e.n, tx("trap_why"))
                if cancelled then return false end
              elseif e.name == "Heal" then say("   " .. tx("trap_heal", { name = fig.name, result = healFigure(fig, e.n) }), GREEN)
              else
                local done = spread({ fig }, { e.name }, e.n)
                if done ~= "" then say("   " .. e.name .. done, GREY) end
              end
            end
            -- wer in der Falle gestorben ist, macht sein Feld frei
            if fig.dead and board.occ[fig.k] == fig then board.occ[fig.k] = nil end
            local card = effects[1].name == "Damage" and effects[1].n >= 2 and LAID.has(board.figs, "again")
            if card and again(world, k, kind, effects, card) then wait = true end
          elseif #effects > 0 then
            broadcastToAll(tx("trap_hand", { name = fig.name, list = table.concat(names, ", ") }), GOLD)
            wait = true
          end
        end
      end
      if not any and not fig.dead then
        broadcastToAll(tx("trap_unknown", { name = fig.name }), GOLD)
        wait = true
      end
      if h.pieces == pieces or #pieces == 0 then h.trap, h.pieces = nil, nil end
    end
  end
  return wait
end

-- ---------------------------------------------------------------- Wirkung einer gebauten Falle

-- Eine Wirkung vermerkt der Mod nur auf Fallen, die er beim Szenarioaufbau legt. Für Fallen aus dem Vorrat bietet der Würfel sie im Kontextmenü der
-- Falle an. Er trägt sie dort ein, wo sie auch bei den anderen steht, deshalb zeigt die Falle danach dieselben Bilder. Fallen, die heilen, gibt es nur
-- in Frosthaven.
local CHOICES, LATER = { "Poison", "Wound", "Immobilize", "Disarm", "Stun", "Muddle" }, { "Brittle", "Bane", "Impair", "Regenerate" }
local menus, edits = {}, {} -- Kennung -> Teil, das schon angesehen ist (Fallen haben seitdem das Menü); Kennung -> { o, want, at }: noch nicht eingetragen

local function listOf(want)
  local names = {}
  if (want.Damage or 0) > 0 then names[1] = tx("damage_n", { n = want.Damage }) end
  if (want.Heal or 0) > 0 then names[#names + 1] = tx("heal_n", { n = want.Heal }) end
  for _, list in ipairs({ CHOICES, LATER }) do for _, c in ipairs(list) do if want[c] then names[#names + 1] = c end end end
  return table.concat(names, ", ")
end

TRAP.listOf = listOf

--- Wirkung auf der Falle eintragen. want = Name -> Anzahl
local function write(o, want)
  if not FH.on() then
    o.call("clearConditions")
    for name, n in pairs(want) do for _ = 1, n do o.call("addCondition", name) end end
    return
  end
  -- Frosthaven Enhanced liest sie beim Erscheinen aus dem Zustand der Falle. Erst alles aufschreiben lassen, was der Mod über sie weiß
  FH.notes(true)
  local ok, s = pcall(function() return JSON.decode(o.script_state) end)
  if not ok or type(s) ~= "table" then s = {} end
  s.type, s.conditions = "trap", {}
  if (want.Damage or 0) > 0 then s.conditions[1] = { name = "Damage", value = want.Damage } end
  for name, n in pairs(want) do if name ~= "Damage" then s.conditions[#s.conditions + 1] = { name = name, value = n } end end
  o.script_state = JSON.encode(s)
  o.reload()
end

--- Ein Eintrag des Kontextmenüs. Mehrere Klicks hintereinander gehören zusammen
local function choose(o, what)
  if o == nil then return end
  local guid = o.getGUID()
  local e = edits[guid]
  if not e or e.o ~= o then
    if FH.on() then FH.notes(true) end
    e = { o = o, want = {} }
    for _, x in ipairs(effectsOf(o)) do e.want[x.name] = x.n end
    edits[guid] = e
  end
  local want = e.want
  if what == "+" or what == "-" then
    local n = (want.Damage or 0) + (what == "+" and 1 or -1)
    want.Damage = n > 0 and math.min(n, 20) or nil
  elseif what == "Heal+" or what == "Heal-" then
    local n = (want.Heal or 0) + (what == "Heal+" and 1 or -1)
    want.Heal = n > 0 and math.min(n, 20) or nil
  elseif what == "=" then want.Damage = tonumber(FH.damage("trap")) or want.Damage
  elseif what == "" then for name in pairs(want) do want[name] = nil end
  else want[what] = not want[what] and 1 or nil end
  e.at = Time.time
  local list = listOf(want)
  if list ~= "" then say(tx("trap_now", { list = list }), GOLD) else say(tx("trap_plain", { n = FH.damage("trap") or "?" }), GOLD) end
  Wait.time(function()
    if edits[guid] ~= e or Time.time - e.at < 0.6 then return end
    edits[guid] = nil
    if o ~= nil and not pcall(write, o, want) then say(tx("trap_stuck"), RED) end
  end, 0.7)
end

--- Regelmäßig nachsehen: Welche Falle auf dem Tisch hat das Menü noch nicht?
function TRAP.menus()
  if resting() then return end
  for _, tag in ipairs({ "Trap", "Signal Loading", "Terrain" }) do
    for _, o in ipairs(getObjectsWithTag(tag)) do
      local guid = o.getGUID()
      local new = menus[guid] ~= o and not o.spawning and not isContainer(o) and o.getPosition().y > MIN_Y
      if new then menus[guid] = o end
      if new and terrainOf(o) == "trap" then
        pcall(function()
          local function item(label, what) o.addContextMenuItem(label, function() try(choose, o, what) end, true) end
          item(tx("trap_more"), "+")
          item(tx("trap_less"), "-")
          item(tx("trap_same"), "=")
          if FH.on() then
            item(tx("trap_cure"), "Heal+")
            item(tx("trap_ail"), "Heal-")
          end
          for _, c in ipairs(CHOICES) do item(tx("trap_with", { what = c }), c) end
          if FH.on() then for _, c in ipairs(LATER) do item(tx("trap_with", { what = c }), c) end end
          item(tx("trap_reset"), "")
        end)
      end
    end
  end
end

-- ---------------------------------------------------------------- Monster legen Fallen, Hindernisse und Wasser

-- Was die Karten nennen: Muster, Art des Teils und seine Namen in Gloomhaven Enhanced und Frosthaven Enhanced
local PIECES = {
  { "^Falle %((.-)%)", "trap", "Bear Trap", "Bear Trap" },
  { "^Hindernis %(1 Feld%)", "obstacle", nil, "Ice Pillar" },
  { "^Wasser %(1 Feld%)", "difficult-terrain", nil, "Water" },
}
-- Eine Falle sieht aus, wie sie wirkt; und ein Feuerdämon legt kein Fangeisen aus
local GAS, SPIKES = { "Poison Gas", "Poison Trap" }, { "Spike Trap", "Spike Pit Trap" }
local THORNY = { ["Flame Demon"] = true }
local TRAP_TYPE = 7 -- so heißen Fallen in der Schnittstelle von Gloomhaven Enhanced
local TILE = 0.113  -- so dick ist dort das Plättchen unter einer Falle, gemessen wird an seiner Oberseite

--- "3 Schaden, Poison" -> { Damage = 3, Poison = 1 }, nil: Der Text nennt eine Wirkung, die der Würfel nicht kennt
local function wanted(text)
  local want = {}
  for part in (text:gsub(" %+ ", ", ") .. ", "):gmatch("(.-), ") do
    local n = tonumber(part:match("^(%d+) Schaden$"))
    if n then want.Damage = n elseif IS_CONDITION[part] then want[part] = 1 else return nil end
  end
  return want
end

--- Ein Teil aus der Schachtel "Overlays" von Frosthaven Enhanced, so wie der Mod selbst es aufstellt: flach oder plastisch, je nach Einstellung
local function fromBox(kind, name, p, want)
  local box, data = getObjectFromGUID("map.overlays"), nil
  for _, d in ipairs(box and box.getData().ContainedObjects or {}) do if d.Nickname == name then data = d end end
  if not data then return end
  local solid = data.States and (data.States[2] or data.States["2"])
  local ok, use = pcall(function() return Global.call("api_options_getValue", { "setup.use3D" }) end)
  local state = { type = kind, conditions = {} }
  if want.Damage then state.conditions[1] = { name = "Damage", value = want.Damage } end
  for c, n in pairs(want) do if c ~= "Damage" then state.conditions[#state.conditions + 1] = { name = c, value = n } end end
  local text = JSON.encode(state)
  -- die Marke "Scenario Piece" tragen alle Teile eines Szenarios: Räumt der Mod es ab, verschwindet auch dieses
  for _, d in ipairs({ data, solid }) do
    d.LuaScriptState, d.Tags = text, d.Tags or {}
    d.Tags[#d.Tags + 1] = "Scenario Piece"
  end
  if solid and ok and type(use) == "table" and use.other then
    data.States = nil
    solid.States = { [1] = data }
    data = solid
  end
  data.Locked = true
  spawnObjectData({ data = data, position = p, rotation = { 0, 180, 0 } })
end

--- Warten, bis das neue Teil auf dem Feld liegt und seine Wirkung trägt. old = Teile, die es schon vorher gab
local function lying(name, p, old, want)
  local limit, since = Time.time + 12, nil
  while Time.time < limit do
    for _, tag in ipairs({ "Trap", "Signal Loading", "Terrain" }) do
      for _, o in ipairs(getObjectsWithTag(tag)) do
        if not old[o.getGUID()] and trim(o.getName()) == name and not o.spawning and not isContainer(o) then
          local q = o.getPosition()
          if (q.x - p[1]) ^ 2 + (q.z - p[3]) ^ 2 < 0.25 then
            since = since or Time.time
            local open = 0
            for c, n in pairs(want) do open = open + n end
            for _, e in ipairs(effectsOf(o)) do open = open - (want[e.name] and math.min(e.n, want[e.name]) or 0) end
            if open <= 0 then return o end
            -- der Mod hat die Wirkung nicht eingetragen: selbst nachholen
            if Time.time - since > 4 then
              pcall(write, o, want)
              pause()
              return o
            end
          end
        end
      end
    end
    pause()
  end
end

--- Ein Teil hinlegen. Rückgabe: Objekt oder nil, wenn der Mod es nicht hergibt
function put(world, k, kind, name, want)
  if not name then return nil end
  local x, z = hexToWorld(world.lat, E.unkey(k))
  local base, thick = world.lat.y or TOP, FH.on() and 0 or TILE
  local p, old = { x, (groundAt(self, x, z, base) or base - thick) + thick, z }, {}
  for _, tag in ipairs({ "Trap", "Signal Loading", "Terrain" }) do for _, o in ipairs(getObjectsWithTag(tag)) do old[o.getGUID()] = true end end
  local ok = pcall(function()
    if FH.on() then return fromBox(kind, name, p, want) end
    local list = {}
    for c in pairs(want) do if c ~= "Damage" then list[#list + 1] = c end end
    Global.call("api_component_spawnElement", { { element = { type = TRAP_TYPE, name = name, damage = want.Damage, conditions = list },
      placement = { position = { x = p[1], y = p[2], z = p[3] }, rotation = { x = 0, y = world.lat.flat and 0 or 30, z = 0 } } } })
  end)
  local new = ok and lying(name, p, old, want) or nil
  if not new then return nil end
  local guid = new.getGUID()
  journal[#journal + 1] = { own = true, undo = function()
    local o = getObjectFromGUID(guid)
    if o ~= nil then destroyObject(o) end
    pause()
  end }
  return new
end

--- Ein Geländeteil ohne eigene Wirkung auf ein Feld legen. Rückgabe: Objekt oder nil
function TRAP.tile(world, k, kind, name)
  local f = world.board.occ[k]
  if f and f.obj ~= nil then
    -- wer dort steht, macht einen Augenblick Platz nach oben
    local p = f.obj.getPosition()
    lift({ posX = p.x, posY = p.y, posZ = p.z })
  end
  return put(world, k, kind, name, {})
end

--- Eine Karte lässt das Monster etwas hinlegen, möglichst nah an einem Gegner. Rückgabe: Feld (false = kein Platz oder abgebrochen) und true, wenn die
--- Spieler es selbst hinlegen müssen; nil = Davon handelt der Text nicht, oder die Zustände macht ihr von Hand
function TRAP.lay(world, fig, text, victim)
  local kind, name, want = nil, nil, {}
  for _, x in ipairs(PIECES) do
    local effect = text:match(x[1])
    if effect then
      kind, name = x[2], FH.on() and x[4] or not FH.on() and x[3] or nil
      if kind == "trap" then want = wanted(effect) end
      if want and kind == "trap" then
        if want.Poison then name = GAS[FH.on() and 2 or 1] elseif THORNY[fig.type] then name = SPIKES[FH.on() and 2 or 1] end
      end
    end
  end
  if not kind or not want or not state.effects then return nil end
  -- bei einer Beschwörung der Helden dürfen sich die Spieler eines der Felder neben ihr aussuchen
  local free = E.emptyNear(world.board, fig, text:find("an das Ziel angrenzend") and victim and victim.k or fig.crew and fig.k or nil)
  if #free == 0 then
    say(tx("place_none"), GREY)
    return false
  end
  local what = kind == "trap" and tx("lay_trap", { list = listOf(want) }) or tx(kind == "obstacle" and "lay_rock" or "lay_water")
  local options, fields = onHexes(world.lat, free)
  local question, pick = tx("ask_lay", { name = fig.name, what = what }), 1
  if not fig.crew then pick = decide(free, question, options, fields) elseif #free > 1 then pick = ask(question, options, fields) end
  if not pick then return false end -- abgebrochen
  local k = free[pick]
  local h = world.board.hex[k]
  actionLines[#actionLines + 1] = hexOutline(world.lat, k, GREEN, 0.75, 0.1, solids())
  showLines()
  local new = put(world, k, kind, name, want)
  -- für den Rest dieses Zugs liegt es schon auf dem Spielbrett
  if kind == "trap" then h.trap, h.pieces = true, new and { new } or nil elseif kind == "obstacle" then h.obst = true else h.diff, h.water = true, true end
  if new then
    say(tx("laid", { name = fig.name, what = what, tie = #free > 1 and state.random and tx("tie_hexes", { n = #free }) or "" }), GREEN)
    return k, false
  end
  say(tx("lay_hand", { what = what }), GOLD)
  return k, true
end

-- ---------------------------------------------------------------- Beute

--- Münzen (Gloomhaven Enhanced) und Beutemarken (Frosthaven Enhanced), aber keine Schatztruhen und nicht der Vorrat
function TRAP.isLoot(o)
  local name = trim(o.getName())
  return (name:find("^Coin") or name == "Loot Pouch" or hasTag(o, "Loot")) and not name:find("Treasure") and not isContainer(o) or false
end

--- Das Monster plündert: Alle Beute auf Feldern bis n weit weg kommt vom Plan, Schatztruhen bleiben liegen.
--- Rückgabe: true, wenn die Spieler sie selbst wegnehmen müssen
function TRAP.loot(world, fig, n)
  local list, count, dist = {}, 0, E.rangeFrom(world.board, fig.k)
  for _, o in ipairs(allObjects()) do
    if TRAP.isLoot(o) and o.held_by_color == nil then
      local p = o.getPosition()
      if p.y > MIN_Y then
        local q, r, err = worldToHex(world.lat, p.x, p.z)
        local k = E.key(q, r)
        if err < 0.95 and world.board.hex[k] and (k == fig.k or dist[k] and dist[k] <= n) then
          list[#list + 1] = o
          count = count + math.max(1, tonumber(o.getQuantity and o.getQuantity()) or 1)
        end
      end
    end
  end
  if count == 0 then
    say(tx("loot_none", { name = fig.name }), GREY)
    return false
  end
  local one = count == 1
  local what = tx(FH.on() and (one and "pouch_1" or "pouch_n") or (one and "coin_1" or "coin_n"), { n = count })
  if not state.effects then
    say(tx("loot_hand", { name = fig.name, what = what }), GOLD)
    return true
  end
  say(tx("loot_got", { name = fig.name, what = what }), GREEN)
  for _, o in ipairs(list) do if o ~= nil then remove(o, fig.obj) end end
  return false
end

end
