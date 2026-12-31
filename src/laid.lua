-- ============================================================================
-- AUSLIEGENDE KARTEN UND GEGENSTÄNDE DER SPIELER
-- ============================================================================
-- Manche Karten der Spieler verändern den Zug eines Monsters: die Dooms des Doomstalkers und andere Karten, die eine Klassenmarke auf einen Gegner legen,
-- dazu alles, was im aktiven Bereich einer Spielermatte liegt. Auch ein paar Gegenstände wirken dauerhaft. Was die Helden als Antwort auf einen
-- Angriff tun (Schild, Vergeltung, Rüstungen), bleibt bei den Spielern.
do -- eigener Block: Lua erlaubt nur 200 lokale Namen auf einmal

--- Name ohne Nummer und Satzzeichen: "Race to the Grave (09)" -> "racetothegrave"
local function plain(s) return (((s or ""):gsub("%s*%([^%)]*%)%s*$", "")):lower():gsub("[^a-z]", "")) end
local function known(list)
  local t = {}
  for name, e in pairs(list) do
    e.name = name
    t[plain(name)] = e
  end
  return t
end

-- Dooms. hurt = Schaden zu Beginn jedes Zugs, less = Abzug auf Bewegung, Angriff und Reichweite, fall = wirkt beim Tod, pain = wirkt bei jedem Schaden;
-- die übrigen gelten nur in den Zügen der Spieler. both = auch die obere Hälfte bleibt liegen, die Karte ist also nicht sicher ein Doom
local DOOM = known({
  ["Race to the Grave"] = { hurt = 2 }, ["Crippling Noose"] = { less = 1 }, ["Sap Life"] = { pain = true, both = true },
  ["Detonation"] = { fall = true }, ["Darkened Skies"] = { fall = true }, ["Rising Momentum"] = { fall = true }, ["Frightening Curse"] = { fall = true, both = true },
  ["Felling Swoop"] = { fall = true, both = true }, ["Vital Charge"] = { fall = true, both = true }, ["Nature's Hunger"] = { fall = true, both = true },
  ["Multi-Pronged Assault"] = {}, ["Singular Focus"] = {}, ["Crashing Wave"] = {}, ["Rain of Arrows"] = { both = true }, ["The Hunt Begins"] = { both = true },
  ["Expose"] = { both = true }, ["Predator and Prey"] = { both = true }, ["Inescapable Fate"] = { both = true },
})
-- Wirkungen im aktiven Bereich, für den Helden, dem die Karte gehört. shade = Angriffe auf ihn haben Nachteil (summons = auf seine Beschwörungen auch,
-- reach = auf Verbündete im Umkreis auch, only = nur auf seine Beschwörungen), all = alle Angriffe der Gegner haben Nachteil, plus = Angriffe auf ihn
-- sind stärker, minus = Gegner im Umkreis (reach) greifen schwächer an, taunt = er zieht Angriffe auf angrenzende Verbündete auf sich (reach = nur von
-- Gegnern im Umkreis, only = nur Angriffe auf seine Beschwörungen), clean = niemand auf seiner Seite bekommt schlechte Zustände, immune = er bekommt
-- diese nicht, firm = er lässt sich nicht stoßen oder ziehen.
-- Beim Bewegen: sting = Schaden für Gegner, die ein Feld neben ihm betreten (every = auch von einem anderen Nachbarfeld aus), shadow = Wound für
-- Gegner, die ein Feld mit einer Schattenmarke betreten, stab = er greift Gegner an, die neben ihm stehen bleiben, snare = eine Falle neben dem Feld,
-- auf dem ein Gegner stehen bleibt, löst aus, again = eine ausgelöste Falle entsteht daneben noch einmal, halb so stark, traps = Fallen wirken auch
-- auf Fliegende und Springende, spare = der nächste Schaden durch gefährliches Gelände entfällt. Nach einem Angriff auf ihn (oder seine
-- Beschwörungen): venom = Poison für den Angreifer oder 1 Schaden, spite = Curse für einen Angreifer neben ihm, mirror = er bekommt dieselben Zustände.
-- half = auch die andere Hälfte der Karte bleibt liegen oder die Wirkung hängt an einem Element: dann wird gefragt, ob sie gilt
local AURA = known({
  ["Provoking Roar"] = { taunt = true }, ["Disorienting Dirge"] = { all = true }, ["Dancing Shadows"] = { shade = true }, ["Terror Blade"] = { shade = true },
  ["Shiny Distraction"] = { shade = true, half = "w_shade" }, ["Scattered Terror"] = { shade = true }, ["Encompassing Shadow"] = { shade = true },
  ["Living Night"] = { shade = true, summons = true, half = "w_shade" }, ["Engulfing Radiance"] = { shade = true, reach = 4 },
  ["Reckless Offensive"] = { plus = 1, melee = true }, ["Battlefield Medicine"] = { clean = true },
  ["Melted Armor"] = { plus = 1 },
  -- Frosthaven
  ["Deflecting Maneuver"] = { shade = true, half = "w_shade" }, ["Mighty Claws"] = { shade = true, half = "w_shade" }, ["Hornet Stingers"] = { shade = true },
  ["Transparency"] = { shade = true }, ["The Night Takes Shape"] = { shade = true, only = true }, ["Stoic Vigilance"] = { taunt = true, reach = 3, half = "w_taunt" },
  ["Interference"] = { taunt = true, only = true }, ["Voice of Salvation"] = { minus = 1, reach = 3, half = "w_minus" }, ["Veil of Protection"] = { immune = { Curse = true } },
  ["Dug In"] = { firm = true, half = "w_firm" }, ["Set for the Charge"] = { sting = 2 }, ["Against All Odds"] = { sting = 3, every = true, slots = true },
  ["Anger of the Dead"] = { shadow = true }, ["Stab Them All"] = { stab = true }, ["Unavoidable Outcome"] = { snare = true, once = true },
  ["Persistent Pitfalls"] = { again = true }, ["Grasping Hazards"] = { traps = true }, ["Return to the Source"] = { spare = true, once = true },
  ["Putrid Cloud"] = { venom = true }, ["Coalescing Darkness"] = { spite = true }, ["Chained by Despair"] = { mirror = true, half = "w_mirror" },
})
-- Marke auf einem Gegner: er handelt gegen die eigene Seite, von selbst oder von den Spielern gesteuert
local CONTROL = known({ ["Hostile Takeover"] = {}, ["Domination"] = { hand = true }, ["Long Con"] = { hand = true } })
-- Marke auf einem fliegenden Gegner: er fliegt nicht mehr. alone = dafür genügt die Marke, die Karte liegt nicht mehr da
local GROUND = known({ ["Bone Breaker"] = { alone = "Berserker" }, ["Spring Loaded"] = {} })
-- Gegenstände, die ein Held trägt. last = für den Fokus gilt Initiative 99, firm = lässt sich nicht stoßen oder ziehen, immune und swap = Zustände, die er
-- nicht oder anders bekommt, ring = der Spieler darf einem Monster ein Element wegnehmen
local WORN = known({
  ["Flea-Bitten Shawl"] = { last = true }, ["Heavy Greaves"] = { firm = true }, ["Heavy Basinet"] = { immune = { Stun = true, Muddle = true } },
  ["Protective Charm"] = { immune = { Poison = true, Wound = true } }, ["Drakescale Armor"] = { immune = { Poison = true, Wound = true } },
  ["Drakescale Helm"] = { swap = { Muddle = "Strengthen" } }, ["Dampening Ring"] = { ring = true },
  -- Frosthaven. round = wirkt in der Runde, in der jemand den Gegenstand umdreht oder quer legt: mist = alle Fernkampfangriffe haben Nachteil und
  -- Reichweite -1, first = für den Fokus der Monster zuerst an der Reihe, bell = ein Monster sieht nur noch diesen Helden, scale = Angriffe von Lurkern
  -- auf ihn -3, stone = ein Element bekommen die Monster nicht. card = wirkt auf einem Monster mit der Marke der Klasse: Angriff -1.
  -- react = darf eingesetzt werden, sobald ein Gegner neben dem Helden stehen bleibt
  ["Decanter of Mists"] = { round = "mist" }, ["Lightning Rod"] = { round = "first" }, ["Enticing Bell"] = { round = "bell" }, ["Tanjo"] = { round = "scale" },
  ["Elemental Stone"] = { round = "stone" }, ["White Card"] = { card = true }, ["Cloak of Warding"] = { react = "w_push" }, ["Parrying Gauntlet"] = { react = "w_parry" },
})
local BAD = { Poison = true, Wound = true, Muddle = true, Immobilize = true, Disarm = true, Stun = true, Curse = true, Bane = true, Brittle = true, Impair = true }

--- Wo auf einer Spielermatte liegt etwas? "active", "played", "pile" (Ablage und verloren) oder "other"
local function zoneOn(mat, p)
  local l = mat.positionToLocal({ p.x, p.y, p.z })
  if FH.on() then
    if l.z < -0.55 then return "played" elseif l.z < -0.26 then return "active" end
    return math.abs(l.z + 0.126) < 0.13 and math.abs(math.abs(l.x) - 0.318) < 0.13 and "pile" or "other"
  end
  if l.z < -0.42 and l.x < 0.4 then return "active" end
  return math.abs(l.z - 0.105) < 0.25 and (math.abs(l.x - 0.581) < 0.25 or math.abs(l.x + 1.133) < 0.25) and "pile" or "other"
end

local found, at = nil, -99
--- Offen ausliegende Karten, die der Würfel kennt: { key, name, zone, class }. class = Klasse der Matte, auf der sie liegt, sonst die auf der Karte
local function look()
  if found and Time.time - at < 1 and Time.time >= at then return found end
  local list, mats, fields, homes, cards = {}, {}, {}, {}, {}
  for _, o in ipairs(allObjects()) do
    local name = trim(o.getName())
    if name == "Player Mat" and not isContainer(o) then mats[#mats + 1] = o
    elseif name == "Play Area" and not isContainer(o) then fields[#fields + 1] = o
    elseif name == "Character Mat" then homes[#homes + 1] = o
    elseif objType(o) == "Card" and (not o.is_face_down or FH.on() and hasTag(o, "Item")) then
      local key = plain(name)
      if (DOOM[key] or AURA[key] or CONTROL[key] or GROUND[key] or WORN[key]) and o.getPosition().y > MIN_Y then
        -- used = verbraucht (umgedreht) oder erschöpft (quer gelegt)
        local down, across = o.is_face_down == true, math.abs((o.getRotation().y + 90) % 180 - 90) > 45
        cards[#cards + 1] = { o = o, key = key, name = name, down = down, used = down or across }
      end
    end
  end
  local function over(area, p)
    local c, s = area.getPosition(), area.getBounds().size
    return math.abs(p.x - c.x) <= s.x / 2 and math.abs(p.z - c.z) <= s.z / 2
  end
  local owner = {}
  for _, c in ipairs(cards) do
    local p = c.o.getPosition()
    c.class = trim(c.o.getDescription())
    for _, m in ipairs(mats) do
      if not c.zone and over(m, p) then
        c.zone = zoneOn(m, p)
        if owner[m] == nil then
          owner[m] = FH.on() and FH.classAt(m) or false
          for _, h in ipairs(homes) do if not FH.on() and over(m, h.getPosition()) then owner[m] = trim(h.getDescription()) end end
        end
        c.on = owner[m] or nil
      end
    end
    for _, f in ipairs(fields) do if not c.zone and over(f, p) then c.zone = "played" end end
    if c.zone then list[#list + 1] = c end
  end
  found, at = list, Time.time
  return list
end

--- Gehört diese Karte zu der Klasse? Auf den Karten steht Volk und Klasse, z. B. "Orchid Doomstalker"
local function ofClass(c, class) return #class > 0 and (c.class:sub(-#class) == class or c.on == class) end

-- Aktiver Bereich vor dem Rest der Matte, dann erst die Karten dieser Runde. Von der Ablage zählt eine Karte nur, wenn schon die Marke zeigt, dass sie gilt
local LYING = { "active", "other", "played" }
local ANYWHERE = { "active", "other", "played", "pile" }
--- Karten einer Liste, die im besten dieser Bereiche liegen
local function best(list, class, zones)
  for _, zone in ipairs(zones) do
    local t = {}
    for _, c in ipairs(look()) do if c.zone == zone and list[c.key] and (not class or ofClass(c, class)) then t[#t + 1] = c end end
    if #t > 0 then return t end
  end
  return {}
end

--- Trägt die Figur die Marke dieser Klasse? Der Mod führt sie wie einen Zustand
local function marked(fig, class) return fig.cond["Tracker" .. class] ~= nil or fig.cond["Tracker " .. class] ~= nil end

--- Welche Dooms liegen auf dem Monster? ask = nachfragen, wenn mehrere in Frage kommen
local function doomsOn(fig, asking)
  local cards, sure, names, bites = best(DOOM, "Doomstalker", LYING), {}, {}, false
  for _, c in ipairs(cards) do if not DOOM[c.key].both then sure[#sure + 1] = c end end
  if #sure > 0 then cards = sure end
  if #cards < 2 then return cards end
  for _, c in ipairs(cards) do
    local e = DOOM[c.key]
    bites = bites or e.hurt ~= nil or e.less ~= nil
    names[#names + 1] = e.name
  end
  -- mehrere Karten: solange keine davon den Zug des Monsters ändert, ist es gleich, welche gilt
  if not bites then return cards end
  table.sort(cards, function(a, b) return a.key < b.key end)
  table.sort(names)
  local id = table.concat(names, "|")
  local before = state.dooms[fig.guid]
  if before and before.id == id then
    local t = {}
    for _, c in ipairs(cards) do if before.pick[c.key] then t[#t + 1] = c end end
    return t
  end
  if not asking then return {} end
  local options = {}
  for i, c in ipairs(cards) do options[i] = DOOM[c.key].name end
  if #cards == 2 then options[3] = tx("both") end
  options[#options + 1] = tx("none_of")
  local n = ask(tx("ask_doom", { name = fig.name }), options)
  if not n then return {} end -- abgebrochen
  local pick, t = {}, {}
  for i, c in ipairs(cards) do if i == n or n == 3 and #cards == 2 then pick[c.key], t[#t + 1] = true, c end end
  state.dooms[fig.guid] = { id = id, pick = pick }
  return t
end

--- Was gilt für das Monster in diesem Zug? hurt = Liste { n, name }, less = Abzug, control = { name, class, hand }, ground = Kartenname.
--- quiet = kein Hinweis, wenn zu einer Marke keine Karte daliegt
function LAID.on(fig, quiet, board)
  local r = { hurt = {} }
  for _, f in ipairs(board and board.figs or {}) do
    if f.summon and f.team ~= fig.team and not f.dead and plainName(f) == "Banner of Doom" and (E.rangeFrom(board, f.k)[fig.k] or 99) <= 4 and E.los(board, f.k, fig.k) then
      r.hurt[#r.hurt + 1] = { n = 1, name = f.name }
    end
  end
  if marked(fig, "Doomstalker") then
    local dooms = doomsOn(fig, true)
    for _, c in ipairs(dooms) do
      local e = DOOM[c.key]
      if e.hurt then r.hurt[#r.hurt + 1] = { n = e.hurt, name = e.name } end
      if e.less then r.less, r.lessBy = (r.less or 0) + e.less, e.name end
    end
    if not quiet and #dooms == 0 and #best(DOOM, "Doomstalker", LYING) == 0 then say(tx("doom_unknown", { name = fig.name }), GREY) end
  else state.dooms[fig.guid] = nil end -- die Marke ist weg: eine neue kann ein anderer Doom sein
  for tracker in pairs(fig.cond) do
    local class = tracker:match("^Tracker%s*(.+)$")
    if class then
      local c = best(CONTROL, class, ANYWHERE)[1]
      if c then r.control = { name = CONTROL[c.key].name, class = class, hand = CONTROL[c.key].hand } end
      if fig.stats and fig.stats.fly then
        local g = best(GROUND, class, LYING)[1]
        if g then r.ground = GROUND[g.key].name end
        for _, e in pairs(GROUND) do if e.alone == class then r.ground = e.name end end
      end
    end
  end
  return r
end

--- Ein Monster mit Doom ist im eigenen Zug gestorben oder hat Schaden genommen: Manche Dooms wirken genau dann
function LAID.remind(fig, what)
  if not fig.monster or not marked(fig, "Doomstalker") then return end
  for _, c in ipairs(doomsOn(fig, false)) do
    if DOOM[c.key][what] then broadcastToAll(tx(what == "fall" and "doom_fall" or "doom_pain", { name = fig.name, card = DOOM[c.key].name }), GOLD) end
  end
end

--- Karten mit Wirkung im aktiven Bereich, dazu der Held, dem sie gehören: { e, hero, guid }. what = nur die mit dieser Wirkung,
--- matters(e, hero) = kommt es gerade darauf an? Nur dann wird gefragt, ob sie gilt
local function auras(figs, what, matters)
  local list = {}
  for _, c in ipairs(best(AURA, nil, { "active" })) do
    local e, hero = AURA[c.key], nil
    for _, f in ipairs(what and not e[what] and {} or figs) do if not f.monster and not f.summon and hasTag(f.obj, "Character") and ofClass(c, f.name) and (not hero or #f.name > #hero.name) then hero = f end end
    local valid = hero ~= nil
    if valid and e.half then
      -- auch die andere Hälfte dieser Karte bleibt liegen: fragen. Ein Nein gilt, solange sie dort liegt, ein Ja nur für die Runde
      local id = c.key
      if state.halves[id] == nil and (not matters or matters(e, hero)) then
        local n = ask(tx("ask_half", { card = e.name, what = tx(e.half, { hero = hero.name }) }), { tx("yes"), tx("no") })
        if n then state.halves[id] = n == 1 end
      end
      valid = state.halves[id] == true
    end
    -- einmalige Wirkung schon verbraucht: die Karte liegt nur noch da, bis sie jemand wegräumt
    local guid = c.o.getGUID()
    if valid and not (e.once and state.used[guid]) then list[#list + 1] = { e = e, hero = hero, guid = guid } end
  end
  return list
end

--- Schützt oder trifft die Karte dieses Ziel? Der Held selbst, bei manchen auch oder nur seine Beschwörungen
local function covers(e, hero, t)
  if t == hero then return not e.only end
  return (e.summons or e.only or e.venom) and t.summon and D.ownerOf(plainName(t)) == hero.name or false
end

--- Muss der Angriff auf dieses Ziel stattdessen den Helden treffen?
local function lures(world, fig, e, hero, t)
  if hero.dead or t == hero or t.team ~= hero.team or e.only and not covers(e, hero, t) then return false end
  local near = E.rangeFrom(world.board, hero.k)
  return near[t.k] == 1 and (near[fig.k] or 99) <= (e.reach or 99)
end

--- Ziele eines Angriffs und was ausliegende Karten daran ändern. Rückgabe: Ziele, dazu je Ziel { bad = Kartenname, plus = n, by = Kartenname }
function LAID.attack(world, fig, targets, ranged)
  local notes = {}
  for i in ipairs(targets) do notes[i] = {} end
  local mist = ranged and LAID.using("mist")
  if mist then for i in ipairs(targets) do notes[i].bad = mist.name end end
  if fig.team ~= "M" then return targets, notes end
  local figs = world.board.figs
  local function any(test, ...) for _, t in ipairs(targets) do if test(t, ...) then return true end end return false end
  for _, a in ipairs(auras(figs, "taunt", function(e, hero) return any(function(t) return lures(world, fig, e, hero, t) end) end)) do
    for i, t in ipairs(targets) do
      if lures(world, fig, a.e, a.hero, t) then
        say(tx("taunt", { card = a.e.name, name = t.name, who = a.hero.name }), GREEN)
        targets[i] = a.hero
      end
    end
  end
  local list = auras(figs, nil, function(e, hero)
    if e.minus then return (E.rangeFrom(world.board, hero.k)[fig.k] or 99) <= e.reach end
    return (e.shade or e.plus) and any(function(t) return covers(e, hero, t) end) or false
  end)
  for i, t in ipairs(targets) do
    local function weigh(n, by) notes[i].plus, notes[i].by = (notes[i].plus or 0) + n, notes[i].by and notes[i].by .. ", " .. by or by end
    for _, a in ipairs(list) do
      local e, mine = a.e, covers(a.e, a.hero, t)
      if e.reach and e.shade and t.team == a.hero.team then
        local n = E.rangeFrom(world.board, a.hero.k)[t.k]
        if n and n <= e.reach then mine = true end
      end
      if e.all or e.shade and mine then notes[i].bad = notes[i].bad or e.name end
      if e.plus and mine and not (e.melee and ranged) then weigh(e.plus, e.name) end
      if e.minus and (E.rangeFrom(world.board, a.hero.k)[fig.k] or 99) <= e.reach then weigh(-e.minus, e.name) end
    end
    local scale, white = LAID.using("scale"), LAID.white(fig)
    if scale and scale.on == t.name and (fig.type or ""):find("^Lurker") then weigh(-3, scale.name) end
    if white then weigh(-1, white) end
    -- eine Beschwörung, die Angreifer neben sich schwächt
    for _, f in ipairs(figs) do
      if f.summon and f.team ~= fig.team and not f.dead and plainName(f) == "Bloat Maggot" and E.rangeFrom(world.board, f.k)[fig.k] == 1 then weigh(-1, f.name) end
    end
  end
  return targets, notes
end

--- Nach dem Angriff: Karten, die den Angreifer treffen. conditions = Zustände des Angriffs
function LAID.after(world, fig, targets, conditions)
  if fig.team ~= "M" then return end
  local bad = {}
  for _, c in ipairs(conditions) do if BAD[c] then bad[#bad + 1] = c end end
  for _, a in ipairs(auras(world.board.figs, nil, function(e, hero)
    for _, t in ipairs(e.mirror and #bad > 0 and targets or {}) do if t == hero then return true end end
    return false
  end)) do
    local e = a.e
    local function back(list) say("   " .. tx("strikes_back", { card = e.name, name = fig.name, what = table.concat(list, ", "), done = (spread({ fig }, list)) }), GREEN) end
    for _, t in ipairs(targets) do
      if not fig.dead and covers(e, a.hero, t) then
        if e.venom then if fig.cond.Poison then hurt(fig, 1, e.name) else back({ "Poison" }) end end
        if e.spite and E.rangeFrom(world.board, a.hero.k)[fig.k] == 1 then back({ "Curse" }) end
        if e.mirror and #bad > 0 then back(bad) end
      end
    end
  end
end

--- Ein Gegner geht von einem Feld auf das nächste. Rückgabe: was ihn dabei trifft, als Liste { n = Schaden, name, slots } oder { cond, name }
function LAID.bites(board, fig, from, to)
  local list = {}
  if fig.team ~= "M" then return list end
  for _, a in ipairs(auras(board.figs, "sting")) do
    local near = E.rangeFrom(board, a.hero.k)
    if not a.hero.dead and near[to] == 1 and (a.e.every or near[from] ~= 1) then list[#list + 1] = { n = a.e.sting, name = a.e.name, slots = a.e.slots } end
  end
  if board.hex[to] and board.hex[to].shadow then for _, a in ipairs(auras(board.figs, "shadow")) do list[#list + 1] = { cond = "Wound", name = a.e.name } end end
  return list
end

--- Das trifft ihn jetzt
function LAID.bite(fig, list)
  for _, b in ipairs(list) do
    if fig.dead then return end
    if b.cond then say("   " .. b.name .. ": " .. b.cond .. (spread({ fig }, { b.cond })), GREEN)
    else
      hurt(fig, b.n, b.name)
      if b.slots then say(tx("slot_on", { card = b.name }), GOLD) end
    end
  end
end

--- Gegenstand, den ein Held einsetzen darf, wenn ein Gegner neben ihm stehen bleibt: { e, hero, id }
local function ready(figs)
  local list = {}
  for _, c in ipairs(FH.on() and look() or {}) do
    local e, id = WORN[c.key], "not/" .. c.o.getGUID()
    if e and e.react and c.on and not c.used and not state.halves[id] then
      for _, f in ipairs(figs) do if hasTag(f.obj, "Character") and f.name == c.on and not f.dead then list[#list + 1] = { e = e, hero = f, id = id } end end
    end
  end
  return list
end

--- Könnte überhaupt etwas geschehen, wenn ein Gegner stehen bleibt?
function LAID.waits(figs) return #auras(figs, "snare") + #auras(figs, "stab") + #ready(figs) > 0 end

--- Ein Gegner hat seine Bewegung beendet (tele = er ist teleportiert, das ist keine Bewegung). Rückgabe: true, wenn jetzt erst die Spieler dran sind
function LAID.landed(world, fig, tele)
  if fig.team ~= "M" or fig.dead then return false end
  local board, wait = world.board, false
  for _, a in ipairs(tele and {} or auras(board.figs, "snare")) do
    local spots = {}
    for _, k in pairs(board.geo.nb[fig.k] or {}) do if board.hex[k] and board.hex[k].trap and board.hex[k].pieces then spots[#spots + 1] = k end end
    table.sort(spots)
    if #spots > 0 then
      local options, fields = onHexes(world.lat, spots)
      local pick = #spots == 1 and 1 or ask(tx("ask_snare", { card = a.e.name, name = fig.name }), options, fields)
      if not pick then return false end -- abgebrochen
      state.used[a.guid] = true
      record(function() state.used[a.guid] = nil end)
      say(tx("snared", { card = a.e.name, name = fig.name }), GOLD)
      if TRAP.spring(world, fig, { spots[pick] }) then wait = true end
      if fig.dead then return wait end
    end
  end
  local function now(name, hero, what)
    broadcastToAll(tx("react_now", { card = name, name = fig.name, hero = hero.name, what = tx(what) }), GOLD)
    wait = true
  end
  for _, a in ipairs(auras(board.figs, "stab")) do if not a.hero.dead and E.rangeFrom(board, a.hero.k)[fig.k] == 1 then now(a.e.name, a.hero, "w_stab") end end
  for _, x in ipairs(tele and {} or ready(board.figs)) do
    if E.rangeFrom(board, x.hero.k)[fig.k] == 1 then
      local n = ask(tx("ask_react", { card = x.e.name, name = fig.name, hero = x.hero.name, what = tx(x.e.react) }), { tx("yes"), tx("no"), tx("not_now") })
      if not n then return false end -- abgebrochen
      if n == 1 then now(x.e.name, x.hero, x.e.react) elseif n == 3 then state.halves[x.id] = true end
    end
  end
  return wait
end

--- Gibt es gerade eine Karte mit dieser Wirkung? once = damit ist sie verbraucht. Rückgabe: Name der Karte
function LAID.has(figs, what, once)
  local a = auras(figs, what)[1]
  if not a then return nil end
  if once then
    state.used[a.guid] = true
    record(function() state.used[a.guid] = nil end)
  end
  return a.e.name
end

-- ---------------------------------------------------------------- Gegenstände, die eine Runde lang wirken

local seen = {} -- Kennung -> war der Gegenstand beim letzten Hinsehen verbraucht oder erschöpft?
local SAYS = { mist = "u_mist", first = "u_first", bell = "u_bell", scale = "u_scale", stone = "u_stone" }
--- Regelmäßig nachsehen: Hat gerade jemand einen Gegenstand eingesetzt, der bis zum Ende der Runde auf die Monster wirkt? Und liegt eine Karte, deren
--- Hälfte nicht gilt, nicht mehr da, wird beim nächsten Mal wieder gefragt
function LAID.watch()
  if resting() or not FH.on() and next(state.halves) == nil then return end
  local lying = {}
  for _, c in ipairs(look()) do if c.zone == "active" then lying[c.key], lying[c.o.getGUID()] = true, true end end
  for id, valid in pairs(state.halves) do if not valid and not lying[id] then state.halves[id] = nil end end
  for id in pairs(state.used) do if not lying[id] then state.used[id] = nil end end
  for _, c in ipairs(FH.on() and look() or {}) do
    local e, guid = WORN[c.key], c.o.getGUID()
    if e and e.round and c.on then
      if c.used and seen[guid] == false then
        state.using[e.round] = { name = e.name, on = c.on, guid = guid }
        say(tx("using", { card = e.name, hero = c.on, what = tx(SAYS[e.round], { hero = c.on }) }), GOLD)
      elseif not c.used and state.using[e.round] and state.using[e.round].guid == guid then state.using[e.round] = nil end
      seen[guid] = c.used
    end
  end
end

--- Wirkt in dieser Runde ein solcher Gegenstand? Rückgabe: { name, on = Klasse }
function LAID.using(what) return state.using[what] end

--- Das Monster, das nur noch einen Helden sieht: beim ersten Mal wird gefragt, welches es ist. Rückgabe: der Held, wenn es dieses Monster ist
function LAID.lured(world, fig)
  local bell = state.using.bell
  if not bell or fig.team ~= "M" then return nil end
  local hero, near = nil, {}
  for _, f in ipairs(world.board.figs) do if f.name == bell.on and hasTag(f.obj, "Character") then hero = f end end
  if not hero then return nil end
  if bell.who == nil then
    local dist = E.rangeFrom(world.board, hero.k)
    for _, f in ipairs(world.board.figs) do if f.monster and f.team == "M" and not f.dead then near[#near + 1] = f end end
    table.sort(near, function(a, b) return (dist[a.k] or 99) < (dist[b.k] or 99) end)
    while #near > 11 do near[#near] = nil end
    local names, fields = overHeads(near)
    local n = ask(tx("ask_bell", { card = bell.name, hero = hero.name }), names, fields)
    if not n then return nil end
    bell.who = near[n].guid
  end
  return bell.who == fig.guid and hero or nil
end

--- Ein Element, das den Monstern in dieser Runde fehlt
function LAID.stone()
  local stone = state.using.stone
  if not stone then return nil end
  if not stone.el then
    local all, names = { "fire", "ice", "air", "earth", "light", "dark" }, {}
    for i, el in ipairs(all) do names[i] = tx(el) end
    local n = ask(tx("ask_stone", { card = stone.name }), names)
    if not n then return nil end
    stone.el = all[n]
  end
  return stone.el, stone.name
end

--- Liegt auf diesem Monster die Karte, die seine Angriffe schwächt? Dazu trägt es die Marke der Klasse, der sie gehört. Rückgabe: Name der Karte
function LAID.white(fig)
  for _, c in ipairs(FH.on() and fig.monster and look() or {}) do
    local e = WORN[c.key]
    if e and e.card and c.used and c.on and marked(fig, c.on) then
      local id = fig.guid .. "/" .. c.o.getGUID()
      if state.marked[id] == nil then
        local n = ask(tx("ask_white", { card = e.name, name = fig.name }), { tx("yes"), tx("no") })
        if n then state.marked[id] = n == 1 end
      end
      if state.marked[id] then return e.name end
    end
  end
end

--- Trägt dieser Held einen Gegenstand mit dieser Wirkung? Rückgabe: Eintrag oder nil
local function wears(class, what)
  for _, c in ipairs(look()) do
    if WORN[c.key] and WORN[c.key][what] and c.on == class and not c.down then return WORN[c.key] end
  end
  -- auch eine Karte im aktiven Bereich kann ihn standhaft machen; wurde nach ihr schon gefragt, gilt die Antwort
  if what == "firm" then
    for _, c in ipairs(best(AURA, class, { "active" })) do if AURA[c.key].firm and (not AURA[c.key].half or state.halves[c.key]) then return AURA[c.key] end end
  end
end
LAID.wears = wears

--- Vor dem Stoßen oder Ziehen: Hängt es an einer Karte, ob sich der Held bewegen lässt, erst danach fragen
function LAID.firmly(figs, targets)
  auras(figs, "firm", function(_, hero) for _, t in ipairs(targets) do if t == hero then return true end end return false end)
end

--- Zustand, den eine Figur wirklich bekommt. Rückgabe: Name, dazu der Gegenstand oder die Karte, die ihn ändert; nil = gar keinen
function LAID.filter(f, c)
  if f.thing then return nil, tx("thing") end
  if f.team ~= "P" or not BAD[c] then return c end
  for _, x in ipairs(look()) do
    local e = WORN[x.key]
    if e and x.on == f.name and not f.monster and not x.down then
      if e.immune and (e.immune[c] or FH.on() and e.name == "Heavy Basinet" and c == "Disarm") then return nil, e.name end
      if e.swap and e.swap[c] and not FH.on() then return e.swap[c], e.name end
    end
    local a = AURA[x.key]
    if a and x.zone == "active" and (a.clean or a.immune and a.immune[c] and not f.monster and ofClass(x, f.name)) then return nil, a.name end
  end
  return c
end

--- Liegt ein Dampening Ring bereit?
function LAID.ring()
  for _, c in ipairs(look()) do if WORN[c.key] and WORN[c.key].ring and c.on and not c.down then return WORN[c.key].name end end
end

--- Neue Runde: Antworten vergessen, die nur für eine Runde galten oder deren Monster nicht mehr da ist
function LAID.round()
  for id, valid in pairs(state.halves) do if valid then state.halves[id] = nil end end
  state.using = {}
  for id in pairs(state.marked) do if getObjectFromGUID(id:match("^[^/]+")) == nil then state.marked[id] = nil end end
  for guid in pairs(state.dooms) do if getObjectFromGUID(guid) == nil then state.dooms[guid] = nil end end
end

end
