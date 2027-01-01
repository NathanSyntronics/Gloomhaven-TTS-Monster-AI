-- ============================================================================
-- MONSTER BESCHWÖREN MONSTER
-- ============================================================================
-- Eine Karte lässt ein Monster andere Monster herbeirufen, oder eine Ooze teilt sich. Beide Mods haben dafür eine eigene Funktion: Sie holt die
-- Figur, gibt ihr eine freie Nummer und das "S" für beschworen und legt, falls nötig, Statuskarte und Fähigkeitskarten der neuen Art bereit.
-- Der Würfel sucht nur das Feld aus und wartet, bis die Figur steht.
do -- eigener Block: Lua erlaubt nur 200 lokale Namen auf einmal

--- Bei Bossen hängen Zahl und Rang von der Zahl der Helden ab: "(je nach Spielerzahl: n/ne/ee)" heißt eine normale Figur bei zwei Helden,
--- eine normale und eine Elite bei drei, zwei Elite bei vier. Rückgabe: Text für diese Runde und die Zahl der Figuren
function SPAWN.ranks(text, players)
  local kind, two, three, four, more = text:match("^Beschwören: (.-) %(je nach Spielerzahl: (%a+)/(%a+)/(%a+)%)(.*)$")
  if not kind then return text, 1 end
  local code, list = ({ two, three, four })[math.max(1, math.min(3, (tonumber(players) or 2) - 1))], {}
  for _, r in ipairs({ { "n", "normal" }, { "e", "Elite" } }) do
    local _, n = code:gsub(r[1], "")
    if n > 0 then list[#list + 1] = (n > 1 and n .. " x " or "") .. kind .. " (" .. r[2] .. ")" end
  end
  return "Beschwören: " .. table.concat(list, ", ") .. more, #code
end

--- "Beschwören: 2 x Living Spirit (normal)" -> Liste aus { kind, rank }, dazu wohin und ob mit den Trefferpunkten des Beschwörers.
--- nil: Der Text nennt keine Art, dann machen es die Spieler
local function parse(text)
  local rest = text:match("^Beschwören: (.+)$")
  if not rest then return nil end
  local where = rest:find("an das Ziel angrenzend", 1, true) and "target" or rest:find("mit Wasser", 1, true) and "water" or nil
  local shared = rest:find(" mit H = ", 1, true) ~= nil
  rest = rest:gsub(" in ein an das Ziel angrenzendes Hex$", ""):gsub(" auf ein angrenzendes Hex mit Wasser$", ""):gsub(" mit H = .*$", "")
  local list = {}
  for part in (rest .. ", "):gmatch("(.-), ") do
    local n, name = part:match("^(%d+) x (.+)$")
    name = trim(name or part)
    local kind, rank = name:match("^(.-)%s*%((.-)%)$")
    kind = kind or name
    rank = (rank or "?"):lower()
    if rank ~= "normal" and rank ~= "elite" and rank ~= "rang wie der beschwörer" then return nil end
    for _ = 1, tonumber(n) or 1 do list[#list + 1] = { kind = kind, rank = rank } end
  end
  return #list > 0 and list or nil, where, shared
end

--- Statuskarte einer Art: Liegt sie schon da, wie viele Figuren gibt es davon (nil = unbekannt), und auf welcher Stufe steht sie?
local function sheetOf(kind)
  local known, most, level = false, nil, nil
  local function get(fn) local ok, v = pcall(fn) return ok and tonumber(v) or nil end
  for _, sheet in ipairs(getObjectsWithTag("MonsterStatSheet")) do
    if sheet.memo == kind and not isContainer(sheet) then
      known = true
      most = most or get(function() return sheet.getVar("count") end) or get(function() return sheet.getTable("stats").amount end)
      level = level or get(function() return sheet.getVar("currentLevel") end)
    end
  end
  return known, most, level
end

--- Figuren einer Art, die gerade auf dem Tisch stehen
local function standing(kind)
  local n = 0
  for _, o in ipairs(getObjectsWithTag("Enemy")) do if o.memo == kind and not isContainer(o) then n = n + 1 end end
  return n
end

--- Warten, bis die neue Figur da ist und der Mod sie fertig eingerichtet hat: Ganz zuletzt bekommt sie das "S". Rückgabe: Objekt oder nil
local function arrive(kind, old, patience)
  local limit, since = Time.time + patience, nil
  while Time.time < limit do
    for _, o in ipairs(getObjectsWithTag("Enemy")) do
      if not old[o.getGUID()] and o.memo == kind and not isContainer(o) and not o.spawning and not o.loading_custom then
        local ok, loaded = pcall(function() return o.call("isOnLoadFinished") end)
        if (not ok or loaded) and o.getDescription():find("%d") then
          since = since or Time.time
          if uiOn(o.UI, "summonIcon") or Time.time - since > 4 then return o end
        end
      end
    end
    pause()
  end
end

--- Ein Monster aufstellen. Rückgabe: Objekt oder nil, wenn der Mod es nicht kann
local function place(world, fig, k, kind, rank)
  local known, _, level = sheetOf(kind)
  local x, z = hexToWorld(world.lat, E.unkey(k))
  local old = {}
  for _, o in ipairs(getObjectsWithTag("Enemy")) do old[o.getGUID()] = true end
  local ok = pcall(function()
    Global.call("spawnMonster", { monsterName = kind, monsterDifficulty = rank, monsterPosition = { x = x, y = (world.lat.y or TOP) + 0.25, z = z }, monsterRotation = { x = 0, y = 0, z = 0 }, summoner = fig.guid, level = level })
  end)
  -- eine Art, die noch nicht auf dem Tisch ist, muss der Mod erst laden
  local new = ok and arrive(kind, old, known and 12 or 25) or nil
  if not new then return nil end
  F.raised(new)
  -- "fig" wird umgestellt, falls die Figur inzwischen einen neuen Körper bekommt
  local who = { guid = new.getGUID(), obj = new }
  journal[#journal + 1] = { own = true, fig = who, undo = function()
    local o = getObjectFromGUID(who.guid)
    if o ~= nil then destroyObject(o) end
    pause()
  end }
  return new
end

--- Ein Monster auf genau dieses Feld stellen. Rückgabe: true, wenn es dort steht; sonst müssen es die Spieler tun
function SPAWN.at(world, fig, k, kind, rank)
  local new = place(world, fig, k, kind, rank)
  if not new then
    world.board.hex[k].token = true
    actionLines[#actionLines + 1] = hexOutline(world.lat, k, GREEN, 0.75, 0.1, solids())
    showLines()
    say(tx("spawn_hand", { kind = kind, rank = rank == "elite" and tx("elite") or "" }), GOLD)
    return false
  end
  local figure = readFigure(new, sheetInfo())
  figure.k = k
  E.addFigure(world.board, figure)
  say(tx("spawned", { name = fig.name, new = new.getName(), rank = rank == "elite" and tx("elite") or "", tie = "" }), GREEN)
  return true
end

--- Eine Karte beschwört. Rückgabe: true = der Würfel hat es erledigt (oder es geht nach den Regeln nicht), "hand" = die Felder stehen fest, aufstellen
--- müssen es die Spieler, false = der Würfel kann damit nichts anfangen
function SPAWN.call(world, fig, text, victim)
  local list, where, shared = parse(text)
  if not list or not state.effects then return false end
  local around = where == "target" and victim and victim.k or nil
  if where == "target" and not around then return true end
  local deaf = false -- der Mod antwortet nicht
  for _, e in ipairs(list) do
    local _, most = sheetOf(e.kind)
    if most and standing(e.kind) >= most then
      say(tx("spawn_none", { name = fig.name, kind = e.kind }), GREY)
      break
    end
    local free = E.emptyNear(world.board, fig, around, where == "water")
    if #free == 0 then
      say(tx("place_none"), GREY)
      break
    end
    local rank = (e.rank == "elite" or e.rank ~= "normal" and fig.elite) and "elite" or "normal"
    local options, fields = onHexes(world.lat, free)
    local pick = decide(free, tx("ask_spawn", { name = fig.name, kind = e.kind }), options, fields)
    if not pick then return true end -- abgebrochen
    local k = free[pick]
    actionLines[#actionLines + 1] = hexOutline(world.lat, k, GREEN, 0.75, 0.1, solids())
    showLines()
    local new = not deaf and place(world, fig, k, e.kind, rank) or nil
    if new then
      if shared then
        -- eine Ooze teilt sich: Die neue hat so viele Trefferpunkte wie die alte, aber nicht mehr als eine normale haben darf
        local mine, full = readHp(fig.obj), select(2, readHp(new))
        if mine and full then pcall(function() new.call("setHp", { value = math.min(mine, full), max = full }) end) end
      end
      -- für den Rest dieses Zugs steht sie schon auf dem Spielbrett
      local figure = readFigure(new, sheetInfo())
      figure.k = k
      E.addFigure(world.board, figure)
      say(tx("spawned", { name = fig.name, new = new.getName(), rank = rank == "elite" and tx("elite") or "", tie = #free > 1 and state.random and tx("tie_hexes", { n = #free }) or "" }), GREEN)
    else
      deaf = true
      world.board.hex[k].token = true
      say(tx("spawn_hand", { kind = e.kind, rank = rank == "elite" and tx("elite") or "" }), GOLD)
    end
  end
  return deaf and "hand" or true
end

end
