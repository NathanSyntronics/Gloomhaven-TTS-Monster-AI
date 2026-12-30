-- ============================================================================
-- GLIEDER
--
-- Die Figuren des Pakets bestehen ab Ausgabe 4 aus Einzelteilen: Das Objekt selbst ist nur das Plättchen, Rumpf, Kopf, Arme, Beine, Waffen und
-- Flügel sind angehängte Modelle. Das Skript setzt Lage und Drehung dieser Teile Bild für Bild (rig.lua rechnet die Haltungen aus). Wo das Spiel
-- das nicht zulässt, bleiben die Figuren steif und werden als Ganzes bewegt (motion.lua).
--
-- Der Gegenstand selbst bleibt dabei immer gerade stehen (0, 90, 180 oder 270 Grad): Schaut eine Figur in eine andere Richtung, dreht sich ihr Körper
-- auf dem Plättchen. Auf der Leiste eines schräg gedrehten Gegenstands kommen in Tabletop Simulator 2.0 keine Klicks an.
-- ============================================================================

local R = (function()
--@include rig.lua
end)()

local STEP = 0.001             -- Teil k ist um k Tausendstel größer als die Figur: daran erkennt es der Würfel wieder
local TINY = 0.01              -- Sterne und Kette warten auf ein Hundertstel geschrumpft auf ihren Einsatz
local BUDGET = 0.0022          -- so viele Sekunden je Bild dürfen Bewegungen kosten, die nur schön aussehen ...
local MOST = 0.006             -- ... und so viele die übrigen. Wer nicht drankommt, ist im nächsten Bild als Erster an der Reihe
local CALM = 1 / 25            -- wer nur dasteht, bewegt sich höchstens fünfundzwanzigmal je Sekunde ...
local MANY, COSTLY = 8, 1      -- ... und je Bild höchstens so viele Figuren, davon so viele, für die erst gerechnet werden muss
local figs, asked = {}, {}     -- GUID -> bewegliche Figur; GUID -> Versuche, sie dazu zu machen
local rigs = {}                -- Textform -> Skelett
local loops, stored = {}, 0    -- Skelett -> Zustand -> gemerkte Stützstellen; wie viele Runden das sind
local MEMORY = 30              -- mehr merkt sich der Würfel nicht, dann fängt er von vorn an
local form, stiff = nil, false -- wie das Spiel drei Zahlen haben will; true = es lässt Teile gar nicht bewegen
local box = nil                -- ein Vektor, der immer wieder benutzt wird, wenn das Spiel ihn sich nicht merkt
local running = false

--- Stoppuhr; das Spiel gibt nicht immer eine Zahl zurück
local function clock()
  local ok, t = pcall(function() return os.clock() + 0 end)
  return ok and t or nil
end

local function rigOf(text)
  rigs[text] = rigs[text] or R.read(text)
  return rigs[text]
end

local function put(t, field, x, y, z)
  if box then
    box.x, box.y, box.z = x, y, z
    return t.set(field, box)
  end
  if form == 1 then return t.set(field, Vector(x, y, z)) elseif form == 2 then return t.set(field, { x, y, z }) end
  return t.set(field, { x = x, y = y, z = z })
end
local function got(t, field)
  local v = t.get(field)
  return (v.x or v[1]) + 0, (v.y or v[2]) + 0, (v.z or v[3]) + 0
end

--- Lassen sich Teile bewegen, und in welcher Form nimmt das Spiel die Zahlen an? Einmal am ersten Teil ausprobieren
local function probe(t)
  for f = 1, 3 do
    form = f
    local ok, good = pcall(function()
      put(t, "localPosition", 0.013, 0.007, 0.011)
      local x, y, z = got(t, "localPosition")
      put(t, "localEulerAngles", 10, 20, 30)
      local a, b, c = got(t, "localEulerAngles")
      return math.abs(x - 0.013) + math.abs(y - 0.007) + math.abs(z - 0.011) < 0.002 and math.abs(a - 10) + math.abs(b - 20) + math.abs(c - 30) < 1
    end)
    if ok and good then
      -- darf derselbe Vektor immer wieder benutzt werden? Sonst entstehen bei jeder Bewegung Hunderte, die das Spiel wieder wegräumen muss
      pcall(function()
        box = f == 1 and Vector(0, 0, 0) or f == 2 and { 0, 0, 0 } or { x = 0, y = 0, z = 0 }
        put(t, "localPosition", 0.017, 0.005, 0.019)
        put(t, "localEulerAngles", 12, 22, 32)
        local x, y, z = got(t, "localPosition")
        local a, b, c = got(t, "localEulerAngles")
        if math.abs(x - 0.017) + math.abs(y - 0.005) + math.abs(z - 0.019) > 0.002 or math.abs(a - 12) + math.abs(b - 22) + math.abs(c - 32) > 1 then box = nil end
      end)
    end
    pcall(function()
      put(t, "localPosition", 0, 0, 0)
      put(t, "localEulerAngles", 0, 0, 0)
    end)
    if ok and good then return true end
    box = nil
  end
  form, box = nil, nil
  return false
end

--- Nummer des Teils aus seinem Maßstab
local function numberOf(size)
  if size < 0.5 then size = size / TINY end
  local k = (size - 1) / STEP
  local n = math.floor(k + 0.5)
  return n >= 1 and n <= 60 and math.abs(k - n) < 0.35 and n or nil
end

--- Die Teile einer Figur: { [Nummer] = Transform }, wie viele es sind, { [Nummer] = GameObject } und { Transform dessen, was am Boden steht }
local function collect(o, want)
  local nodes, found, bodies, layer, grounds = {}, 0, {}, o.getChildren() or {}, {}
  for _ = 1, 2 do
    local all, loose, deeper, odd = {}, {}, {}, 0
    for _, go in ipairs(layer) do
      local t, x, y, z = nil, nil, nil, nil
      pcall(function()
        t = go.getComponent("Transform")
        x, y, z = got(t, "localScale")
      end)
      -- was fest auf dem Boden steht, ist genau in Originalgröße da und zählt nicht mit
      if x and math.abs(x - 1) + math.abs(y - 1) + math.abs(z - 1) > 0.0004 then
        local part, n = { t, go }, numberOf(x)
        all[#all + 1] = part
        if math.abs(y - x) + math.abs(z - x) > 0.0006 then odd = odd + 1 end
        if n and n <= want and not nodes[n] then nodes[n], bodies[n], found = t, go, found + 1 else loose[#loose + 1] = part end
      elseif x and tostring(go.name):find("Model") then grounds[#grounds + 1] = t end
      pcall(function() for _, g in ipairs(go.getChildren() or {}) do deeper[#deeper + 1] = g end end)
    end
    if found == want then break end
    if found > 0 and #all == want then
      -- im gespeicherten Spiel war die Figur gerade gestaucht: dann sagen die Maßstäbe nichts, es gilt die Reihenfolge. War es nur ein Teil,
      -- füllt es die Lücke
      if odd > 1 then for n = 1, want do nodes[n], bodies[n] = all[n][1], all[n][2] end else
        for n = 1, want do
          local l = not nodes[n] and table.remove(loose, 1)
          if l then nodes[n], bodies[n] = l[1], l[2] end
        end
      end
      found = want
      break
    end
    if found > 0 or #deeper == 0 then break end
    layer = deeper
  end
  return nodes, found, bodies, grounds
end

--- Alle Kollisionskörper eines Teils
local function solidsOf(go, list, depth)
  for _, c in ipairs(go.getComponents() or {}) do if tostring(c.name):find("Collider") then list[#list + 1] = c end end
  if depth > 0 then for _, g in ipairs(go.getChildren() or {}) do solidsOf(g, list, depth - 1) end end
  return list
end

-- Zwei Arten, einen Kollisionskörper unwirksam zu machen: in einen bloßen Fühler verwandeln oder abschalten. Bis Version 2.1 waren sie abgeschaltet.
-- Seit Tabletop Simulator 2.0 nimmt die Leiste einer solchen Figur keine Klicks mehr an, sobald ein Skript sie verschoben hat. Fasst ein Spieler die
-- Figur an, schaltet das Spiel alles wieder ein, und die Leiste geht wieder. Ein Fühler bleibt eingeschaltet
local WAYS = { { "isTrigger", true }, { "enabled", false } }
local way = 1

--- Alle Teile einer Figur auf Art w unwirksam machen, w = 0: alle wieder fest. Rückgabe: hat es geklappt?
local function soften(f, w)
  local all = true
  for _, go in pairs(f.bodies) do
    for _, c in ipairs(solidsOf(go, {}, 1)) do
      for i, kind in ipairs(WAYS) do
        local field, goal = kind[1], kind[2]
        if i ~= w then goal = not goal end
        local ok, is = pcall(c.get, field)
        if ok and is ~= goal then
          pcall(c.set, field, goal)
          ok, is = pcall(c.get, field)
        end
        if i == w and (not ok or is ~= goal) then all = false end
      end
    end
  end
  return all
end

--- Nennt das Spiel noch vernünftige Maße für die Figur? Ein abgeschalteter Kollisionskörper zählt vielleicht als Punkt in der Mitte der Welt
local function sane(o)
  local ok, good = pcall(function()
    local b, p = o.getBounds(), o.getPosition()
    local function near(c, size, q) return math.abs(c - q) + size / 2 < 3 end
    return near(b.center.x, b.size.x, p.x) and near(b.center.z, b.size.z, p.z) and b.center.y - b.size.y / 2 > p.y - 0.8
  end)
  return not ok or good
end

--- Arme, Beine und Waffen sollen durch alles hindurchgehen: Ihre winzigen Kollisionskörper würden sonst Nachbarn anstoßen oder unter den Tisch
--- geraten und die Figur hochdrücken. Nur der Körper des ganzen Gegenstands bleibt fest. Beim Laden entstehen sie vielleicht erst später und das
--- Spiel schaltet sie vielleicht wieder ein, deshalb wird immer wieder nachgesehen. Rückgabe: false, wenn es nicht geht
local function loosen(f, o)
  if Time.time < f.look and not f.firm then return true end
  f.firm = nil
  f.looks = f.looks + 1
  f.look = Time.time + (f.looks < 8 and 0.8 or 10)
  local ok, good = pcall(function()
    while WAYS[way] do
      local done = soften(f, way)
      if done and sane(o) then return true end
      soften(f, 0)
      -- stimmen die Maße auch so nicht, liegt es nicht an den Teilen
      if done and not sane(o) then return soften(f, way) end
      way = way + 1
    end
    return false
  end)
  return not ok or good
end

--- Spiegelt das Spiel die Modelle beim Einlesen? Neben jedem Plättchen liegen zwei winzige Splitter bei +x und +z, dadurch ist die Mitte des
--- sichtbaren Kastens immer dorthin verschoben
local votes = { x = 0, z = 0 }
local function measureMirror(o)
  local ok, x, z = pcall(function()
    local b, s = o.getVisualBoundsNormalized(), o.getScale().x
    local d = b.offset
    if not d or math.abs(d.y or d[2] or 0) < 0.02 then
      local p = o.getPosition()
      d = { x = b.center.x - p.x, y = b.center.y - p.y, z = b.center.z - p.z }
    end
    -- die Mitte liegt bestimmt über dem Boden: daran ist zu sehen, wie herum der Abstand gemeint ist
    local sign = d.y >= 0 and 1 or -1
    return d.x * sign / s, d.z * sign / s
  end)
  if not ok or not x or math.abs(x) < 0.03 or math.abs(z) < 0.03 then return end
  votes.x, votes.z = votes.x + (x > 0 and 1 or -1), votes.z + (z > 0 and 1 or -1)
  state.mirror = { x = votes.x >= 0 and 1 or -1, z = votes.z >= 0 and 1 or -1 }
  for _, f in pairs(figs) do f.loop = nil end
end
local function mirror() return state.mirror or { x = -1, z = 1 } end

--- Teil k hinstellen; gesetzt wird nur, was sich merklich geändert hat. f.aim = so weit ist der Körper auf seinem Plättchen gedreht
local function fix(f, k, x, y, z, a, b, c, s1, s2, s3)
  local t, was = f.nodes[k], f.last[k]
  if not t then return end
  if f.aim ~= 0 then x, z, b = x * f.cos + z * f.sin, z * f.cos - x * f.sin, b + f.aim end
  if not was then
    was = { 9, 9, 9, 999, 999, 999, 0, 0, 0 }
    f.last[k] = was
  end
  if math.abs(x - was[1]) + math.abs(y - was[2]) + math.abs(z - was[3]) > 0.0008 then
    put(t, "localPosition", x, y, z)
    was[1], was[2], was[3] = x, y, z
  end
  if math.abs(a - was[4]) + math.abs(b - was[5]) + math.abs(c - was[6]) > 0.08 then
    put(t, "localEulerAngles", a, b, c)
    was[4], was[5], was[6] = a, b, c
  end
  if math.abs(s1 - was[7]) + math.abs(s2 - was[8]) + math.abs(s3 - was[9]) > 0.0008 then
    local s = 1 + k * STEP
    put(t, "localScale", s1 * s, s2 * s, s3 * s)
    was[7], was[8], was[9] = s1, s2, s3
  end
end

--- Eine Haltung in Zahlen, wie das Spiel sie haben will: neun je Teil, nämlich Lage, Drehwinkel und Maßstab. t = Zeitpunkt der
--- Eigenbewegungen, skip = Teile, auf die es nicht ankommt; dann stehen auch die Maßstäbe nur da, wo sie sich ändern
local function numbers(f, st, t, skip)
  local m, list = mirror(), {}
  local out = R.out(f.rig, R.place(f.rig, R.finish(f.rig, st, t, f.sign), skip))
  for k = 1, #f.rig.parts do
    local n, q = 9 * k - 9, out[k]
    if q then
      list[n + 1], list[n + 2], list[n + 3] = q.x * m.x, q.y, q.z * m.z
      list[n + 4], list[n + 5], list[n + 6] = R.euler(q.q, m.x, m.z)
      if not skip or R.swells(f.rig, k) then list[n + 7], list[n + 8], list[n + 9] = q.s1, q.s2, q.s3 end
    end
  end
  return list
end

--- Haltung auf die Teile übertragen
local function apply(f, st)
  f.now = st
  local l = numbers(f, st, Time.time + f.shift)
  for k = 1, #f.rig.parts do
    local n = 9 * k - 9
    fix(f, k, l[n + 1], l[n + 2], l[n + 3], l[n + 4], l[n + 5], l[n + 6], l[n + 7], l[n + 8], l[n + 9])
  end
end

-- ---------------------------------------------------------------- Ruhe

--- Wie sich die Figur gerade regt, ausgerechnet
local function breathe(f) apply(f, R.idle(f.rig, f.home, Time.time + f.shift, f.calm)) end

--- Die augenblickliche Haltung noch einmal auf alle Teile übertragen, weil sich der Körper gedreht hat
local function refresh(f) if f.calm > 0 then breathe(f) else apply(f, f.now) end end

--- Richtung des Körpers auf seinem Plättchen festlegen, in Grad gegenüber dem Gegenstand
local function setAim(f, aim)
  aim = (aim + 180) % 360 - 180
  if math.abs(aim) < 0.02 then aim = 0 end
  f.aim, f.sin, f.cos = aim, math.sin(math.rad(aim)), math.cos(math.rad(aim))
  state.face[f.guid] = aim ~= 0 and math.floor(aim * 100 + 0.5) / 100 or nil
  for _, t in ipairs(f.grounds) do pcall(put, t, "localEulerAngles", 0, aim, 0) end
end

--- Aus der Ruhe heraus etwas anderes beginnen: von der augenblicklichen Haltung aus, damit nichts springt
local function waken(f)
  if f.calm > 0 then f.now = R.idle(f.rig, f.home, Time.time + f.shift, f.calm) end
  f.calm = 0
end

--- Die Runde der Ruhebewegung für das, was diese Figur gerade ist. Alle derselben Art teilen sie sich. { time = Dauer, count = Stützstellen,
--- skip = Teile, die stehen bleiben, moving = die übrigen, [i] = Stützstelle, way = { [i] = Weg von dort zur nächsten } }
local function loopOf(f)
  local m, of = mirror(), loops[f.rig]
  local id = f.mood .. "/" .. f.want.stars .. f.want.bonds .. "/" .. m.x .. m.z
  if of and of[id] then return of[id] end
  if stored >= MEMORY then
    local n = 0
    for _ in pairs(figs) do n = n + 1 end
    if stored >= 2 * n then
      loops, stored, of = {}, 0, nil
      for _, g in pairs(figs) do g.loop = nil end
    end
  end
  of = of or {}
  loops[f.rig] = of
  local l = { skip = {}, moving = {}, way = {} }
  l.time, l.count = R.loop(f.rig)
  for k in pairs(R.roots(f.rig)) do l.skip[k] = true end
  if f.want.stars == 0 and f.rig.at.stars then l.skip[f.rig.at.stars] = true end
  for k = 1, #f.rig.parts do if not l.skip[k] and f.nodes[k] then l.moving[#l.moving + 1] = k end end
  of[id], stored = l, stored + 1
  return l
end
local function keyAt(f, l, i)
  if not l[i] then
    local t = i * l.time / l.count
    l[i] = numbers(f, R.idle(f.rig, f.home, t, 1), t, l.skip)
  end
  return l[i]
end
--- kürzester Weg zwischen zwei Winkeln
local function near(d) return d > 180 and d - 360 or d < -180 and d + 360 or d end
--- Weg von Stützstelle i zur nächsten. Steht ein Teil fast senkrecht, springen seine Drehwinkel, ohne dass es sich viel bewegt: dann gibt es
--- dazwischen nichts zu vermitteln
local function wayFrom(f, l, i)
  if not l.way[i] then
    local a, b, w = keyAt(f, l, i), keyAt(f, l, (i + 1) % l.count), {}
    for _, k in ipairs(l.moving) do
      local n = 9 * k - 9
      for j = n + 1, n + 3 do w[j] = b[j] - a[j] end
      for j = n + 4, n + 6 do w[j] = near(b[j] - a[j]) end
      if math.abs(w[n + 4]) + math.abs(w[n + 5]) + math.abs(w[n + 6]) > 100 then w[n + 4], w[n + 5], w[n + 6] = 0, 0, 0 end
      if a[n + 7] then for j = n + 7, n + 9 do w[j] = b[j] - a[j] end end
    end
    l.way[i] = w
  end
  return l.way[i]
end

--- Wer nur dasteht, regt sich ein wenig: zwischen zwei Stützstellen vermitteln und die Teile dorthin stellen. may = darf dafür gerechnet werden?
--- Rückgabe: wurde gerechnet? nil = diesmal nicht drangekommen
local function rest(f, now, may)
  local calm, dt, far = f.calm, math.min(0.1, now - f.drawn), 1
  if calm < 1 then
    -- in gut einer Sekunde aus der Grundhaltung in die Bewegung hineinfinden
    far = math.min(1, dt / 1.2 / (1 - calm))
    calm = math.min(1, calm + dt / 1.2)
  end
  local l = f.loop
  if not l then
    l = loopOf(f)
    f.loop = l
  end
  local at = (now + f.shift) % l.time / l.time * l.count
  local i = math.floor(at) % l.count
  local u, new = at - math.floor(at), not l.way[i]
  if new and not may then return nil end
  f.calm = calm
  local w, a, nodes, last = wayFrom(f, l, i), l[i], f.nodes, f.last
  for _, k in ipairs(l.moving) do
    local n, was, t = 9 * k - 9, last[k], nodes[k]
    local x, y, z = a[n + 1] + w[n + 1] * u, a[n + 2] + w[n + 2] * u, a[n + 3] + w[n + 3] * u
    local p, q, r = a[n + 4] + w[n + 4] * u, a[n + 5] + w[n + 5] * u, a[n + 6] + w[n + 6] * u
    if f.aim ~= 0 then x, z, q = x * f.cos + z * f.sin, z * f.cos - x * f.sin, q + f.aim end
    if far < 1 then
      local dp, dq, dr = near(p - was[4]), near(q - was[5]), near(r - was[6])
      if math.abs(dp) + math.abs(dq) + math.abs(dr) < 70 then p, q, r = was[4] + dp * far, was[5] + dq * far, was[6] + dr * far end
      x, y, z = was[1] + (x - was[1]) * far, was[2] + (y - was[2]) * far, was[3] + (z - was[3]) * far
    end
    if math.abs(x - was[1]) + math.abs(y - was[2]) + math.abs(z - was[3]) > 0.0008 then
      put(t, "localPosition", x, y, z)
      was[1], was[2], was[3] = x, y, z
    end
    if math.abs(p - was[4]) + math.abs(q - was[5]) + math.abs(r - was[6]) > 0.08 then
      put(t, "localEulerAngles", p, q, r)
      was[4], was[5], was[6] = p, q, r
    end
    if w[n + 7] then
      local s1, s2, s3 = a[n + 7] + w[n + 7] * u, a[n + 8] + w[n + 8] * u, a[n + 9] + w[n + 9] * u
      if far < 1 then s1, s2, s3 = was[7] + (s1 - was[7]) * far, was[8] + (s2 - was[8]) * far, was[9] + (s3 - was[9]) * far end
      if math.abs(s1 - was[7]) + math.abs(s2 - was[8]) + math.abs(s3 - was[9]) > 0.0008 then
        local s = 1 + k * STEP
        put(t, "localScale", s1 * s, s2 * s, s3 * s)
        was[7], was[8], was[9] = s1, s2, s3
      end
    end
  end
  return new
end

--- Einen ganzen Gegenstand körperlos machen, sodass er niemanden anstoßen kann. Rückgabe: false, wenn das Spiel das nicht zulässt
function Limbs.airy(o)
  local ok, done = pcall(function()
    local list, all = solidsOf(o, {}, 2), true
    for _, c in ipairs(list) do
      local off = false
      -- hier zuerst ganz abschalten: Auf diesen Gegenständen ist nichts anzuklicken
      for w = #WAYS, 1, -1 do
        local kind = WAYS[w]
        if not off then
          pcall(c.set, kind[1], kind[2])
          local good, is = pcall(c.get, kind[1])
          off = good and is == kind[2]
        end
      end
      all = all and off
    end
    return all and #list > 0
  end)
  return ok and done
end

--- Steckbrief für die Fehlersuche: Was sagt das Spiel zu den Teilen der ersten Figur? Steht nur im Spielstand
local function describe(o, found, want)
  local known = state.facts.limbs
  if known and (found < want or known:sub(1, 2) == "ok") then return end
  local t = { (found == want and "ok " or "only ") .. found .. " of " .. want .. " parts, form " .. tostring(form) .. ", way " .. way }
  pcall(function()
    local list = o.getChildren() or {}
    t[2] = #list .. " children"
    for i = 1, math.min(3, #list) do
      local go, names, size = list[i], {}, "?"
      for j, c in ipairs(go.getComponents() or {}) do names[j] = tostring(c.name) end
      pcall(function() size = string.format("%.4f", (got(go.getComponent("Transform"), "localScale"))) end)
      t[#t + 1] = tostring(go.name) .. " " .. size .. " " .. table.concat(names, "+") .. " > " .. #(go.getChildren() or {})
    end
  end)
  pcall(function()
    local d = o.getVisualBoundsNormalized().offset
    t[#t + 1] = string.format("offset %.3f %.3f %.3f", d.x, d.y, d.z)
  end)
  pcall(function()
    local b, p = o.getBounds(), o.getPosition()
    t[#t + 1] = string.format("box %.2f %.2f %.2f, foot %.2f", b.size.x, b.size.y, b.size.z, b.center.y - b.size.y / 2 - p.y)
  end)
  state.facts.limbs = table.concat(t, "; "):sub(1, 700)
  -- womit das Spiel die Teile malt: Bisher beachtet es nicht, dass Geister durchsichtig sein sollen
  pcall(function()
    local m, names = o.getChildren()[1].getMaterials()[1], {}
    for name in pairs(m.getVars() or {}) do names[#names + 1] = tostring(name) end
    table.sort(names)
    state.facts.paint = (tostring(m.shader) .. ": " .. table.concat(names, " ")):sub(1, 1200)
  end)
end

--- Das Spiel macht nicht mit: ab jetzt bewegen sich auch diese Figuren nur als Ganzes
function Limbs.giveUp()
  stiff = true
  say(tx("limbs_stiff"), GREY)
  Limbs.rest()
end

--- Während das Spiel eine Figur absetzt, sind ihre Teile so fest wie bei einer, die ein Spieler hinstellt. Das geht nur, solange sie ruhig dasteht:
--- Dann bleiben die winzigen Kollisionskörper alle innerhalb der Figur
function Limbs.firm(o, seconds)
  local f = Limbs.of(o)
  if not f or f.clip or f.walking or f.drag or f.down or f.mood == "disarm" or f.rig.at.saw then return end
  if pcall(soften, f, 0) then f.firm, f.look, f.looks = true, Time.time + seconds, math.min(f.looks, 7) end
end
--- Führt sie gerade eine Bewegung aus?
function Limbs.acting(o)
  local f = Limbs.of(o)
  return f ~= nil and (f.clip ~= nil or f.walking == true)
end

--- Neuer Versuch, wenn die Spieler den Schalter wieder auf bewegliche Glieder stellen
function Limbs.again() stiff, asked, way = false, {}, 1 end

--- Figur, deren Körper sich auf dem Plättchen drehen lässt, oder nil. Das geht auch, wenn die Animationen abgeschaltet sind
function Limbs.body(o)
  local f = o ~= nil and figs[o.getGUID()] or nil
  return f and f.o == o and f or nil
end
--- Sollen sich Arme und Beine bewegen?
local function alive() return state.motion and state.limbs end
--- Bewegliche Figur zu einem Objekt oder nil
function Limbs.of(o) return alive() and Limbs.body(o) or nil end

--- Aus einer Figur mit Einzelteilen eine bewegliche machen. text = Skelett in Textform
function Limbs.attach(o, text)
  if stiff or not text or text == "" then return nil end
  local guid = o.getGUID()
  local f = figs[guid]
  if f and f.o == o then return f end
  local a = asked[guid]
  if not a or a.o ~= o then
    a = { o = o, n = 0, next = 0 }
    asked[guid] = a
  end
  if Time.time < a.next then return nil end
  if a.n > 15 then
    -- keine einzige Figur gibt ihre Teile her
    if not form then Limbs.giveUp() end
    return nil
  end
  a.n, a.next = a.n + 1, Time.time + 0.4 + 0.25 * a.n
  local rig = rigOf(text)
  local ok, nodes, found, bodies, grounds = pcall(collect, o, #rig.parts)
  if not ok or found < #rig.parts then
    if a.n > 5 then describe(o, ok and found or 0, #rig.parts) end
    return nil
  end
  f = { bodies = bodies, looks = 0, look = 0 }
  if not loosen(f, o) or not form and not probe(nodes[1]) then return Limbs.giveUp() end
  f = { bodies = bodies, looks = 1, look = Time.time + 0.5, o = o, guid = guid, rig = rig, grounds = grounds, aim = 0, kind = R.kindOf(rig), nodes = nodes, last = {}, home = R.home(rig), now = R.home(rig), mood = "", sign = { stars = 0, bonds = 0 }, want = { stars = 0, bonds = 0 }, shift = math.random() * R.LOOP, drawn = 0, calm = 0 }
  asked[guid], figs[guid] = nil, f
  -- Höhe des Bezugspunkts über dem Boden: jetzt messen, denn schlägt sie zu, zählen auch die Fühler ihrer Arme und Beine zu ihren Maßen
  f.foot = math.max(0, math.min(1.5, o.getPosition().y - bottom(o)))
  describe(o, found, #rig.parts)
  if not state.face[guid] or not state.mirror then measureMirror(o) end
  setAim(f, state.face[guid] or 0)
  if state.down[guid] then f.down, f.home = true, f.kind.stance(rig, "down") end
  try(apply, f, f.home)
  Limbs.run()
  return f
end

--- Bewegung abspielen: keys = Folge von Haltungen, seconds = Dauer
function Limbs.play(f, keys, seconds)
  waken(f)
  loosen(f, f.o)
  keys[1] = { 0, f.now } -- von der augenblicklichen Haltung aus, damit nichts springt
  f.clip = { keys = keys, since = Time.time, time = seconds }
  Limbs.run()
end

--- Grundhaltung nach den Zuständen: "" = keiner
function Limbs.mood(f, name, stars, bonds)
  if f.down then name, stars, bonds = "down", false, false end
  stars, bonds = stars and 1 or 0, bonds and 1 or 0
  if stars ~= f.want.stars or bonds ~= f.want.bonds then f.want.stars, f.want.bonds, f.loop = stars, bonds, nil end
  if f.mood == name then return end
  waken(f)
  f.mood, f.loop = name, nil
  f.home = name == "" and R.home(f.rig) or f.kind.stance(f.rig, name)
  if not f.clip and not f.walking then Limbs.play(f, { { 0 }, { 1, f.home } }, 0.45) end
end

--- Körper sofort in eine Richtung stellen (Grad gegenüber dem Gegenstand)
function Limbs.aim(f, aim)
  f.turning = nil
  setAim(f, aim)
  if not f.walking and not f.clip then try(refresh, f) end
end
--- Körper dorthin drehen; ohne Animationen steht er sofort so da
function Limbs.turn(f, aim, seconds)
  local by = (aim - f.aim + 540) % 360 - 180
  if math.abs(by) < 0.1 then f.turning = nil return end
  if not state.motion then return Limbs.aim(f, aim) end
  f.turning = { from = f.aim, by = by, since = Time.time, time = seconds or 0.12 + math.abs(by) / 600 }
  Limbs.run()
end
local function veer(f)
  local t = f.turning
  local u = math.min(1, (Time.time - t.since) / t.time)
  setAim(f, t.from + t.by * u * u * (3 - 2 * u))
  if u >= 1 then f.turning = nil end
  if not f.clip and not f.walking and not f.drag then refresh(f) end
end

--- Richtung im Raum in die Richtungen der Figur umrechnen
local function toFigure(f, ux, uz)
  local a, m = math.rad(f.o.getRotation().y + f.aim), mirror()
  return R.into(f.rig, m.x * (ux * math.cos(a) - uz * math.sin(a)), m.z * (ux * math.sin(a) + uz * math.cos(a)))
end

function Limbs.attack(f, ranged, seconds) Limbs.play(f, f.kind.attack(f.rig, f.home, ranged), seconds) end
function Limbs.hit(f, ux, uz, seconds)
  local bx, bz = toFigure(f, ux, uz)
  Limbs.play(f, f.kind.hit(f.rig, f.home, bx, bz), seconds)
end
function Limbs.fall(f, ux, uz, seconds)
  local bx, bz = toFigure(f, ux, uz)
  local keys = f.kind.die(f.rig, f.home, bx, bz)
  waken(f)
  f.down, f.mood, f.home, f.loop = true, "down", keys[#keys][2], nil
  f.want.stars, f.want.bonds = 0, 0
  Limbs.play(f, keys, seconds)
end
function Limbs.rise(f, seconds)
  f.down, f.mood, f.home, f.loop = false, "", R.home(f.rig), nil
  Limbs.play(f, { { 0 }, { 1, f.home } }, seconds)
end
function Limbs.cheer(f)
  local up = {}
  for k, v in pairs(f.home) do up[k] = v end
  up.y = (up.y or 0) + 0.13
  if f.rig.kind == "man" then up.chest, up.head = R.turn(-9), R.turn(-14) end
  Limbs.play(f, { { 0 }, { 0.4, up, "out" }, { 1, f.home } }, 0.55)
end

-- so viele Doppelschritte (oder Hüpfer, Wellen) macht eine Figur auf einem Feld
local PACE = { hop = 0.5, glide = 0.5, slither = 0.6, swarm = 0.5, fly = 0.5, heavy = 0.75, shamble = 0.75 }
--- Laufen: way = zurückgelegte Felder, w = 0 bis 1, wie weit die Figur schon im Tritt ist
function Limbs.stride(f, way, w)
  if not f.walking then
    waken(f)
    f.walking, f.clip, f.before = true, nil, f.now
    loosen(f, f.o)
  end
  local st = f.kind.walk(f.rig, f.home, way * (PACE[f.rig.style.move or f.rig.style.walk or ""] or 1))
  try(apply, f, w < 1 and R.blend(f.rig, f.before, st, w) or st)
end
function Limbs.halt(f)
  f.walking, f.before = false, nil
  if not f.clip then Limbs.play(f, { { 0 }, { 1, f.home } }, 0.22) end
end

--- Ein Spieler zieht die Figur über den Tisch: Sie läuft dabei, und ihr Körper dreht sich auf dem Plättchen in die Richtung, in die es geht.
--- front = so weit ist ihre Vorderseite gegen den Gegenstand gedreht
function Limbs.carry(f, front)
  if f.down or f.walking then return end
  local p = f.o.getPosition()
  waken(f)
  f.clip, f.turning = nil, nil
  f.drag = { x = p.x, z = p.z, front = front, root = f.o.getRotation().y, start = f.aim, way = 0, w = 0, speed = 0, still = false }
  Limbs.run()
end
--- Losgelassen. yaw = in diese Richtung schaut sie jetzt, nil = wie vorher
function Limbs.release(f, yaw)
  local d = f.drag
  if d then d.yaw, d.freed = yaw, d.freed or Time.time end
end
local function pulled(f, dt)
  local d = f.drag
  local p, root = f.o.getPosition(), f.o.getRotation().y
  local dx, dz = p.x - d.x, p.z - d.z
  local far = math.sqrt(dx * dx + dz * dz) / HEX_W
  d.x, d.z = p.x, p.z
  if far > 2.5 or d.freed then far = 0 end -- umgesetzt, nicht gezogen
  d.speed = d.speed + (far / math.max(dt, 0.005) - d.speed) * math.min(1, 12 * dt)
  local moving = d.speed > 0.4
  -- dreht der Spieler die Figur in der Hand, dreht sich ihr Körper einfach mit
  if math.abs((root - d.root + 540) % 360 - 180) > 4 then d.root, d.yaw = root, nil end
  if moving and far > 0.008 then d.yaw = math.deg(math.atan2(dx, dz)) end
  d.w = math.max(0, math.min(1, d.w + (moving and 7 or -7) * dt))
  d.way = d.way + math.min(far, 2.6 * dt)
  -- der Körper dreht sich mit begrenzter Geschwindigkeit
  local off = ((d.yaw and d.yaw + d.front - root or d.start) - f.aim + 540) % 360 - 180
  local turned = math.abs(off) > 0.1
  if turned then setAim(f, f.aim + math.max(-600 * dt, math.min(600 * dt, off))) end
  if d.freed and d.w == 0 and not turned then
    f.drag = nil
    return Limbs.play(f, { { 0 }, { 1, f.home } }, 0.15)
  end
  if f.clip or d.w == 0 and d.still and not turned then return end
  d.still = d.w == 0
  local st = d.w > 0 and f.kind.walk(f.rig, f.home, d.way * (PACE[f.rig.style.move or f.rig.style.walk or ""] or 1)) or f.home
  try(apply, f, d.w > 0 and d.w < 1 and R.blend(f.rig, f.home, st, d.w) or st)
end

--- Zeichen für gelähmt und gefesselt wachsen oder schrumpfen
local function signs(f, dt)
  local busy = false
  for k, want in pairs(f.want) do
    local is = f.sign[k]
    if is ~= want then
      f.sign[k] = want > is and math.min(want, is + 3 * dt) or math.max(want, is - 3 * dt)
      busy = true
    end
  end
  return busy
end

--- Der Reihe nach, wer am längsten gewartet hat zuerst, bis die Zeit um ist
local function inTurn(list, seconds, least, fn)
  table.sort(list, function(a, b) return a.drawn < b.drawn end)
  local since = clock()
  for n, f in ipairs(list) do
    f.drawn = Time.time
    try(fn, f)
    local now = clock()
    if n >= least and (not since or not now or now - since > seconds) then break end
  end
end
local function playOn(f)
  local c = f.clip
  local u, last = (Time.time - c.since) / c.time, c.keys[#c.keys][2]
  if u < 1 then return apply(f, R.at(f.rig, c.keys, u)) end
  f.clip = nil
  apply(f, last)
  -- inzwischen gilt eine andere Grundhaltung
  if last ~= f.home then Limbs.play(f, { { 0 }, { 1, f.home } }, 0.4) end
end

--- Ein Bild weiter. Rückgabe: gibt es noch etwas zu tun?
local before, turnOf, cost = 0, 0, { frames = 0, moved = 0, time = 0 }
function Limbs.step()
  local now, acting, idle, any, due = Time.time, {}, {}, false, nil
  local dt = math.min(0.1, now - before)
  before = now
  for guid, f in pairs(figs) do
    if f.o == nil then figs[guid] = nil else
      any = true
      if f.looks < 8 and now >= f.look then due = f f.firm = nil end
      if f.turning then try(veer, f) end
      local grows = alive() and signs(f, dt)
      if f.drag then try(pulled, f, dt) end
      if not alive() then -- hier dreht sich höchstens der Körper
      elseif f.clip then acting[#acting + 1] = f
      elseif not f.walking and not f.drag then
        if grows then try(breathe, f)
        elseif not f.down and (state.idle or f.mood == "stun" or f.mood == "bound") then idle[#idle + 1] = f end
      end
    end
  end
  if due and not loosen(due, due.o) then
    Limbs.giveUp()
    return false
  end
  if #acting > 0 then inTurn(acting, MOST, 2, playOn) end
  -- wer nur dasteht: reihum, wer am Ende eines Bildes nicht mehr drankam, ist im nächsten der Erste
  local n, since, done, paid = #idle, clock(), 0, 0
  for i = 1, n do
    local f = idle[(turnOf + i - 1) % n + 1]
    if now - f.drawn >= CALM then
      local new = nil
      if state.idle then new = try(rest, f, now, paid < COSTLY)
      elseif paid < COSTLY then
        -- Ruhebewegung abgeschaltet: nur die Zeichen für gelähmt und gefesselt drehen sich
        try(apply, f, f.home)
        new = true
      end
      if new ~= nil then
        f.drawn, done = now, done + 1
        if new then paid = paid + 1 end
      end
      local t = clock()
      if done >= MANY or since and t and t - since > BUDGET then
        turnOf = (turnOf + i) % n
        break
      end
    end
  end
  -- für die Fehlersuche im Spielstand: Was kostet die Ruhe?
  cost.frames, cost.moved = cost.frames + 1, cost.moved + done
  local t = since and clock()
  if t then cost.time = cost.time + t - since end
  if cost.frames >= 1800 then
    state.facts.idle = string.format("%d figures, %.1f moved and %.2f ms per frame", n, cost.moved / cost.frames, cost.time / cost.frames * 1000)
    cost = { frames = 0, moved = 0, time = 0 }
  end
  return any
end

--- Schalter für die Ruhebewegung umgelegt: Wer sich eben noch regte, stellt sich wieder gerade hin
function Limbs.calm()
  for _, f in pairs(figs) do
    if not state.idle and f.o ~= nil and not f.clip and not f.walking and not f.drag and not f.down then Limbs.play(f, { { 0 }, { 1, f.home } }, 0.5) end
  end
end
function Limbs.run()
  if running then return end
  running = true
  before = Time.time
  local function frame()
    if Limbs.step() and state.motion then Wait.frames(frame, 1) else running = false end
  end
  Wait.frames(frame, 1)
end

--- Alles in Ruhehaltung (Animationen abgeschaltet). In welche Richtung jeder schaut, steht in state.face
function Limbs.rest()
  for _, f in pairs(figs) do
    if f.turning then setAim(f, f.turning.from + f.turning.by) f.turning = nil end
    f.sign = { stars = 0, bonds = 0 }
    if f.o ~= nil then pcall(apply, f, R.home(f.rig)) end
  end
  figs, asked = {}, {}
end
function Limbs.forget(guid) figs[guid], asked[guid] = nil, nil end

-- Mitspieler bekommen jede Bewegung eines Teils einzeln geschickt. Wer erst später dazukam oder eine Figur gerade noch lud, hat welche verpasst: Bei ihm
-- schaute dann vielleicht der Rumpf woandershin als die Beine. Deshalb setzt der Würfel in Ruhe reihum alle Teile einer Figur noch einmal
local EVERY, soon, hurry, company = 2, 0, 0, { at = -99, any = false }
--- Jemand ist dazugekommen: eine Weile lang schneller herumgehen, bis auch er alles geladen hat
function Limbs.hurry() hurry, company.at = Time.time + 240, -99 end
function Limbs.remind()
  local now = Time.time
  if now < soon then return end
  soon = now + (now < hurry and 0.4 or EVERY)
  if now - company.at > 5 then
    local ok, n = pcall(function() return #Player.getPlayers() end)
    company.at, company.any = now, ok and n > 1
  end
  if not company.any then return end
  local f = nil
  for _, x in pairs(figs) do
    if x.o ~= nil and not x.o.spawning and not (x.clip or x.walking or x.drag or x.turning) and (not f or (x.sent or 0) < (f.sent or 0)) then f = x end
  end
  if not f then return end
  f.sent, f.last = now, {}
  for _, t in ipairs(f.grounds) do pcall(put, t, "localEulerAngles", 0, f.aim, 0) end
  refresh(f)
end

-- ---------------------------------------------------------------- Teile im Spielstand

--- Angehängtes Teil k als Daten. part = Adresse oder { Adresse, Bild }. was, tint = Aussehen des Originals bei Miniaturen des Mods, solid = wie
--- undurchsichtig das Teil ist (Geister)
local function childOf(k, part, own, was, tint, solid)
  local mesh, image, sign = part, was and was.DiffuseURL or own.image, type(part) == "table"
  if sign then mesh, image, was, tint = part[1], part[2], nil, nil end
  local s = (1 + k * STEP) * (sign and TINY or 1)
  local white = { r = 1, g = 1, b = 1 }
  if solid and not sign then tint = { r = 1, g = 1, b = 1, a = solid } end
  return { GUID = string.format("%06x", 0xa00000 + k), Name = "Custom_Model", Transform = { posX = 0, posY = 0, posZ = 0, rotX = 0, rotY = 0, rotZ = 0, scaleX = s, scaleY = s, scaleZ = s },
    Nickname = "", Description = "", GMNotes = "", AltLookAngle = { x = 0, y = 0, z = 0 }, ColorDiffuse = tint or white, LayoutGroupSortIndex = 0, Value = 0, Locked = false, Grid = false, Snap = false,
    IgnoreFoW = false, MeasureMovement = false, DragSelectable = true, Autoraise = true, Sticky = true, Tooltip = true, GridProjection = false, HideWhenFaceDown = false, Hands = false,
    CustomMesh = { MeshURL = mesh, DiffuseURL = image, NormalURL = was and was.NormalURL or "", ColliderURL = own.speck or own.solid, Convex = true, MaterialIndex = was and was.MaterialIndex or 1, TypeIndex = 0,
      CustomShader = was and was.CustomShader or { SpecularColor = white, SpecularIntensity = 0, SpecularSharpness = 2, FresnelStrength = 0 }, CastShadows = not was or was.CastShadows == true },
    LuaScript = "", LuaScriptState = "", XmlUI = "" }
end
--- Ein Teil als Daten um die Mitte des Plättchens drehen
local function aimed(part, aim)
  local t, a = part.Transform, math.rad(aim or 0)
  t.posX, t.posZ = t.posX * math.cos(a) + t.posZ * math.sin(a), t.posZ * math.cos(a) - t.posX * math.sin(a)
  t.rotY = t.rotY + (aim or 0)
  return part
end
--- aim = in diese Richtung schaut der Körper von Anfang an
function Limbs.children(own, was, tint, aim)
  if not own.rig or not own.parts then return nil end
  local list, rig = {}, rigOf(own.rig)
  local ghost, still = not was and rig.style.ghost, not was and R.still(rig)
  for k, part in ipairs(own.parts) do
    -- durch einen Geist sieht man hindurch, durch seine Waffen etwas weniger
    local p, solid = rig.parts[k], ghost
    if ghost and p and (p.name:match("^tool") or p.name:match("^tip")) then solid = (1 + ghost) / 2 end
    list[k] = childOf(k, part, own, was, tint, solid)
    -- wer fliegt, hängt von Anfang an in der Luft
    if still then
      local q, m, t = still[k], mirror(), list[k].Transform
      t.posX, t.posY, t.posZ = q.x * m.x, q.y, q.z * m.z
      t.rotX, t.rotY, t.rotZ = R.euler(q.q, m.x, m.z)
    end
    aimed(list[k], aim)
  end
  return list
end

--- Was bei einer Figur fest auf dem Boden steht (Nest, Untergestell, Schlangenleib): ein Teil in Originalgröße, das sich nie bewegt
function Limbs.ground(what, own, aim) return aimed(childOf(0, what.mesh, { image = what.image, speck = own.speck, solid = own.solid }), aim) end
--- Dasselbe bei einer Miniatur des Mods, mit ihrem Bild und ihrer Farbe
function Limbs.relic(mesh, own, was, tint, aim) return aimed(childOf(0, mesh, own, was, tint), aim) end

--- Adressen der Teile einer Vorlage: Liste für own.parts und Kollisionskörper der Teile; nil = die Vorlage ist unvollständig
function Limbs.read(o, text)
  local want, parts, speck = #rigOf(text).parts, {}, nil
  local ok, children = pcall(function() return o.getData().ChildObjects end)
  if not ok or type(children) ~= "table" or #children < want then return nil end
  local image = nil
  pcall(function() image = o.getCustomObject().diffuse end)
  for i, c in ipairs(children) do
    local m = c.CustomMesh or {}
    local k = numberOf((c.Transform or {}).scaleX or 0) or i
    if k <= want and (m.MeshURL or "") ~= "" then
      parts[k] = (m.DiffuseURL or "") ~= (image or "") and { m.MeshURL, m.DiffuseURL } or m.MeshURL
      speck = speck or m.ColliderURL
    end
  end
  for k = 1, want do if not parts[k] then return nil end end
  return parts, speck
end

-- ---------------------------------------------------------------- Vorführung

--- Alle Bewegungen einer Figur nacheinander, zum Ansehen und Ausprobieren. pause = so lange steht sie vorher nur da. Rückgabe: Dauer in Sekunden
function Limbs.show(f, pause)
  local t = pause or 0
  local function at(seconds, fn)
    Wait.time(function() if Limbs.of(f.o) == f then try(fn) end end, t + 0.01)
    t = t + seconds
  end
  local since = 0
  at(2.4, function()
    since = Time.time
    local function frame()
      local d = Time.time - since
      if Limbs.of(f.o) ~= f then return end
      if d < 2.1 then
        Limbs.stride(f, d / 0.55, math.min(1, d / 0.15))
        Wait.frames(frame, 1)
      else Limbs.halt(f) end
    end
    frame()
  end)
  at(1.5, function() Limbs.attack(f, false, 0.95) end)
  if f.rig.style.ranged then at(1.5, function() Limbs.attack(f, true, 0.95) end) end
  at(1.4, function()
    local a = math.rad(f.o.getRotation().y + f.aim)
    Limbs.hit(f, -math.sin(a) * mirror().z, -math.cos(a) * mirror().z, 0.65)
  end)
  at(3.6, function() Limbs.mood(f, "stun", true, false) end)
  at(2.6, function() Limbs.mood(f, "disarm", false, false) end)
  at(2.6, function() Limbs.mood(f, "bound", false, true) end)
  at(0.8, function() Limbs.mood(f, "", false, false) end)
  at(2.6, function() Limbs.fall(f, 0, 0, 1.15) end)
  at(1.6, function() Limbs.rise(f, 0.7) end)
  return t
end
function Limbs.count() local n = 0 for _ in pairs(figs) do n = n + 1 end return n end
function Limbs.stiff() return stiff end
