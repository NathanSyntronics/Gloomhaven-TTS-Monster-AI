-- Glieder einer Figur bewegen: reine Rechnung ohne das Spiel, wird vom Würfel und von der Vorschau benutzt.
-- Koordinaten der Figur: y nach oben, sie schaut nach +z. Eine Haltung (Pose) sagt für jedes Teil eine Drehung (Quaternion { x, y, z, w }) gegenüber
-- der Ruhehaltung, bezogen auf sein Bezugsteil: Arme und Kopf auf die Brust, Beine auf die Hüfte.
local R = {}

local sqrt, sin, cos, abs, max, min, pi = math.sqrt, math.sin, math.cos, math.abs, math.max, math.min, math.pi

-- ---------------------------------------------------------------- Rechnen mit Drehungen

local ONE = { 0, 0, 0, 1 }
local function qmul(a, b)
  return { a[4] * b[1] + a[1] * b[4] + a[2] * b[3] - a[3] * b[2], a[4] * b[2] - a[1] * b[3] + a[2] * b[4] + a[3] * b[1],
    a[4] * b[3] + a[1] * b[2] - a[2] * b[1] + a[3] * b[4], a[4] * b[4] - a[1] * b[1] - a[2] * b[2] - a[3] * b[3] }
end
local function qrot(q, x, y, z)
  local a, b, c, w = q[1], q[2], q[3], q[4]
  local tx, ty, tz = 2 * (b * z - c * y), 2 * (c * x - a * z), 2 * (a * y - b * x)
  return x + w * tx + b * tz - c * ty, y + w * ty + c * tx - a * tz, z + w * tz + a * ty - b * tx
end
local function axis(x, y, z, deg)
  local l, h = sqrt(x * x + y * y + z * z), math.rad(deg) / 2
  if l < 1e-9 then return ONE end
  local s = sin(h) / l
  return { x * s, y * s, z * s, cos(h) }
end
--- Nicken (x), Drehen (y), Neigen (z) in Grad: erst neigen, dann nicken, dann drehen, alles in einem Schritt
local HALF = pi / 360
local function turn(px, py, pz)
  local cx, sx, cy, sy, cz, sz = 1, 0, 1, 0, 1, 0
  if px and px ~= 0 then cx, sx = cos(px * HALF), sin(px * HALF) end
  if py and py ~= 0 then cy, sy = cos(py * HALF), sin(py * HALF) end
  if pz and pz ~= 0 then cz, sz = cos(pz * HALF), sin(pz * HALF) end
  return { cy * sx * cz + sy * cx * sz, sy * cx * cz - cy * sx * sz, cy * cx * sz - sy * sx * cz, cy * cx * cz + sy * sx * sz }
end
local function slerp(a, b, t)
  if t <= 0 then return a elseif t >= 1 then return b end
  local d, s = a[1] * b[1] + a[2] * b[2] + a[3] * b[3] + a[4] * b[4], 1
  if d < 0 then d, s = -d, -1 end
  local p, q = 1 - t, t * s
  if d < 0.9995 then
    local o = math.acos(d)
    local k = sin(o)
    p, q = sin((1 - t) * o) / k, sin(t * o) / k * s
  end
  local x, y, z, w = a[1] * p + b[1] * q, a[2] * p + b[2] * q, a[3] * p + b[3] * q, a[4] * p + b[4] * q
  local l = 1 / sqrt(x * x + y * y + z * z + w * w)
  return { x * l, y * l, z * l, w * l }
end
--- kürzeste Drehung von Richtung a nach Richtung b
local function between(a, b)
  local ax, ay, az, bx, by, bz = a[1], a[2], a[3], b[1], b[2], b[3]
  local k = sqrt((ax * ax + ay * ay + az * az) * (bx * bx + by * by + bz * bz))
  if k < 1e-9 then return ONE end
  local w = ax * bx + ay * by + az * bz + k
  local x, y, z = ay * bz - az * by, az * bx - ax * bz, ax * by - ay * bx
  if w < 1e-6 * k then x, y, z, w = 1, 0, 0, 0 end
  local l = 1 / sqrt(x * x + y * y + z * z + w * w)
  return { x * l, y * l, z * l, w * l }
end
R.turn, R.slerp, R.qmul, R.qrot, R.between, R.axis = turn, slerp, qmul, qrot, between, axis

local function clamp(u) return max(0, min(1, u)) end
local function smooth(u) return u * u * (3 - 2 * u) end
local function part(u, a, b) return clamp((u - a) / (b - a)) end
local function lerp(a, b, t) return a + (b - a) * t end
local function conj(q) return { -q[1], -q[2], -q[3], q[4] } end

-- Was sich von selbst regt, wiederholt sich nach so vielen Sekunden: Dann genügt es, eine Runde davon auszurechnen und sich zu merken
R.LOOP = 12
--- Schwingung, die in einer Runde n-mal hin- und hergeht. Der Takt steht immer fest, überblendet wird nur der Ausschlag: Wer stattdessen den Takt
--- verändert, bringt nach einer Stunde Spielzeit alles zum Flattern
local function beat(n, t, a) return sin(n * pi / 6 * t + (a or 0)) end
--- Winkel, der sich in einer Runde n-mal ganz herumdreht, von -180 bis 180
local function round(n, t) return (30 * n * t + 180) % 360 - 180 end

-- ---------------------------------------------------------------- Skelett

-- Bezugsteil für die Drehung; wer hier fehlt, dreht sich mit dem Teil, an dem er hängt
local FRAME = { armR = "chest", armL = "chest", foreR = "chest", foreL = "chest", toolR = "chest", toolL = "chest", legR = "pelvis", legL = "pelvis", shinR = "pelvis", shinL = "pelvis",
  fR2 = "body", fL2 = "body", bR2 = "body", bL2 = "body" }

--- Skelett aus seiner Textform: "art;stil;name,elternteil,gelenk x,y,z,ende x,y,z;..."
function R.read(text)
  local rig, n = { parts = {}, at = {} }, 0
  for field in (text .. ";"):gmatch("([^;]*);") do
    n = n + 1
    if n == 1 then rig.kind = field elseif n == 2 then
      rig.style = {}
      for k, v in field:gmatch("(%w+)=([^,]+)") do rig.style[k] = tonumber(v) or v end
    elseif field ~= "" then
      local name, up, rest = field:match("^(%w+),(%d+),(.*)$")
      local v = {}
      for x in rest:gmatch("[^,]+") do v[#v + 1] = tonumber(x) end
      local p = { name = name, up = tonumber(up), at = { v[1], v[2], v[3] }, dir = { v[4] - v[1], v[5] - v[2], v[6] - v[3] } }
      p.long = sqrt(p.dir[1] ^ 2 + p.dir[2] ^ 2 + p.dir[3] ^ 2)
      rig.parts[#rig.parts + 1] = p
      rig.at[name] = #rig.parts
    end
  end
  for _, p in ipairs(rig.parts) do p.frame = FRAME[p.name] and rig.at[FRAME[p.name]] or p.up end
  return rig
end

--- Aus einer Haltung die Lage aller Teile: je Teil { q = Drehung, x, y, z = Verschiebung, s = Maßstab }.
--- pose = { [Teil] = Drehung, body = Drehung des ganzen Körpers, x, y, z = Verschiebung des Körpers, free = { [Teil] = { q, x, y, z, t } } }
--- skip = { [Nummer] = true }: diese Teile (und was an ihnen hängt) braucht gerade niemand
function R.place(rig, pose, skip)
  local out, bq = {}, pose.whole or rig.kind == "man" and pose.body or ONE
  local cx, cy, cz = pose.cx or 0, pose.cy or 0, pose.cz or 0 -- Punkt, um den sich der ganze Körper dreht
  local bx, by, bz = qrot(bq, -cx, -cy, -cz)
  bx, by, bz = bx + cx + (pose.x or 0), by + cy + (pose.y or 0), bz + cz + (pose.z or 0)
  for k, p in ipairs(rig.parts) do if not (skip and skip[k]) then
    local up, f = out[p.up], out[p.frame]
    -- ohne eigene Angabe bewegt sich ein Teil starr mit dem mit, an dem es hängt
    local own = pose[p.name]
    local q = own and (f and qmul(f.q, own) or qmul(bq, own)) or up and up.q or bq
    -- wohin ist das Gelenk gewandert?
    local jx, jy, jz = 0, 0, 0
    if up then
      jx, jy, jz = qrot(up.q, p.at[1] * up.s1, p.at[2] * up.s2, p.at[3] * up.s3)
      jx, jy, jz = jx + up.x, jy + up.y, jz + up.z
    else
      jx, jy, jz = qrot(bq, p.at[1], p.at[2], p.at[3])
      jx, jy, jz = jx + bx, jy + by, jz + bz
    end
    local s = pose.size and pose.size[p.name] or 1
    local s1, s2, s3 = s, s, s
    if type(s) == "table" then s1, s2, s3 = s[1], s[2], s[3] end
    local ox, oy, oz = qrot(q, p.at[1] * s1, p.at[2] * s2, p.at[3] * s3)
    local o = { q = q, x = jx - ox, y = jy - oy, z = jz - oz, s1 = s1, s2 = s2, s3 = s3 }
    local off = pose.move and pose.move[p.name]
    if off then o.x, o.y, o.z = o.x + off[1], o.y + off[2], o.z + off[3] end
    if p.name == "stars" or p.name == "bonds" then
      -- Zeichen: ihr Netz liegt um den Nullpunkt und wird an seinen Platz geschoben
      o.x, o.y, o.z = jx, jy, jz
      if p.name == "bonds" then o.q, o.x, o.y, o.z = ONE, p.at[1], p.at[2], p.at[3] end
    end
    local free = pose.free and pose.free[p.name]
    if free then
      -- liegt für sich (eine fallen gelassene Waffe)
      local t = free.t or 1
      local qx, qy, qz = qrot(free.q, p.at[1], p.at[2], p.at[3])
      local fx, fy, fz = free.x - qx, free.y - qy, free.z - qz
      if t < 1 then
        -- das Gelenk wandert im Bogen, die Drehung geht mit
        local gx, gy, gz = jx + (free.x - jx) * t, jy + (free.y - jy) * t * t, jz + (free.z - jz) * t
        q = slerp(q, free.q, t)
        qx, qy, qz = qrot(q, p.at[1], p.at[2], p.at[3])
        fx, fy, fz = gx - qx, gy - qy, gz - qz
      else q = free.q end
      o.q, o.x, o.y, o.z = q, fx, fy, fz
    end
    out[k] = o
  end end
  return out
end

--- Drehwinkel des Spiels (erst z, dann x, dann y) zu einer Drehung; mx, mz = -1, wenn das Spiel die Modelle in dieser Richtung spiegelt
function R.euler(q, mx, mz)
  local x, y, z, w = q[1], q[2], q[3], q[4]
  if mx * mz < 0 then
    -- gespiegelt: die Achse bleibt in der gespiegelten Richtung, die anderen beiden kehren sich um
    if mx < 0 then y, z = -y, -z else x, y = -x, -y end
  elseif mx < 0 then x, z = -x, -z end
  local s = max(-1, min(1, 2 * (w * x - y * z)))
  local ex = math.asin(s)
  local ey, ez = 0, 0
  if abs(s) < 0.9999999 then
    ey = math.atan2(2 * (x * z + w * y), 1 - 2 * (x * x + y * y))
    ez = math.atan2(2 * (x * y + w * z), 1 - 2 * (x * x + z * z))
  else
    ey, ez = math.atan2(-2 * (x * z - w * y), 1 - 2 * (y * y + z * z)), 0
  end
  return math.deg(ex), math.deg(ey), math.deg(ez)
end

-- ---------------------------------------------------------------- Haltungen

--- Punkte, mit denen eine Figur den Boden berührt: { Teil, x, y, z }
local function soles(rig)
  if rig.soles then return rig.soles end
  local l = {}
  for _, n in ipairs({ "shinR", "shinL" }) do
    local p = rig.parts[rig.at[n]]
    if p then
      local x, y, z = p.at[1] + p.dir[1], p.at[2] + p.dir[2], p.at[3] + p.dir[3]
      l[#l + 1] = { rig.at[n], x, y - 0.04, z }
      l[#l + 1] = { rig.at[n], x, y - 0.04, z + 0.10 }
      l[#l + 1] = { rig.at[n], p.at[1], p.at[2] - 0.03, p.at[3], true }
    end
  end
  for _, p in ipairs(rig.parts) do
    if p.name:match("^low") then l[#l + 1] = { rig.at[p.name], p.at[1] + p.dir[1], p.at[2] + p.dir[2], p.at[3] + p.dir[3] } end
  end
  rig.soles, rig.ground = l, 99
  for _, c in ipairs(l) do if not c[5] then rig.ground = min(rig.ground, c[3]) end end
  if rig.ground > 90 then rig.ground = 0.12 end
  return l
end

--- Den Körper so hoch setzen, dass der tiefste Fuß auf dem Boden steht
local function settle(rig, pose, deeper)
  local l = soles(rig)
  pose.y = deeper or 0
  if #l == 0 then return pose end
  local out, low = R.place(rig, pose), 99
  for _, c in ipairs(l) do
    local o = out[c[1]]
    local _, y = qrot(o.q, c[2], c[3], c[4])
    low = min(low, y + o.y)
  end
  pose.y = rig.ground - low + 2 * (deeper or 0)
  return pose
end

--- Angaben ergänzen: ein Teil ohne eigene Drehung bekommt die seines Vorgängers, damit Überblenden immer dasselbe vergleicht
local FOLLOW = { foreR = "armR", foreL = "armL", toolR = "foreR", toolL = "foreL", shinR = "legR", shinL = "legL" }
local ORDER = { "foreR", "foreL", "toolR", "toolL", "shinR", "shinL" }
local function complete(rig, pose)
  -- wer keine Brust hat, neigt sich im Ganzen
  if not rig.at.chest and pose.chest then pose.pelvis = pose.pelvis and qmul(pose.pelvis, pose.chest) or pose.chest end
  for _, n in ipairs(ORDER) do if rig.at[n] and not pose[n] then pose[n] = pose[FOLLOW[n]] end end
  return pose
end

-- Wer fliegt (hov = so hoch), berührt den Boden nicht: Alle Haltungen sind gerechnet, als stünde er darauf, angehoben wird erst ganz am Ende
-- (R.finish). low = 1: liegt am Boden, dazwischen hängt er tiefer
--- Zwischen zwei Haltungen überblenden
function R.mix(rig, a, b, t)
  if t <= 0 then return a elseif t >= 1 then return b end
  local o = { x = lerp(a.x or 0, b.x or 0, t), y = lerp(a.y or 0, b.y or 0, t), z = lerp(a.z or 0, b.z or 0, t) }
  o.cx, o.cy, o.cz = b.cx or a.cx, b.cy or a.cy, b.cz or a.cz
  if a.whole or b.whole then o.whole = slerp(a.whole or ONE, b.whole or ONE, t) end
  if a.body or b.body then o.body = slerp(a.body or ONE, b.body or ONE, t) end
  if a.flying or b.flying then o.flying = lerp(a.flying or 0, b.flying or 0, t) end
  if a.wings or b.wings then o.wings = lerp(a.wings or 0, b.wings or 0, t) end
  if a.blow or b.blow then o.blow = lerp(a.blow or 0, b.blow or 0, t) end
  if a.low or b.low then o.low = lerp(a.low or 0, b.low or 0, t) end
  if a.spell or b.spell then o.spell = lerp(a.spell or 1, b.spell or 1, t) end
  if a.swipe or b.swipe then o.swipe = lerp(a.swipe or 0, b.swipe or 0, t) end
  for _, p in ipairs(rig.parts) do
    local n = p.name
    if a[n] or b[n] then o[n] = slerp(a[n] or ONE, b[n] or ONE, t) end
  end
  for _, src in ipairs({ a.free or {}, b.free or {} }) do
    for n in pairs(src) do
      if not (o.free and o.free[n]) then
        local f, g = a.free and a.free[n], b.free and b.free[n]
        o.free = o.free or {}
        local w = g or f
        o.free[n] = { q = w.q, x = w.x, y = w.y, z = w.z, t = lerp(f and (f.t or 1) or 0, g and (g.t or 1) or 0, t) }
      end
    end
  end
  if a.size or b.size then
    o.size = {}
    for _, src in ipairs({ a.size or {}, b.size or {} }) do
      for n in pairs(src) do
        local f, g = a.size and a.size[n] or 1, b.size and b.size[n] or 1
        if type(f) == "table" or type(g) == "table" then
          if type(f) ~= "table" then f = { f, f, f } end
          if type(g) ~= "table" then g = { g, g, g } end
          o.size[n] = { lerp(f[1], g[1], t), lerp(f[2], g[2], t), lerp(f[3], g[3], t) }
        else o.size[n] = lerp(f, g, t) end
      end
    end
  end
  return o
end

--- Drehung, die ein Glied in eine Richtung zeigen lässt (bezogen auf Brust oder Hüfte). chest = deren Drehung, wenn die Richtung für den Raum gilt
local function aim(rig, name, x, y, z, chest)
  local p = rig.parts[rig.at[name]]
  if not p then return nil end
  if chest then x, y, z = qrot({ -chest[1], -chest[2], -chest[3], chest[4] }, x, y, z) end
  return between(p.dir, { x, y, z })
end

-- ---------------------------------------------------------------- Zweibeiner

local man = {}

--- Beine in Winkeln: thigh = Oberschenkel nach vorn, knee = Beugung (Grad), out = nach außen
local function leg(rig, pose, side, thigh, knee, out)
  if not rig.at["leg" .. side] then return end
  -- wer geduckt schleicht, geht in den Knien
  if rig.style.walk == "crouch" and knee < 100 then thigh, knee = 0.75 * thigh + 30, 0.8 * knee + 58 end
  local s, a, b = side == "R" and 1 or -1, math.rad(thigh), math.rad(thigh - knee)
  pose["leg" .. side] = aim(rig, "leg" .. side, s * (out or 0.14), -cos(a), sin(a))
  pose["shin" .. side] = aim(rig, "shin" .. side, s * (out or 0.14) * 0.5, -cos(b), sin(b))
end
local function arm(rig, pose, side, ax, ay, az, bx, by, bz, chest)
  if not rig.at["arm" .. side] then return end
  local s = side == "R" and 1 or -1
  pose["arm" .. side] = aim(rig, "arm" .. side, s * ax, ay, az, chest)
  pose["fore" .. side] = aim(rig, "fore" .. side, s * bx, by, bz, chest)
end
local function tool(rig, pose, side, x, y, z, chest)
  if rig.at["tool" .. side] and not rig.style["shield" .. side] then pose["tool" .. side] = aim(rig, "tool" .. side, (side == "R" and 1 or -1) * x, y, z, chest) end
end
--- Flaches flach hinlegen: Bogen, Klinge oder Wimpel um die Achse d drehen, bis die Senkrechte ihrer Ebene nach oben zeigt. n = "x:y:z"
local function level(q, d, n)
  if not n then return q end
  local x, y, z = tostring(n):match("^([^:]+):([^:]+):([^:]+)$")
  if not x then return q end
  x, y, z = qrot(q, tonumber(x), tonumber(y), tonumber(z))
  local l = sqrt(d[1] ^ 2 + d[2] ^ 2 + d[3] ^ 2)
  local a, b, c = d[1] / l, d[2] / l, d[3] / l
  -- u = nach oben, w = quer dazu, beide senkrecht zur Achse
  local ux, uy, uz = -b * a, 1 - b * b, -b * c
  local wx, wy, wz = b * uz - c * uy, c * ux - a * uz, a * uy - b * ux
  local turnBy = math.deg(math.atan2(x * wx + y * wy + z * wz, x * ux + y * uy + z * uz))
  if turnBy > 90 then turnBy = turnBy - 180 elseif turnBy < -90 then turnBy = turnBy + 180 end
  return qmul(axis(a, b, c, -turnBy), q)
end

--- Waffe neben die Figur auf den Boden legen. both = es liegen zwei da, jede auf ihrer Seite; broken = sie ist dabei zerbrochen
local function drop(rig, pose, side, both, broken)
  local p = rig.parts[rig.at["tool" .. side] or 0]
  if not p then return end
  local s = side == "R" and 1 or -1
  local flat = rig.style["shield" .. side]
  pose.free = pose.free or {}
  -- lange Waffen quer vor die Füße, damit sie nicht weit über das Plättchen ragen
  local dx, dz = -s * 0.93, 0.36
  if both then dx, dz = -s * 0.78, 0.62 end
  local q = flat and turn(-78, 20 * s, 0) or between(p.dir, { dx, 0.02, dz })
  if not flat then q = level(q, { dx, 0.02, dz }, rig.style["n" .. side]) end
  -- die Mitte der Waffe liegt vor der Mitte des Plättchens
  local back = rig.style["back" .. side] or 0
  local half = (p.long - back) * 0.5
  local e = broken and rig.parts[rig.at["tip" .. side] or 0]
  local far = e and sqrt((e.at[1] - p.at[1]) ^ 2 + (e.at[2] - p.at[2]) ^ 2 + (e.at[3] - p.at[3]) ^ 2) or 0
  -- ein langer Schaft bricht vor der Hand: beide Hälften liegen vor den Füßen über Kreuz
  local staff = e and back > 0.45
  if staff then half = (far - back) * 0.5 end
  local x, z = flat and s * 0.38 or both and s * 0.25 - dx * half or -dx * half, flat and 0.30 or (both and 0.33 or 0.36) - dz * half
  local floor = rig.style.walk == "float" and 0.12 or rig.ground or 0.12
  if staff then
    local ex, ez = -s * 0.86, -0.51
    pose.free["tip" .. side] = { q = level(between(e.dir, { ex, 0.03, ez }), { ex, 0.03, ez }, rig.style["m" .. side]), x = -0.5 * ex * e.long, y = floor + 0.07, z = 0.40 - 0.5 * ez * e.long }
  elseif e then
    -- das abgebrochene Ende liegt daneben, in einer anderen Richtung
    local ex, ez = dx * 0.62 + dz * 0.78 * s, dz * 0.62 - dx * 0.78 * s
    pose.free["tip" .. side] = { q = qmul(axis(ex, 0, ez, 24 * s), between(e.dir, { ex, 0, ez })), x = x + dx * (far + 0.05) - 0.5 * ex * e.long, y = floor + 0.035, z = min(0.52, z + dz * (far + 0.05) + 0.03) - 0.25 * ez * e.long }
  end
  if rig.style.twist then
    local t = turn(0, rig.style.twist)
    q = qmul(t, q)
    local x1, _, z1 = qrot(t, x, 0, z)
    x, z = x1, z1
  end
  pose.free["tool" .. side] = { q = q, x = x, y = floor + 0.035, z = z }
end

--- Manche Miniaturen des Mods stehen verdreht da: Der Körper zeigt in eine andere Richtung als die Figur. Wer läuft oder zuschlägt, dreht sich nach vorn
local function align(rig, pose)
  if not rig.style.twist then return pose end
  local t = turn(0, rig.style.twist)
  pose.body = pose.body and qmul(t, pose.body) or t
  if pose.x or pose.z then
    local x, _, z = qrot(t, pose.x or 0, 0, pose.z or 0)
    pose.x, pose.z = x, z
  end
  return pose
end

--- Wer fliegt, lässt die Beine baumeln
function man.hang(rig, pose)
  if rig.at.legR and not pose.legR then
    leg(rig, pose, "R", 12, 36, 0.10) leg(rig, pose, "L", -10, 44, 0.10)
    settle(rig, pose)
  end
  return complete(rig, pose)
end

function man.slack(rig, pose, chest, by)
  arm(rig, pose, "R", 0.26, -0.95, 0.10, 0.10, -0.95, 0.26, chest)
  arm(rig, pose, "L", 0.26, -0.95, 0.10, 0.10, -0.95, 0.26, chest)
  return pose
end

--- Hängende Arme so weit anwinkeln, dass Hände und Klauen auf dem Boden liegen und nicht darin. rR, rL = wie weit sie über das Handgelenk hinausreichen
local function hands(rig, p, chest)
  for _, side in ipairs({ "R", "L" }) do
    local far, k = rig.style["r" .. side], rig.at["fore" .. side]
    if far and k then
      local q = rig.parts[k]
      local f = 1 + far / q.long
      for i = 0, 6 do
        if i > 0 then arm(rig, p, side, 0.26 + 0.05 * i, -0.95 + 0.06 * i, 0.10 + 0.04 * i, 0.10 + 0.03 * i, -0.95 + 0.15 * i, 0.26 + 0.15 * i, chest) end
        local o = R.place(rig, p)[k]
        local _, y = qrot(o.q, q.at[1] + q.dir[1] * f, q.at[2] + q.dir[2] * f, q.at[3] + q.dir[3] * f)
        if y + o.y > 0.12 then break end
      end
    end
  end
end

--- Grundhaltungen: nil = Ruhe, "stun", "disarm", "bound", "down"
function man.stance(rig, name)
  soles(rig)
  local p = {}
  if name == "stun" then
    p.pelvis, p.chest = turn(3), turn(14)
    p.head = turn(24, 0, 10)
    man.slack(rig, p, qmul(p.pelvis, p.chest))
    for _, side in ipairs({ "R", "L" }) do
      -- wer einen Stab oder Speer hält, stützt sich darauf
      if rig.at["tool" .. side] and (rig.style["back" .. side] or 0) > 0.45 and not rig.style["shield" .. side] and not rig.style.two and rig.style.attack ~= "shoot" then
        local w = conj(qmul(p.pelvis, p.chest))
        p["arm" .. side], p["fore" .. side], p["tool" .. side] = w, w, w
      end
    end
    leg(rig, p, "R", 12, 26, 0.22) leg(rig, p, "L", 6, 24, 0.22)
    settle(rig, p)
    if rig.style.hov then p.low = 0.5 else hands(rig, p, qmul(p.pelvis, p.chest)) end
  elseif name == "disarm" then
    local side = rig.style.hand or "R"
    -- der Bogen steckt in der anderen Hand als die Sehne
    if (rig.style.attack == "shoot") and not rig.at["tool" .. side] or rig.style.attack == "shoot" and rig.at.toolL and rig.at.toolR and side == "R" then side = "L" end
    local other, s = side == "R" and "L" or "R", side == "R" and 1 or -1
    if rig.at["tool" .. side] or rig.at["tool" .. other] and not rig.style["shield" .. other] then
      if not rig.at["tool" .. side] then side, other, s = other, side, -s end
      p.chest = turn(10, 6 * s)
      p.head = turn(22, 16 * s)
      arm(rig, p, side, 0.34, -0.86, 0.36, 0.05, -0.45, 0.88, p.chest)
      -- auch die zweite Hand lässt los, wenn darin kein Schild steckt
      local second = rig.at["tool" .. other] and not rig.style["shield" .. other] and rig.style.attack ~= "shoot"
      drop(rig, p, side, second, true)
      if second or rig.style.two or rig.style.both or rig.style.attack == "shoot" then arm(rig, p, other, 0.34, -0.86, 0.30, 0.05, -0.52, 0.80, p.chest) end
      if second then drop(rig, p, other, true, true) end
    else
      -- nichts in der Hand, was fallen könnte: die Handgelenke sind vor dem Bauch zusammengebunden
      p.chest = turn(13)
      p.head = turn(20, 0, 8)
      arm(rig, p, "R", 0.16, -0.88, 0.40, -0.52, -0.42, 0.74, p.chest)
      arm(rig, p, "L", 0.16, -0.88, 0.40, -0.52, -0.42, 0.74, p.chest)
    end
  elseif name == "bound" then
    p.chest = turn(12, 10)
    p.head = turn(16, -12)
    p.low = rig.style.hov and 0.55 or nil -- die Kette zieht einen Flieger herunter
  elseif name == "down" then
    p.low = rig.style.hov and 1 or nil
    p.pelvis, p.chest = turn(8, 0, 5), turn(44, 10, 6)
    p.head = turn(34, 14, 10)
    man.slack(rig, p, qmul(p.pelvis, p.chest))
    if rig.at.legR then
      leg(rig, p, "R", 62, 150, 0.32) leg(rig, p, "L", 56, 146, 0.32)
      settle(rig, p)
      if rig.style.walk == "float" then p.y = p.y - max(0, rig.ground - 0.12) end
    elseif not rig.style.seat then p.y = -0.34 end
    if not rig.style.seat then p.z = -0.06 end
    p.tail = turn(34)
    hands(rig, p, qmul(p.pelvis, p.chest))
    local both = rig.at.toolR and rig.at.toolL and not rig.style.shieldR and not rig.style.shieldL
    for _, side in ipairs({ "R", "L" }) do if not rig.style["shield" .. side] then drop(rig, p, side, both, rig.style.spare or (rig.style["back" .. side] or 0) > 0.45) end end
  end
  if name == "stun" or name == "disarm" or name == "down" then
    if rig.at.xR1 then p.swipe = name == "stun" and 0.55 or 1 end
    align(rig, p)
    p.spell = 0 -- wer nicht bei Sinnen oder entwaffnet ist, hält keinen Zauber aufrecht
  end
  p.mood = name
  if rig.style.hov and name ~= "down" then man.hang(rig, p) end
  return complete(rig, p)
end

--- Eine Drehung zu der hinzufügen, die ein Teil in seiner Grundhaltung hat
local function add(p, home, n, q) p[n] = home[n] and qmul(q, home[n]) or q end

--- Ruhe: home ist die Grundhaltung, t die Zeit in Sekunden, w = 0 bis 1, wie sehr sie sich regt. Atmen, das Gewicht verlagern, sich umsehen.
--- Wer gelähmt ist, taumelt, wer gefesselt ist, zerrt an seinen Ketten
function man.idle(rig, home, t, w)
  local p, st, m = {}, rig.style, home.mood
  for k, v in pairs(home) do p[k] = v end
  if m == "down" or w <= 0 then return p end
  local breath, sway, slow = beat(3, t), beat(2, t, 0.7), st.walk == "heavy" and 1.25 or st.walk == "shamble" and 1.7 or 1
  local look = 0.62 * beat(1, t, 0.4) + 0.38 * beat(3, t, 1.9)
  local nod = 0.6 * beat(2, t, 2.6) + 0.4 * beat(5, t, 0.2)
  local stand = st.seat and 0.3 or 1
  --- aus der Hüfte: Die Beine drehen sich gegen, damit die Füße stehen bleiben
  local function hips(q)
    add(p, home, "pelvis", q)
    if st.hov then
      -- in der Luft pendeln sie nach
      for i, n in ipairs({ "legR", "legL", "shinR", "shinL" }) do if rig.at[n] then add(p, home, n, turn((i > 2 and 6 or 3.5) * w * beat(3, t, i % 2 == 1 and 1.2 or 2.8))) end end
      return
    end
    local fix = qmul(conj(p.pelvis), home.pelvis or ONE)
    for _, n in ipairs({ "legR", "legL", "shinR", "shinL" }) do if rig.at[n] then add(p, home, n, fix) end end
  end
  if m == "stun" then
    hips(turn(2.6 * w * stand * beat(3, t, pi / 2), 0, 3.2 * w * stand * beat(3, t)))
    add(p, home, "chest", turn(1.6 * w * beat(2, t), 0, 1.8 * w * beat(3, t, -0.5)))
    add(p, home, "head", turn(3 * w * beat(3, t, 0.8), 2 * w * beat(2, t), 7 * w * beat(3, t, -0.7)))
    return p
  end
  if m == "bound" then
    local tug = beat(4, t) * (0.6 + 0.4 * beat(1, t))
    hips(turn(0, 2 * w * stand * tug, 0.8 * w * stand * tug))
    add(p, home, "chest", turn(1.6 * w * breath, 4.5 * w * tug, -1.6 * w * tug))
    add(p, home, "head", turn(1.5 * w * nod, -5 * w * tug + 3 * w * look, 0))
  else
    hips(turn(w * slow * stand * beat(2, t, 1.9), 0, 1.9 * w * slow * stand * sway))
    add(p, home, "chest", turn(2.3 * w * breath, 3 * w * beat(2, t, 2.2), -1.1 * w * slow * sway))
    add(p, home, "head", turn(1.8 * w * nod - 1.2 * w * breath, (m == "disarm" and 4 or 8) * w * look, 1.6 * w * slow * slow * beat(2, t, 0.2)))
  end
  -- Arme schwingen nur, wenn nicht beide Hände dasselbe halten
  if not (st.two or st.hold or st.both or st.attack == "shoot" or st.attack == "bolt" or st.attack == "smash" or st.attack == "play") then
    for i, side in ipairs({ "R", "L" }) do
      local a, b = 3.1 * w * slow * beat(3, t, i == 1 and 0.9 or 2.2), 2 * w * beat(2, t, i == 1 and 0 or 1.3)
      -- ein langer Stab steht auf dem Boden, da hält die Hand still
      if (st["back" .. side] or 0) > 0.45 and not st["shield" .. side] then a, b = 0.25 * a, 0.25 * b end
      if rig.at["arm" .. side] then add(p, home, "arm" .. side, turn(a, 0, b)) end
      if rig.at["fore" .. side] then add(p, home, "fore" .. side, turn(1.7 * a, 0, b)) end
      if rig.at["tool" .. side] then add(p, home, "tool" .. side, turn(1.9 * a, 0, b)) end
    end
  end
  return p
end

--- Schritte: phase 0 bis 1 ist ein Doppelschritt
local STEP = { { 28, 6 }, { 19, 20 }, { 2, 8 }, { -14, 10 }, { -26, 18 }, { -16, 52 }, { 14, 62 }, { 33, 28 } }
local function stride(phase)
  local x = (phase % 1) * 8
  local i = math.floor(x)
  local t = x - i
  local a, b = STEP[i % 8 + 1], STEP[(i + 1) % 8 + 1]
  return lerp(a[1], b[1], t), lerp(a[2], b[2], t)
end
function man.walk(rig, home, phase)
  local st, up = rig.style.walk, rig.style.hov and 0 or 1
  if st == "fly" then
    -- hebt ab: Beine hängen nach hinten, die Flügel schlagen
    local s = sin(phase * 4 * pi)
    local p = { pelvis = turn(16), chest = qmul(turn(10, 0, 3 * sin(phase * 2 * pi)), home.chest or ONE), head = qmul(turn(-22), home.head or ONE), free = home.free }
    leg(rig, p, "R", -12 + 6 * s, 38, 0.12) leg(rig, p, "L", -20 - 6 * s, 46, 0.12)
    for _, side in ipairs({ "R", "L" }) do for _, n in ipairs({ "arm", "fore", "tool" }) do if rig.at[n .. side] then p[n .. side] = qmul(turn(8 * s), home[n .. side] or ONE) end end end
    p.flying, p.y, p.tail = 1, 0.17 * up + 0.035 * s, turn(-16, 8 * s)
    return complete(rig, align(rig, p))
  elseif st == "float" then
    -- schwebt vorgebeugt dahin, die Beine schleifen nach
    local s, c = sin(phase * 2 * pi), cos(phase * 2 * pi)
    local p = { pelvis = turn(10), chest = qmul(turn(7, 0, 2 * s), home.chest or ONE), head = qmul(turn(-13), home.head or ONE), free = home.free }
    leg(rig, p, "R", -8 + 5 * s, 26, 0.10) leg(rig, p, "L", -16 - 5 * s, 34, 0.10)
    for i, side in ipairs({ "R", "L" }) do for _, n in ipairs({ "arm", "fore", "tool" }) do if rig.at[n .. side] then p[n .. side] = qmul(turn((i == 1 and 5 or -5) * c), home[n .. side] or ONE) end end end
    p.y, p.blow, p.spell = 0.07 * up + 0.02 * s, 14 + 5 * s, home.spell
    return complete(rig, align(rig, p))
  end
  local p, wide = {}, st == "heavy" and 0.24 or 0.14
  local amp = st == "shamble" and 0.62 or st == "heavy" and 0.85 or 1
  local c = sin(phase * 2 * pi)
  for i, side in ipairs({ "R", "L" }) do
    local a, b = stride(phase + (i - 1) * 0.5)
    leg(rig, p, side, a * amp, b * (st == "shamble" and i == 1 and 0.35 or amp), wide)
  end
  local k = cos(phase * 2 * pi)
  p.pelvis = turn(0, -7 * k, (st == "heavy" and 5 or 2.5) * c)
  p.chest = qmul(turn(st == "shamble" and 14 or 7, 12 * k, -(st == "heavy" and 6 or 3) * c), home.chest or ONE)
  p.head = qmul(turn(-4, -5 * k, 0), home.head or ONE)
  for i, side in ipairs({ "R", "L" }) do
    -- wer ein Instrument spielt, lässt die Hände daran
    local f = rig.style.hold and not home["arm" .. side] and 0 or 1
    local w = turn((i == 1 and 1 or -1) * 14 * k * amp * f)
    for _, n in ipairs({ "arm", "fore", "tool" }) do
      if rig.at[n .. side] then p[n .. side] = qmul(n == "arm" and w or turn((i == 1 and 1 or -1) * 18 * k * amp * f), home[n .. side] or ONE) end
    end
  end
  p.free, p.blow, p.spell = home.free, 9 + 4 * sin(phase * 4 * pi), home.spell
  if rig.at.legR then settle(rig, p) elseif rig.style.seat then
    -- reitet auf dem, worauf sie sitzt
    p.pelvis, p.chest, p.body = nil, qmul(turn(4, 4 * k, 2 * c), home.chest or ONE), turn(3, 0, 3 * c)
  else
    -- ein Gewand schwebt wiegend dahin
    p.body = turn(6, 4 * c, 5 * sin(phase * 4 * pi))
    p.y = 0.025 * abs(c)
  end
  return align(rig, p)
end

--- Bewegungen als Folge von Haltungen: { Zeitpunkt 0 bis 1, Haltung, "in" = beschleunigt }
function man.attack(rig, home, ranged)
  local side = rig.style.hand or "R"
  local other = side == "R" and "L" or "R"
  local s = side == "R" and 1 or -1
  local how = rig.style.attack or "swing"
  if ranged and rig.style.ranged then how = rig.style.ranged end
  local a, b, c = {}, {}, {}
  if how == "swing" or how == "smash" then
    local two = how == "smash"
    a.pelvis, a.chest, a.head = turn(-2, 8 * s), turn(-12, 24 * s), turn(6, -20 * s)
    arm(rig, a, side, two and 0.30 or 0.62, 0.72, -0.35, two and -0.05 or 0.22, 0.86, -0.38)
    tool(rig, a, side, -0.20, 0.45, -0.87)
    b.pelvis, b.chest, b.head = turn(6, -8 * s), turn(24, -26 * s), turn(-10, 18 * s)
    arm(rig, b, side, 0.05, -0.16, 0.98, -0.18, -0.34, 0.92)
    tool(rig, b, side, -0.22, -0.42, 0.88)
    c.pelvis, c.chest, c.head = turn(8, -10 * s), turn(30, -34 * s), turn(-12, 20 * s)
    arm(rig, c, side, -0.18, -0.55, 0.80, -0.42, -0.72, 0.52)
    tool(rig, c, side, -0.62, -0.70, 0.32)
    if two then
      arm(rig, a, other, 0.30, 0.72, -0.10, -0.05, 0.86, -0.38)
      arm(rig, b, other, -0.05, -0.16, 0.98, -0.18, -0.34, 0.92)
      arm(rig, c, other, 0.05, -0.55, 0.80, -0.05, -0.72, 0.60)
    end
  elseif how == "thrust" then
    a.pelvis, a.chest, a.head = turn(-2, 14 * s), turn(-6, 24 * s), turn(2, -30 * s)
    arm(rig, a, side, 0.42, -0.30, -0.80, 0.10, -0.25, 0.75)
    tool(rig, a, side, -0.38, 0.05, 0.92)
    b.pelvis, b.chest, b.head = turn(4, -10 * s), turn(16, -26 * s), turn(-10, 24 * s)
    arm(rig, b, side, 0.10, -0.08, 1.0, 0.0, 0.02, 1.0)
    tool(rig, b, side, 0.38, 0.13, 0.92)
    c.pelvis, c.chest, c.head = b.pelvis, turn(18, -28 * s), b.head
    arm(rig, c, side, 0.10, -0.12, 1.0, 0.0, -0.02, 1.0)
    tool(rig, c, side, 0.40, 0.09, 0.92)
  elseif how == "shoot" then
    -- die Figur steht schon mit gespannter Waffe da
    a.chest, a.head = qmul(turn(-2, 4 * s), home.chest or ONE), qmul(turn(3, 0, -4), home.head or ONE)
    local function pull(p, back, up)
      for _, n in ipairs({ "arm", "fore", "tool" }) do
        if rig.at[n .. side] then p[n .. side] = qmul(turn(0, back * s, 0), qmul(turn(n == "arm" and up or 1.6 * up), home[n .. side] or ONE)) end
        if rig.at[n .. other] then p[n .. other] = qmul(turn(-up * 0.35), home[n .. other] or ONE) end
      end
    end
    pull(a, 9, 0)
    a.pelvis, a.chest = turn(-3), qmul(turn(-7, 9 * s), home.chest or ONE)
    -- die Hand fliegt von der Sehne nach hinten, der Bogen kippt nach vorn
    b.pelvis, b.chest, b.head = turn(3), qmul(turn(7, 16 * s), home.chest or ONE), qmul(turn(-5, -10 * s), home.head or ONE)
    pull(b, 0, 0)
    arm(rig, b, side, 0.84, 0.10, -0.52, 0.62, 0.42, -0.66)
    c.pelvis, c.chest, c.head = turn(2), qmul(turn(4, 12 * s), home.chest or ONE), qmul(turn(-3, -7 * s), home.head or ONE)
    pull(c, 0, 0)
    arm(rig, c, side, 0.80, -0.20, -0.55, 0.60, 0.05, -0.78)
    for _, p in ipairs({ b, c }) do
      p["tool" .. side] = nil
      if rig.at["tool" .. other] then p["tool" .. other] = qmul(turn(p == b and 20 or 28, 0, 8 * s), home["tool" .. other] or ONE) end
    end
  elseif how == "bolt" then
    -- Armbrust: zielen, Rückstoß
    a.pelvis, a.chest, a.head = turn(2), qmul(turn(6), home.chest or ONE), qmul(turn(5, 0, 6 * s), home.head or ONE)
    b.pelvis, b.chest, b.head = turn(-4), qmul(turn(-13), home.chest or ONE), qmul(turn(7), home.head or ONE)
    c.pelvis, c.chest, c.head = turn(-3), qmul(turn(-8), home.chest or ONE), home.head or ONE
    for _, q in ipairs({ { a, 0 }, { b, -15 }, { c, -8 } }) do
      for _, h in ipairs({ side, other }) do for _, n in ipairs({ "arm", "fore", "tool" }) do if rig.at[n .. h] then q[1][n .. h] = qmul(turn(n == "arm" and q[2] * 0.6 or q[2]), home[n .. h] or ONE) end end end
    end
  elseif how == "play" then
    -- ein lauter Akkord: zurücklehnen, dann mit dem ganzen Körper in die Saiten
    a.pelvis, a.chest, a.head = turn(-3), turn(-13, 12 * s), turn(-12, -8 * s)
    b.pelvis, b.chest, b.head = turn(5), turn(20, -10 * s), turn(8, 6 * s)
    c.pelvis, c.chest, c.head = turn(4), turn(15, -14 * s), turn(-6, 10 * s)
    for _, q in ipairs({ { a, -26 }, { b, 16 }, { c, 30 } }) do
      for _, h in ipairs({ side, other }) do for _, n in ipairs({ "arm", "fore", "tool" }) do if rig.at[n .. h] then q[1][n .. h] = h == side and n == "fore" and qmul(turn(0.4 * q[2], 0, 0.8 * q[2] * s), home[n .. h] or ONE) or home[n .. h] or ONE end end end
    end
  elseif how == "claw" then
    a.pelvis, a.chest, a.head = turn(-3), turn(-16), turn(-10)
    if rig.style.low then -- schwere Arme holen nach hinten aus statt nach oben
      arm(rig, a, "R", 0.80, -0.22, -0.42, 0.60, 0.05, 0.80) arm(rig, a, "L", 0.80, -0.22, -0.42, 0.60, 0.05, 0.80)
    else
      arm(rig, a, "R", 0.86, 0.40, -0.20, 0.42, 0.85, 0.20) arm(rig, a, "L", 0.86, 0.40, -0.20, 0.42, 0.85, 0.20)
    end
    b.pelvis, b.chest, b.head = turn(8), turn(30, -14 * s), turn(-22, 8 * s)
    arm(rig, b, side, 0.05, -0.10, 1.0, -0.25, -0.42, 0.88) arm(rig, b, other, 0.45, 0.25, 0.80, 0.10, 0.10, 1.0)
    c.pelvis, c.chest, c.head = turn(9), turn(34, 14 * s), turn(-22, -8 * s)
    arm(rig, c, side, -0.10, -0.62, 0.74, -0.35, -0.80, 0.40) arm(rig, c, other, 0.05, -0.12, 1.0, -0.25, -0.45, 0.86)
  elseif how == "breath" then
    -- holt tief Luft und speit
    a.pelvis, a.chest, a.head = turn(-3), turn(-15), turn(-26)
    arm(rig, a, side, 0.62, -0.50, -0.45, 0.45, -0.20, 0.60) arm(rig, a, other, 0.62, -0.50, -0.45, 0.45, -0.20, 0.60)
    b.pelvis, b.chest, b.head = turn(5), turn(22), turn(-6)
    arm(rig, b, side, 0.70, -0.45, -0.50, 0.55, -0.55, 0.10) arm(rig, b, other, 0.70, -0.45, -0.50, 0.55, -0.55, 0.10)
    c.pelvis, c.chest, c.head = turn(4), turn(18), turn(-9, 10 * s)
    arm(rig, c, side, 0.66, -0.50, -0.45, 0.50, -0.55, 0.20) arm(rig, c, other, 0.66, -0.50, -0.45, 0.50, -0.55, 0.20)
  else
    -- "cast": Kraft sammeln, dann mit beiden Händen nach vorn
    a.pelvis, a.chest, a.head = turn(-2), turn(-13, 10 * s), turn(-12, -6 * s)
    arm(rig, a, side, 0.55, -0.35, -0.60, 0.15, 0.55, 0.55) arm(rig, a, other, 0.72, 0.10, -0.40, 0.30, 0.75, 0.40)
    tool(rig, a, side, 0.10, 1, -0.10) tool(rig, a, other, 0.10, 1, -0.10)
    b.pelvis, b.chest, b.head = turn(4), turn(17, -12 * s), turn(-10, 8 * s)
    arm(rig, b, side, 0.16, 0.10, 1.0, 0.02, 0.22, 1.0) arm(rig, b, other, 0.30, 0.05, 0.95, 0.06, 0.28, 0.95)
    tool(rig, b, side, -0.10, 0.80, 0.60) tool(rig, b, other, -0.10, 0.80, 0.60)
    c.pelvis, c.chest, c.head = b.pelvis, turn(14, -10 * s), b.head
    arm(rig, c, side, 0.18, 0.02, 1.0, 0.04, 0.12, 1.0) arm(rig, c, other, 0.32, -0.03, 0.95, 0.08, 0.18, 0.95)
    tool(rig, c, side, -0.08, 0.86, 0.50) tool(rig, c, other, -0.08, 0.86, 0.50)
  end
  -- der freie Arm hält das Gleichgewicht
  for _, p in ipairs({ a, b, c }) do
    if not p["arm" .. other] and rig.at["arm" .. other] then
      local w = turn(p == a and -14 or 24, (p == a and -10 or 12) * s)
      for _, n in ipairs({ "arm", "fore", "tool" }) do if rig.at[n .. other] then p[n .. other] = qmul(w, home[n .. other] or ONE) end end
    end
  end
  -- Ausfallschritt
  if rig.at.legR and how ~= "shoot" and how ~= "bolt" then
    leg(rig, a, side, -8, 16, 0.18) leg(rig, a, other, 16, 22, 0.18) settle(rig, a) a.z = -0.07
    leg(rig, b, side, -34, 14, 0.18) leg(rig, b, other, 40, 44, 0.18) settle(rig, b) b.z = ranged and 0.02 or 0.12
    leg(rig, c, side, -34, 16, 0.18) leg(rig, c, other, 42, 48, 0.18) settle(rig, c) c.z = b.z
  elseif rig.style.seat then a.body, b.body, c.body = turn(-4), turn(5), turn(5)
  elseif how ~= "shoot" and how ~= "bolt" then a.z, b.z, c.z = -0.05, ranged and 0.02 or 0.12, 0.10 a.body, b.body, c.body = turn(-6), turn(9), turn(9) end
  a.blow, b.blow, c.blow = -4, 20, 12
  a.spell, b.spell, c.spell = (home.spell or 1) * 0.8, 1.3 * (home.spell or 1), 1.15 * (home.spell or 1)
  if rig.at.wingR then a.wings, b.wings, c.wings, b.flying = 16, -26, -20, 0.3 end
  if rig.at.xR1 then a.swipe, b.swipe, c.swipe = -1, 1, 0.8 end -- wer mehr als zwei Arme hat, schlägt mit allen zu
  for _, p in ipairs({ a, b, c }) do
    p.free, p.low = home.free, home.low
    align(rig, complete(rig, p))
  end
  if rig.style.hov then a.low, b.low = (home.low or 0) - 0.15, (home.low or 0) + 0.2 end -- holt Schwung und stößt herab
  if how == "shoot" or how == "bolt" then return { { 0, home }, { 0.34, a }, { 0.47, b, "in" }, { 0.62, c }, { 1, home } } end
  return { { 0, home }, { 0.36, a }, { 0.50, b, "in" }, { 0.62, c }, { 1, home } }
end

--- Getroffen: back = Richtung des Stoßes in der Figur (x, z), Länge 1
function man.hit(rig, home, bx, bz)
  bx, bz = bx or 0, bz or -1
  local a, b = {}, {}
  -- kippt in Stoßrichtung: Drehachse liegt quer dazu
  local function push(deg) return axis(bz, 0, -bx, deg) end
  a.pelvis, a.chest, a.head = push(7), qmul(push(22), home.chest or ONE), qmul(push(26), home.head or ONE)
  for i, side in ipairs({ "R", "L" }) do
    local s = i == 1 and 1 or -1
    local w = turn(-16, 0, 20 * s)
    for _, n in ipairs({ "arm", "fore", "tool" }) do if rig.at[n .. side] then a[n .. side] = qmul(n == "arm" and w or turn(-26, 0, 27 * s), home[n .. side] or ONE) end end
  end
  if rig.at.legR then leg(rig, a, "R", 14, 30, 0.18) leg(rig, a, "L", -4, 24, 0.18) settle(rig, a) end
  local far = rig.style.seat and 0.025 or 0.07
  a.x, a.z, a.free, a.flying, a.wings, a.blow = far * bx, far * bz, home.free, 0.4, -14, -10
  a.body, b.body, a.spell, b.spell = home.body, home.body, home.spell, home.spell
  b.pelvis, b.chest, b.head = push(-3), qmul(push(-9), home.chest or ONE), qmul(push(-14), home.head or ONE)
  for _, side in ipairs({ "R", "L" }) do for _, n in ipairs({ "arm", "fore", "tool" }) do if rig.at[n .. side] then b[n .. side] = qmul(turn(12), home[n .. side] or ONE) end end end
  b.free = home.free
  if rig.style.hov then a.low, b.low = home.low, home.low man.hang(rig, b) end
  complete(rig, a) complete(rig, b)
  return { { 0, home }, { 0.16, a, "out" }, { 0.55, b }, { 1, home } }
end

function man.die(rig, home, bx, bz)
  local down, hit = man.stance(rig, "down"), man.hit(rig, home, bx, bz)
  local a = {}
  a.pelvis, a.chest, a.head = turn(-3, 0, 3), turn(-8, 8), turn(-16, 10, -8)
  man.slack(rig, a, a.chest)
  if rig.at.legR then leg(rig, a, "R", 34, 78, 0.24) leg(rig, a, "L", 26, 66, 0.24) settle(rig, a) elseif not rig.style.seat then a.y = -0.10 end
  a.free, a.blow, a.low = home.free, 12, rig.style.hov and 0.75 or nil
  align(rig, complete(rig, a))
  return { { 0, home }, { 0.12, hit[2][2], "out" }, { 0.42, a }, { 0.72, down, "in" }, { 1, down } }
end
R.man = man

-- ---------------------------------------------------------------- Vierbeiner

local quad = {}
local LEGS = { "fR", "fL", "bR", "bL" }

--- Wer mit einem erhobenen Huf dasteht (style.stands), setzt ihn auf, sobald sich etwas tut: Winkel, um die beide Teile dieses Beins von dem Bein
--- der anderen Seite abweichen
local function raised(rig, name)
  rig.raised = rig.raised or {}
  if rig.raised[name] == nil then
    local other, a = name:sub(1, 1) .. (name:sub(2, 2) == "R" and "L" or "R"), {}
    for i, n in ipairs({ name, other, name .. "2", other .. "2" }) do
      local p = rig.parts[rig.at[n] or 0]
      if p then a[i] = math.deg(math.atan2(p.dir[3], -p.dir[2])) end
    end
    rig.raised[name] = a[1] and a[2] and a[3] and a[4] and a[1] - a[2] > 20 and { a[2] - a[1], a[4] - a[3] } or false
  end
  return rig.raised[name]
end

--- Bein drehen: up = oberer Teil nach vorn (Grad), bend = unterer Teil zusätzlich nach hinten
local function limb(rig, pose, name, up, bend, out)
  local s, low = name:sub(2, 2) == "R" and 1 or -1, bend - up
  local lift = rig.style.stands and raised(rig, name)
  if lift then up, low = up + lift[1], low - lift[2] end
  pose[name] = turn(-up, 0, (out or 0) * s)
  pose[name .. "2"] = turn(low, 0, (out or 0) * s * 0.5)
end
--- Steht das Tier auf den Hinterbeinen? Ein schweres Pferd bäumt sich nur zum Schlag auf
local function reared(rig) return rig.style.attack == "rear" and not rig.style.stands end
local function quadSoles(rig)
  if rig.soles then return end
  local l = {}
  for _, n in ipairs(LEGS) do
    local k = rig.at[n .. "2"]
    local p = rig.parts[k or 0]
    if p then l[#l + 1] = { k, p.at[1] + p.dir[1], p.at[2] + p.dir[2] - 0.03, p.at[3] + p.dir[3] + 0.03 } end
  end
  rig.soles, rig.ground = l, 99
  for _, c in ipairs(l) do rig.ground = min(rig.ground, c[3]) end
end

function quad.stance(rig, name)
  quadSoles(rig)
  local p = {}
  local body = rig.parts[rig.at.body or 1]
  local rear, maw, stands = reared(rig), rig.style.attack == "maw", rig.style.stands
  if name == "stun" then
    p.body = turn(4, 0, 6)
    p.neck, p.head = turn(16, 0, 8), turn(14, 10, 16)
    if maw then p.body, p.head = turn(6, 0, 9), turn(-9, 0, 5) end
    if not rear then
      limb(rig, p, "fR", 10, 26, 8) limb(rig, p, "fL", 6, 24, 8) limb(rig, p, "bR", 16, 26, 8) limb(rig, p, "bL", 12, 22, 8)
      settle(rig, p)
    end
    p.tail = turn(14)
  elseif name == "disarm" then
    p.body = turn(-5)
    p.neck, p.head = turn(26, 10), turn(16, 22)
    -- ein Maul ist entwaffnet, wenn es zu ist
    if maw then p.body, p.head = turn(10), turn(33) end
    if stands then
      p.body = turn(2)
      for _, n in ipairs(LEGS) do limb(rig, p, n, -2, 0) end
      settle(rig, p)
    elseif not rear then
      limb(rig, p, "fR", 4, 12, 3) limb(rig, p, "fL", 0, 10, 3) limb(rig, p, "bR", 22, 40, 4) limb(rig, p, "bL", 20, 38, 4)
      settle(rig, p)
    end
    p.tail = turn(-42)
    if rig.at.rider and rig.at.toolR and rig.style.mace then
      -- der Reiter sitzt mit leerer Hand da, seine Waffe liegt vor den Hufen
      p.rider, p.armR, p.foreR = turn(11, 8), turn(34), turn(52)
      drop(rig, p, "R", false, true)
    end
  elseif name == "bound" then
    p.neck, p.head = turn(12), turn(8, -10)
  elseif name == "down" then
    -- liegt auf der Seite
    local h, r = body.at[2], rig.style.flank or 0.17
    p.whole = turn(0, 0, 80)
    p.cx, p.cy, p.cz = 0, h, 0
    p.x, p.y, p.z = -0.20, -(h - r - rig.ground), 0.02
    p.neck, p.head = turn(16, 0, 12), turn(12, 0, 10)
    if rear then p.whole = turn(38, 0, 74) p.y = -(h - r - rig.ground) end
    limb(rig, p, "fR", 8, 24) limb(rig, p, "fL", 26, 34) limb(rig, p, "bR", -4, 10) limb(rig, p, "bL", -20, 6)
    p.tail = turn(8, 14)
    if rig.at.rider and rig.at.toolR and rig.style.mace then drop(rig, p, "R", false, true) end
    if maw then
      -- plumpst auf den Bauch, alle viere von sich gestreckt
      p.whole, p.cx, p.cy, p.cz, p.x, p.z = nil, nil, nil, nil, 0, 0
      p.body, p.head = turn(7, 0, 9), turn(13, 0, 4)
      p.y = -(h - r - rig.ground) - 0.02
      for i, n in ipairs(LEGS) do
        local s, f = i % 2 == 1 and 1 or -1, i < 3 and 1 or -1
        p[n], p[n .. "2"] = aim(rig, n, s * 0.95, -0.22 - 0.14 * s, 0.30 * f), aim(rig, n .. "2", -0.05 * s, -0.32 - 0.10 * s, 0.80 * f)
      end
    end
  end
  p.mood = name
  return p
end

--- Ruhe: Flanken heben und senken sich, der Kopf pendelt, der Schwanz schlägt. Die Beine bleiben stehen, wo sie sind
function quad.idle(rig, home, t, w)
  local p, st, m = {}, rig.style, home.mood
  for k, v in pairs(home) do p[k] = v end
  if m == "down" or w <= 0 then return p end
  local maw, breath = st.attack == "maw", beat(3, t)
  local look = 0.62 * beat(1, t, 0.4) + 0.38 * beat(3, t, 1.9)
  -- je weiter der Kopf vor dem Hals sitzt, desto weniger muss er sich drehen
  local k = rig.parts[rig.at.neck or 0]
  if k and rig.at.head then
    local h = rig.parts[rig.at.head]
    look = look * min(1, 0.30 / sqrt((h.at[1] + h.dir[1] - k.at[1]) ^ 2 + (h.at[3] + h.dir[3] - k.at[3]) ^ 2 + 1e-6))
  end
  local d = nil
  if m == "stun" then
    d = turn(2.0 * w * beat(3, t, pi / 2), 0, 2.8 * w * beat(3, t))
    add(p, home, "neck", turn(2.5 * w * beat(3, t, 0.8), 0, 4 * w * beat(3, t, -0.7)))
    add(p, home, "head", maw and turn(4 * w * beat(2, t)) or turn(2 * w * beat(2, t), 0, 5 * w * beat(3, t, -0.7)))
  else
    local calm = m == "disarm" and 0.6 or 1
    d = maw and turn(1.2 * w * beat(2, t, 1.9), 1.8 * w * look, 1.4 * w * beat(2, t)) or turn(0.8 * w * beat(2, t, 1.9), 0, 1.1 * w * beat(2, t))
    if m == "bound" then d = qmul(d, turn(0, 2.4 * w * beat(4, t), 0)) end
    add(p, home, "neck", turn(2.4 * w * breath, 4.5 * w * calm * look, 0))
    -- ein Maul atmet mit offenem Rachen
    add(p, home, "head", maw and turn(4.5 * w * calm * beat(3, t, 0.6)) or turn(2.6 * w * beat(5, t, 0.3) * calm - 1.2 * w * breath, 6.5 * w * calm * look, 2 * w * beat(2, t)))
  end
  add(p, home, "body", d)
  -- Gegendrehung der Beine, damit die Füße nicht rutschen
  local fix = qmul(conj(p.body), home.body or ONE)
  for _, n in ipairs(LEGS) do
    if rig.at[n] then add(p, home, n, fix) end
    if rig.at[n .. "2"] then add(p, home, n .. "2", fix) end
  end
  -- nur in der Höhe: An der Breite erkennt der Würfel die Teile in einem geladenen Spielstand wieder
  if rig.at.body then p.size = { body = { 1, 1 + 0.016 * w * breath, 1 } } end
  if rig.at.tail then add(p, home, "tail", turn(3 * w * beat(2, t), (m == "stun" and 4 or 11) * w * beat(3, t, 0.5), 0)) end
  if rig.at.rider then
    add(p, home, "rider", turn(1.8 * w * breath, 4 * w * look, 1.2 * w * beat(2, t)))
    if m ~= "disarm" then for i, n in ipairs({ "armR", "foreR", "toolR" }) do if rig.at[n] then add(p, home, n, turn((1.4 + 0.6 * i) * w * beat(3, t, 0.9))) end end end
  end
  return p
end

--- Trab: über Kreuz, phase 0 bis 1 ist ein Doppelschritt
function quad.walk(rig, home, phase)
  quadSoles(rig)
  local p, st = {}, rig.style.walk
  local amp = (st == "heavy" or rig.style.stands) and 20 or 27
  if reared(rig) then
    -- steht auf den Hinterbeinen: springt in Sätzen
    local s = sin(phase * 2 * pi)
    p.body = turn(12 + 9 * s)
    p.y, p.z = 0.10 * abs(s), 0
    limb(rig, p, "fR", 16 * s, -14 * s) limb(rig, p, "fL", -16 * s, 14 * s) limb(rig, p, "bR", -16 * s, 0) limb(rig, p, "bL", -12 * s, 0)
    p.neck, p.head = turn(-6 * s), turn(5 * s)
  else
    for i, n in ipairs(LEGS) do
      local f = (phase + ((i == 1 or i == 4) and 0 or 0.5)) * 2 * pi
      local lift = max(0, cos(f))
      limb(rig, p, n, amp * sin(f), (i < 3 and 50 or 38) * lift * lift)
    end
    p.body = turn(3.5 * sin(phase * 4 * pi), 0, 2.5 * sin(phase * 2 * pi))
    settle(rig, p)
    p.y = p.y + 0.035 * abs(sin(phase * 2 * pi))
    if rig.at.rider then p.rider = turn(-3.5 * sin(phase * 4 * pi + 0.5), 0, -2 * sin(phase * 2 * pi)) end
    p.neck = qmul(turn(-4 * sin(phase * 4 * pi + 0.6)), home.neck or ONE)
    p.head = qmul(turn(4 * sin(phase * 4 * pi)), home.head or ONE)
  end
  p.tail = turn(6 * sin(phase * 4 * pi), 14 * sin(phase * 2 * pi))
  return p
end

function quad.attack(rig, home, ranged)
  quadSoles(rig)
  local how = ranged and rig.style.ranged or rig.style.attack or "bite"
  local a, b, c = {}, {}, {}
  if how == "maw" then
    -- reißt das Maul auf, springt vor und beißt zu; aus der Ferne speit es
    a.body, a.head = turn(ranged and 9 or -7), turn(ranged and 24 or -27)
    limb(rig, a, "fR", 12, 24) limb(rig, a, "fL", 8, 22) limb(rig, a, "bR", 20, 30) limb(rig, a, "bL", 16, 28)
    settle(rig, a) a.z = -0.10
    b.body, b.head = turn(ranged and -9 or 11), turn(ranged and -31 or 31)
    limb(rig, b, "fR", 20, 4) limb(rig, b, "fL", 14, 2) limb(rig, b, "bR", -22, -8) limb(rig, b, "bL", -18, -6)
    settle(rig, b) b.z = ranged and 0.03 or 0.20
    c.body, c.head = turn(ranged and -6 or 9, ranged and 0 or 9, ranged and 0 or 7), turn(ranged and -24 or 33)
    limb(rig, c, "fR", 18, 6) limb(rig, c, "fL", 12, 4) limb(rig, c, "bR", -16, -4) limb(rig, c, "bL", -12, -2)
    settle(rig, c) c.z = ranged and 0.03 or 0.17
  elseif how == "pounce" or ranged and how ~= "breath" then
    a.body, a.neck, a.head = turn(6), turn(-16), turn(8)
    limb(rig, a, "fR", 18, 30) limb(rig, a, "fL", 14, 28) limb(rig, a, "bR", 26, 40) limb(rig, a, "bL", 22, 38)
    settle(rig, a) a.z = -0.12
    b.body, b.neck, b.head = turn(-17), turn(20), turn(-22)
    limb(rig, b, "fR", 50, -14) limb(rig, b, "fL", 42, -8) limb(rig, b, "bR", -34, -22) limb(rig, b, "bL", -28, -20)
    b.y, b.z = 0.15, ranged and 0.12 or 0.30
    c.body, c.neck, c.head = turn(8), turn(26, 8), turn(2, 12, 12)
    limb(rig, c, "fR", 24, 22) limb(rig, c, "fL", 16, 16) limb(rig, c, "bR", -14, 6) limb(rig, c, "bL", -6, 8)
    settle(rig, c) c.z = ranged and 0.08 or 0.24
  elseif how == "ram" then
    a.body, a.neck, a.head = turn(5), turn(12), turn(14)
    limb(rig, a, "fR", 14, 22) limb(rig, a, "fL", 6, 18) limb(rig, a, "bR", 22, 34) limb(rig, a, "bL", 14, 26)
    settle(rig, a) a.z = -0.15
    b.body, b.neck, b.head = turn(3), turn(16), turn(14)
    limb(rig, b, "fR", 30, 4) limb(rig, b, "fL", 22, 2) limb(rig, b, "bR", -28, -8) limb(rig, b, "bL", -22, -6)
    settle(rig, b) b.z = 0.30
    c.body, c.neck, c.head = turn(-9), turn(-26), turn(-24, 10)
    limb(rig, c, "fR", 24, 6) limb(rig, c, "fL", 14, 4) limb(rig, c, "bR", -16, 2) limb(rig, c, "bL", -10, 2)
    settle(rig, c) c.z = 0.26
  elseif how == "breath" then
    a.body, a.neck, a.head = turn(-5), turn(-24), turn(-6)
    b.body, b.neck, b.head = turn(4), turn(20, -10), turn(-10, -6)
    c.body, c.neck, c.head = turn(4), turn(20, 12), turn(-10, 8)
    a.z, b.z, c.z = -0.05, 0.04, 0.04
  elseif how == "rear" then
    -- bäumt sich auf und schlägt mit den Vorderhufen herunter
    a.body, a.neck, a.head = turn(-10), turn(-8), turn(6)
    limb(rig, a, "fR", 26, -8) limb(rig, a, "fL", 10, 10)
    limb(rig, a, "bR", 8, 0) limb(rig, a, "bL", 8, 0)
    b.body, b.neck, b.head = turn(24), turn(10), turn(8)
    limb(rig, b, "fR", 14, 30) limb(rig, b, "fL", 30, 26)
    limb(rig, b, "bR", -22, 0) limb(rig, b, "bL", -22, 0)
    a.z, b.z = -0.05, 0.14
    if rig.style.stands then
      -- steht sonst auf allen vieren: steigt hoch auf die Hinterbeine und kommt mit dem Schlag wieder herunter
      a.body, a.neck, a.head = turn(-34), turn(-4), turn(20)
      limb(rig, a, "fR", 42, 70) limb(rig, a, "fL", 60, 84)
      limb(rig, a, "bR", -36, -6) limb(rig, a, "bL", -28, 8)
      settle(rig, a) a.z = -0.10
      b.body, b.neck, b.head = turn(9), turn(18), turn(8)
      limb(rig, b, "fR", 30, 22) limb(rig, b, "fL", 16, 8)
      limb(rig, b, "bR", -14, 4) limb(rig, b, "bL", -4, 12)
      settle(rig, b) b.z = 0.16
    end
    c = b
    if rig.at.rider and rig.style.mace and rig.style.stands then
      a.rider, a.armR, a.foreR, a.toolR = turn(16, 12), turn(-16, 8), turn(-10), turn(-14)
      b.rider, b.armR, b.foreR, b.toolR = turn(15, -18), turn(50, -10), turn(22), turn(22)
    elseif rig.at.rider and rig.style.mace then
      -- ausholen und von oben zuschlagen
      a.rider, a.armR, a.foreR, a.toolR = turn(-9, 12), turn(-20, 8), turn(-12), turn(-16)
      b.rider, b.armR, b.foreR, b.toolR = turn(14, -16), turn(46, -10), turn(20), turn(20)
    elseif rig.at.rider then
      a.rider, a.armR, a.foreR = turn(-8, 14), turn(0, 26), turn(0, 20)
      a.toolR = turn(0, 6)
      b.rider, b.armR, b.foreR = turn(10, -18), turn(8, -40), turn(4, -34)
      b.toolR = turn(12, -4)
    end
  else
    -- "bite": der Hals schnellt vor
    a.body, a.neck, a.head = turn(-5), turn(-28), turn(12)
    b.body, b.neck, b.head = turn(7), turn(34), turn(-16)
    c.body, c.neck, c.head = turn(8), turn(38, 8), turn(-12, 14, 12)
    a.z, b.z, c.z = -0.07, 0.15, 0.14
  end
  for _, p in ipairs({ a, b, c }) do
    p.tail = p.tail or turn(p == a and 12 or -8)
    -- eine angenähte Schlange stößt mit zu
    if rig.at.serpA then p.serpA, p.serpB, p.serpC = turn(p == a and -10 or 16), turn(p == a and -16 or 34), turn(p == a and 10 or 6) end
  end
  return { { 0, home }, { 0.36, a }, { 0.50, b, "in" }, { 0.64, c }, { 1, home } }
end

function quad.hit(rig, home, bx, bz)
  quadSoles(rig)
  bx, bz = bx or 0, bz or -1
  local a, b = {}, {}
  local function push(deg) return axis(bz, 0, -bx, deg) end
  a.body, a.neck, a.head = push(10), qmul(push(18), home.neck or ONE), qmul(push(16), home.head or ONE)
  if not reared(rig) then
    limb(rig, a, "fR", 16, 18, 4) limb(rig, a, "fL", 12, 16, 4) limb(rig, a, "bR", 14, 30, 4) limb(rig, a, "bL", 10, 26, 4)
    settle(rig, a)
  end
  a.x, a.z, a.tail = 0.09 * bx, 0.09 * bz, turn(20)
  b.body, b.neck, b.head = push(-4), qmul(push(-8), home.neck or ONE), qmul(push(-8), home.head or ONE)
  if rig.at.serpA then a.serpA, a.serpB, a.serpC = push(14), push(24), push(30) end
  return { { 0, home }, { 0.16, a, "out" }, { 0.55, b }, { 1, home } }
end

function quad.die(rig, home, bx, bz)
  local down, hit = quad.stance(rig, "down"), quad.hit(rig, home, bx, bz)
  local a = {}
  a.body, a.neck, a.head = turn(6, 0, 10), turn(20, 0, 8), turn(14, 0, 10)
  if not reared(rig) then
    limb(rig, a, "fR", 24, 62) limb(rig, a, "fL", 18, 56) limb(rig, a, "bR", 26, 52) limb(rig, a, "bL", 22, 48)
    settle(rig, a)
  end
  return { { 0, home }, { 0.12, hit[2][2], "out" }, { 0.42, a }, { 0.74, down, "in" }, { 1, down } }
end
R.quad = quad

-- ---------------------------------------------------------------- Alles andere: Schwärme, Schlangen, Schleim, Dinge

-- Hier ist eine Haltung eine Liste von Reglern: lean = nach vorn geneigt, roll = zur Seite, yaw = gedreht (Grad), x, y, z = Verschiebung,
-- squash = gestaucht (1 = normal), head = Kopf und Hals nach vorn, tent = Fangarme und Arme nach vorn, droop = lassen sie hängen,
-- dash = Schwarm stößt nach vorn, spread = Schwarm stiebt auseinander, fall = Schwarm fällt herunter, flip = liegt auf dem Rücken, sink = versinkt,
-- roller = Rollwinkel, long = Zunge, glow = pulsiert, live = wie lebhaft es sich von selbst regt (1 = normal),
-- puls = nur in der Höhe gedehnt (daran ändert sich die Breite nicht, an der der Würfel die Teile in einem geladenen Spielstand wiedererkennt)
local wild = {}

--- Ruhe: Fangarme, Köpfe, Ringe und Flügel regen sich schon von selbst (wild.pose). Dazu wiegt sich das Ganze, bebt oder wippt, je nach Körper
function wild.idle(rig, home, t, w)
  local o, st, m = {}, rig.style, home.mood
  for k, v in pairs(home) do o[k] = v end
  if m == "down" or w <= 0 then return o end
  local function more(k, v) o[k] = (o[k] or 0) + v * w end
  if rig.at.muzzle then
    -- das Geschütz sucht langsam sein Ziel
    if m == "stun" then more("yaw", 5 * beat(1, t)) elseif m ~= "disarm" then more("gun", 2.4 * beat(2, t)) more("yaw", 3 * beat(1, t, 1)) end
  elseif rig.at.c1 or st.fall == "sink" then
    -- Schwärme und schwere Dinge aus Stein wiegen sich nicht; eine Stachelkugel ruckt hin und her
    if st.move == "roll" then more("roller", 5 * beat(2, t)) end
  elseif st.beats then
    -- ein Herz: zwei kurze Stöße, dann eine Pause
    local u, k = t % 1.2, m == "stun" and 0.5 or 1
    local function knock(at, long) local d = (u - at) / long return d * d < 1 and (1 - d * d) ^ 2 or 0 end
    more("puls", k * (0.065 * knock(0.25, 0.22) + 0.040 * knock(0.55, 0.18))) more("roll", 1.2 * beat(5, t)) more("lean", 1.0 * beat(5, t, 1.2))
  elseif st.soft then
    more("puls", 0.07 * beat(3, t)) more("roll", 5 * beat(2, t)) more("lean", 4 * beat(3, t, 1.2))
  elseif st.spring then more("roll", 3 * beat(5, t)) more("lean", 2.2 * beat(4, t, 1))
  elseif st.fall == "tilt" and st.move == "glide" then more("roll", 0.9 * beat(2, t)) more("lean", 0.7 * beat(3, t, 1))
  else
    local k = m == "stun" and 1.8 or 1
    more("roll", 1.7 * k * beat(2, t)) more("lean", 1.5 * k * beat(3, t, 1.2))
    if st.move == "hop" then more("puls", 0.022 * beat(4, t, 0.5)) end
    if st.move == "slither" then more("yaw", 1.8 * beat(2, t, 2)) more("head", 2.5 * beat(3, t, 2)) end
    if st.move == "glide" then more("y", 0.012 * (1 + beat(3, t))) end
  end
  return o
end

local function wildStance(rig, name)
  local fall = rig.style.fall
  if rig.at.muzzle then
    -- ein Geschütz: entwaffnet = das Rohr ist gebrochen, besiegt = es stürzt aus seiner Gabel
    if name == "stun" then return { gun = -11, yaw = 13, live = 0 } end
    if name == "disarm" then return { gun = -12, broken = 1, live = 0 } end
    if name == "down" then return { broken = 1, crash = 1, sink = 0.02, lean = 3, roll = -5, live = 0 } end
    return {}
  end
  if name == "stun" then return { lean = 4, roll = 7, head = 14, droop = 0.55, squash = 0.93, live = 0.35, drift = 1, sink = rig.style.hov and 0.14 or nil } end
  if name == "disarm" then return { lean = 5, head = 24, droop = 0.8, squash = 0.95, live = 0.4, long = 0.6 } end
  if name == "bound" then return { squash = 0.97, live = 0.8, sink = rig.style.hov and 0.16 or nil } end
  if name == "down" then
    if fall == "melt" then return { squash = 0.34, wide = 0.86, head = 40, droop = 1, live = 0 } end
    if fall == "limp" then return { squash = 0.62, wide = 0.95, roll = 9, lean = 5, head = 16, droop = 1, live = 0, long = 1.25 } end
    if fall == "drop" then return { fall = 1, lean = 0, live = 0, head = 20, droop = 1, sink = rig.at.c1 and 0 or 0.30, roll = rig.at.c1 and 0 or 55 } end
    if fall == "flip" then return { flip = 1, live = 0, droop = 1, head = 10 } end
    if fall == "tilt" then return { roll = 34, sink = 0.10, live = 0, droop = 1, head = 20 } end
    if fall == "sink" then return { sink = 0.42, roll = 13, lean = 9, live = 0, squash = 0.96 } end
    if fall == "sag" then return { sink = 0.20, lean = 12, roll = 8, head = 34, droop = 1, live = 0, squash = 0.82 } end
    return { sink = 0.10, lean = 16, squash = 0.70, wide = 1.08, head = 52, droop = 1, live = 0 } -- "droop"
  end
  return {}
end
function wild.stance(rig, name)
  local o = wildStance(rig, name)
  -- ein Geschütz ohne eigenes Bruchstück lässt den Lauf hängen
  if rig.at.gun and not rig.at.muzzle and rig.style.attack ~= "volley" then o.gun = name == "stun" and -12 or name == "disarm" and -20 or name == "down" and -26 or nil end
  o.mood = name
  return o
end

function wild.walk(rig, home, phase)
  local m, s, o = rig.style.move, sin(phase * 2 * pi), {}
  for k, v in pairs(home) do o[k] = v end
  local function add(k, v) o[k] = (o[k] or (k == "squash" and 1 or 0)) + v end
  if m == "hop" then
    -- zwei Hüpfer je Doppelschritt
    local h = abs(s)
    add("y", 0.20 * h) add("squash", 0.16 * h - 0.10 * (1 - h) ^ 2) add("lean", 7 * cos(phase * 4 * pi)) add("tent", 14 * h)
  elseif m == "glide" then add("y", 0.03 + 0.02 * s) add("lean", 7) add("roll", 4 * s)
  elseif m == "slither" then add("yaw", 6 * s) add("roll", 4 * cos(phase * 2 * pi)) add("squash", 0.05 * sin(phase * 4 * pi)) add("head", 6 * sin(phase * 4 * pi)) add("lean", 5) add("tent", 12 * s)
  elseif m == "scuttle" then add("yaw", 7 * s) add("y", 0.03 * abs(sin(phase * 6 * pi))) add("roll", 3 * sin(phase * 6 * pi)) add("step", phase) add("tent", 5 * s)
  elseif m == "waddle" then add("roll", 9 * s) add("y", 0.04 * abs(s)) add("step", phase) add("tent", 12 * s) add("lean", 4)
  elseif m == "drive" then add("step", phase) add("y", 0.012 * abs(sin(phase * 8 * pi))) add("lean", 1.5) add("roll", 0.8 * sin(phase * 6 * pi))
  elseif m == "roll" then add("roller", 360 * phase * 0.72)
  elseif m == "fly" then add("y", rig.style.hov and 0.06 or 0.20) add("lean", 14) add("fly", 1)
  elseif m == "swarm" then add("lean", 0) add("dash", 0.10) add("fly", 1)
  else add("y", 0.03 * abs(s)) add("roll", 3 * s) end
  return o
end

function wild.attack(rig, home, ranged)
  local how = ranged and rig.style.ranged or rig.style.attack or "slam"
  local a, b, c = nil, nil, nil
  if how == "bite" then a, b, c = { lean = -7, head = -26, tent = -16, squash = 1.05, z = -0.05, jaw = 1 }, { lean = 16, head = 44, tent = 34, squash = 0.96, z = 0.13 }, { lean = 17, head = 48, tent = 28, z = 0.12, yaw = 7 }
  elseif how == "spit" then a, b, c = { lean = -7, head = -30, tent = -12, squash = 0.94 }, { lean = 11, head = 22, tent = 22, squash = 1.06, z = 0.03 }, { lean = 5, head = 6, tent = 14 }
  elseif how == "whip" then a, b, c = { lean = -6, head = -14, tent = -38, squash = 1.03 }, { lean = 13, head = 14, tent = 62, z = 0.05 }, { lean = 14, head = 16, tent = 70, z = 0.05 }
  elseif how == "slam" then a, b, c = { lean = -10, head = -12, tent = -34, squash = 1.10, z = -0.05 }, { lean = 20, head = 18, tent = 52, squash = 0.90, z = 0.12 }, { lean = 20, head = 20, tent = 58, squash = 0.88, z = 0.12 }
  elseif how == "pinch" then a, b, c = { lean = -8, tent = -26, z = -0.07 }, { lean = 11, tent = 48, z = 0.15 }, { lean = 11, tent = 52, z = 0.14, yaw = 6 }
  elseif how == "swarm" then a, b, c = { dash = -0.22, spread = 0.2, live = 2 }, { dash = 1, live = 3 }, { dash = 0.9, live = 3 }
  elseif how == "tongue" then a, b, c = { lean = -5, squash = 0.94, long = 0.55 }, { lean = 8, squash = 1.04, long = 2.3, z = 0.04 }, { lean = 6, long = 1.7, z = 0.04 }
  elseif how == "roll" then a, b, c = { roller = -70, z = -0.10 }, { roller = 200, z = 0.20, squash = 1.03 }, { roller = 250, z = 0.17 }
  elseif how == "recoil" then a, b, c = { gun = -5 }, { gun = 13, back = 0.10 }, { gun = 8, back = 0.07 }
  elseif how == "volley" then a, b, c = { back = 0.05 }, { back = -0.18 }, { back = -0.13 } -- Bolzen fahren gerade heraus
  elseif how == "dive" then a, b, c = { y = 0.24, lean = -24, head = 14, fly = 1, z = -0.10 }, { y = 0.10, lean = 30, head = -24, fly = 1, z = 0.30 }, { y = 0.12, lean = 16, fly = 1, z = 0.26 }
  elseif how == "glare" then a, b, c = { lean = -7, squash = 0.95, tent = -14, glow = -0.10 }, { lean = 11, squash = 1.04, tent = 24, glow = 0.16 }, { lean = 11, tent = 22, glow = 0.12 }
  elseif how == "pulse" then a, b, c = { squash = 0.95, y = 0 }, { squash = 1.05, y = 0.06, spin = 1 }, { squash = 1.02, y = 0.04, spin = 1 } end
  a, b, c = a or {}, b or {}, c or {}
  if rig.style.move == "roll" then return { { 0, home }, { 0.34, a }, { 0.52, b, "in" }, { 0.64, c }, { 1, home } } end
  return { { 0, home }, { 0.36, a }, { 0.50, b, "in" }, { 0.62, c }, { 1, home } }
end

function wild.hit(rig, home, bx, bz)
  bx, bz = bx or 0, bz or -1
  local a = { lean = 17 * bz, roll = -17 * bx, x = 0.07 * bx, z = 0.07 * bz, head = 20 * bz, tent = -22, spread = 1, squash = 0.90, live = 2, long = 0.6 }
  local b = { lean = -6 * bz, roll = 6 * bx, head = -8 * bz, tent = 8, spread = 0.3, squash = 1.04, live = 1.5 }
  return { { 0, home }, { 0.16, a, "out" }, { 0.55, b }, { 1, home } }
end

function wild.die(rig, home, bx, bz)
  local down, hit = wild.stance(rig, "down"), wild.hit(rig, home, bx, bz)
  local a = { lean = -6, roll = 6, squash = 1.05, head = -14, tent = -20, spread = 0.4, live = 1.5 }
  return { { 0, home }, { 0.12, hit[2][2], "out" }, { 0.38, a }, { 0.76, down, "in" }, { 1, down } }
end

--- Aus den Reglern die Drehungen aller Teile, t = Zeit in Sekunden
function wild.pose(rig, o, t)
  local p, live = { size = {}, move = {} }, o.live or 1
  local base = rig.parts[rig.at.trunk or 0]
  local sq, wide = o.squash or 1, o.wide or 1
  if rig.style.hard then sq, wide = 1, 1 end -- Eisen und Stein geben nicht nach
  -- Schleim zeigt in der Höhe, was andere mit der Neigung zeigen
  if rig.style.soft and not o.wide then sq = 1 + (sq - 1) * 1.7 end
  local breath = 1 + ((rig.style.still or rig.style.hard) and 0 or 0.018) * live * beat(4, t)
  if sq ~= 1 or wide ~= 1 or not rig.at.c1 then
    local s = sq * breath * (1 + (o.puls or 0))
    local w = wide * (1 / sqrt(max(0.3, sq)) * 0.6 + 0.4)
    for _, q in ipairs(rig.parts) do if not q.name:match("^spin") and q.name ~= "stars" and q.name ~= "bonds" then p.size[q.name] = { w, s, w } end end
  end
  -- was am Boden klebt, neigt sich weniger: sonst hebt sich sein Rand
  local soft = rig.style.soft or 1
  local fast = rig.style.base and 0.15 or 1 -- was im Boden verankert ist, neigt sich kaum und rutscht nicht
  p.whole = turn((o.lean or 0) * soft * fast, (o.yaw or 0) * fast, (o.roll or 0) * soft * fast)
  local at = base and base.at or { 0, 0.1, 0 }
  p.cx, p.cy, p.cz = at[1], rig.style.move == "roll" and 0.12 or at[2], at[3]
  p.x, p.y, p.z = (o.x or 0) * fast, (o.y or 0) - (o.sink or 0) * fast, (o.z or 0) * fast
  if rig.style.hov then p.y = p.y + rig.style.hov * (1 - max(o.fall or 0, o.low or 0)) end
  -- ein Kasten kippt über seine Kante, statt mit ihr im Boden zu versinken
  if rig.style.edge then p.y = p.y + rig.style.edge * (abs(sin(math.rad(o.lean or 0))) + abs(sin(math.rad(o.roll or 0)))) end
  if o.fly and rig.style.air then p.y = p.y + 0.03 * min(1, o.fly) * sin(t * 5) end
  local flipped = o.flip or 0
  -- wie schnell etwas kreist, hängt nicht von der Lebhaftigkeit ab; nur wer erlahmt, dreht sich in seine Ruhelage zurück
  local spin = min(1, live)
  for k, q in ipairs(rig.parts) do
    local n, seed = q.name, k * 1.7
    if n == "head" or n == "neck" then
      p[n] = turn((o.head or 0) * soft * (rig.at.neck and 0.5 or 1) + 3 * live * beat(3, t, seed), 5 * live * beat(2, t, seed), 0)
    elseif n:match("^h%d") then
      p[n] = turn((o.head or 0) * 0.9 + 6 * live * beat(3, t, seed), 8 * live * beat(2, t, seed), 0)
    elseif n == "tail" then p[n] = turn(0, 14 * live * beat(3, t) + (o.yaw or 0) * -1.5, 0)
    elseif n == "flag" then p[n] = turn(5 * live * beat(4, t) - (o.lean or 0) * 0.8, 0, 2 * live * beat(3, t))
    elseif n == "tongue" then
      local l = o.long or 1
      p.size[n] = { 0.6 + 0.4 / max(0.5, l), l, l }
      p[n] = turn(l > 1 and 34 * min(1, l - 1) or 4 * live * beat(4, t))
    elseif n == "ball" then
      p[n] = turn(3 * live * beat(2, t), 9 * live * beat(1, t), 0)
      if rig.style.move == "glide" then p[n] = turn(0, round(1, t) * spin) end
      if o.glow then p.size[n] = 1 + o.glow end
      if rig.style.fade and (o.droop or 0) > 0 then p.size[n] = max(0.01, 1 - o.droop) end
    elseif n == "gun" then
      p[n] = turn(-(o.gun or 0), (rig.style.still and 0 or 4) * live * beat(1, t))
      if o.back then p.move[n] = { 0, 0, -o.back } end
    elseif n:match("^wheel") then p[n] = axis(q.dir[1], q.dir[2], q.dir[3], (o.gun or 0) * 14)
    elseif n:match("^saw") then
      -- läuft im Leerlauf langsam und kreischt erst beim Zuschlagen; saw2 und saw4 greifen als Zahnräder in ihre Nachbarn und laufen andersherum
      local way = (n == "saw2" or n == "saw4") and -1 or 1
      -- rotor: ein Propeller, der im Flug und beim Zustoßen schneller läuft
      p[n] = axis(q.dir[1], q.dir[2], q.dir[3], way * ((abs(o.tent or 0) > 6 or rig.style.rotor and (o.fly or 0) > 0.5) and t * 760 % 360 or round(rig.style.rotor or 2, t)) * spin)
    elseif n:match("^roll%d") then p[n] = axis(q.dir[1], q.dir[2], q.dir[3], (o.step or 0) * 720 % 360) -- Räder drehen sich nur beim Fahren
    elseif n:match("^spin") then p[n] = turn(0, round(1, t) * spin)
    elseif rig.style.fade and n:match("^ring") and (o.droop or 0) > 0.98 then p.size[n] = 0.01 -- Gedankenringe erlöschen mit ihrem Wesen
    elseif n == "ringA" then p[n] = qmul(axis(1, 0, 0.3, 14 * beat(2, t)), turn(0, round(1, t) * spin))
    elseif n == "ringB" then p[n] = qmul(axis(0.3, 0, 1, 14 * beat(1, t, 1)), turn(0, -round(1, t) * spin))
    elseif n:match("^t%d") then
      -- nach vorn schlagen: Drehung um die Achse quer zur Figur; hängen lassen: Spitze nach unten
      local up = q.dir[2] / max(q.long, 0.01)
      -- k1, k2 ...: wie weit dieser Arm ausholt, i1, i2 ...: wie unruhig er in Ruhe ist
      local reach = (o.tent or 0) * soft * (rig.style["k" .. n:sub(2)] or 1) * (1 + 0.15 * sin(seed))
      local calm = live * (rig.style["i" .. n:sub(2)] or 1)
      -- ein Fangarm, der aus dem Boden kommt, schlägt höchstens bis auf den Boden
      if rig.style.flat and q.at[2] < 0.35 and reach > 0 then reach = min(reach, max(0, math.deg(math.atan2(q.dir[2], q.dir[3])) - 24)) end
      local swing = turn(reach + 7 * calm * beat(3, t, seed), 0, 6 * calm * beat(2, t, seed * 2))
      local d = o.droop or 0
      -- f1, f2 ...: so weit kippt dieser Arm nach vorn, wenn das Wesen fällt (Speere und Stäbe, die sonst im Boden steckten)
      if d > 0 and rig.style["f" .. n:sub(2)] then swing = qmul(turn(rig.style["f" .. n:sub(2)] * d), swing)
      elseif d > 0 then swing = qmul(slerp(ONE, between(q.dir, { q.dir[1] * 1.1, (rig.style.flat and 0.16 or -0.35) * q.long, q.dir[3] * 1.1 }), d * (up > -0.2 and (rig.style.flat and 1 or 0.75) or 0.2)), swing) end
      p[n] = swing
    elseif n:match("^leg") then
      local f = (o.step or 0) * 2 * pi * (rig.style.move == "scuttle" and 2 or 1) + (k % 2) * pi
      if o.step then
        local h = sqrt(q.dir[1] ^ 2 + q.dir[3] ^ 2)
        if h > 0.2 then p[n] = qmul(turn(0, 13 * sin(f)), axis(q.dir[3], 0, -q.dir[1], -9 * max(0, cos(f)))) else p[n] = turn(-26 * sin(f)) end
      elseif (o.sink or 0) > 0.05 and q.dir[1] ^ 2 + q.dir[3] ^ 2 > 0.04 then
        -- sackt zusammen: die Beine spreizen sich, statt im Boden zu verschwinden
        p[n] = axis(q.dir[3], 0, -q.dir[1], -120 * o.sink)
      elseif rig.style.move == "hop" and (o.y or 0) > 0.03 then p[n] = axis(q.dir[3], 0, -q.dir[1], 95 * o.y) -- im Sprung strecken sich die Beine
      end
    elseif n:match("^s%d") then p.move[n] = { 0.02 * beat(2, t, seed), 0.05 * live * beat(4, t, seed) - 0.6 * (o.fall or 0), 0.03 * beat(3, t, seed) }
      if (o.droop or 0) >= 1 then p.size[n] = 0.01 end
    elseif n:match("^c%d+$") then
      -- einzelne Tiere eines Schwarms
      local dx, dz = q.at[1], q.at[3]
      local r = max(0.2, sqrt(dx * dx + dz * dz))
      local air = rig.style.air and 1 or 0
      local x, y, z = 0, 0, 0
      if air == 1 then
        x, y, z = 0.022 * live * beat(5, t, seed), 0.024 * live * beat(5, t, seed * 2) + 0.012 * live * beat(10, t, seed), 0.022 * live * beat(5, t, seed * 3)
        p[n] = turn(4 * live * beat(5, t, seed + 1), 8 * live * beat(5, t, seed * 2 + 2), 6 * live * beat(5, t, seed * 3 + 1))
      elseif rig.style.move == "scuttle" then
        local g = 0.35 * min(1, live) + 0.65 * clamp(live - 1)
        x, z = 0.012 * g * beat(9, t, seed), 0.012 * g * beat(8, t, seed + 1.6)
        p[n] = turn(0, 9 * g * beat(4, t, seed), 0)
        if o.step then p[n] = turn(0, 12 * sin(t * 9 + seed), 3 * sin(t * 13 + seed)) y = 0.012 * abs(sin(t * 11 + seed)) end
      else
        -- Würmer wiegen sich am Boden; der Kopfteil folgt mit eigenem Schwung
        p[n] = turn((o.lean or 0) * 0.4 + (o.head or 0) * 0.35 + 4 * live * beat(3, t, seed), 0, 4 * live * beat(2, t, seed * 2))
      end
      local d = o.dash or 0
      if d ~= 0 then
        -- nacheinander nach vorn stoßen, zur Mitte hin gebündelt
        local w = air == 1 and 1 or 0.55
        x, z = x - dx * 0.55 * max(0, d) * w, z + d * (0.62 - dz * 0.35) * w
        y = y + (air == 1 and (0.80 - q.at[2]) * 0.35 * max(0, d) or 0.05 * abs(d))
      end
      if o.spread then x, y, z = x + dx / r * 0.12 * o.spread, y + 0.05 * o.spread, z + dz / r * 0.12 * o.spread end
      if o.drift and air == 1 then x, z = x + 0.07 * beat(2, t, seed), z + 0.07 * beat(2, t, seed + pi / 2) end
      if o.fall then
        y = y - (q.at[2] - 0.17) * o.fall
        p[n] = slerp(p[n] or ONE, turn(20 * sin(seed), 40 * cos(seed), 150), o.fall)
      end
      if flipped > 0 and (rig.style.move == "scuttle") then
        y = y + (0.05 + 0.02 * sin(seed)) * flipped
        p[n] = slerp(p[n] or ONE, turn(8 * sin(seed), 30 * cos(seed * 2), 168), flipped)
      end
      p.move[n] = { x, y, z }
    end
    if n:match("^c?%d*w[RL]$") then
      -- Flügelschlag: Achse steht quer zum Flügel
      local a = (rig.style.flap or 20) * min(1.2, live) * beat(rig.style.slow and 20 or 55, t, n:match("%d") and seed or 0)
      -- wer nicht in der Luft ist, hält die Flügel fast still und schlägt nur ab und zu sacht damit
      if not rig.style.air then a = lerp(4 * min(1, live) * beat(5, t, seed), a, max(clamp(live - 1), clamp(o.fly or 0))) end
      if rig.style.move == "fly" then a = lerp(min(1, live) * (9 * beat(5, t) + 3 * beat(2, t, 1)), a, clamp(o.fly or 0)) end
      if o.fall then a = lerp(a, rig.at.trunk and not rig.at.c1 and -78 or -30, o.fall) end
      p[n] = axis(-q.dir[3], 0, q.dir[1], a)
    end
  end
  local br, cr = o.broken or 0, o.crash or 0
  if rig.at.muzzle and br + cr > 0 then
    p.free = {}
    local m = rig.parts[rig.at.muzzle]
    -- das abgebrochene Stück liegt vorn quer auf den Steinen
    if br > 0 then p.free.muzzle = { q = between(m.dir, { 0.90, -0.10, 0.42 }), x = -0.20, y = 0.315, z = 0.40, t = br } end
    if cr > 0 then
      p.free.gun = { q = qmul(turn(20, 32), axis(0, 0, 1, 34)), x = 0.06, y = 0.735, z = 0.03, t = cr }
      if rig.at.wheelR then p.free.wheelR = { q = turn(4, 0, 86), x = 0.44, y = 0.17, z = 0.10, t = cr } end
      if rig.at.wheelL then p.free.wheelL = { q = turn(18, 10, 58), x = -0.40, y = 0.30, z = 0.02, t = cr } end
    end
  end
  if o.roller and base then p.trunk = turn(o.roller) end
  if flipped > 0 and rig.at.trunk then
    -- ein einzelnes Tier dreht sich auf den Rücken
    local h = rig.style.high or 0.36
    p.whole = turn(0, 0, 172 * flipped)
    p.cy, p.y = h, -0.02 * flipped
  end
  if rig.style.turning then p.trunk = turn(0, round(1, t) * spin) end
  return p
end

--- Zwischen zwei Reglerstellungen überblenden
function wild.mix(a, b, t)
  if t <= 0 then return a elseif t >= 1 then return b end
  local o = {}
  local function rest(k) return (k == "squash" or k == "wide" or k == "live" or k == "long") and 1 or 0 end
  for k, v in pairs(a) do if type(v) == "number" then o[k] = lerp(v, b[k] or rest(k), t) end end
  for k, v in pairs(b) do if type(v) == "number" and o[k] == nil then o[k] = lerp(rest(k), v, t) end end
  return o
end
R.wild = wild

-- ---------------------------------------------------------------- Abspielen

--- Haltung zu einem Zeitpunkt u von 0 bis 1
function R.at(rig, keys, u)
  local last = keys[1]
  for i = 2, #keys do
    local k = keys[i]
    if u < k[1] then
      local t = part(u, last[1], k[1])
      t = k[3] == "in" and t * t * t or k[3] == "out" and 1 - (1 - t) ^ 3 or k[3] == "line" and t or smooth(t)
      return R.blend(rig, last[2], k[2], t)
    end
    last = k
  end
  return last[2]
end
function R.blend(rig, a, b, t)
  if rig.kind == "wild" then return wild.mix(a, b, t) end
  return R.mix(rig, a, b, t)
end
function R.kindOf(rig) return R[rig.kind] end
function R.idle(rig, home, t, w) return R[rig.kind].idle(rig, home, t, w) end
--- Haltung, zu der eine Figur immer wieder zurückkehrt. Wer fliegt, schwebt schon in Ruhe
function R.home(rig)
  if not rig.base then rig.base = rig.style.hov and R[rig.kind].hang and R[rig.kind].hang(rig, {}) or {} end
  return rig.base
end
--- Dieselbe Haltung als Lage der Teile, ohne alles, was sich von selbst bewegt: So kommt die Figur schon auf den Tisch, auch bei Spielern, deren
--- Spiel die Bewegungen nicht zeigt. nil = die Teile liegen einfach an ihrem Platz
function R.still(rig)
  local h = rig.style.hov
  if not h then return nil end
  local p = {}
  for k, v in pairs(R.home(rig)) do p[k] = v end
  p.y = (p.y or 0) + h
  return R.out(rig, R.place(rig, p))
end
--- Wie lange eine Runde der Ruhebewegung dauert und mit wie vielen Stützstellen sie sich nachzeichnen lässt. Bei Schwärmen schwirren die Flügel,
--- dafür wiederholt sich dort alles schon nach 2,4 Sekunden
function R.loop(rig)
  if not rig.round then
    rig.round = { R.LOOP, 48 }
    for _, p in ipairs(rig.parts) do if p.name:match("^c%d+w[RL]$") and rig.style.air then rig.round = { R.LOOP / 5, 66 } end end
    if rig.style.beats then rig.round = { R.LOOP / 5, 24 } end
  end
  return rig.round[1], rig.round[2]
end
--- Ändert Teil k in der Ruhe seine Größe? Nur Leiber, die sich beim Atmen heben
function R.swells(rig, k) return rig.kind == "wild" and not rig.at.c1 or rig.kind == "quad" and k == rig.at.body end
--- Teile, die in der Ruhe stehen bleiben: { [Nummer] = true }. Wer schwebt, nimmt seine Beine mit
function R.roots(rig)
  if not rig.roots then
    local hover = rig.style.walk == "float" or rig.style.hov
    if rig.kind == "man" and rig.at.wingR and rig.at.legR then
      soles(rig)
      hover = hover or rig.ground > 0.15
    end
    rig.roots = {}
    for k, p in ipairs(rig.parts) do
      if p.name == "bonds" or not hover and (p.name:match("^leg") or p.name:match("^shin") or p.name:match("^[fb][RL]2?$")) then rig.roots[k] = true end
    end
  end
  return rig.roots
end

--- Haltung fertig machen: Flügel, Wirbel und Zusatzteile, die sich von selbst bewegen. t = Zeit in Sekunden, sign = { stars, bonds }: Zeichen für
--- gelähmt und gefesselt, 0 bis 1
function R.finish(rig, o, t, sign)
  local p = o
  if rig.kind == "wild" then p = wild.pose(rig, o, t) else
    p = {}
    for k, v in pairs(o) do p[k] = v end
    local flying = o.flying or 0
    for k, q in ipairs(rig.parts) do
      local n = q.name
      if n == "wingR" or n == "wingL" then
        -- in Ruhe ein gemächlicher Schlag, im Flug ein kräftiger. Beide Takte laufen immer weiter, überblendet wird der Ausschlag
        local a = (1 - flying) * (rig.style.hov and 15 * clamp(1 - (o.low or 0)) * beat(6, t) + 3 * beat(2, t, 1) or 10 * beat(5, t) + 3 * beat(2, t, 1)) + 30 * flying * sin(t * 2 * pi * 2.95) + (o.wings or 0)
        p[n] = axis(-q.dir[3], 0, q.dir[1], a)
      elseif n == "whirl" then
        p[n] = turn(0, round(2, t))
        -- was um den Körper kreist, vergeht mit ihm
        local fallen = clamp((-(o.y or 0) - 0.14) / 0.16)
        if fallen > 0 then p.size = p.size or {} p.size[n] = max(0.01, 1 - fallen) end
      elseif n == "tail" and rig.kind == "man" then p[n] = qmul(turn(0, 10 * beat(3, t)), o.tail or ONE)
      elseif n == "rune" then
        p.size = p.size or {}
        p.size[n] = max(0.01, o.spell or 1)
      elseif n == "cape" then
        -- ein Umhang hängt auch dann nach unten, wenn sich der Oberkörper neigt; im Lauf weht er nach hinten
        local w = qmul(qmul(o.body or ONE, o.pelvis or ONE), o.chest or ONE)
        local wind = o.blow or 0
        local wave = min(1, abs(wind) / 8) -- wer stillsteht, dessen Umhang bewegt sich nicht
        local ux, uy, uz = qrot(w, 0, 1, 0)
        p[n] = qmul(qmul(conj(w), qmul(slerp(ONE, between({ ux, uy, uz }, { 0, 1, 0 }), 0.8), w)), turn(wind + 1.5 * wave * beat(3, t), 0, 1.2 * wave * beat(2, t)))
      elseif n:match("^serp") and not o[n] then p[n] = turn(5 * beat(3, t, k), 7 * beat(2, t, k * 2))
      elseif n:match("^x[RL]%d$") then
        -- weitere Arme: die oberen (1) hauen von oben, die unteren (2) stoßen von außen nach innen; o.swipe = -1 ausgeholt, 1 zugeschlagen
        local side, w = n:sub(2, 2) == "R" and 1 or -1, o.swipe or 0
        local a, b = 3.4 * beat(3, t, k), 3 * beat(2, t, 1.7 * k)
        if n:sub(3) == "1" then p[n] = turn((w > 0 and 62 or 16) * w + a, -8 * side * max(0, w), b)
        else p[n] = turn(-6 * w + a, -(w > 0 and 40 or 18) * side * w, b) end
      end
    end
  end
  -- wer schwebt, steht nie ganz still
  if rig.style.hov and rig.kind ~= "wild" then
    local up = 1 - (o.low or 0)
    p.y = (o.y or 0) + rig.style.hov * up + (rig.at.wingR and -0.026 * beat(6, t, 0.9) or 0.028 * beat(3, t)) * clamp(up)
  elseif rig.style.walk == "float" and (o.y or 0) > -0.05 then p.y = (o.y or 0) + 0.028 * beat(3, t)
  elseif rig.kind == "man" and rig.at.wingR and rig.at.legR and (o.y or 0) > -0.05 then
    -- Geflügelte, deren Füße den Boden nicht berühren, heben sich mit jedem Schlag ein wenig
    soles(rig)
    if rig.ground > 0.15 then p.y = (o.y or 0) - 0.024 * (1 - (o.flying or 0)) * beat(5, t, 0.9) end
  end
  p.size = p.size or {}
  local s = sign or {}
  p.size.stars, p.size.bonds = max(0.01, s.stars or 0), max(0.01, s.bonds or 0)
  if rig.at.stars then p.stars = turn(0, round(5, t)) end
  return p
end

--- Lage der Teile in der Richtung, in der ihre Netze gespeichert sind: Die Miniaturen des Mods schauen in ihren Dateien nach -z
function R.out(rig, list)
  local a = rig.style.yaw
  if not a then return list end
  local t = turn(0, a)
  local back = conj(t)
  for _, o in pairs(list) do
    o.q = qmul(qmul(t, o.q), back)
    o.x, o.y, o.z = qrot(t, o.x, o.y, o.z)
  end
  return list
end
--- Richtung in Dateikoordinaten in die der Figur umrechnen
function R.into(rig, x, z)
  local a = rig.style.yaw
  if not a then return x, z end
  local rx, _, rz = qrot(turn(0, -a), x, 0, z)
  return rx, rz
end
--- Den ganzen Körper auf dem Plättchen drehen (Grad)
function R.spin(list, a)
  local t = turn(0, a)
  for _, o in pairs(list) do
    o.q = qmul(t, o.q)
    o.x, o.y, o.z = qrot(t, o.x, o.y, o.z)
  end
  return list
end
R.settle, R.complete = settle, complete
return R
