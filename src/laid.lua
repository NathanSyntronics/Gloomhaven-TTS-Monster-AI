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
-- reach = auf Verbündete im Umkreis auch), all = alle Angriffe der Gegner haben Nachteil, plus = Angriffe auf ihn sind stärker, taunt = er zieht
-- Angriffe auf angrenzende Verbündete auf sich, clean = niemand auf seiner Seite bekommt schlechte Zustände.
-- half = auch die andere Hälfte der Karte bleibt liegen: dann wird gefragt
local AURA = known({
  ["Provoking Roar"] = { taunt = true }, ["Disorienting Dirge"] = { all = true }, ["Dancing Shadows"] = { shade = true }, ["Terror Blade"] = { shade = true },
  ["Shiny Distraction"] = { shade = true, half = true }, ["Scattered Terror"] = { shade = true }, ["Encompassing Shadow"] = { shade = true },
  ["Living Night"] = { shade = true, summons = true, half = true }, ["Engulfing Radiance"] = { shade = true, reach = 4 },
  ["Reckless Offensive"] = { plus = 1, melee = true }, ["Battlefield Medicine"] = { clean = true },
  ["Deflecting Maneuver"] = { shade = true }, ["Melted Armor"] = { plus = 1 },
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
    elseif objType(o) == "Card" and not o.is_face_down then
      local key = plain(name)
      if (DOOM[key] or AURA[key] or CONTROL[key] or GROUND[key] or WORN[key]) and o.getPosition().y > MIN_Y then
        cards[#cards + 1] = { o = o, key = key, name = name }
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
function LAID.on(fig, quiet)
  local r = { hurt = {} }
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

--- Karten mit Wirkung im aktiven Bereich, dazu der Held, dem sie gehören: { e, hero }
local function auras(figs)
  local list = {}
  for _, c in ipairs(best(AURA, nil, { "active" })) do
    local e, hero = AURA[c.key], nil
    for _, f in ipairs(figs) do if not f.monster and not f.summon and hasTag(f.obj, "Character") and ofClass(c, f.name) and (not hero or #f.name > #hero.name) then hero = f end end
    local valid = hero ~= nil
    if valid and e.half then
      -- auch die obere Hälfte dieser Karte bleibt liegen: einmal je Runde fragen
      local id = c.key
      if state.halves[id] == nil then
        local n = ask(tx("ask_half", { card = e.name }), { tx("yes"), tx("no") })
        if n then state.halves[id] = n == 1 end
      end
      valid = state.halves[id] == true
    end
    if valid then list[#list + 1] = { e = e, hero = hero } end
  end
  return list
end

--- Ziele eines Angriffs und was ausliegende Karten daran ändern. Rückgabe: Ziele, dazu je Ziel { bad = Kartenname, plus = n, by = Kartenname }
function LAID.attack(world, fig, targets, ranged)
  local notes = {}
  for i in ipairs(targets) do notes[i] = {} end
  if fig.team ~= "M" then return targets, notes end
  local list = auras(world.board.figs)
  for _, a in ipairs(list) do
    if a.e.taunt and not a.hero.dead then
      local near = E.rangeFrom(world.board, a.hero.k)
      for i, t in ipairs(targets) do
        if t ~= a.hero and t.team == a.hero.team and near[t.k] == 1 then
          say(tx("taunt", { card = a.e.name, name = t.name, who = a.hero.name }), GREEN)
          targets[i] = a.hero
        end
      end
    end
  end
  for i, t in ipairs(targets) do
    for _, a in ipairs(list) do
      local e, mine = a.e, t == a.hero
      if e.summons and t.summon and D.ownerOf(plainName(t)) == a.hero.name then mine = true end
      if e.reach and t.team == a.hero.team then
        local n = E.rangeFrom(world.board, a.hero.k)[t.k]
        if n and n <= e.reach then mine = true end
      end
      if e.all or e.shade and mine then notes[i].bad = notes[i].bad or e.name end
      if e.plus and mine and not (e.melee and ranged) then notes[i].plus, notes[i].by = (notes[i].plus or 0) + e.plus, e.name end
    end
  end
  return targets, notes
end

--- Trägt dieser Held einen Gegenstand mit dieser Wirkung? Rückgabe: Eintrag oder nil
local function wears(class, what)
  for _, c in ipairs(look()) do
    if WORN[c.key] and WORN[c.key][what] and c.on == class then return WORN[c.key] end
  end
end
LAID.wears = wears

--- Zustand, den eine Figur wirklich bekommt. Rückgabe: Name, dazu der Gegenstand oder die Karte, die ihn ändert; nil = gar keinen
function LAID.filter(f, c)
  if f.team ~= "P" or not BAD[c] then return c end
  for _, x in ipairs(look()) do
    local e = WORN[x.key]
    if e and x.on == f.name and not f.monster then
      if e.immune and (e.immune[c] or FH.on() and e.name == "Heavy Basinet" and c == "Disarm") then return nil, e.name end
      if e.swap and e.swap[c] and not FH.on() then return e.swap[c], e.name end
    end
    if AURA[x.key] and AURA[x.key].clean and x.zone == "active" then return nil, AURA[x.key].name end
  end
  return c
end

--- Liegt ein Dampening Ring bereit?
function LAID.ring()
  for _, c in ipairs(look()) do if WORN[c.key] and WORN[c.key].ring and c.on then return WORN[c.key].name end end
end

--- Neue Runde: Antworten vergessen, die nur für eine Runde galten oder deren Monster nicht mehr da ist
function LAID.round()
  state.halves = {}
  for guid in pairs(state.dooms) do if getObjectFromGUID(guid) == nil then state.dooms[guid] = nil end end
end

end
