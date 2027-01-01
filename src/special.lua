-- ============================================================================
-- WIRKUNGEN OHNE ANGRIFF, STOSSEN UND ZIEHEN, SPEZIALAKTIONEN DER BOSSE
-- ============================================================================
-- Was eine Karte ohne Angriff anrichtet, führt der Würfel sofort aus: Schaden trägt er ein, Gestoßene und Gezogene rücken auf ihr neues Feld. Hängt es an
-- einem Angriff, wartet er damit, bis ihr den Angriff abgewickelt habt: Der nächste Klick macht dort weiter.
do -- eigener Block: Lua erlaubt nur 200 lokale Namen auf einmal

-- ---------------------------------------------------------------- Schaden ohne Angriff

--- Ein Held darf Schaden abwenden, indem er Karten verliert. Beschwörungen und der Bär können das nicht
local function isHero(f) return hasTag(f.obj, "Character") and f.name ~= "Bear Companion" end

--- Diese Figuren erleiden Schaden ohne Angriff. Sind Helden dabei, wird einmal gefragt, ob jemand ihn abwendet.
--- Rückgabe: true, wenn ihr ihn selbst eintragen müsst
function ACT.harm(list, n, why)
  local open, spared = {}, {}
  for _, f in ipairs(list) do if not f.dead and f.obj ~= nil and isHero(f) then open[#open + 1] = f end end
  while state.effects and n > 0 and #open > 0 do
    local options = { tx("harm_none") }
    for i, f in ipairs(open) do options[i + 1] = f.name end
    local pick = ask(tx("ask_harm", { why = why, n = n, list = listNames(open) }), options)
    if not pick then return false end -- abgebrochen
    if pick == 1 then break end
    local f = table.remove(open, pick - 1)
    spared[f] = true
    say(tx("harm_spared", { name = f.name }), GREEN)
  end
  for _, f in ipairs(list) do if n > 0 and not f.dead and f.obj ~= nil and not spared[f] then hurt(f, n, why) end end
  return not state.effects
end

--- Wert, den der Mod an einer Figur zeigt (Schild, Vergeltung), mit dem, was diese Runde dazukommt
local function worth(f, name, mark_)
  local n = 0
  for _, e in ipairs(readState(f.obj).effects or {}) do if e.name == name then n = n + (tonumber(e.value) or 0) end end
  return n + (f.cond[mark_] or 0) + ((state.icons[f.guid] or {})[mark_] or 0)
end

-- ---------------------------------------------------------------- Stoßen und Ziehen

--- Eine Figur rutscht diesen Weg entlang. Fallen und gefährliches Gelände wirken auf jedem Feld. Rückgabe: true, wenn ihr danach etwas eintragen müsst
local function slide(world, t, path)
  local board, mode, wait = world.board, t.stats and t.stats.fly and "fly" or "walk", false
  local p, yaw, onTop = t.obj.getPosition(), F.heading(t.obj), board.hex[t.k] and board.hex[t.k].obst
  local who, x, z = { guid = t.guid, obj = t.obj }, p.x, p.z
  journal[#journal + 1] = { own = true, fig = who, undo = function()
    local o = getObjectFromGUID(who.guid)
    if o == nil then return end
    carry(o, x, z, onTop)
    if F.is3D(o) then
      F.face(o, yaw)
      F.shifted(o)
    end
  end }
  local line, part, entered = { t.k }, {}, {}
  for _, k in ipairs(path) do line[#line + 1] = k end
  actionLines[#actionLines + 1] = lineBetween(world.lat, line, YELLOW, 0.1)
  showLines()
  for i, k in ipairs(path) do
    part[#part + 1] = k
    if TRAP.on(board, path, i, mode) then entered[#entered + 1] = k end
    if i == #path or #entered > 0 and not board.occ[k] then
      walkTo(world, t, part, "shove")
      E.moveFigure(board, t, k)
      if #entered > 0 and TRAP.spring(world, t, entered) then wait = true end
      if cancelled or t.dead then break end
      part, entered = {}, {}
    end
  end
  return wait
end

--- Figuren stoßen oder ziehen, jede so weit wie möglich. Von gleichwertigen Feldern entscheidet der Zufall oder ihr; wohin eine Beschwörung der Helden
--- jemanden schiebt, entscheidet immer ihr. Rückgabe: true, wenn ihr danach etwas erledigen müsst
function ACT.shove(world, fig, list, n, pull)
  local board, verb, wait = world.board, tx(pull and "pull" or "push", { n = n }), false
  LAID.firmly(board.figs, list)
  if cancelled then return false end
  local queue, late, i = {}, {}, 0
  for _, t in ipairs(list) do if not t.dead and t.obj ~= nil then queue[#queue + 1] = t end end
  while i < #queue do
    i = i + 1
    local t = queue[i]
    local firm = not t.monster and not t.helper and LAID.wears(t.name, "firm")
    local ends = (firm or t.thing or FH.on() and D.fh.firm[plainName(t)]) and {} or E.forced(board, fig.k, t, n, pull)
    if firm then
      say(tx("forced_firm", { verb = verb, name = t.name, card = firm.name }), GREY)
    elseif (ends.steps or 0) < n and not late[t] and #queue > 1 then
      -- vielleicht wird der Platz hinter ihm noch frei: erst kommen die anderen dran
      late[t], queue[#queue + 1] = true, t
    elseif #ends == 0 then
      say(tx("forced_none", { verb = verb, name = t.name }), GREY)
    else
      local pick = 1
      if #ends > 1 then
        local keys = {}
        for j, e in ipairs(ends) do keys[j] = e.k end
        local options, fields = onHexes(world.lat, keys)
        local question = tx("ask_shove", { verb = verb, name = t.name })
        if fig.crew then pick = ask(question, options, fields) else pick = decide(ends, question, options, fields) end
        if not pick then return false end -- abgebrochen
      end
      say(tx("shoved", { verb = verb, name = t.name, tie = #ends > 1 and state.random and not fig.crew and tx("tie", { n = #ends }) or "" }), GREEN)
      if slide(world, t, ends[pick].path) then wait = true end
      if cancelled then return false end
    end
  end
  return wait
end

-- ---------------------------------------------------------------- Was nach einem Angriff kommt

--- Die Figuren zu diesen Kennungen, soweit sie noch stehen
local function found(world, list)
  local t = {}
  for _, guid in ipairs(list or {}) do for _, f in ipairs(world.board.figs) do if f.guid == guid and not f.dead then t[#t + 1] = f break end end end
  return t
end
ACT.found = found
--- Ihre Kennungen
function ACT.names(list)
  local t = {}
  for i, f in ipairs(list) do t[i] = f.guid end
  return t
end

-- Aktionen, die warten, bis ihr den Angriff abgewickelt habt: Name -> Funktion(world, fig, a), Rückgabe: true, wenn ihr danach etwas erledigen müsst
local LATER = {}

function LATER.force(world, fig, a) return ACT.shove(world, fig, found(world, a.who), a.n, a.pull) end
function LATER.harm(world, fig, a) return ACT.harm(found(world, a.who), a.n, a.why) end

--- Das Monster geht an seiner eigenen Karte zugrunde
function LATER.die(world, fig)
  if state.effects and hitPoints(fig, -(fig.hp or 0)) then
    broadcastToAll(tx("killed", { name = fig.name, why = tx("own_card") }), GOLD)
  else
    broadcastToAll(tx("die_hand", { name = fig.name }), GOLD)
    fig.dead = true
  end
  return true
end

--- Heilung in Höhe des Schadens, den das Ziel seit dem Angriff erlitten hat. Wer schon vom Tisch ist, hat alles verloren, was er noch hatte
function LATER.drain(world, fig, a)
  local o = getObjectFromGUID(a.who[1])
  if not a.hp then return true end
  local lost = a.hp - (o ~= nil and readHp(o) or 0)
  if lost <= 0 then
    say(tx("drain_none", { name = fig.name, target = a.name }), GREY)
    return false
  end
  return doHeal(world, fig, { v = lost, o = { self = true } }, { use = {} })
end

--- Heilung für jedes Ziel, das der Angriff verletzt hat; jede zählt einzeln. Lässt sich das nicht ablesen, zählen alle Ziele
function LATER.mend(world, fig, a)
  local count = 0
  for i, guid in ipairs(a.who) do
    local o = getObjectFromGUID(guid)
    local now = o ~= nil and readHp(o) or 0
    if not a.hp[i] or now < a.hp[i] then count = count + 1 end
  end
  if count == 0 then say(tx("mend_none", { name = fig.name }), GREY) end
  for _ = 1, count do doHeal(world, fig, { v = a.n, o = { self = true } }, { use = {} }) end
  return not state.effects and count > 0
end

--- Schaden in Höhe des Schilds, mit dem sich das Ziel gegen den Angriff gewehrt hat. Bei Helden wissen nur die Spieler, wie viel das war
function LATER.smash(world, fig, a)
  local wait = false
  for _, t in ipairs(found(world, a.who)) do
    local n = worth(t, "Shield", MARK.shield)
    if not t.monster then
      local options = {}
      for i = 0, 8 do options[i + 1] = tostring(i) end
      local pick = ask(tx("ask_shield", { name = t.name, foe = fig.name }), options)
      if not pick then return false end -- abgebrochen
      n = pick - 1
    end
    if n > 0 and ACT.harm({ t }, n * a.times, fig.name) then wait = true end
    if cancelled then return false end
  end
  return wait
end

--- Gedankenkontrolle: Jedes Ziel schlägt nach einem eigenen Verbündeten neben sich
function LATER.turncoat(world, fig, a)
  local list, any = found(world, a.who), false
  table.sort(list, function(x, y) return (x.ini or 999) < (y.ini or 999) end)
  for _, t in ipairs(list) do
    local near, dist = {}, E.rangeFrom(world.board, t.k)
    for _, f in ipairs(world.board.figs) do if f ~= t and f.team == t.team and not f.dead and not f.thing and dist[f.k] == 1 then near[#near + 1] = f end end
    local pick = 1
    if #near > 1 then
      local names, fields = overHeads(near)
      pick = decide(near, tx("ask_turncoat", { name = t.name }), names, fields)
      if not pick then return false end -- abgebrochen
    end
    if #near == 0 then say(tx("turncoat_none", { name = t.name }), GREY)
    else
      any = true
      broadcastToAll(tx("turncoat", { name = t.name, victim = near[pick].name, n = a.n }), { 1, 0.6, 0.5 })
      actionLines[#actionLines + 1] = lineBetween(world.lat, { t.k, near[pick].k }, RED)
      near[pick].obj.highlightOn(RED, 10)
      F.strike(t.obj, { near[pick].obj })
    end
  end
  showLines()
  return any
end

--- Eine solche Aktion ausführen
function ACT.later(world, fig, a) return LATER[a.v](world, fig, a) end

--- Wer zugeschlagen hat, lebt nicht mehr, zum Beispiel wegen einer Vergeltung. Was sein Angriff noch bewirkt, geschieht trotzdem.
--- Rückgabe: true, wenn etwas davon zu tun war
function ACT.legacy(world, entry)
  local list = {}
  for _, a in ipairs(entry.actions or {}) do if a.t == "later" and a.from and (a.v == "force" or a.v == "harm") then list[#list + 1] = a end end
  if #list == 0 then return false end
  journal = {}
  actionLines = {}
  lastMove = { fig = { guid = entry.guid, name = entry.name, cond = {} }, pos = { x = 0, z = 0 }, alternatives = {}, picks = {}, lat = world.lat, journal = journal, skipped = true }
  for _, a in ipairs(list) do
    local q, r = worldToHex(world.lat, a.from[1], a.from[2])
    LATER[a.v](world, { k = E.key(q, r), name = entry.name, crew = a.crew, cond = {} }, a)
    if cancelled then break end
  end
  return true
end

-- ---------------------------------------------------------------- Wirkungen, die erst beim Tod eintreten

--- Ein Monster hat keine Trefferpunkte mehr. Steht auf seiner Karte dieser Runde, was es im Sterben noch tut?
function ACT.fallen(o)
  if resting() then return end
  local kind, ally, text = kindOf(o, sheetInfo()), isAlly(o), nil
  for _, g in ipairs(collectGroups()) do
    if g.kind == kind and g.ally == ally and g.ini then
      for _, a in ipairs(resolveCard(g.deck, g.ini, g.text or "", g.shuffle == true, g.sum) or {}) do if a.t == "text" and a.s:find("^Beim Tod: Angriff %+%d+ auf alle angrenzenden Gegner") then text = a.s end end
    end
  end
  if not text then return end
  local world = scan()
  for _, part in ipairs(world and world.parts or {}) do
    for _, fig in ipairs(part.board.figs) do
      if fig.guid == o.getGUID() then
        local dist, list, plus = E.rangeFrom(part.board, fig.k), {}, tonumber(text:match("%+(%d+)"))
        for _, f in ipairs(part.board.figs) do if f.team ~= fig.team and f.team ~= "N" and not f.dead and not f.invisible and dist[f.k] == 1 then list[#list + 1] = f end end
        if fig.cond.Stun or fig.cond.Disarm then return broadcastToAll(tx("last_gasp_not", { name = fig.name, what = fig.cond.Stun and "Stun" or "Disarm" }), GOLD) end
        if #list == 0 then return end
        local good, bad = fig.cond.Strengthen ~= nil or fig.stats.advantage, fig.cond.Muddle ~= nil
        local value = evalStat(fig.stats.atk, { C = 2, L = 0, X = 0 }) + plus + (state.boost[fig.guid] or 0)
        broadcastToAll(tx("last_gasp", { name = fig.name, n = value, list = listNames(list), more = good and not bad and ", " .. tx("advantage") or bad and not good and ", " .. tx("disadvantage") or "" }), { 1, 0.6, 0.5 })
        for _, f in ipairs(list) do f.obj.highlightOn(RED, 10) end
        return
      end
    end
  end
end

--- Alle Angriffe auf dieses Monster haben bis zum Ende der Runde Nachteil
function ACT.veil(fig)
  if state.veil[fig.guid] then return end
  state.veil[fig.guid] = true
  local who = { guid = fig.guid, obj = fig.obj }
  journal[#journal + 1] = { fig = who, undo = function() state.veil[who.guid] = nil end }
end

-- ---------------------------------------------------------------- Spezialaktionen der Bosse

--- Szenariostufe und Zahl der Helden
local function level()
  local ok, n = pcall(function() return Global.call("api_scenario_getScenarioLevel", {}) end)
  if ok and tonumber(n) then return tonumber(n) end
  for _, sheet in ipairs(getObjectsWithTag("MonsterStatSheet")) do
    local known, v = pcall(function() return sheet.getVar("currentLevel") end)
    if known and tonumber(v) and not isContainer(sheet) then return tonumber(v) end
  end
  return 1
end
local function players()
  local ok, n = pcall(function() return Global.call("api_scenario_getCharacterCount", {}) end)
  if ok and (tonumber(n) or 0) > 0 then return tonumber(n) end
  local count = 0
  for _, o in ipairs(getObjectsWithTag("Character")) do if trim(o.getName()) ~= "Bear Companion" and not isContainer(o) then count = count + 1 end end
  return math.max(1, count)
end

--- Buchstaben, mit denen das Szenario Felder, Türen und Hindernisse bezeichnet: Buchstabe -> Liste { o, x, z }. Gloomhaven Enhanced nennt jede
--- Buchstabenmarke "Aid", der Buchstabe steht nur im Bild; in Frosthaven Enhanced ist er ihr Name
local function letters()
  local list = {}
  local function add(name, o)
    name = tostring(name):lower()
    if not name:find("^%a$") then return end
    local p = o.getPosition()
    list[name] = list[name] or {}
    table.insert(list[name], { o = o, x = p.x, z = p.z })
  end
  for _, tag in ipairs({ "Token", "Has Aid Tokens", "Terrain" }) do
    for _, o in ipairs(getObjectsWithTag(tag)) do
      if not isContainer(o) and o.getPosition().y > MIN_Y then
        local name = trim(o.getName())
        if tag == "Token" then
          if name == "Aid" then add(uiText(o.UI, "token.value", "text"), o) else add(name, o) end
        else for _, c in pairs(tag == "Terrain" and FH.letters(o) or tag ~= "Terrain" and readState(o).tokens or {}) do add(c, o) end end
      end
    end
  end
  return list
end

--- Feld des Plans an dieser Stelle
local function hexAt(world, x, z)
  local q, r, err = worldToHex(world.lat, x, z)
  local k = E.key(q, r)
  return err < 0.95 and world.board.hex[k] and k or nil
end

--- Nächste Felder zu k, auf denen diese Figur stehen kann; k selbst, wenn es frei ist
local function spotsAt(board, fig, k)
  local best, list = 99, {}
  for n, d in pairs(E.rangeFrom(board, k)) do
    local h, o = board.hex[n], board.occ[n]
    if d <= best and not h.blocked and not h.obst and (not o or o == fig) and (d == 0 or not h.trap and not h.hazard) then
      if d < best then best, list = d, {} end
      list[#list + 1] = n
    end
  end
  table.sort(list)
  return list
end

--- Der wievielte Buchstabe einer festen Reihenfolge ist dran? Gezählt wird je Figur, "Rückgängig" zählt zurück
local function count(guid, n)
  local before = state.steps[guid]
  state.steps[guid] = n or (before or 0) + 1
  local who = { guid = guid }
  journal[#journal + 1] = { fig = who, undo = function() state.steps[who.guid] = before end }
  return before or 0
end
local function letterOf(order, n) return order:sub(n % #order + 1, n % #order + 1) end

--- env beschreibt den laufenden Zug: world, fig, group, a = Aktion, tell = Zusatztext ausführen, put = vormerken. Ändert eine Aktion, wo der Boss steht
--- (moved) oder den ganzen Plan (world, fig), sucht er danach seinen Fokus neu
--- Der Boss springt auf dieses Feld oder auf das nächste freie. Rückgabe: true, wenn er jetzt dort steht
local function hop(env, k, text)
  local world, fig = env.world, env.fig
  local list = spotsAt(world.board, fig, k)
  if #list == 0 then
    say(tx("hop_none", { name = fig.name }), GOLD)
    return false
  end
  local options, fields = onHexes(world.lat, list)
  local pick = decide(list, tx("ask_hop", { name = fig.name }), options, fields)
  if not pick then return false end -- abgebrochen
  local to = list[pick]
  if text then say(text, GREY) end
  if to ~= fig.k then
    actionLines[#actionLines + 1] = lineBetween(world.lat, { fig.k, to }, GOLD, 0.08)
    showLines()
    carryTo(world, fig, to)
    E.moveFigure(world.board, fig, to)
    if TRAP.on(world.board, { to }, 1, fig.stats.fly and "fly" or "jump") and TRAP.spring(world, fig, { to }) then env.hands = true end
  end
  env.moved = true
  return true
end

-- Name der Aktion -> Funktion(env). Rückgabe: nichts = weiter; true = ihr müsst danach etwas erledigen
local DOES = {}

--- Der Plan hat sich geändert: neu lesen
local function renew(env)
  local fig, world = reread(env.fig.guid)
  if fig then env.fig, env.world = fig, world end
  return fig ~= nil
end

--- Warten, bis der Mod einen aufgedeckten Raum fertig aufgebaut hat
local function built(test)
  local limit, last, since = Time.time + 15, -1, Time.time
  while Time.time < limit do
    pause()
    local n = #allObjects()
    if n ~= last then last, since = n, Time.time end
    if Time.time - since > 1.5 and test() then return true end
  end
  return false
end
--- Liegt an dieser Stelle noch eine geschlossene Tür? Beim Öffnen tauscht der Mod sie manchmal gegen ein anderes Modell
local function shut(x, z)
  for _, o in ipairs(allObjects()) do
    local p = o.getPosition()
    if (p.x - x) ^ 2 + (p.z - z) ^ 2 < 0.3 and not isContainer(o) and terrainOf(o) == "door" and isClosedDoor(o) then return true end
  end
  return false
end
--- Eine Tür öffnen, wie mit ihrem Knopf. Rückgabe: true, wenn sie offen ist
local function unlock(o)
  local p = o.getPosition()
  pcall(function() o.call("performActionInstantly") end)
  return built(function() return not shut(p.x, p.z) end)
end

--- Der Boss springt in die nächste Tür der Reihenfolge und öffnet sie
function DOES.door(env)
  local order, all, doors, n = env.a.o.order, letters(), {}, nil
  for i = 1, #order do
    local c = order:sub(i, i)
    for _, e in ipairs(all[c] or {}) do if terrainOf(e.o) == "door" then doors[c] = e end end
    -- diese Türen öffnet nur er: Die erste, die noch zu ist, kommt als Nächstes. Sind alle offen, geht es reihum weiter
    if not n and doors[c] and isClosedDoor(doors[c].o) then n = i - 1 end
  end
  n = n or state.steps[env.fig.guid] or 0
  local c = letterOf(order, n)
  local door = doors[c]
  if not door then
    say(tx("door_none", { name = env.fig.name }), GOLD)
    return true
  end
  count(env.fig.guid, n + 1)
  if isClosedDoor(door.o) then
    local known = {}
    for _, o in ipairs(getObjectsWithTag("Enemy")) do known[o.getGUID()] = true end
    if not unlock(door.o) or not renew(env) then
      say(tx("door_hand", { name = env.fig.name, door = c }), GOLD)
      return true
    end
    say(tx("door_open", { name = env.fig.name, door = c }), GREEN)
    env.new = known
  end
  local k = hexAt(env.world, door.x, door.z)
  if not k or not hop(env, k, not env.new and tx("jumps", { name = env.fig.name, mark = c })) then return not cancelled end
  if env.new then
    -- wer aufgedeckt wird und diese Runde eigentlich schon dran war, handelt gleich nach diesem Zug
    for _, g in ipairs(collectGroups()) do if g.done and not g.crew then ACT.encore(env, g, function(f) return not env.new[f.guid] end) end end
  end
end

--- Diese Gruppe handelt gleich nach diesem Zug (noch einmal), mit der Karte dieser Runde. only = wer davon. Rückgabe: wie viele es sind
function ACT.encore(env, g, only)
  local list = {}
  for _, f in ipairs(ACT.members(scan() or { parts = { env.world } }, g)) do
    if (not only or only(f)) and not (f.summoned and g.card and state.seen[f.guid] == g.card) then list[#list + 1] = f end
  end
  if #list == 0 or not ACT.start(g) then return 0 end
  g.create = env.group.create -- Elemente, die sie erzeugt, entstehen zusammen mit denen des Bosses
  lastMove.extra = lastMove.extra or {}
  for _, f in ipairs(list) do table.insert(lastMove.extra, { guid = f.guid, name = f.name, elite = f.elite, actions = g.actions, group = g, full = true }) end
  say(tx("encore", { list = listNames(list) }), GREEN)
  return #list
end
function DOES.encore(env)
  local kind, any = env.a.o.kind, 0
  for _, g in ipairs(collectGroups()) do if g.kind == kind and g.ally == env.group.ally and g.ini then any = any + ACT.encore(env, g) end end
  if any == 0 then say(tx("encore_none", { kind = kind }), GREY) end
end

--- Der Boss springt auf das nächste markierte Feld
function DOES.jump(env)
  local order = env.a.o.order
  local n = state.steps[env.fig.guid] or 0
  local c = letterOf(order, n)
  local e = (letters()[c] or {})[1]
  local k = e and hexAt(env.world, e.x, e.z)
  if not k then
    say(tx("mark_none", { name = env.fig.name, mark = c }), GOLD)
    return true
  end
  count(env.fig.guid, n + 1)
  hop(env, k, tx("jumps", { name = env.fig.name, mark = c }))
end

-- ---------------------------------------------------------------- Der Altar des Prime Demon

-- Die Buchstaben liegen zum Teil in Räumen, die noch zu sind: Buchstabe -> Platz auf dem Tisch, Raum und der Dämon, der dort erscheint
local RIFT = { order = "abcdef", a = { 3.06, -5.3, 3, "Frost Demon" }, b = { -0.88, 0, 3, "Wind Demon" }, c = { -0.88, 9.09, 2, "Night Demon" }, d = { 3.06, 14.4, 2, "Earth Demon" },
  e = { 7, 9.09, 4, "Flame Demon" }, f = { 7, 0, 5, "Sun Demon" } }
local function altarHere()
  for _, o in ipairs(getObjectsWithTag("Has Health")) do if o.getName():find("^Altar") and not isContainer(o) and o.getPosition().y > MIN_Y then return o end end
end

--- Räume, die eine Tür verbindet
local function roomsOf(o)
  local a, list = readState(o).action or {}, {}
  for _, r in pairs(type(a.rooms) == "table" and a.rooms or {}) do list[#list + 1] = tonumber(r) end
  return list
end
--- Diesen Raum aufdecken, mit allen Türen zu schon offenen Räumen
local function reveal(env, room)
  for _ = 1, 4 do
    local door = nil
    for _, o in ipairs(allObjects()) do
      if not isContainer(o) and o.getPosition().y > MIN_Y and terrainOf(o) == "door" and isClosedDoor(o) then
        local leads, other = false, nil
        for _, r in ipairs(roomsOf(o)) do if r == room then leads = true else other = r end end
        -- eine geschlossene Tür liegt schon da, sobald einer ihrer Räume offen ist; ist es der andere, führt sie hierher
        local seen = other == 1
        for _, c in pairs(RIFT) do if type(c) == "table" and c[3] == other and hexAt(env.world, c[1], c[2]) then seen = true end end
        if leads and seen then door = door or o end
      end
    end
    if not door then return true end
    if not unlock(door) or not renew(env) then return false end
  end
  return true
end

function DOES.altar(env)
  local altar = altarHere()
  if not altar then return true end
  local p, now = altar.getPosition(), #RIFT.order
  for i = 1, #RIFT.order do
    local spot = RIFT[RIFT.order:sub(i, i)]
    if (spot[1] - p.x) ^ 2 + (spot[2] - p.z) ^ 2 < 1 then now = i end
  end
  local c = letterOf(RIFT.order, now)
  local spot = RIFT[c]
  local k = hexAt(env.world, spot[1], spot[2])
  if not k or #roomsOf(altar) == 0 then
    if not reveal(env, spot[3]) then say(tx("room_hand", { name = altar.getName() }), GOLD) return true end
    k = hexAt(env.world, spot[1], spot[2])
  end
  if not k then
    say(tx("altar_hand", { mark = c }), GOLD)
    return true
  end
  local world = env.world
  local board, old = world.board, hexAt(world, p.x, p.z)
  if old then board.hex[old].obst = nil end
  board.hex[k].obst = true
  local inWay = board.occ[k]
  if inWay then
    -- wer dort steht, macht dem Altar Platz
    local list = spotsAt(board, inWay, k)
    local options, fields = onHexes(world.lat, list)
    local pick = #list > 0 and decide(list, tx("ask_shove", { verb = altar.getName(), name = inWay.name }), options, fields)
    if cancelled then return end
    if pick then
      ACT.march(world, inWay, { list[pick] }, "fly")
      say(tx("makes_room", { name = inWay.name }), GREY)
    end
  end
  local guid = altar.getGUID()
  local function to(x, z)
    local o = getObjectFromGUID(guid)
    if o == nil then return end
    glide(o, { o.getPosition().x, p.y + 2.5, o.getPosition().z })
    glide(o, { x, p.y + 2.5, z })
    glide(o, { x, p.y, z })
    o.setPosition({ x, p.y, z })
  end
  journal[#journal + 1] = { own = true, undo = function() to(p.x, p.z) end }
  to(spot[1], spot[2])
  say(tx("altar_moved", { mark = c }), GREEN)
  local text = SPAWN.ranks("Beschwören: " .. spot[4] .. " (je nach Spielerzahl: " .. env.a.o.ranks .. ")", world.players)
  env.moved = true
  return SPAWN.call(world, { guid = env.fig.guid, obj = env.fig.obj, name = altar.getName(), k = k, team = env.fig.team }, text) == "hand"
end

-- ---------------------------------------------------------------- Marken für Wesen ohne Statuskarte: Zephyre und Eier

--- Eine Zielmarke des Mods auf ein Feld legen. hp = Trefferpunkte. Rückgabe: Objekt oder nil, wenn der Mod keine hergibt
local function token(world, k, name, number, hp)
  local x, z = hexToWorld(world.lat, E.unkey(k))
  local old, new = {}, nil
  for _, o in ipairs(getObjectsWithTag("Token")) do old[o.getGUID()] = true end
  local ok = pcall(function()
    Global.call("api_component_spawnElement", { { element = { type = 15, name = tostring(number) },
      placement = { name = name .. " " .. number, position = { x = x, y = (world.lat.y or TOP) + 0.1, z = z }, rotation = { x = 0, y = 180, z = 0 } } } })
  end)
  local limit = Time.time + 8
  while ok and not new and Time.time < limit do
    pause()
    for _, o in ipairs(getObjectsWithTag("Token")) do
      local p = o.getPosition()
      if not old[o.getGUID()] and not o.spawning and (p.x - x) ^ 2 + (p.z - z) ^ 2 < 0.5 then new = o end
    end
  end
  if not new then return nil end
  local guid = new.getGUID()
  new.setName(name .. " " .. number)
  state.sides[guid] = "M"
  journal[#journal + 1] = { own = true, undo = function()
    local o = getObjectFromGUID(guid)
    if o ~= nil then destroyObject(o) end
    state.sides[guid] = nil
    pause()
  end }
  limit = Time.time + 4
  while hp and new ~= nil and Time.time < limit do
    pcall(function() new.call("setHp", { value = hp, max = hp }) end)
    if readHp(new) == hp then break end
    pause()
  end
  return new
end

--- Eine Marke oder ein Geländeteil verschwindet, "Rückgängig" legt es wieder hin
local function whisk(o)
  local data, side = o.getData(), state.sides[o.getGUID()]
  local ok, text = pcall(function() return o.call("onSave") end)
  if ok and type(text) == "string" and text ~= "" then data.LuaScriptState = text end
  destroyObject(o)
  pause()
  journal[#journal + 1] = { own = true, undo = function()
    local new = spawnObjectData({ data = data })
    pause()
    if new ~= nil and side then state.sides[new.getGUID()] = side end
  end }
end

--- Solche Marken, die auf dem Tisch liegen, nach ihrer Nummer
local function tokens(name)
  local list = {}
  for _, o in ipairs(getObjectsWithTag("Token")) do
    local n = o.getName():match("^" .. name .. " (%d+)$")
    if n and not isContainer(o) and o.getPosition().y > MIN_Y then list[#list + 1] = { o = o, n = tonumber(n) } end
  end
  table.sort(list, function(a, b) return a.n < b.n end)
  return list
end

--- Leere Felder neben dem Boss, die einem Gegner am nächsten liegen; er kann mehrere Felder einnehmen
local function around(board, fig)
  local best, list, known = 999, {}, {}
  for _, seat in ipairs(fig.seats or { fig.k }) do
    for _, k in ipairs(E.emptyNear(board, { k = seat, team = fig.team })) do
      local dist, near = E.rangeFrom(board, k), 998
      for _, f in ipairs(board.figs) do if f.team ~= fig.team and f.team ~= "N" and not f.dead and (dist[f.k] or 998) < near then near = dist[f.k] end end
      if near < best then best, list, known = near, {}, {} end
      if near == best and not known[k] then list[#list + 1], known[k] = k, true end
    end
  end
  return list
end

--- So viele Marken neben den Boss legen. Rückgabe: true, wenn ihr es selbst tun müsst
local function place(env, name, n, hp)
  local hands = false
  for _ = 1, n do
    local board = env.world.board
    local list, number = around(board, env.fig), 1
    if #list == 0 then
      say(tx("place_none"), GREY)
      break
    end
    for _, t in ipairs(tokens(name)) do if t.n == number then number = number + 1 end end
    local options, fields = onHexes(env.world.lat, list)
    local pick = decide(list, tx("ask_spawn", { name = env.fig.name, kind = name }), options, fields)
    if not pick then return false end -- abgebrochen
    local k = list[pick]
    actionLines[#actionLines + 1] = hexOutline(env.world.lat, k, GREEN, 0.75, 0.1, solids())
    showLines()
    local new = not hands and token(env.world, k, name, number, hp)
    if new then
      local f = readFigure(new, sheetInfo())
      f.k = k
      E.addFigure(board, f)
      say(tx("spawned", { name = env.fig.name, new = new.getName(), rank = "", tie = #list > 1 and state.random and tx("tie_hexes", { n = #list }) or "" }), GREEN)
    else
      hands, board.hex[k].token = true, true
      say(tx("token_hand", { kind = name, hp = hp and tx("token_hp", { n = hp }) or "" }), GOLD)
    end
  end
  return hands
end

--- Eier legen: so viele wie Helden
function DOES.eggs(env) return place(env, "Egg", env.world.players, 2 + math.ceil(level() / 2)) end

--- Die Eier schlüpfen: Aus jedem wird auf seinem Feld ein Night Demon
function DOES.hatch(env)
  local list, hands = tokens("Egg"), false
  if #list == 0 then say(tx("eggs_none"), GREY) end
  for _, t in ipairs(list) do
    local p = t.o.getPosition()
    local k, guid = hexAt(env.world, p.x, p.z), t.o.getGUID()
    if k then
      whisk(t.o)
      local board = env.world.board
      for i = #board.figs, 1, -1 do if board.figs[i].guid == guid then table.remove(board.figs, i) end end
      if board.occ[k] and board.occ[k].guid == guid then board.occ[k] = nil end
      if not SPAWN.at(env.world, env.fig, k, "Night Demon", "normal") then hands = true end
    end
  end
  return hands
end

-- ---------------------------------------------------------------- Der Elder Drake auf seinen Felsen

--- Die Felsen, auf denen er sitzen kann: Buchstabe -> { x, z, seats }, x und z = Mitte
local function perches(world)
  local list = {}
  for c, all in pairs(letters()) do
    for _, e in ipairs(all) do
      local hexes = terrainOf(e.o) == "obst" and footprint(world.lat, e.o) or {}
      if #hexes == 3 then
        local x, z, seats = 0, 0, {}
        for i, h in ipairs(hexes) do
          local a, b = hexToWorld(world.lat, h[1], h[2])
          x, z, seats[i] = x + a / 3, z + b / 3, E.key(h[1], h[2])
        end
        list[c] = { x = x, z = z, seats = seats }
      end
    end
  end
  return list
end

--- Zwei Zephyre beschwören und zum nächsten Felsen fliegen
function DOES.perch(env)
  local hands = place(env, "Zephyr", 2)
  if cancelled then return end
  local all, order, p = perches(env.world), env.a.o.order, env.fig.obj.getPosition()
  local now, near = nil, 9
  for i = 1, #order do
    local s = all[order:sub(i, i)]
    local d = s and (s.x - p.x) ^ 2 + (s.z - p.z) ^ 2 or 99
    if d < near then now, near = i, d end
  end
  local c = now and letterOf(order, now)
  local to = c and all[c]
  if not to then
    say(tx("mark_none", { name = env.fig.name, mark = c or order:sub(1, 1) }), GOLD)
    return true
  end
  carry(env.fig.obj, to.x, to.z, true)
  E.moveFigure(env.world.board, env.fig, to.seats[1])
  env.fig.seats, env.moved = to.seats, true
  say(tx("jumps", { name = env.fig.name, mark = c }), GREY)
  return hands
end

--- Wer mehrere Felder einnimmt, darf von jedem davon angreifen: Er tut es von dem, das seinen Zielen am nächsten liegt
function ACT.sit(board, fig, mode, att)
  local best, seat = nil, fig.k
  for _, k in ipairs(fig.seats) do
    E.moveFigure(board, fig, k)
    local ctx = E.focus(board, fig, mode, att)
    local r = ctx.focus and ctx.rank[ctx.focus]
    if r and (not best or E.rankLess(r, best)) then best, seat = r, k end
  end
  E.moveFigure(board, fig, seat)
end

-- Ein Zephyr läuft 2 Felder und greift mit der Zahl der Helden an, unmittelbar vor dem Drachen
local WINDS = { move = 2, atk = "C", range = 0, target = 1, cond = {}, extra = {} }
-- Werte für Marken, die handeln: Name -> Ausstattung(fig)
ACT.outfits = { Zephyr = function(fig) fig.stats, fig.type, fig.thing = WINDS, "Zephyr", nil end }

-- ---------------------------------------------------------------- Der Dark Rider kommt und geht

local RIDER = "abcdef"
--- Wer steht neben dem Plan und kommt mit seinem Zug darauf? Liste der Objekte
function ACT.waiting(group, world)
  local list, here = {}, {}
  if group.kind ~= "Dark Rider" or FH.on() or not letters().f then return list end
  for _, part in ipairs(world.parts) do for _, f in ipairs(part.board.figs) do here[f.guid] = true end end
  for _, o in ipairs(getObjectsWithTag("Enemy")) do
    if kindOf(o, sheetInfo()) == group.kind and not isContainer(o) and o.getPosition().y > MIN_Y and not here[o.getGUID()] and (readHp(o) or 1) > 0 then list[#list + 1] = o end
  end
  return list
end
--- Wer vor dem Boss handelt, kommt an den Anfang der Reihe, und wer noch neben dem Plan wartet, kommt dazu
function ACT.join(queue, group, world)
  for _, o in ipairs(ACT.waiting(group, world)) do queue[#queue + 1] = { guid = o.getGUID(), name = o.getName(), enter = true } end
  if group.kind ~= "Elder Drake" or #queue == 0 then return end
  for i, t in ipairs(tokens("Zephyr")) do table.insert(queue, i, { guid = t.o.getGUID(), name = t.o.getName(), actions = { M(0), A(0) }, outfit = "Zephyr" }) end
end

--- Er taucht auf: Das nächste markierte Feld oder das nächste freie daneben. Rückgabe: Figur und Teil des Plans. Hingestellt wird er erst in seinem Zug
function ACT.appear(world, o)
  local c = letterOf(RIDER, state.steps[o.getGUID()] or 0)
  local e = (letters()[c] or {})[1]
  for _, part in ipairs(e and world and world.parts or {}) do
    local k = hexAt(part, e.x, e.z)
    if k then
      local fig = readFigure(o, sheetInfo())
      local list = spotsAt(part.board, fig, k)
      if #list > 0 then
        fig.k, fig.enters = list[state.random and math.random(#list) or 1], c
        E.addFigure(part.board, fig)
        return fig, part
      end
    end
  end
end
--- Erste Handlung seines Zugs
function ACT.enter(world, fig)
  local p = fig.obj.getPosition()
  local before, guid = state.steps[fig.guid .. "/home"], fig.guid
  state.steps[guid .. "/home"] = { x = p.x, z = p.z }
  journal[#journal + 1] = { undo = function() state.steps[guid .. "/home"] = before end }
  count(fig.guid)
  say(tx("appears", { name = fig.name, mark = fig.enters }), GOLD)
  carryTo(world, fig, fig.k)
  fig.enters = nil
end
--- Nach einem Nahkampfangriff verschwindet er sofort wieder
function ACT.leaves(fig) return fig.type == "Dark Rider" and not FH.on() and letters().f ~= nil end
function LATER.leave(world, fig)
  local home = state.steps[fig.guid .. "/home"]
  if type(home) ~= "table" then
    -- links neben den Plan
    local x, z = 99, 0
    for k in pairs(world.board.hex) do x = math.min(x, (hexToWorld(world.lat, E.unkey(k)))) end
    home = { x = x - 3, z = z }
  end
  if world.board.occ[fig.k] == fig then world.board.occ[fig.k] = nil end
  say(tx("vanishes", { name = fig.name }), GOLD)
  local p, who, yaw = fig.obj.getPosition(), { guid = fig.guid, obj = fig.obj }, F.heading(fig.obj)
  journal[#journal + 1] = { own = true, fig = who, undo = function()
    local o = getObjectFromGUID(who.guid)
    if o == nil then return end
    carry(o, p.x, p.z)
    if F.is3D(o) then F.face(o, yaw) end
  end }
  carry(fig.obj, home.x, home.z)
  fig.gone = true
  return false
end

-- ---------------------------------------------------------------- The Betrayer bewegt die Helden

--- Helden und ihre Beschwörungen in der Reihenfolge ihrer Initiative
local function party(board, fig)
  local list = {}
  for _, f in ipairs(board.figs) do if f.team ~= fig.team and not f.helper and not f.monster and not f.dead then list[#list + 1] = f end end
  table.sort(list, function(a, b)
    local x, y = a.ini or 999, b.ini or 999
    if x ~= y then return x < y end
    return a.guid < b.guid
  end)
  return list
end

--- Eine andere Figur geht diesen Weg; "Rückgängig" stellt sie zurück
function ACT.march(world, t, path, style)
  local p, yaw, who, onTop = t.obj.getPosition(), F.heading(t.obj), { guid = t.guid, obj = t.obj }, world.board.hex[t.k] and world.board.hex[t.k].obst
  journal[#journal + 1] = { own = true, fig = who, undo = function()
    local o = getObjectFromGUID(who.guid)
    if o == nil then return end
    carry(o, p.x, p.z, onTop)
    if F.is3D(o) then
      F.face(o, yaw)
      F.shifted(o)
    end
  end }
  local line = { t.k }
  for _, k in ipairs(path) do line[#line + 1] = k end
  actionLines[#actionLines + 1] = lineBetween(world.lat, line, YELLOW, 0.1)
  showLines()
  walkTo(world, t, path, style or "walk")
  E.moveFigure(world.board, t, path[#path])
end

--- Kann sich diese Figur bewegen, wenn sie dazu gezwungen wird?
local function stuck(f)
  for _, c in ipairs({ "Immobilize", "Stun" }) do
    if f.cond[c] then
      say(tx("stuck", { name = f.name, what = c }), GREY)
      return true
    end
  end
  return false
end

--- Alle Helden und ihre Beschwörungen laufen n Felder, so weit vom Boss weg wie möglich
function DOES.flee(env)
  local world, fig, n = env.world, env.fig, env.a.o.n
  local board = world.board
  for _, f in ipairs(party(board, fig)) do
    if not stuck(f) then
      local paths, far, best, list = E.paths(board, f, "walk"), E.rangeFrom(board, fig.k), -1, {}
      for k, c in pairs(paths.cost) do
        local d = far[k] or 0
        if c <= n and d >= best then
          if d > best then best, list = d, {} end
          list[#list + 1] = k
        end
      end
      table.sort(list)
      local options, fields = onHexes(world.lat, list)
      local pick = decide(list, tx("ask_flee", { name = f.name, boss = fig.name }), options, fields)
      if not pick then return end -- abgebrochen
      if list[pick] ~= f.k then ACT.march(world, f, E.route({ paths = paths }, list[pick])) end
      say(tx("fled", { name = f.name, n = best }), GREY)
    end
  end
  env.moved = true
end

--- Alle Helden und ihre Beschwörungen kommen auf das nächste freie Feld neben dem Boss
function DOES.gather(env)
  local world, fig = env.world, env.fig
  local board = world.board
  for _, f in ipairs(party(board, fig)) do
    local list = E.beside(board, f, fig)
    if #list == 0 then say(tx("gather_none", { name = f.name }), GREY)
    elseif list[1] ~= f.k then
      local options, fields = onHexes(world.lat, list)
      local pick = decide(list, tx("ask_shove", { verb = fig.name, name = f.name }), options, fields)
      if not pick then return end -- abgebrochen
      local paths = E.paths(board, f, "walk")
      if paths.cost[list[pick]] then ACT.march(world, f, E.route({ paths = paths }, list[pick])) else ACT.march(world, f, { list[pick] }, "fly") end
      say(tx("gathered", { name = f.name, boss = fig.name }), GREY)
    end
  end
  env.moved = true
end

--- Der Held, der als Letzter mit zwei Karten handelt, steht bis zum Ende der Runde unter Gedankenkontrolle. Seinen Zug spielt ihr, seine Beschwörungen
--- greifen so lange die Helden an
function DOES.mind(env)
  local last = nil
  for _, f in ipairs(party(env.world.board, env.fig)) do if isHero(f) and f.shown and f.shown < 99 and (not last or (f.ini or 0) > (last.ini or 0)) then last = f end end
  if not last then
    broadcastToAll(tx("mind_open"), GOLD)
    return true
  end
  local before = state.steps.mind
  state.steps.mind = last.name
  journal[#journal + 1] = { undo = function() state.steps.mind = before end }
  broadcastToAll(tx("mind_now", { name = last.name }), GOLD)
  return true
end

-- ---------------------------------------------------------------- Bosse in Frosthaven

-- So heißt dieses Gelände in den Meldungen
local CALLED = { ["hazardous-terrain"] = "lay_spikes", ["icy-terrain"] = "lay_ice", ["difficult-terrain"] = "lay_rubble" }

--- Gegner des Bosses, die auf diesem Brett stehen
local function foesOf(board, fig)
  local list = {}
  for _, f in ipairs(board.figs) do if f.team ~= fig.team and f.team ~= "N" and not f.dead then list[#list + 1] = f end end
  return list
end

--- Zwei Figuren desselben Bosses, aber nur die eine handelt. Welche welche ist, wissen nur die Spieler
function DOES.only(env)
  local fig, id = env.fig, env.fig.guid .. "/no"
  if not state.steps[id] then
    local pick = ask(tx("ask_which", { name = fig.name }), { "1", "2" })
    if not pick then return end -- abgebrochen
    count(id, pick)
  end
  if state.steps[id] ~= env.a.o.n then
    say(tx("idle_now", { name = fig.name, n = state.steps[id] }), GREY)
    env.stop = true
  end
end

--- Von mehreren gleichen Figuren mit Buchstaben handelt nur eine: die erste aus dieser Reihe, die noch lebt
function DOES.letter(env)
  local first, mine = nil, nil
  for c in env.a.o.who:gmatch("%a") do
    for _, f in ipairs(env.world.board.figs) do
      for _, x in ipairs(not f.dead and (f.hp or 1) > 0 and plainName(f) == plainName(env.fig) and FH.letters(f.obj) or {}) do
        if x == c then first = first or f end
        if f == env.fig then mine = x end
      end
    end
  end
  if first and first ~= env.fig then
    say(tx("idle_now", { name = env.fig.name, n = mine or "?" }), GREY)
    env.stop = true
  end
end

--- Ein Plättchen gefährliches Gelände entsteht so nah wie möglich am nächsten Gegner. Danach leiden alle Gegner, die auf oder neben solchem Gelände stehen
function DOES.spikes(env)
  local world, fig = env.world, env.fig
  local board = world.board
  local dist, best, near = E.rangeFrom(board, fig.k), 999, {}
  for _, f in ipairs(foesOf(board, fig)) do
    local d = dist[f.k] or 999
    if d < best then best, near = d, {} end
    if d == best and d < 999 then near[#near + 1] = f end
  end
  if #near == 0 then return end
  local pick = 1
  if #near > 1 then
    local names, over = overHeads(near)
    pick = decide(near, tx("ask_focus", { name = fig.name }), names, over)
    if not pick then return end -- abgebrochen
  end
  local hands, free = false, E.emptyAround(board, near[pick].k)
  if #free > 0 then
    local options, fields = onHexes(world.lat, free)
    local at = decide(free, tx("ask_lay", { name = fig.name, what = tx("lay_spikes") }), options, fields)
    if not at then return end -- abgebrochen
    local k = free[at]
    actionLines[#actionLines + 1] = hexOutline(world.lat, k, GREEN, 0.75, 0.1, solids())
    showLines()
    if TRAP.tile(world, k, "hazardous-terrain", "Ice Spikes") then say(tx("laid", { name = fig.name, what = tx("lay_spikes"), tie = "" }), GREEN)
    else
      say(tx("lay_hand", { what = tx("lay_spikes") }), GOLD)
      hands = true
    end
    board.hex[k].hazard = true
  end
  local list = {}
  for _, f in ipairs(foesOf(board, fig)) do
    local beside = board.hex[f.k].hazard
    for _, k in pairs(board.geo.nb[f.k] or {}) do if board.hex[k] and board.hex[k].hazard then beside = true end end
    if beside then list[#list + 1] = f end
  end
  return ACT.harm(list, FH.damage("terrain") or 0, tx("hazard_why")) or hands
end

--- Nach dem Angriff: Auf allen Feldern neben den Zielen, auf denen noch nichts liegt, entsteht dieses Gelände. hurt = wer dort steht, erleidet Schaden
function DOES.tiles(env)
  local o, spots = env.a.o, {}
  for _, f in ipairs(env.fresh and lastMove.hits or {}) do spots[#spots + 1] = { hexToWorld(env.world.lat, E.unkey(f.k)) } end
  if #spots == 0 then return end
  env.put("tiles", { spots = spots, kind = o.kind, name = o.name, n = o.hurt and math.max(0, env.world.players - 1 + (env.group.use.fire and 1 or 0)) or 0, why = env.fig.name })
end
function LATER.tiles(world, fig, a)
  local board, done, hands, list = world.board, {}, false, {}
  for _, p in ipairs(a.spots) do
    local k = hexAt(world, p[1], p[2])
    for _, n in pairs(k and board.geo.nb[k] or {}) do
      local h = board.hex[n]
      if h and not done[n] and not (h.blocked or h.obst or h.trap or h.hazard or h.diff or h.ice or h.water or h.conn or h.token) then
        done[n] = true
        if not hands and not TRAP.tile(world, n, a.kind, a.name) then hands = true end
        if hands then actionLines[#actionLines + 1] = hexOutline(world.lat, n, GREEN, 0.75, 0.1, solids()) end
        if a.kind == "icy-terrain" then h.ice = true else h.hazard = true end
        local f = board.occ[n]
        if f and f.team ~= fig.team and f.team ~= "N" and not f.dead then list[#list + 1] = f end
      end
    end
  end
  showLines()
  if hands then say(tx("lay_hand", { what = tx(CALLED[a.kind]) }), GOLD) elseif next(done) then say(tx("laid", { name = a.why, what = tx(CALLED[a.kind]), tie = "" }), GREEN) end
  if a.n > 0 and #list > 0 and ACT.harm(list, a.n, a.why) then hands = true end
  return hands
end

--- Das nächste Piranha Pig stirbt, und wer neben seinem Feld steht, leidet wie in einer Falle
function DOES.pig(env) env.put("pig", {}) end
function LATER.pig(world, fig)
  local board = world.board
  local dist, best, near = E.rangeFrom(board, fig.k), 999, {}
  for _, f in ipairs(board.figs) do
    local d = f.type == "Piranha Pig" and f.team == fig.team and not f.dead and dist[f.k] or 999
    if d < best then best, near = d, {} end
    if d == best and d < 999 then near[#near + 1] = f end
  end
  if #near == 0 then return false end
  local names, over = overHeads(near)
  local pick = decide(near, tx("ask_victim", { name = fig.name }), names, over)
  if not pick then return false end -- abgebrochen
  local pig, list = near[pick], {}
  for _, f in ipairs(foesOf(board, fig)) do if E.rangeFrom(board, pig.k)[f.k] == 1 then list[#list + 1] = f end end
  if state.effects and hitPoints(pig, -(pig.hp or 0)) then broadcastToAll(tx("killed", { name = pig.name, why = fig.name }), GOLD) else broadcastToAll(tx("die_hand", { name = pig.name }), GOLD) end
  return ACT.harm(list, FH.damage("trap") or 0, pig.name) or not state.effects
end

--- Weitere Figuren, die der Mod neben den Plan gestellt hat, kommen auf die markierten Felder. at = Buchstaben bei zwei, drei und vier Helden
function DOES.sparks(env)
  local world, hands = env.world, false
  local board, want = world.board, env.a.o.at[math.max(1, math.min(3, env.world.players - 1))]
  for c in want:gmatch("%a") do
    local e, spare = (letters()[c] or {})[1], nil
    local k = e and hexAt(world, e.x, e.z)
    for _, o in ipairs(allObjects()) do
      local p = o.getPosition()
      if not spare and trim(o.getName()) == env.a.o.name and not isContainer(o) and p.y > MIN_Y and not hexAt(world, p.x, p.z) then spare = o end
    end
    local list = k and spotsAt(board, {}, k) or {}
    if not spare or #list == 0 then
      say(tx("spark_hand", { kind = env.a.o.name, mark = c }), GOLD)
      hands = true
    else
      local options, fields = onHexes(world.lat, list)
      local pick = decide(list, tx("ask_spawn", { name = env.fig.name, kind = env.a.o.name }), options, fields)
      if not pick then return end -- abgebrochen
      local p, who = spare.getPosition(), { guid = spare.getGUID(), obj = spare }
      journal[#journal + 1] = { own = true, fig = who, undo = function()
        local o = getObjectFromGUID(who.guid)
        if o ~= nil then carry(o, p.x, p.z) end
      end }
      local x, z = hexToWorld(world.lat, E.unkey(list[pick]))
      carry(spare, x, z)
      local f = readFigure(spare, sheetInfo())
      f.k = list[pick]
      E.addFigure(board, f)
      say(tx("spark", { kind = env.a.o.name, mark = c }), GREEN)
    end
  end
  return hands
end

--- Jeder Gegner rückt ein Feld auf den nächsten freien Durchgang zu, auch wer sich selbst nicht bewegen kann
function DOES.drift(env)
  local world = env.world
  local board = world.board
  for _, f in ipairs(foesOf(board, env.fig)) do
    local dist, best, goals, steps = E.rangeFrom(board, f.k), 999, {}, {}
    for k, h in pairs(board.hex) do
      local d = h.conn and not h.blocked and not h.obst and not board.occ[k] and dist[k] or 999
      if d < best then best, goals = d, {} end
      if d == best and d < 999 then goals[#goals + 1] = k end
    end
    for _, k in pairs(board.geo.nb[f.k] or {}) do
      local h, near = board.hex[k], false
      for _, goal in ipairs(goals) do if (E.rangeFrom(board, goal)[k] or 999) < best then near = true end end
      if near and h and not h.blocked and not h.obst and not board.occ[k] and not f.thing and not f.still then steps[#steps + 1] = k end
    end
    table.sort(steps)
    if #steps > 0 then
      local options, fields = onHexes(world.lat, steps)
      local pick = decide(steps, tx("ask_shove", { verb = env.fig.name, name = f.name }), options, fields)
      if not pick then return end -- abgebrochen
      if slide(world, f, { steps[pick] }) then env.hands = true end
      if cancelled then return end
      say(tx("drifted", { name = f.name }), GREY)
    end
  end
  env.moved = true
end

--- Ein Zusatz, der drei Elemente auf einmal verbraucht: ein bestimmtes und zwei beliebige. Ob sie da sind, steht seit Beginn der Gruppe fest
function DOES.mix(env)
  if (env.group.mixed or {})[env.a] then env.tell(env.a.o.s) else say(tx("mix_none", { el = tx(env.a.o.el) }), GREY) end
end
--- Zu Beginn der Gruppe: Welche dieser Zusätze lassen sich bezahlen?
function ACT.pay(group)
  group.mixed = {}
  for _, a in ipairs(group.actions) do
    if a.t == "boss" and a.v == "mix" then
      local list = {}
      for _, el in ipairs({ "fire", "ice", "air", "earth", "light", "dark" }) do
        local there, charged = elementToken(el)
        if there and charged and not group.use[el] then if el == a.o.el then list.main = true else list[#list + 1] = el end end
      end
      if list.main and #list >= 2 then
        group.mixed[a], group.use[a.o.el] = true, true
        for i = 1, 2 do
          local names = {}
          for j, el in ipairs(list) do names[j] = tx(el) end
          local pick = #list > 3 - i and decide(list, tx("ask_element", { kind = group.kind }), names) or 1
          if cancelled then return end
          group.use[table.remove(list, pick)] = true
        end
      end
    end
  end
end

--- Die leuchtende Kugel des Szenarios wird geheilt; steht sie nicht mehr, heilt sich der Boss selbst
function DOES.orb(env)
  local n, orb = math.ceil((level() + 3) * env.world.players / 2), env.fig
  for _, f in ipairs(env.world.board.figs) do if f.name == "Glowing Orb" and (f.hp or 0) > 0 then orb = f end end
  if not state.effects then
    broadcastToAll(tx("heal_say", { name = env.fig.name, who = orb.name, n = n, more = "" }), GREEN)
    return true
  end
  say(tx("heal_done", { name = env.fig.name, who = orb.name, n = n, result = healFigure(orb, n), tie = "" }), GREEN)
end

--- Zielmarken, die ihr selbst auf den Plan gelegt habt: { o, k }. Sie tragen Zahlen, keine Buchstaben
local function carvings(world)
  local list = {}
  for _, o in ipairs(getObjectsWithTag("Token")) do
    local p = o.getPosition()
    local k = not isContainer(o) and p.y > MIN_Y and not trim(o.getName()):find("^%a$") and hexAt(world, p.x, p.z)
    if k then list[#list + 1] = { o = o, k = k } end
  end
  return list
end
--- Teleport neben die am weitesten entfernte Marke, die danach zerstört ist
function DOES.warp(env)
  local world, fig = env.world, env.fig
  local dist, best, far = E.rangeFrom(world.board, fig.k), -1, {}
  for _, c in ipairs(carvings(world)) do
    local d = dist[c.k] or -1
    if d > best then best, far = d, {} end
    if d == best and d >= 0 then far[#far + 1] = c end
  end
  if #far == 0 then
    say(tx("carving_none", { name = fig.name }), GREY)
    return
  end
  local keys = {}
  for i, c in ipairs(far) do keys[i] = c.k end
  local options, fields = onHexes(world.lat, keys)
  local pick = decide(far, tx("ask_hop", { name = fig.name }), options, fields)
  if not pick then return end -- abgebrochen
  local spots = E.beside(world.board, fig, { k = far[pick].k })
  if #spots > 0 and spots[1] ~= fig.k then
    options, fields = onHexes(world.lat, spots)
    local at = decide(spots, tx("ask_hop", { name = fig.name }), options, fields)
    if not at then return end -- abgebrochen
    hop(env, spots[at])
    if cancelled then return end
  end
  say(tx("carving_gone", { name = fig.name, n = 1 }), GREEN)
  whisk(far[pick].o)
  env.moved = true
end
--- Alle Marken neben dem Boss sind zerstört
function DOES.crush(env)
  local dist, count_ = E.rangeFrom(env.world.board, env.fig.k), 0
  for _, c in ipairs(carvings(env.world)) do
    if dist[c.k] == 1 then
      whisk(c.o)
      count_ = count_ + 1
    end
  end
  say(tx(count_ > 0 and "carving_gone" or "carving_none", { name = env.fig.name, n = count_ }), GREY)
end

--- Wer auf einer Druckplatte steht, leidet wie in einer Falle
function DOES.plates(env)
  local plates, list = {}, {}
  for _, o in ipairs(getObjectsWithTag("Terrain")) do
    local p = o.getPosition()
    local k = trim(o.getName()) == "Pressure Plate" and not isContainer(o) and p.y > MIN_Y and hexAt(env.world, p.x, p.z)
    if k then plates[k] = true end
  end
  for _, f in ipairs(env.world.board.figs) do if plates[f.k] and isHero(f) and not f.dead then list[#list + 1] = f end end
  if #list > 0 then env.put("harm", { who = ACT.names(list), n = FH.damage("trap") or 0, why = "Pressure Plate" }) end
end

--- Unter jedem Helden entsteht schwieriges Gelände; war dort schon welches, wird es gefährlich. Am Ende der Runde erinnert der Würfel an den Schaden für
--- alle, die den Boss nicht angegriffen haben
function DOES.ground(env)
  local world, hands = env.world, false
  local board = world.board
  for _, f in ipairs(party(board, env.fig)) do
    local h = board.hex[f.k]
    if isHero(f) and not h.obst and not h.trap and not h.hazard then
      local worse = h.diff
      for _, o in ipairs(worse and getObjectsWithTag("Terrain") or {}) do
        local p = o.getPosition()
        if not isContainer(o) and p.y > MIN_Y and terrainOf(o) == "diff" and hexAt(world, p.x, p.z) == f.k then whisk(o) break end
      end
      local kind, name = "difficult-terrain", "Rubble"
      if worse then kind, name = "hazardous-terrain", "Ice Spikes" end
      local what = tx(CALLED[kind])
      if TRAP.tile(world, f.k, kind, name) then say(tx("under", { name = f.name, what = what }), GREEN)
      else
        say(tx("under_hand", { name = f.name, what = what }), GOLD)
        hands = true
      end
      if worse then h.hazard, h.diff = true, nil else h.diff = true end
    end
  end
  local before = state.steps.dusk
  state.steps.dusk = { name = env.fig.name, n = FH.damage("trap") }
  journal[#journal + 1] = { undo = function() state.steps.dusk = before end }
  return hands
end

--- Steht der Schrank mit diesem Buchstaben noch? Jeder gibt The Relic einen Vorteil
local function cabinet(c)
  local e = (letters()[c] or {})[1]
  for _, o in ipairs(e and getObjectsWithTag("Terrain") or {}) do
    local p = o.getPosition()
    if trim(o.getName()) == "Metal Cabinet" and not isContainer(o) and (p.x - e.x) ^ 2 + (p.z - e.z) ^ 2 < 0.6 and (readHp(o) or 0) > 0 then return true end
  end
  return false
end
--- Was der Boss zu Beginn seines Zugs bekommt
function ACT.begins(fig)
  if fig.type ~= "The Relic" or not cabinet("b") then return end
  local n = math.ceil(1 + level() / 2)
  say(tx("cabinet_b", { name = fig.name, n = n }) .. mark({ fig }, MARK.shield, n), GREEN)
end
--- Was sein Angriff beim Fokus zusätzlich bewirkt
function ACT.marks(fig, target, focus)
  if fig.type ~= "The Relic" or target ~= focus or not cabinet("a") then return end
  say(tx("cabinet_a", { name = target.name }) .. (spread({ target }, { "Immobilize" })), GREEN)
end

-- ---------------------------------------------------------------- Anbindung an den Zug

--- Spezialaktion n eines Bosses, mit eingesetzten Werten. Steht in s ein #, kommt dort die ausgerechnete Zahl hin
function ACT.special(kind, n)
  -- im anderen Szenario des Prime Demon gibt es keinen Altar, dort läuft er nur und schlägt zu
  if kind == "Prime Demon" and not FH.on() and not altarHere() then return { M(0), A(0) } end
  -- nur in Szenario 77 stirbt dabei ein Piranha Pig
  if kind == "Fish King" and FH.on() and (FH.notes(true).scenario or "fh-77") == "fh-77" then kind = "Fish King Scenario 77" end
  if kind == "The Relic" and FH.on() and n == 1 and cabinet("c") then return { { t = "focus", v = "far", o = {} }, M(2), A(0, { through = true }) } end
  if kind == "The Relic" and FH.on() and n == 2 and cabinet("d") then return { X("Beschwören: Ruined Machine (je nach Spielerzahl: nn/ne/ee)") } end
  local list, l, c = {}, nil, nil
  for _, a in ipairs(((FH.on() and D.fh.boss or D.boss)[kind] or {})[n] or {}) do
    if a.n then
      l, c = l or level(), c or players()
      local copy = {}
      for k, v in pairs(a) do copy[k] = v end
      if a.s then copy.s = a.s:gsub("#", tostring(math.floor(a.n(l, c)))) else copy.v = math.floor(a.n(l, c)) end
      copy.n, a = nil, copy
    end
    list[#list + 1] = a
  end
  return #list > 0 and list or nil
end

--- Aktion eines Bosses ausführen
function ACT.run(env) return DOES[env.a.v](env) end

--- Die Runde ist vorbei
function ACT.round()
  local dusk = state.steps.dusk
  state.steps.mind, state.steps.dusk = nil, nil
  if dusk then broadcastToAll(tx("dusk", { name = dusk.name, n = dusk.n or "?" }), GOLD) end
end

end
