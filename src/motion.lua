-- ============================================================================
-- ANIMATIONEN
--
-- Jede Figur wird als Ganzes bewegt, so wie man eine Miniatur von Hand spielt: verschoben, gedreht und über den Rand ihres Plättchens gekippt.
-- Das geht mit allen: eigenen Figuren, denen des Spiels, den Miniaturen des Mods und Pappaufstellern. Eine Bewegung ist eine Funktion, die zu
-- einem Anteil u von 0 bis 1 sagt, wie weit die Figur gerade von ihrem Platz abweicht: { x, z, y = verschoben, yaw = gedreht,
-- lx, lz = gekippt (Grad, in Richtung x und z) }.
-- ============================================================================

local RIM = 0.62            -- so weit von der Mitte liegt der Rand, über den eine Figur kippt
local playing = {}          -- GUID -> laufende Bewegung
local pinned = {}           -- GUID -> { o, n }: Nachbarn, die niemand umstoßen soll, solange sich daneben etwas bewegt
local moods, mooded = {}, 0 -- GUID -> gesehene Zustände und wann die nächste kleine Geste fällig ist
local walking = {}          -- GUID -> diese Figur läuft gerade
local driving = false       -- werden die Bewegungen schon Bild für Bild weitergestellt?
local placed = {}           -- GUID -> { o, at }: vom Würfel verschoben und seitdem noch nicht abgesetzt
local landing = {}          -- GUID -> { o, y, held = gerade festgestellt }: wird gerade abgesetzt
local watching, acting = false, nil -- läuft der Blick auf placed schon? GUID der Figur, die gerade am Zug ist
local FAR = 1.9             -- ab diesem Abstand ist ein Angriff ein Fernangriff (Nachbarfelder sind 1,52 entfernt)
local LIFT, DROP, QUIET = 0.2, 0.04, 0.3 -- so hoch hebt der Würfel eine Figur zum Absetzen an, von hier an fällt sie, und so lange hat sie vorher still gestanden
local ROUTE = { walk = 0.34, leap = 0.5, stride = 0.55 } -- Sekunden je Feld (steife Figuren hüpfen, bewegliche laufen) und je Sprung

--- fn in jedem Bild rufen, solange sie true zurückgibt
local function everyFrame(fn)
  local function step() if fn() then Wait.frames(step, 1) end end
  Wait.frames(step, 1)
end

local function clamp(u) return math.max(0, math.min(1, u)) end
local function smooth(u) return u * u * (3 - 2 * u) end
--- Anteil eines Abschnitts von a bis b
local function part(u, a, b) return clamp((u - a) / (b - a)) end

--- Drehwinkel des Spiels für eine Figur, die um yaw gedreht und dann um a Grad in Himmelsrichtung dir gekippt ist
local function angles(yaw, dir, a)
  local y, x, r = math.rad(dir), math.rad(a), math.rad(yaw - dir)
  local sy, cy, sx, cx, sr, cr = math.sin(y), math.cos(y), math.sin(x), math.cos(x), math.sin(r), math.cos(r)
  return math.deg(math.asin(math.max(-1, math.min(1, sx * cr)))), math.deg(math.atan2(cy * sr + sy * cx * cr, cy * cx * cr - sy * sr)), math.deg(math.atan2(sx * sr, cx))
end

--- Figur in eine Haltung bringen. b = Ausgangslage { x, y, z, yaw, h = Höhe des Bezugspunkts über dem Boden }
local function pose(o, b, d)
  local lx, lz = d.lx or 0, d.lz or 0
  local a = math.sqrt(lx * lx + lz * lz)
  local x, y, z, yaw = b.x + (d.x or 0), b.y + (d.y or 0), b.z + (d.z or 0), b.yaw + (d.yaw or 0)
  if a < 0.05 then
    o.setPosition({ x, y, z })
    o.setRotation({ 0, yaw, 0 })
    return
  end
  -- der Rand auf der Seite, zu der sie kippt, bleibt am Boden
  local s, c = math.sin(math.rad(a)), math.cos(math.rad(a))
  local along, up = b.h * s + RIM * (1 - c), RIM * s - b.h * (1 - c)
  local rx, ry, rz = angles(yaw, math.deg(math.atan2(lx, lz)), a)
  o.setPosition({ x + lx / a * along, y + up, z + lz / a * along })
  o.setRotation({ rx, ry, rz })
end

local function still(o)
  pcall(function()
    o.setVelocity({ 0, 0, 0 })
    o.setAngularVelocity({ 0, 0, 0 })
  end)
end

--- Alle Figuren im Umkreis so lange festhalten: { Objekte }
local function pin(o, spots, radius)
  local list, mine = {}, o.getGUID()
  for _, f in ipairs(FH.figures()) do
    if f.getGUID() ~= mine and f.held_by_color == nil then
      local p = f.getPosition()
      for _, s in ipairs(spots) do
        if (p.x - s.x) ^ 2 + (p.z - s.z) ^ 2 < radius * radius then
          list[f.getGUID()] = f
          break
        end
      end
    end
  end
  for guid, f in pairs(list) do
    if pinned[guid] then pinned[guid].n = pinned[guid].n + 1
    elseif not f.locked or landing[guid] and landing[guid].held then
      f.locked = true
      pinned[guid] = { o = f, n = 1 }
    end
  end
  return list
end
local function unpin(list)
  for guid in pairs(list or {}) do
    local p = pinned[guid]
    if p then
      p.n = p.n - 1
      if p.n <= 0 then
        pinned[guid] = nil
        if p.o ~= nil then p.o.locked = false end
      end
    end
  end
end

--- Anzeige der Figur weiter zu den Spielern drehen; der Mod richtet sie nur nach, wenn ein Spieler die Figur dreht
local function frameTo(o, yaw)
  if FH.piece(o) then return end -- Begleiter in Frosthaven: ihre Anzeige führt der Mod allein
  pcall(function() o.UI.setAttribute("Frame", "rotation", (yaw % 360 - 90) .. " 270 90") end)
end

-- ---------------------------------------------------------------- Absetzen

-- Tabletop Simulator 2.0 nimmt auf der Leiste über einer Figur (Trefferpunkte, Zustände) keine Klicks mehr an, nachdem ein Skript die Figur Bild für
-- Bild verschoben hat. Erst wenn ein Spieler sie anfasst, geht es weiter. Deshalb setzt der Würfel jede Figur, die er bewegt hat, zum Schluss noch
-- einmal ab wie ein Spieler: Ihre Teile bekommen ihre Körper zurück, das Spiel hebt sie ein Stück an, senkt sie wieder ab, und das letzte bisschen
-- fällt sie von selbst. Klemmt die Leiste trotzdem, gibt es weitere Mittel (cure.lua).

--- Was sagt das Spiel zu dieser Figur? Nur für die Fehlersuche im Spielstand
local function vitals(o)
  local list = {}
  local function add(name, fn)
    local ok, v = pcall(fn)
    list[#list + 1] = name .. " " .. (ok and tostring(v) or "?")
  end
  for _, name in ipairs({ "locked", "interactable", "use_gravity", "resting", "spawning" }) do add(name, function() return o[name] end) end
  add("smooth", function() return o.isSmoothMoving() end)
  add("ui loading", function() return o.UI.loading end)
  add("frame", function() return o.UI.getAttribute("Frame", "rotation") end)
  add("yaw", function() return math.floor(o.getRotation().y * 10 + 0.5) / 10 end)
  add("aim", function() return state.face[o.getGUID()] or 0 end)
  for _, name in ipairs({ "isKinematic", "useGravity", "detectCollisions", "constraints" }) do add(name, function() return o.getComponent("Rigidbody").get(name) end) end
  pcall(function()
    for _, c in ipairs(o.getComponents()) do
      if tostring(c.name):find("Collider") then add(tostring(c.name), function() return tostring(c.get("enabled")) .. "/" .. tostring(c.get("isTrigger")) end) end
    end
  end)
  local text = table.concat(list, ", "):sub(1, 500)
  -- was hängt an der Figur? Bei ihren Modellen zählt nur, ob ihre Körper wirken; am Rest verrät sich vielleicht, was die Leiste sperrt
  local parts, solid = {}, { on = 0, ghost = 0, off = 0 }
  pcall(function()
    for _, c in ipairs(o.getChildren()) do
      local t, model = {}, tostring(c.name):find("Model") ~= nil
      for _, k in ipairs(c.getComponents()) do
        local name = tostring(k.name)
        local function field(what) local ok, v = pcall(function() return k.get(what) end) return ok and v ~= nil and tostring(v) or "?" end
        if name:find("Collider") then
          local on, ghost = field("enabled"), field("isTrigger")
          if model then local s = on ~= "true" and "off" or ghost == "true" and "ghost" or "on" solid[s] = solid[s] + 1 end
          t[#t + 1] = name .. " " .. on .. "/" .. ghost .. "/" .. field("convex")
        elseif name == "RectTransform" then
          for _, what in ipairs({ "position", "eulerAngles", "lossyScale", "sizeDelta" }) do
            local ok, at = pcall(function() local q = k.get(what) return string.format("%.2f/%.2f/%.2f", q.x or q[1], q.y or q[2], q.z or q[3] or 0) end)
            if ok then t[#t + 1] = what .. " " .. at end
          end
        elseif name ~= "Transform" then t[#t + 1] = name .. " " .. field("enabled") end
      end
      if not model then parts[#parts + 1] = tostring(c.name) .. " (" .. table.concat(t, ", ") .. ")" end
    end
  end)
  return text .. string.format(" | parts: %d on, %d ghost, %d off | ", solid.on, solid.ghost, solid.off) .. table.concat(parts, " "):sub(1, 700)
end
--- when = "fresh" (gerade eingekleidet), "turn" (nach dem Zug), "land" (abgesetzt) oder "hand" (von einem Spieler bewegt)
local function record(when, o)
  if not hasTag(o, "Enemy") then return end
  state.facts.bar = state.facts.bar or {}
  state.facts.bar[when] = o.getName() .. ": " .. vitals(o)
end
F.record = record

--- fn rufen, sobald das Spiel mit seiner eigenen Bewegung fertig ist
local function whenStill(o, fn)
  local limit = Time.time + 1.5
  Wait.frames(function()
    Wait.condition(function() try(fn) end, function() return o == nil or not o.isSmoothMoving() or Time.time > limit end)
  end, 2)
end

--- Eine zum Absetzen festgestellte Figur wieder loslassen
local function release(guid, m)
  if not m.held then return end
  m.held = nil
  if m.o ~= nil then m.o.locked = pinned[guid] ~= nil end
end

local function land(o)
  local guid, p, r = o.getGUID(), o.getPosition(), o.getRotation()
  local mine = { o = o, y = p.y }
  local function gone() return landing[guid] ~= mine or o == nil or o.held_by_color ~= nil end
  local function done()
    if gone() then
      if landing[guid] == mine then landing[guid] = nil end
      return
    end
    landing[guid] = nil
    -- ein kleiner Stoß nach unten, damit die Figur nicht im Schlaf hängen bleibt
    if mine.falls and not o.locked then pcall(function() o.setVelocity({ 0, -0.3, 0 }) end) end
    -- die Leiste einmal wirklich verändern, sonst überspringt das Spiel es; der Mod richtet sie gleich darauf genau aus
    pcall(function() o.UI.setAttribute("Frame", "rotation", ((r.y + 0.05) % 360 - 90) .. " 270 90") end)
    pcall(function() o.call("onRotate") end)
    Limbs.firm(o, 1.5)
    try(F.arrived, o)
    Wait.time(function() if o ~= nil and o.held_by_color == nil then try(record, "land", o) end end, 1)
  end
  landing[guid] = mine
  try(record, "turn", o)
  -- wie beim ersten Anfassen: Bis dahin lässt der Mod eine frisch aufgebaute Figur schweben
  if hasTag(o, "Soft-Lock") and not state.perched[guid] and not state.down[guid] then
    o.removeTag("Soft-Lock")
    o.use_gravity = true
  end
  pcall(function()
    if o.interactable then
      o.interactable = false
      o.interactable = true
    end
  end)
  Limbs.firm(o, 4)
  o.setPositionSmooth({ p.x, p.y + LIFT, p.z }, false, true)
  whenStill(o, function()
    if gone() then return done() end
    -- feststellen und wieder loslassen: Damit nimmt das Spiel die Figur neu in seine Physik auf
    if not o.locked then mine.held, o.locked = true, true end
    Wait.frames(function()
      release(guid, mine)
      if gone() then return done() end
      mine.falls = o.use_gravity ~= false and not state.perched[guid] and not state.down[guid]
      o.setPositionSmooth({ p.x, p.y + (mine.falls and DROP or 0), p.z }, false, true)
      o.setRotationSmooth({ r.x, r.y, r.z }, false, true)
      whenStill(o, done)
    end, 2)
  end)
end

--- Der Würfel hat diese Figur verschoben: absetzen, sobald sie zur Ruhe gekommen ist. late = nur, wenn sie nicht ohnehin schon wartet
local function shifted(o, late)
  if o == nil or late and placed[o.getGUID()] then return end
  placed[o.getGUID()] = { o = o, at = Time.time }
  if watching then return end
  watching = true
  local function look()
    local list = {}
    for guid in pairs(placed) do list[#list + 1] = guid end
    for _, guid in ipairs(list) do
      local m = placed[guid]
      local o = m.o
      if o == nil or o.held_by_color ~= nil or o.locked and not pinned[guid] and not (landing[guid] and landing[guid].held) then placed[guid] = nil
      elseif not (playing[guid] or walking[guid] or landing[guid] or pinned[guid] or o == carried or o.spawning or o.isSmoothMoving())
        -- wer noch am Zug ist, wartet höchstens auf eine Antwort der Spieler
        and Time.time - m.at > (guid == acting and 1.2 or QUIET) and (not Limbs.acting(o) or Time.time - m.at > 2.5) then
        placed[guid] = nil
        try(land, o)
      end
    end
    if next(placed) then Wait.time(look, 0.15) else watching = false end
  end
  Wait.time(look, 0.15)
end
F.shifted = shifted
--- guid = diese Figur ist jetzt am Zug, nil = niemand mehr
function F.actor(guid) acting = guid end
--- Der Würfel kommt gerade vom Tisch: nichts Neues mehr anfangen
function F.quiet() watching = true end

--- Bewegung beenden. leave = Figur bleibt, wo sie gerade ist (ein Spieler hat sie in der Hand)
local function finish(guid, leave)
  local m = playing[guid]
  if not m then return end
  playing[guid] = nil
  state.air2[guid] = nil
  unpin(m.pins)
  if m.o ~= nil then
    if not leave then
      pose(m.o, m.base, m.path(1))
      still(m.o)
      shifted(m.o)
    end
    if not m.keep or leave then m.o.use_gravity = not m.soft end
  end
  if m.done then try(m.done, leave) end
end

--- Ein Bild weiter
local function advance()
  local list = {}
  for guid in pairs(playing) do list[#list + 1] = guid end
  for _, guid in ipairs(list) do
    local m = playing[guid]
    if m.o == nil then
      playing[guid] = nil
      state.air2[guid] = nil
      unpin(m.pins)
    elseif m.o.held_by_color ~= nil then finish(guid, true)
    else
      local u = (Time.time - m.since) / m.time
      while m.events[1] and u >= m.events[1].at do try(table.remove(m.events, 1).fn) end
      if u >= 1 then finish(guid) else pose(m.o, m.base, m.path(u)) end
    end
  end
  driving = next(playing) ~= nil
  return driving
end

--- Was zu einer Bewegung dazugehört, ohne die Figur selbst zu verschieben
local function quietly(o, what)
  for _, e in ipairs(what.events or {}) do Wait.time(function() if o ~= nil then try(e.fn) end end, e.at * what.time) end
  Wait.time(function() if o ~= nil and what.done then try(what.done) end end, what.time)
  return true
end

--- Bewegung beginnen. what = { path, time, keep = Endhaltung bleibt, events = { { at, fn }, ... }, done, radius = Nachbarn in diesem Umkreis festhalten }
local function start(o, what)
  if o == nil or o.held_by_color ~= nil or o.spawning then return false end
  if F.gentle() then return quietly(o, what) end -- hier setzt der Würfel nichts Bild für Bild
  local guid = o.getGUID()
  finish(guid)
  local p, r = o.getPosition(), o.getRotation()
  local soft = o.use_gravity == false
  local limb = Limbs.of(o)
  local h = limb and limb.foot or p.y - bottom(o)
  if h < 0 or h > 1.5 then h = 0 end
  -- wird sie gerade abgesetzt, geht es von ihrem Platz auf dem Boden aus weiter
  if landing[guid] then p.y, landing[guid] = landing[guid].y, nil end
  o.use_gravity = false
  still(o)
  playing[guid] = { o = o, path = what.path, since = Time.time, time = what.time, keep = what.keep, events = what.events or {}, done = what.done, soft = soft,
    base = what.base or { x = p.x, y = p.y + 0.01, z = p.z, yaw = r.y, h = h }, pins = what.radius and pin(o, { p }, what.radius) or nil }
  -- falls gerade jetzt gespeichert wird: beim Laden bekommt die Figur ihre Schwerkraft zurück
  state.air2[guid] = not soft or nil
  if not driving then
    driving = true
    everyFrame(advance)
  end
  return true
end

--- Warten, bis eine Figur ausgespielt hat (nur in der Coroutine)
local function ended(o)
  if o == nil then return end
  local guid, limit = o.getGUID(), Time.time + 4
  while (playing[guid] or Limbs.acting(o)) and Time.time < limit do pause() end
end

--- Darf sich diese Figur bewegen?
local function lively(o)
  if not state.motion or o == nil or o == carried or not settled(o) then return false end
  local guid = o.getGUID()
  return not playing[guid] and not walking[guid] and not landing[guid] and not state.down[guid] and leaning(o) < 5
end

-- ---------------------------------------------------------------- Eingebaute Animationen

--- Modelle mit eigenen Animationen (eingebaute Figuren, bewegliche Modelle): eine Funktion, die die passende abspielt, oder nil
local WORDS = { attack = { "attack", "angriff", "strike" }, hit = { "hit", "hurt", "damage", "treffer" }, die = { "die", "death", "tod" }, walk = { "walk", "run", "move", "lauf" } }
local function clipOf(o, what)
  if o.RPGFigurine then return what == "attack" and function() o.RPGFigurine.attack() end or nil end
  local clip = nil
  pcall(function()
    for _, e in ipairs(o.AssetBundle.getTriggerEffects() or {}) do
      local name = tostring(e.name):lower()
      for _, w in ipairs(WORDS[what]) do
        if not clip and name:find(w, 1, true) then clip = function() o.AssetBundle.playTriggerEffect(e.index) end end
      end
    end
  end)
  return clip
end
local function builtIn(o, what)
  local clip = clipOf(o, what)
  if clip then pcall(clip) end
  return clip ~= nil
end

-- ---------------------------------------------------------------- Laufen

--- Höhe der höchsten Figur, der jemand auf dem Weg von a nach b zu nahe käme; nil = der Weg ist frei
local function inTheWay(o, a, b)
  local top, dx, dz = nil, b.x - a.x, b.z - a.z
  local length = dx * dx + dz * dz
  for _, f in ipairs(FH.figures()) do
    if f.getGUID() ~= o.getGUID() then
      local p = f.getPosition()
      local t = length > 0 and clamp(((p.x - a.x) * dx + (p.z - a.z) * dz) / length) or 0
      if p.y > MIN_Y and (a.x + t * dx - p.x) ^ 2 + (a.z + t * dz - p.z) ^ 2 < 1.24 ^ 2 then
        local ok, box = pcall(function() return f.getBounds() end)
        if ok and box then top = math.max(top or 0, box.center.y + box.size.y / 2) end
      end
    end
  end
  return top
end

--- Eine Figur läuft (nur in der Coroutine). stops = Plätze { x, y, z, over = hier steht jemand oder etwas, darüber hinweg },
--- style = "walk", "jump", "fly" oder "shove": gestoßen oder gezogen rutscht sie über den Boden und dreht sich dabei nicht um.
--- Rückgabe: false, wenn unterwegs ein Spieler zugegriffen hat
function F.walk(o, stops, style)
  local p, r, guid = o.getPosition(), o.getRotation(), o.getGUID()
  finish(guid)
  local is3D, turn = F.is3D(o), turned[guid] or 0
  -- body: der Körper dreht sich auf seinem Plättchen, der Gegenstand selbst bleibt gerade
  local limb, body = Limbs.of(o), Limbs.body(o)
  local base = { x = p.x, y = p.y, z = p.z, yaw = r.y, h = limb and limb.foot or math.max(0, math.min(1.5, p.y - bottom(o))) }
  -- Etappen: über besetzte Felder und Hindernisse geht es in einem Satz, ein Flug ist eine einzige
  local legs, from, over = {}, { x = p.x, y = p.y, z = p.z }, false
  for i, s in ipairs(stops) do
    if i == #stops or not s.over and style ~= "fly" then
      legs[#legs + 1] = { a = from, b = s, over = over }
      from, over = s, false
    elseif s.over then over = true end
  end
  local spots = { p }
  for _, s in ipairs(stops) do spots[#spots + 1] = s end
  local pins = pin(o, spots, 1.7)
  local free, way, begun, shoved = true, 0, Time.time, style == "shove"
  walking[guid] = true
  if not shoved then builtIn(o, "walk") end
  for n, leg in ipairs(legs) do
    local a, b = leg.a, leg.b
    local dx, dz = b.x - a.x, b.z - a.z
    local far = math.sqrt(dx * dx + dz * dz)
    if far < 0.05 then far = 0.05 end
    local ux, uz = dx / far, dz / far
    local top = inTheWay(o, a, b)
    local leap = not shoved and style ~= "walk" or leg.over or top ~= nil
    -- gleicher Rhythmus für alle, weite Sprünge dauern etwas länger
    local high = limb and 0.05 or 0.24
    if leap then
      high = style == "jump" and 0.9 or style == "fly" and 1.1 or 0.6
      if top then high = math.max(high, top - math.min(a.y, b.y) + 0.35) end
      if leg.over then high = math.max(high, 2.2) end
      high = math.min(high, 6)
    end
    local time = leap and ROUTE.leap + 0.1 * far + 0.05 * high or shoved and 0.14 + 0.1 * far or limb and ROUTE.stride * math.max(0.6, far / HEX_W) or ROUTE.walk
    local yaw, aim, veer = is3D and not shoved and angleTo(a, b.x, b.z) + turn or base.yaw, body and body.aim, 0
    if body and not shoved then yaw, veer = base.yaw, (yaw - base.yaw - aim + 540) % 360 - 180 end
    if shoved and limb and not limb.down then Limbs.hit(limb, ux, uz, time + 0.25) end
    local spin = (yaw - base.yaw + 540) % 360 - 180
    if is3D and not body and not shoved then frameTo(o, yaw) end
    local since = Time.time
    while free do
      if o == nil then free = false break end
      if o.held_by_color ~= nil then free = false break end
      local u = clamp((Time.time - since) / time)
      local go, hop, tip, sway = 0, 0, 0, 0
      if leap then
        -- hoch, hinüber, hinunter: über dem Nachbarfeld ist sie schon über allen Köpfen
        go = smooth(part(u, 0.16, 0.86))
        hop = high * smooth(part(u, 0, 0.34)) * (1 - smooth(part(u, 0.68, 1)))
        tip = (style == "fly" and 14 or 18) * math.sin(math.pi * 2 * part(u, 0.08, 0.94)) * (u < 0.5 and 1 or 0.6)
        if style == "fly" then sway = 5 * math.sin(math.pi * 3 * u) * math.sin(math.pi * u) end
      elseif shoved then
        -- ein Ruck am Anfang, dann läuft es aus; wer keine Glieder hat, kippt dabei mit dem Oberkörper nach hinten
        go = 1 - (1 - u) ^ 2
        tip = limb and 0 or -11 * math.sin(math.pi * u)
      elseif limb then
        -- das Plättchen gleitet, die Beine laufen; nur beim ersten und letzten Schritt wird beschleunigt und gebremst
        go = #legs == 1 and smooth(u) or n == 1 and u * u * (2 - u) or n == #legs and 1 - (1 - u) ^ 2 * (1 + u) or u
        hop = high * math.sin(math.pi * u)
      else
        go = smooth(u)
        hop = high * 4 * u * (1 - u)
        tip = 9 * math.sin(math.pi * u)
        sway = (n % 2 == 0 and 7 or -7) * math.sin(math.pi * u)
      end
      pose(o, base, { x = a.x + dx * go - base.x, z = a.z + dz * go - base.z, y = a.y + (b.y - a.y) * go + hop - base.y, yaw = spin * smooth(part(u, 0, 0.4)),
        lx = ux * tip + uz * sway, lz = uz * tip - ux * sway })
      if body and veer ~= 0 then Limbs.aim(body, aim + veer * smooth(part(u, 0, 0.4))) end
      if limb and not shoved then Limbs.stride(limb, way + go * far / HEX_W, math.min(1, (Time.time - begun) / 0.15)) end
      if u >= 1 then break end
      pause()
    end
    if not free then break end
    base.yaw = yaw
    way = way + far / HEX_W
  end
  if limb and not shoved then Limbs.halt(limb) end
  unpin(pins)
  walking[guid] = nil
  if o ~= nil and free then
    still(o)
    if is3D and not body and not shoved then F.square(o) end
    shifted(o)
  end
  return free
end

-- ---------------------------------------------------------------- Zuschlagen

--- Was fliegt bei einem Fernangriff? { Länge, Dicke, Farbe, dreht sich }
local SHOTS = {
  arrow = { 0.62, 0.05, { 0.46, 0.31, 0.17 } }, bolt = { 0.95, 0.10, { 0.25, 0.75, 0.95 } }, fire = { 0.22, 0.22, { 1, 0.45, 0.08 }, true }, ice = { 0.30, 0.12, { 0.62, 0.90, 1 }, true },
  stone = { 0.24, 0.24, { 0.45, 0.44, 0.42 }, true }, ball = { 0.24, 0.24, { 0.13, 0.12, 0.12 }, true }, lance = { 1.05, 0.05, { 0.66, 0.52, 1 } }, acid = { 0.18, 0.18, { 0.55, 0.88, 0.15 }, true }, dark = { 0.20, 0.20, { 0.45, 0.20, 0.75 }, true }, light = { 0.20, 0.20, { 1, 0.88, 0.40 }, true },
}
local SHOOTS = {}
for shot, names in pairs({
  arrow = { "Archer", "Longbowman", "Tracker", "Quartermaster", "Doomstalker", "Vermling Scout", "Deep Terror" }, bolt = { "Battle Bot", "Kill Bot" }, ball = { "Artillery" }, lance = { "Aesther" },
  fire = { "Flame", "Lava", "Burning", "Torch", "Elder Drake", "Prime Demon", "Living Bomb" }, ice = { "Frost", "Icestorm", "Wind" }, stone = { "Golem", "Earth", "Colossus", "Craghead" },
  acid = { "Spitting", "Thorn", "Infester", "Ooze", "Viper", "Cobra", "Adder", "Swamp" }, light = { "Sun", "Healing", "Mystic", "Spellweaver", "Archon" },
}) do for _, n in ipairs(names) do SHOOTS[#SHOOTS + 1] = { n, shot } end end
local function shotOf(o)
  local name = o.getName()
  for _, s in ipairs(SHOOTS) do if name:find(s[1], 1, true) then return SHOTS[s[2]] end end
  return SHOTS.dark
end

--- Ein Geschoss fliegt im Bogen von a nach b und verschwindet. Es ist nur zum Ansehen da und darf niemanden umwerfen: Es entsteht winzig unter
--- dem Tisch, wird dort körperlos und fliegt erst dann los. Lässt das Spiel ihm seinen Körper, fliegt gar nichts
local function shoot(o, x, z)
  local p, shot = o.getPosition(), shotOf(o)
  local dx, dz = x - p.x, z - p.z
  local far = math.max(0.1, math.sqrt(dx * dx + dz * dz))
  local yaw = math.deg(math.atan2(dx, dz))
  local a = { x = p.x + dx / far * 0.5, y = p.y + 1.0, z = p.z + dz / far * 0.5 }
  local color, time, arc, low = shot[3], 0.16 + 0.045 * far, math.min(0.8, 0.06 * far), p.y - 5
  local data = { Name = "BlockSquare", Nickname = "", Transform = { posX = a.x, posY = low, posZ = a.z, rotX = 0, rotY = yaw, rotZ = 0, scaleX = 0.02, scaleY = 0.02, scaleZ = 0.02 },
    ColorDiffuse = { r = color[1], g = color[2], b = color[3] }, Locked = true, Grid = false, Snap = false, Autoraise = false, Sticky = false, Tooltip = false, GUID = "a5c0de" }
  spawnObjectData({ data = data, position = { a.x, low, a.z }, rotation = { 0, yaw, 0 }, sound = false, callback_function = function(s)
    pcall(function() s.interactable = false end)
    local airy = Limbs.airy(s)
    state.facts.shot = airy and "airy" or "solid" -- für die Fehlersuche, steht nur im Spielstand
    if not airy then return s.destruct() end
    local since, big = Time.time, false
    everyFrame(function()
      local u = s ~= nil and (Time.time - since) / time or 2
      if u >= 1 then
        if s ~= nil then s.destruct() end
        return false
      end
      s.setPosition({ a.x + (x - a.x) * u, a.y + arc * 4 * u * (1 - u) - 0.25 * u, a.z + (z - a.z) * u })
      s.setRotation({ shot[4] and 720 * u or -math.deg(math.atan2(arc * 4 * (1 - 2 * u), far)), yaw, shot[4] and 500 * u or 0 })
      if not big then
        big = true
        s.setScale({ shot[2], shot[2], shot[1] })
      end
      return true
    end)
  end })
end

--- Zum Ziel drehen und zuschlagen: ausholen, vorschnellen, zurück. after wird im Augenblick des Treffers gerufen
function F.swing(o, x, z, after)
  if not lively(o) then return false end
  local p, guid = o.getPosition(), o.getGUID()
  local dx, dz = x - p.x, z - p.z
  local far = math.max(0.1, math.sqrt(dx * dx + dz * dz))
  local ux, uz, spin = dx / far, dz / far, 0
  local limb, body, own, ranged = Limbs.of(o), Limbs.body(o), clipOf(o, "attack"), far > FAR
  if F.is3D(o) then
    local yaw = angleTo(p, x, z) + (turned[guid] or 0)
    if body then Limbs.turn(body, yaw - o.getRotation().y, 0.28)
    else
      spin = (yaw - o.getRotation().y + 540) % 360 - 180
      if F.gentle() and math.abs(spin) > 1 then
        F.face(o, angleTo(p, x, z))
        spin = 0
      else frameTo(o, yaw) end
    end
  end
  local function strike()
    if ranged then shoot(o, x, z) end
    if after then Wait.time(function() try(after) end, ranged and 0.16 + 0.045 * far or 0) end
  end
  if limb then
    -- das Plättchen bleibt stehen, den Schlag führen die Glieder
    Limbs.attack(limb, ranged, 0.95)
    return quietly(o, { time = 0.95, events = { { at = 0.49, fn = strike } } })
  end
  local function done() if spin ~= 0 and o ~= nil then F.square(o) end end
  local reach = ranged and 0.06 or math.max(0.1, math.min(0.55, far - 0.95))
  -- wer eine eigene Angriffsanimation hat, dreht sich erst um und lehnt sich dann nur ein wenig hinein
  local t = own and { 0.24, 0.40, 0.52, 0.70 } or { 0.08, 0.38, 0.50, 0.62 }
  local function path(u)
    local s, a = 0, 0
    if ranged then
      -- anlegen, Rückstoß, zurück
      s, a = 0, 6 * smooth(part(u, 0.1, 0.45)) * (1 - part(u, 0.45, 0.5)) - 13 * smooth(part(u, 0.45, 0.54)) * (1 - smooth(part(u, 0.58, 1)))
      s = -0.10 * smooth(part(u, 0.45, 0.54)) * (1 - smooth(part(u, 0.6, 1)))
    else
      local back, hit, home = smooth(part(u, t[1], t[2])), part(u, t[2], t[3]) ^ 2, smooth(part(u, t[4], 1))
      s = (-0.12 * back * (1 - hit) + reach * hit) * (1 - home)
      a = (-14 * back * (1 - hit) + 22 * hit) * (1 - home)
      if own then a = a * 0.4 end
    end
    return { x = ux * s, z = uz * s, y = ranged and 0 or 0.12 * clamp(math.abs(s) / 0.3), yaw = spin * smooth(part(u, 0, own and 0.2 or 0.3)), lx = ux * a, lz = uz * a }
  end
  local events = { { at = ranged and 0.46 or t[3], fn = strike } }
  if own then table.insert(events, 1, { at = 0.21, fn = own }) end
  return start(o, { path = path, time = own and 1.25 or 0.85, radius = 2.4, events = events, done = done })
end

-- ---------------------------------------------------------------- Treffer, Heilung, Tod

--- Getroffen: zurückprallen und nachzittern. (fx, fz) = von dort kam der Schlag
function F.hit(o, fx, fz)
  if o == nil or not state.motion then return end
  pcall(function() o.highlightOn({ 1, 0.12, 0.08 }, 0.45) end)
  local limb = Limbs.of(o)
  if limb then if limb.walking or limb.down then return end elseif not lively(o) then return end
  local p, r = o.getPosition(), math.rad(F.heading(o))
  local ux, uz = -math.sin(r), -math.cos(r)
  if fx then
    local dx, dz = p.x - fx, p.z - fz
    local far = math.sqrt(dx * dx + dz * dz)
    if far > 0.2 then ux, uz = dx / far, dz / far end
  end
  if limb then return Limbs.hit(limb, ux, uz, 0.65) end
  builtIn(o, "hit")
  start(o, { time = 0.6, radius = 2.2, path = function(u)
    local k = smooth(part(u, 0, 0.14)) * (1 - part(u, 0.14, 1)) ^ 1.6
    local a = 19 * k * math.cos(math.pi * 3.5 * math.max(0, u - 0.14))
    return { x = ux * 0.10 * k, z = uz * 0.10 * k, y = 0.02 * k, lx = ux * a + uz * 5 * k * math.sin(u * 40), lz = uz * a - ux * 5 * k * math.sin(u * 40) }
  end })
end

--- Geheilt: ein kleiner Hüpfer
function F.cheer(o)
  if o == nil or not state.motion then return end
  pcall(function() o.highlightOn({ 0.25, 1, 0.35 }, 0.5) end)
  local limb = Limbs.of(o)
  if limb then
    if not limb.walking and not limb.down then Limbs.cheer(limb) end
    return
  end
  if not lively(o) then return end
  start(o, { time = 0.5, path = function(u) return { y = 0.2 * 4 * u * (1 - u), yaw = 0, lx = 0, lz = 0 } end })
end

--- In welche Richtung ist am meisten Platz zum Umfallen? Am liebsten weg vom Angreifer
local function roomAround(o, ux, uz)
  local p, best, bx, bz, others = o.getPosition(), -99, ux, uz, FH.figures()
  for i = 0, 11 do
    local a = math.rad(i * 30)
    local x, z, free = math.sin(a), math.cos(a), 9
    for _, f in ipairs(others) do
      if f.getGUID() ~= o.getGUID() then
        local q = f.getPosition()
        local d = math.sqrt((q.x - p.x - x * 1.1) ^ 2 + (q.z - p.z - z * 1.1) ^ 2)
        if d < free then free = d end
      end
    end
    local worth = math.min(free, 1.6) + 0.35 * (x * ux + z * uz)
    if worth > best then best, bx, bz = worth, x, z end
  end
  return bx, bz
end

--- Keine Trefferpunkte mehr: taumeln und nach hinten umkippen. Die Figur bleibt schräg liegen, bis die Spieler sie besiegen oder heilen
function F.fall(o, fx, fz)
  if o == nil or not state.motion or state.down[o.getGUID()] then return end
  pcall(function() o.highlightOn({ 1, 0.12, 0.08 }, 0.8) end)
  if o.RPGFigurine then return end -- die eingebauten Figuren legen sich selbst hin
  local guid, limb = o.getGUID(), Limbs.of(o)
  finish(guid)
  if not limb and not lively(o) then return end
  local p, r = o.getPosition(), math.rad(F.heading(o))
  local ux, uz = -math.sin(r), -math.cos(r)
  if fx and (p.x - fx) ^ 2 + (p.z - fz) ^ 2 > 0.04 then
    local far = math.sqrt((p.x - fx) ^ 2 + (p.z - fz) ^ 2)
    ux, uz = (p.x - fx) / far, (p.z - fz) / far
  end
  if limb then
    -- bricht auf seinem Plättchen zusammen
    state.down[guid] = { limbs = true }
    return Limbs.fall(limb, ux, uz, 1.2)
  end
  ux, uz = roomAround(o, ux, uz)
  builtIn(o, "die")
  local soft, h = o.use_gravity == false, math.max(0, math.min(1.5, p.y - bottom(o)))
  start(o, { time = 1.1, radius = 2.2, keep = true, path = function(u)
    local k, wild = part(u, 0.32, 0.72), 9 * math.sin(part(u, 0, 0.36) * math.pi * 3) * (1 - part(u, 0.3, 0.4))
    -- kippt immer schneller, federt einmal nach
    local a = 27 * k * k + 4 * math.sin(part(u, 0.72, 1) * math.pi) * (k >= 1 and -1 or 0)
    return { y = 0.03 * clamp(u * 4), lx = ux * a + uz * wild, lz = uz * a - ux * wild }
  end })
  state.down[guid] = { x = p.x, y = p.y, z = p.z, yaw = o.getRotation().y, h = h, lx = ux * 27, lz = uz * 27, soft = soft }
end

--- Wieder auf den Beinen
function F.rise(o)
  local guid = o ~= nil and o.getGUID()
  local d = guid and state.down[guid]
  if not d then return end
  finish(guid)
  state.down[guid] = nil
  if d.limbs then
    local limb = Limbs.of(o)
    if limb then Limbs.rise(limb, 0.7) end
    return
  end
  if o.held_by_color ~= nil then return end
  start(o, { time = 0.6, base = d, path = function(u)
    local k = 1 - smooth(u)
    return { y = 0.03 * k + 0.12 * math.sin(math.pi * u), lx = d.lx * k, lz = d.lz * k }
  end, done = function()
    if o ~= nil then o.use_gravity = not d.soft end
  end })
end

--- Besiegt: Der Mod nimmt die Figur vom Tisch und lässt im selben Augenblick an ihrer Stelle eine Münze fallen. Dort darf nichts mehr stehen,
--- sonst prallt die Münze ab und rollt über den Tisch. Deshalb gibt es kein Abbild mehr, das noch versinkt: zusammengebrochen ist sie schon vorher.
--- Und falls das Spiel zum Abräumen einen Moment länger braucht, ist die Figur bis dahin wenigstens ohne Körper
function F.vanish(o)
  if o == nil then return end
  if F.is3D(o) then Limbs.airy(o) end
  local guid = o.getGUID()
  Limbs.forget(guid)
  if playing[guid] then unpin(playing[guid].pins) end
  playing[guid], walking[guid], state.air2[guid], state.down[guid], moods[guid], placed[guid], landing[guid], state.face[guid] = nil, nil, nil, nil, nil, nil, nil, nil
end

-- ---------------------------------------------------------------- Zustände

--- Kleine Gesten, an denen man einen Zustand erkennt. first = er ist gerade erst dazugekommen
local GESTURES = {}
--- Stun: taumelt benommen im Kreis
function GESTURES.Stun(o, first)
  local size = first and 13 or 9
  start(o, { time = first and 2.2 or 1.8, path = function(u)
    local a, k = u * math.pi * 2 * 2, size * math.sin(math.pi * u)
    return { lx = k * math.sin(a), lz = k * math.cos(a), yaw = F.is3D(o) and 10 * math.sin(a) * math.sin(math.pi * u) or 0 }
  end })
end
--- Immobilize: reißt an unsichtbaren Fesseln
function GESTURES.Immobilize(o, first)
  local r = math.rad(F.heading(o))
  local ux, uz = math.sin(r), math.cos(r)
  start(o, { time = first and 1.2 or 0.9, path = function(u)
    local k = math.sin(math.pi * u)
    local a, b = 7 * k * math.sin(u * math.pi * 6), 6 * k * math.sin(u * math.pi * 9)
    return { lx = ux * a + uz * b, lz = uz * a - ux * b, yaw = (first and 9 or 6) * k * math.sin(u * math.pi * 7) }
  end })
end
--- Disarm: zuckt zurück und lässt dann den Kopf hängen
function GESTURES.Disarm(o, first)
  local r = math.rad(F.heading(o))
  local ux, uz = math.sin(r), math.cos(r)
  start(o, { time = first and 1.7 or 1.5, path = function(u)
    local a = first and -15 * smooth(part(u, 0, 0.1)) * (1 - smooth(part(u, 0.1, 0.35))) or 0
    a = a + 10 * smooth(part(u, first and 0.35 or 0, first and 0.6 or 0.35)) * (1 - smooth(part(u, 0.8, 1)))
    return { lx = ux * a, lz = uz * a }
  end })
end
local MOODS = { "Stun", "Disarm", "Immobilize" }

--- Zustände einer Figur beobachten; wer einen hat, zeigt es alle paar Sekunden
local function mood(o, guid)
  local m, new = moods[guid], nil
  local now = { next = m and m.next or Time.time + 3 + 3 * math.random() }
  for _, c in ipairs(MOODS) do
    now[c] = uiOn(o.UI, c)
    if now[c] and m and not m[c] and not new then new = c end
  end
  moods[guid] = now
  local limb = Limbs.of(o)
  if limb then return Limbs.mood(limb, now.Stun and "stun" or now.Disarm and "disarm" or now.Immobilize and "bound" or "", now.Stun, now.Immobilize) end
  if state.down[guid] then return end
  if new and lively(o) then
    now.next = Time.time + 6
    GESTURES[new](o, true)
  elseif Time.time > now.next and mooded < 3 and lively(o) and not busy then
    now.next = Time.time + 5 + 3 * math.random()
    for _, c in ipairs(MOODS) do
      if now[c] then
        mooded = mooded + 1
        GESTURES[c](o, false)
        break
      end
    end
  end
end

--- Einmal je halbe Sekunde für alle Figuren auf dem Tisch
function F.moods(list)
  if not state.motion then return end
  mooded = 0
  F.join(list)
  local seen = {}
  for _, o in ipairs(list) do
    local guid = o.getGUID()
    seen[guid] = true
    try(mood, o, guid)
  end
  for guid in pairs(moods) do if not seen[guid] then moods[guid] = nil end end
end

-- ---------------------------------------------------------------- Aufräumen

--- Ein Spieler greift zu: Bewegung abbrechen, Schwerkraft zurückgeben
function F.grabbed(o)
  local guid = o.getGUID()
  finish(guid, true)
  placed[guid], landing[guid] = nil, nil
  local d = state.down[guid]
  if d and not d.limbs then
    state.down[guid] = nil
    o.use_gravity = not d.soft
  end
end

--- Alles sofort zu Ende bringen (Würfel wird gelöscht, Animationen abgeschaltet)
function F.freeze()
  local list = {}
  for guid in pairs(playing) do list[#list + 1] = guid end
  for _, guid in ipairs(list) do finish(guid) end
  for guid, d in pairs(state.down) do
    local o = getObjectFromGUID(guid)
    if o ~= nil and not d.limbs then
      pose(o, d, {})
      o.use_gravity = not d.soft
    end
    state.down[guid] = nil
  end
  for guid, p in pairs(pinned) do
    if p.o ~= nil then p.o.locked = false end
    pinned[guid] = nil
  end
  -- wer gerade abgesetzt wird, kommt ohne den Würfel zu Ende
  for guid, m in pairs(landing) do
    release(guid, m)
    if m.o ~= nil and m.o.held_by_color == nil then
      local p = m.o.getPosition()
      m.o.setPositionSmooth({ p.x, m.y, p.z }, false, true)
    end
    landing[guid] = nil
  end
  Limbs.rest()
end

--- Beim Speichern merken, wer gerade festgehalten wird, und beim Laden loslassen
function F.pins()
  local list = {}
  for guid in pairs(pinned) do list[#list + 1] = guid end
  for guid, m in pairs(landing) do if m.held and not pinned[guid] then list[#list + 1] = guid end end
  return list
end
function F.thaw(pins, air)
  for _, guid in ipairs(pins or {}) do
    local o = getObjectFromGUID(guid)
    if o ~= nil then o.locked = false end
  end
  for guid in pairs(air or {}) do
    local o = getObjectFromGUID(guid)
    if o ~= nil and not (state.down or {})[guid] then
      stand(o, o.getPosition().x, o.getPosition().y + 0.05, o.getPosition().z)
      o.use_gravity = true
    end
  end
end

--- Bewegt der Würfel oder das Spiel diese Figur gerade noch?
function F.unsettled(o)
  local guid = o.getGUID()
  return (playing[guid] or walking[guid] or landing[guid] or placed[guid] or Limbs.acting(o) or o.isSmoothMoving()) and true or false
end
function F.playing(o) return o ~= nil and (playing[o.getGUID()] ~= nil or landing[o.getGUID()] ~= nil) end
--- Ein Spieler hat die Figur bewegt: festhalten, wie das Spiel sie danach sieht
function F.byHand(o) Wait.time(function() if o ~= nil and o.held_by_color == nil then try(record, "hand", o) end end, 1.8) end
F.ended, F.lively = ended, lively
