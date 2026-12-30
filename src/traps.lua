-- ============================================================================
-- FALLEN, GEFÄHRLICHES GELÄNDE UND BEUTE
-- ============================================================================
-- Betritt ein Monster ein solches Feld, wirkt es zuerst. Erst danach geht der Zug weiter, falls das Monster dann noch kann.
do -- eigener Block: Lua erlaubt nur 200 lokale Namen auf einmal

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
    if (a.name == "Damage") ~= (b.name == "Damage") then return a.name == "Damage" end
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
  for _, tag in ipairs({ "Enemy", "Character", "Summon" }) do
    for _, f in ipairs(getObjectsWithTag(tag)) do
      local q = f.getPosition()
      if not isContainer(f) and f.held_by_color == nil and math.abs(q.y - p.posY) < 1 and (q.x - p.posX) ^ 2 + (q.z - p.posZ) ^ 2 < 0.75 ^ 2 then
        f.setPosition({ q.x, q.y + 0.2, q.z })
        F.shifted(f)
      end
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

--- Gefährliche Felder auf einem Weg: Wer geht, spürt jedes, wer springt nur das letzte, wer fliegt keines
function TRAP.on(board, path, i, mode)
  local h = board.hex[path[i]]
  return h ~= nil and (h.trap or h.hazard) and (mode == "walk" or mode == "jump" and i == #path) or false
end

--- Das Monster hat gerade diese Felder betreten. Rückgabe: true, wenn die Spieler die Wirkung erst eintragen müssen
function TRAP.spring(board, fig, list)
  local wait = false
  for _, k in ipairs(list) do
    local h = board.hex[k]
    if h.hazard and not fig.dead then
      local n = hazard()
      if n and state.effects then
        if n > 0 then hurt(fig, n, tx("hazard_why")) end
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
            names[i] = e.name == "Damage" and tx("damage_n", { n = e.n }) or e.name .. (e.n > 1 and " x" .. e.n or "")
            if e.name ~= "Damage" and not IS_CONDITION[e.name] then odd = true end
          end
          any = any or #effects > 0
          if #effects > 0 and state.effects and not odd then
            broadcastToAll(tx(bare and "trap_level" or "trap_on", { name = fig.name, list = table.concat(names, ", ") }), GOLD)
            remove(o, fig.obj)
            for _, e in ipairs(effects) do
              if fig.dead then break end
              if e.name == "Damage" then hurt(fig, e.n, tx("trap_why"))
              else
                local done = spread({ fig }, { e.name }, e.n)
                if done ~= "" then say("   " .. e.name .. done, GREY) end
              end
            end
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
      h.trap, h.pieces = nil, nil
    end
  end
  return wait
end

-- ---------------------------------------------------------------- Wirkung einer gebauten Falle

-- Eine Wirkung vermerkt der Mod nur auf Fallen, die er beim Szenarioaufbau legt. Für Fallen aus dem Vorrat bietet der Würfel sie im Kontextmenü der
-- Falle an. Er trägt sie dort ein, wo sie auch bei den anderen steht, deshalb zeigt die Falle danach dieselben Bilder.
local CHOICES, LATER = { "Poison", "Wound", "Immobilize", "Disarm", "Stun", "Muddle" }, { "Brittle", "Bane", "Impair" }
local menus, edits = {}, {} -- Kennung -> Teil, das schon angesehen ist (Fallen haben seitdem das Menü); Kennung -> { o, want, at }: noch nicht eingetragen

local function listOf(want)
  local names = {}
  if (want.Damage or 0) > 0 then names[1] = tx("damage_n", { n = want.Damage }) end
  for _, list in ipairs({ CHOICES, LATER }) do for _, c in ipairs(list) do if want[c] then names[#names + 1] = c end end end
  return table.concat(names, ", ")
end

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
          for _, c in ipairs(CHOICES) do item(tx("trap_with", { what = c }), c) end
          if FH.on() then for _, c in ipairs(LATER) do item(tx("trap_with", { what = c }), c) end end
          item(tx("trap_reset"), "")
        end)
      end
    end
  end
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
