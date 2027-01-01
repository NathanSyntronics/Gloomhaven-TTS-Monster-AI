-- ============================================================================
-- REGEL-LOGIK (kennt Tabletop Simulator nicht, nur Hexfelder und Figuren)
--
-- Hexfelder werden in axialen Koordinaten (q, r) geführt. Für die Sichtlinie
-- werden Ecken in ganzzahligen Einheiten gerechnet (x = halbe Kantenlänge,
-- y = halbe Hexhöhe), damit "berührt die Linie eine Wand?" exakt ist.
-- ============================================================================
local E = {}

-- Zufallsgenerator für gleichwertige Möglichkeiten: E.random(n) liefert 1..n. Ohne ihn gilt immer die erste Möglichkeit.
E.random = nil
local function chance(n) return E.random ~= nil and E.random(n) == 1 end

-- sechs Nachbarn gegen den Uhrzeigersinn, dazu die beiden Ecken der gemeinsamen Kante
local DIR = { { 1, 0 }, { 0, 1 }, { -1, 1 }, { -1, 0 }, { 0, -1 }, { 1, -1 } }
local EDGE = {
  { 2, 0, 1, 1 }, { 1, 1, -1, 1 }, { -1, 1, -2, 0 },
  { -2, 0, -1, -1 }, { -1, -1, 1, -1 }, { 1, -1, 2, 0 },
}
local CORNER = { { 2, 0 }, { 1, 1 }, { -1, 1 }, { -2, 0 }, { -1, -1 }, { 1, -1 } }
local BIG = 1000000

function E.key(q, r) return (q + 500) * 1000 + (r + 500) end

function E.unkey(k)
  local q = math.floor(k / 1000)
  return q - 500, k - q * 1000 - 500
end

local key = E.key

-- ---------------------------------------------------------------- Spielbrett

function E.newBoard()
  return { hex = {}, figs = {}, occ = {} }
end

--- Legt ein Hexfeld an oder ergänzt es. props: conn, blocked, obst, trap, hazard, diff, ice, water
function E.addHex(board, q, r, tile, props)
  local k = key(q, r)
  local h = board.hex[k]
  if not h then
    h = { k = k, q = q, r = r, tiles = {} }
    board.hex[k] = h
  end
  if tile then h.tiles[tile] = true end
  for name, value in pairs(props or {}) do h[name] = value end
  return h
end

function E.addFigure(board, fig)
  board.figs[#board.figs + 1] = fig
  if not board.occ[fig.k] then board.occ[fig.k] = fig end
  return fig
end

function E.moveFigure(board, fig, k)
  if board.occ[fig.k] == fig then board.occ[fig.k] = nil end
  fig.k = k
  board.occ[k] = fig
end

local function sameTile(a, b)
  for id in pairs(a.tiles) do
    if b.tiles[id] then return true end
  end
  return false
end

local geoCache = {}

--- Bestimmt offene Kanten und Wände. Zwei Felder hängen zusammen, wenn sie auf demselben Kartenteil
--- liegen oder eines davon Tür/Korridor ist. Alles andere ist Wand (auch die Linie zwischen zwei
--- aneinanderliegenden Kartenteilen).
function E.finish(board)
  local keys = {}
  for k, h in pairs(board.hex) do
    keys[#keys + 1] = k
    if h.ice then board.ice = true end
  end
  table.sort(keys)
  board.keys = keys

  local sig = {}
  for i, k in ipairs(keys) do
    local h = board.hex[k]
    local ids = {}
    for id in pairs(h.tiles) do ids[#ids + 1] = tostring(id) end
    table.sort(ids)
    sig[i] = k .. (h.conn and "c" or "") .. (h.blocked and "b" or "") .. table.concat(ids, "+")
  end
  local signature = table.concat(sig, ";")
  if geoCache.signature == signature then
    board.geo = geoCache.geo
    return board
  end

  local geo = { nb = {}, wall = {}, wallPt = {}, range = {}, los = {} }
  for _, k in ipairs(keys) do
    local h = board.hex[k]
    if not h.blocked then
      local nb = {}
      for d = 1, 6 do
        local nk = key(h.q + DIR[d][1], h.r + DIR[d][2])
        local n = board.hex[nk]
        if n and not n.blocked and (h.conn or n.conn or sameTile(h, n)) then
          nb[d] = nk
        else
          local cx, cy = 3 * h.q, 2 * h.r + h.q
          local e = EDGE[d]
          local x1, y1, x2, y2 = cx + e[1], cy + e[2], cx + e[3], cy + e[4]
          geo.wall[#geo.wall + 1] = { x1, y1, x2, y2 }
          geo.wallPt[x1 * 10000 + y1] = true
          geo.wallPt[x2 * 10000 + y2] = true
        end
      end
      geo.nb[k] = nb
    end
  end
  geoCache = { signature = signature, geo = geo }
  board.geo = geo
  return board
end

--- Entfernung in Feldern; zählt durch Hindernisse und Figuren, aber nie durch Wände.
function E.rangeFrom(board, k)
  local cached = board.geo.range[k]
  if cached then return cached end
  local dist = { [k] = 0 }
  local queue, head = { k }, 1
  while queue[head] do
    local cur = queue[head]
    head = head + 1
    for d = 1, 6 do
      local n = (board.geo.nb[cur] or {})[d]
      if n and not dist[n] then
        dist[n] = dist[cur] + 1
        queue[#queue + 1] = n
      end
    end
  end
  board.geo.range[k] = dist
  return dist
end

-- Berühren sich zwei Strecken (auch nur in einem Punkt)?
local function touches(ax, ay, bx, by, cx, cy, dx, dy)
  local d1 = (bx - ax) * (cy - ay) - (by - ay) * (cx - ax)
  local d2 = (bx - ax) * (dy - ay) - (by - ay) * (dx - ax)
  if (d1 > 0 and d2 > 0) or (d1 < 0 and d2 < 0) then return false end
  local d3 = (dx - cx) * (ay - cy) - (dy - cy) * (ax - cx)
  local d4 = (dx - cx) * (by - cy) - (dy - cy) * (bx - cx)
  if (d3 > 0 and d4 > 0) or (d3 < 0 and d4 < 0) then return false end
  if d1 == 0 and d2 == 0 then
    return math.max(ax, bx) >= math.min(cx, dx) and math.max(cx, dx) >= math.min(ax, bx)
      and math.max(ay, by) >= math.min(cy, dy) and math.max(cy, dy) >= math.min(ay, by)
  end
  return true
end

local function freeCorners(board, k)
  local q, r = E.unkey(k)
  local cx, cy = 3 * q, 2 * r + q
  local list = {}
  for i = 1, 6 do
    local x, y = cx + CORNER[i][1], cy + CORNER[i][2]
    if not board.geo.wallPt[x * 10000 + y] then list[#list + 1] = { x, y } end
  end
  return list, cx, cy
end

--- Sichtlinie: eine Linie von irgendeiner Ecke zu irgendeiner Ecke, die keine Wand berührt.
function E.los(board, a, b)
  if a == b then return true end
  if a > b then a, b = b, a end
  local ck = a * 1000000 + b
  local cached = board.geo.los[ck]
  if cached ~= nil then return cached end

  local result = false
  for d = 1, 6 do
    if (board.geo.nb[a] or {})[d] == b then result = true end
  end
  if not result then
    local ca, ax, ay = freeCorners(board, a)
    local cb, bx, by = freeCorners(board, b)
    local x1, x2 = math.min(ax, bx) - 2, math.max(ax, bx) + 2
    local y1, y2 = math.min(ay, by) - 1, math.max(ay, by) + 1
    local near = {}
    for _, w in ipairs(board.geo.wall) do
      if math.max(w[1], w[3]) >= x1 and math.min(w[1], w[3]) <= x2
        and math.max(w[2], w[4]) >= y1 and math.min(w[2], w[4]) <= y2 then
        near[#near + 1] = w
      end
    end
    for i = 1, #ca do
      for j = 1, #cb do
        local p, s = ca[i], cb[j]
        local clear = true
        for n = 1, #near do
          local w = near[n]
          if touches(p[1], p[2], s[1], s[2], w[1], w[2], w[3], w[4]) then
            clear = false
            break
          end
        end
        if clear then
          result = true
          break
        end
      end
      if result then break end
    end
  end
  board.geo.los[ck] = result
  return result
end

-- ---------------------------------------------------------------- Bewegung

local function heapPush(heap, prio, value)
  local i = #heap + 1
  heap[i] = { prio, value }
  while i > 1 do
    local p = math.floor(i / 2)
    if heap[p][1] <= heap[i][1] then break end
    heap[p], heap[i] = heap[i], heap[p]
    i = p
  end
end

local function heapPop(heap)
  local top = heap[1]
  local n = #heap
  heap[1] = heap[n]
  heap[n] = nil
  n = n - 1
  local i = 1
  while true do
    local l, s = 2 * i, i
    if l <= n and heap[l][1] < heap[s][1] then s = l end
    if l + 1 <= n and heap[l + 1][1] < heap[s][1] then s = l + 1 end
    if s == i then break end
    heap[s], heap[i] = heap[i], heap[s]
    i = s
  end
  return top
end

-- Kosten werden als trapCount * 1000 + Bewegungspunkte geführt: Fallen und gefährliches Gelände
-- werden nur betreten, wenn es gar keinen anderen Weg gibt.
local TRAP = 1000
-- Karten und Gegenstände der Spieler können das für einen Zug ändern: careless = das Monster achtet nicht auf solche Felder,
-- snares = Fallen wirken auch auf Fliegende und Springende, und zwar auf jedem Feld
E.careless, E.snares = false, false

--- Greift die eine Figur die andere an? prey = ein Ziel des Szenarios, das zerstört werden soll: Dafür interessiert sich nur, wer für die Helden kämpft (hunts)
local function foes(mover, f)
  return f.team ~= mover.team and (f.team ~= "N" or f.prey and mover.hunts) and not f.invisible and not f.dead
end

local function canPass(board, mover, mode, h)
  if h.blocked then return false end
  if mode ~= "walk" then return true end
  if h.obst then return false end
  local o = board.occ[h.k]
  -- an einem Gegenstand der eigenen Seite kommt zu Fuß auch niemand vorbei
  return not o or o == mover or o.team == mover.team and not o.thing
end

local function canEnd(board, mover, mode, h)
  if h.blocked then return false end
  local o = board.occ[h.k]
  if o and o ~= mover then return false end
  return mode == "fly" or not h.obst
end

local function stepCost(mode, h)
  local bad = E.careless and 0 or TRAP
  if mode ~= "walk" then return 1 + (E.snares and h.trap and bad or 0) end
  return (h.diff and 2 or 1) + ((h.trap or h.hazard) and bad or 0)
end

-- Aufschlag, wenn ein Sprung auf diesem Feld endet (das letzte Feld zählt als normale Bewegung)
local function landing(mode, h)
  if mode ~= "jump" then return 0 end
  return (h.diff and 1 or 0) + ((h.trap and not E.snares or h.hazard and not (E.snares and h.trap)) and not E.careless and TRAP or 0)
end

--- Ein Schritt von Feld k in Richtung d. Auf Eis (Frosthaven) rutscht jeder, der geht, in derselben Richtung weiter, ohne dafür Bewegung auszugeben,
--- bis er wieder festen Boden unter den Füßen hat oder etwas im Weg steht.
--- Rückgabe: Feld, auf dem der Schritt endet, seine Kosten und die Felder, über die er bis dahin führt; nil, wenn er nicht möglich ist
local function step(board, mover, mode, k, d)
  local n = (board.geo.nb[k] or {})[d]
  local h = n and board.hex[n]
  if not h or not canPass(board, mover, mode, h) then return nil end
  local c, via = stepCost(mode, h), nil
  while h.ice and mode == "walk" do
    local nk = (board.geo.nb[n] or {})[d]
    local nh, o = nk and board.hex[nk], nk and board.occ[nk]
    if not nh or nh.blocked or nh.obst or (o and o ~= mover) then break end
    via = via or {}
    via[#via + 1] = n
    n, h = nk, nh
    c = c + ((h.trap or h.hazard) and not E.careless and TRAP or 0)
  end
  return n, c, via
end

--- Kürzeste Wege vom Standort der Figur. Ergebnis: cost[k] (Ende auf k), mid[k], prev[k], via[k] (überrutschte Felder davor)
function E.paths(board, mover, mode)
  local mid, prev, cost, via = { [mover.k] = 0 }, {}, { [mover.k] = 0 }, {}
  local done, heap, same = {}, {}, {}
  heapPush(heap, 0, mover.k)
  while #heap > 0 do
    local top = heapPop(heap)
    local k = top[2]
    if not done[k] then
      done[k] = true
      for d = 1, 6 do
        local n, more, over = step(board, mover, mode, k, d)
        if n and not done[n] then
          local c = mid[k] + more
          if not mid[n] or c < mid[n] then
            mid[n] = c
            prev[n], via[n] = k, over
            same[n] = 1
            heapPush(heap, c, n)
          elseif c == mid[n] then
            -- gleich langer Weg: der Zufall entscheidet
            same[n] = same[n] + 1
            if chance(same[n]) then prev[n], via[n] = k, over end
          end
        end
      end
    end
  end
  for k, c in pairs(mid) do
    if k ~= mover.k and canEnd(board, mover, mode, board.hex[k]) then
      cost[k] = c + landing(mode, board.hex[k])
    end
  end
  return { cost = cost, mid = mid, prev = prev, via = via, start = mover.k }
end

--- Dasselbe wie costsTo, wenn Eis auf dem Plan liegt: Schritte lassen sich dann nicht einfach rückwärts gehen
local function costsOnIce(board, mover, mode, target)
  local back = {}
  for _, k in ipairs(board.keys) do
    if k == mover.k or canPass(board, mover, mode, board.hex[k]) then
      for d = 1, 6 do
        local n, c = step(board, mover, mode, k, d)
        if n then
          back[n] = back[n] or {}
          table.insert(back[n], { k, c })
        end
      end
    end
  end
  local rem, done, heap = { [target] = 0 }, {}, {}
  heapPush(heap, 0, target)
  while #heap > 0 do
    local k = heapPop(heap)[2]
    if not done[k] then
      done[k] = true
      for _, e in ipairs(back[k] or {}) do
        local c = rem[k] + e[2]
        if not done[e[1]] and (not rem[e[1]] or c < rem[e[1]]) then
          rem[e[1]] = c
          heapPush(heap, c, e[1])
        end
      end
    end
  end
  return rem
end

--- Restkosten von jedem Feld bis zum Ziel (Kosten entstehen beim Betreten).
local function costsTo(board, mover, mode, target)
  if board.ice and mode == "walk" then return costsOnIce(board, mover, mode, target) end
  local rem, done, heap = { [target] = 0 }, {}, {}
  heapPush(heap, 0, target)
  while #heap > 0 do
    local top = heapPop(heap)
    local k = top[2]
    if not done[k] then
      done[k] = true
      local h = board.hex[k]
      local enter = stepCost(mode, h) + (k == target and landing(mode, h) or 0)
      local nb = board.geo.nb[k] or {}
      for d = 1, 6 do
        local n = nb[d]
        if n and not done[n] and (n == mover.k or canPass(board, mover, mode, board.hex[n])) then
          local c = rem[k] + enter
          if not rem[n] or c < rem[n] then
            rem[n] = c
            heapPush(heap, c, n)
          end
        end
      end
    end
  end
  return rem
end

local function route(paths, k)
  local list = {}
  while k and k ~= paths.start do
    table.insert(list, 1, k)
    local via = paths.via[k] or {}
    for i = #via, 1, -1 do table.insert(list, 1, via[i]) end
    k = paths.prev[k]
  end
  return list
end

-- ---------------------------------------------------------------- Angriff

local patternCache = {}

--- "ett_st" -> relative Felder in allen Drehungen und Spiegelungen.
--- Jede zweite Reihe ist um ein halbes Feld nach rechts versetzt. s = Angreifer, t = Ziel, x = auch hier steht der Angreifer, er nimmt mehrere Felder ein.
function E.pattern(text)
  if patternCache[text] then return patternCache[text] end
  local cells, y, self, also = {}, 0, nil, {}
  for row in (text .. "_"):gmatch("([^_]*)_") do
    for x = 0, #row - 1 do
      local c = row:sub(x + 1, x + 1)
      local q, r = x - (y - y % 2) / 2, y
      if c == "s" then self = { q, r }
      elseif c == "t" then cells[#cells + 1] = { q, r }
      elseif c == "x" then also[#also + 1] = { q, r } end
    end
    y = y + 1
  end
  local variants, seen = {}, {}
  for mirror = 0, 1 do
    for turn = 0, 5 do
      local v, id = {}, {}
      local function turned(c)
        local q, r = c[1] - (self and self[1] or cells[1][1]), c[2] - (self and self[2] or cells[1][2])
        if mirror == 1 then q, r = r, q end
        for _ = 1, turn do q, r = -r, q + r end
        return { q, r }
      end
      for i, c in ipairs(cells) do v[i] = turned(c) end
      if #also > 0 then
        v.also = {}
        for i, c in ipairs(also) do v.also[i] = turned(c) end
      end
      -- bei freien Mustern zählt nur die Form, nicht welches Feld den Ursprung bildet
      local oq, or_ = 0, 0
      if not self then
        local best = nil
        for _, c in ipairs(v) do
          if not best or c[1] < best[1] or (c[1] == best[1] and c[2] < best[2]) then best = c end
        end
        oq, or_ = best[1], best[2]
      end
      for i, c in ipairs(v) do id[i] = (c[1] - oq) .. "," .. (c[2] - or_) end
      table.sort(id)
      local name = table.concat(id, " ")
      if not seen[name] then
        seen[name] = true
        variants[#variants + 1] = v
      end
    end
  end
  patternCache[text] = { variants = variants, melee = self ~= nil }
  return patternCache[text]
end

local function visible(board, from, fig, range)
  local d = E.rangeFrom(board, from)[fig.k]
  return d ~= nil and d <= range and E.los(board, from, fig.k)
end

local function rankLess(a, b)
  if a.cost ~= b.cost then return a.cost < b.cost end
  if a.dist ~= b.dist then return a.dist < b.dist end
  return a.ini < b.ini
end

local function cellId(cells)
  local t = {}
  for i, k in ipairs(cells) do t[i] = k end
  table.sort(t)
  return table.concat(t, ",")
end

--- Ein weiteres Ziel neben dem Fokus? Ein großes Ziel steht auf mehreren Feldern (body), lässt sich aber nur einmal angreifen
local function apart(e, focus, extras)
  if e == focus or e.body and e.body == focus.body then return false end
  if e.body then for _, x in ipairs(extras) do if x.body == e.body then return false end end end
  return true
end

--- Beste Angriffsmöglichkeit von Feld k auf den Fokus.
--- Rückgabe: nil oder { focusDis, extras = {Figuren}, extraDis, cells = {Felder des Flächenangriffs} }
--- quick = true prüft nur, ob der Angriff überhaupt möglich ist.
function E.option(ctx, k, focus, quick)
  local board, att = ctx.board, ctx.att
  local dist = E.rangeFrom(board, k)
  if quick and not att.area then return visible(board, k, focus, att.range) end
  if att.area and not E.los(board, k, focus.k) then return nil end

  if att.area then
    local pat = E.pattern(att.area)
    local kq, kr = E.unkey(k)
    local best, equal, seen = nil, nil, nil
    for _, v in ipairs(pat.variants) do
      local anchors = pat.melee and 1 or #v
      for _, c in ipairs(v.also or {}) do
        -- die übrigen Felder des Angreifers müssen dort liegen, wo er wirklich steht
        local there = false
        for _, seat in ipairs(att.seats or {}) do if seat == key(kq + c[1], kr + c[2]) then there = true end end
        if not there then anchors = 0 end
      end
      for a = 1, anchors do
        local oq, or_ = kq, kr
        if not pat.melee then
          local fq, fr = E.unkey(focus.k)
          oq, or_ = fq - v[a][1], fr - v[a][2]
        end
        local cells, hit, near = {}, {}, pat.melee
        for i, c in ipairs(v) do
          local ck = key(oq + c[1], or_ + c[2])
          cells[i] = ck
          hit[ck] = true
          if not near and dist[ck] and dist[ck] <= att.range and E.los(board, k, ck) then near = true end
        end
        if near and hit[focus.k] then
          if quick then return true end
          local extras, extraDis = {}, 0
          for _, e in ipairs(ctx.enemies) do
            if apart(e, focus, extras) and hit[e.k] and E.los(board, k, e.k) then
              extras[#extras + 1] = e
              if att.ranged and dist[e.k] == 1 then extraDis = extraDis + 1 end
            end
          end
          table.sort(extras, function(x, y) return rankLess(ctx.rank[x], ctx.rank[y]) end)
          local o = { focusDis = (att.ranged and dist[focus.k] == 1) and 1 or 0, extras = extras, extraDis = extraDis, cells = cells }
          local c = best and E.compare(ctx, o, best) or -1
          if c < 0 then
            best, equal, seen = o, 1, { [cellId(cells)] = true }
          elseif c == 0 and E.random and not seen[cellId(cells)] then
            -- andere, aber gleich gute Lage des Musters: jede bekommt dieselbe Chance
            equal, seen[cellId(cells)] = equal + 1, true
            if chance(equal) then best = o end
          end
        end
      end
    end
    return best
  end

  if not visible(board, k, focus, att.range) then return nil end
  local extras = {}
  if att.all or att.target > 1 then
    for _, e in ipairs(ctx.enemies) do
      if apart(e, focus, extras) and visible(board, k, e, att.range) then extras[#extras + 1] = e end
    end
    table.sort(extras, function(x, y) return rankLess(ctx.rank[x], ctx.rank[y]) end)
    if not att.all then
      while #extras > att.target - 1 do extras[#extras] = nil end
    end
  end
  local extraDis = 0
  if att.ranged then
    for _, e in ipairs(extras) do
      if dist[e.k] == 1 then extraDis = extraDis + 1 end
    end
  end
  return { focusDis = (att.ranged and dist[focus.k] == 1) and 1 or 0, extras = extras, extraDis = extraDis }
end

--- Vergleich zweier Angriffsmöglichkeiten nach der FAQ-Reihenfolge:
--- 1. kein Nachteil gegen den Fokus, 2. mehr Zusatzziele, 3. bessere Zusatzziele, 4. weniger Nachteil, 5. kürzerer Weg
function E.compare(ctx, a, b)
  if a.focusDis ~= b.focusDis then return a.focusDis < b.focusDis and -1 or 1 end
  if #a.extras ~= #b.extras then return #a.extras > #b.extras and -1 or 1 end
  for i = 1, #a.extras do
    local x, y = ctx.rank[a.extras[i]], ctx.rank[b.extras[i]]
    if rankLess(x, y) then return -1 end
    if rankLess(y, x) then return 1 end
  end
  if a.extraDis ~= b.extraDis then return a.extraDis < b.extraDis and -1 or 1 end
  local ca, cb = a.cost or 0, b.cost or 0
  if ca ~= cb then return ca < cb and -1 or 1 end
  return 0
end

-- ---------------------------------------------------------------- Fokus und Zielfeld

local NO_ATTACK = { range = 1, target = 1 }

--- Fokus bestimmen: kürzester Weg zu einem Angriffsfeld, dann Nähe, dann Initiative.
--- only = statt der Gegner zählt nur diese Figur: Dann geht es darum, zu ihr zu laufen.
--- Rückgabe: ctx mit focus (oder nil) und ties (Liste, wenn die Regeln keinen Sieger liefern)
function E.focus(board, mover, mode, att, forced, only)
  local ctx = { board = board, mover = mover, mode = mode, att = att or NO_ATTACK, rank = {}, enemies = {} }
  local start = E.rangeFrom(board, mover.k)
  for _, f in ipairs(board.figs) do
    if only and f == only or not only and foes(mover, f) then
      ctx.enemies[#ctx.enemies + 1] = f
      ctx.rank[f] = { cost = BIG, dist = start[f.k] or BIG, ini = f.ini or BIG }
    end
  end
  ctx.paths = E.paths(board, mover, mode)

  local order = {}
  for k, c in pairs(ctx.paths.cost) do order[#order + 1] = { c, k } end
  table.sort(order, function(a, b) if a[1] ~= b[1] then return a[1] < b[1] end return a[2] < b[2] end)
  ctx.order = order

  local open = #ctx.enemies
  for _, entry in ipairs(order) do
    if open == 0 then break end
    for _, e in ipairs(ctx.enemies) do
      if ctx.rank[e].cost == BIG and E.option(ctx, entry[2], e, true) then
        ctx.rank[e].cost = entry[1]
        open = open - 1
      end
    end
  end

  local best = nil
  for _, e in ipairs(ctx.enemies) do
    if ctx.rank[e].cost < BIG and (not best or rankLess(ctx.rank[e], ctx.rank[best])) then best = e end
  end
  if forced and ctx.rank[forced] and ctx.rank[forced].cost < BIG then
    ctx.focus = forced
    ctx.ties = { forced }
    return ctx
  end
  ctx.focus = best
  ctx.ties = {}
  if best then
    local rb = ctx.rank[best]
    for _, e in ipairs(ctx.enemies) do
      local r = ctx.rank[e]
      -- eine Initiative unter 0 heißt: sicher zuerst an der Reihe, auch wenn die der anderen nicht bekannt ist
      if r.cost == rb.cost and r.dist == rb.dist and (r.ini == rb.ini or rb.ini >= 0 and (not e.ini or not best.ini)) then
        ctx.ties[#ctx.ties + 1] = e
      end
    end
  end
  return ctx
end

E.rankLess = rankLess
function E.reachable(ctx, e) return ctx.rank[e].cost < BIG end

--- Beste Felder aus einer Liste (alle gleichwertigen werden zurückgegeben).
local function pickBest(ctx, keys, focus)
  local best, list = nil, {}
  for _, k in ipairs(keys) do
    local o = E.option(ctx, k, focus)
    if o then
      o.k, o.cost = k, ctx.paths.cost[k]
      local c = best and E.compare(ctx, o, best) or -1
      if c < 0 then
        best, list = o, { o }
      elseif c == 0 then
        list[#list + 1] = o
      end
    end
  end
  return list
end

--- Zielfeld für diesen Zug. Rückgabe: { k, path, canAttack, option, alternatives, traps }
function E.plan(ctx, points)
  local focus = ctx.focus
  local result = { k = ctx.mover.k, path = {}, canAttack = false, alternatives = {}, traps = 0 }
  if not focus then return result end

  local cost = ctx.paths.cost
  local traps = math.floor(ctx.rank[focus].cost / TRAP)
  local limit = traps * TRAP + points
  local now, later = {}, {}
  for _, entry in ipairs(ctx.order) do
    if math.floor(entry[1] / TRAP) == traps then
      if entry[1] <= limit then now[#now + 1] = entry[2] end
      later[#later + 1] = entry[2]
    end
  end

  local list = pickBest(ctx, now, focus)
  if #list > 0 then
    result.canAttack = true
    result.option = list[1]
    result.k = list[1].k
    for i = 1, #list do result.alternatives[i] = list[i].k end
  elseif points > 0 then
    -- diese Runde nicht erreichbar: so weit wie möglich auf dem Weg zum besten Angriffsfeld
    local goals = pickBest(ctx, later, focus)
    local best, ends = nil, {}
    for g = 1, #goals do
      local rem = costsTo(ctx.board, ctx.mover, ctx.mode, goals[g].k)
      for _, entry in ipairs(ctx.order) do
        -- Bewegungspunkte begrenzen den Zug, Fallen unterwegs zählen nur in der Summe
        local k, c = entry[2], entry[1] % TRAP
        if c <= points and rem[k] and math.floor((entry[1] + rem[k]) / TRAP) <= traps then
          local left = rem[k] % TRAP
          if not best or left < best.left or (left == best.left and c < best.c) then
            best = { left = left, c = c }
            ends = { [k] = true }
          elseif left == best.left and c == best.c then
            ends[k] = true
          end
        end
      end
      local here = rem[ctx.mover.k]
      if here and best and here % TRAP <= best.left then
        best, ends = { left = here % TRAP, c = 0 }, { [ctx.mover.k] = true }
      end
    end
    for _, entry in ipairs(ctx.order) do
      if ends[entry[2]] then result.alternatives[#result.alternatives + 1] = entry[2] end
    end
    result.k = result.alternatives[1] or ctx.mover.k
  end

  result.path = route(ctx.paths, result.k)
  result.traps = math.floor((cost[result.k] or 0) / TRAP)
  return result
end

--- Weg zu einem der gleichwertigen Felder
E.route = function(ctx, k) return route(ctx.paths, k) end

--- Gegner auf einem der Felder oder direkt daneben
local function alongside(board, mover, path)
  local list, once = {}, {}
  for _, f in ipairs(board.figs) do
    if foes(mover, f) and not once[f.body or 0] then
      for _, k in ipairs(path) do
        if (E.rangeFrom(board, k)[f.k] or 9) <= 1 then
          list[#list + 1] = f
          if f.body then once[f.body] = true end
          break
        end
      end
    end
  end
  return list
end

--- Dasselbe für einen Sprung, der alle trifft, an denen er vorbeiführt: Von gleich langen Wegen dürfen die Spieler wählen, also den mit den wenigsten Opfern
function E.quiet(ctx, k)
  local board, mover, mode = ctx.board, ctx.mover, ctx.mode
  if mode == "walk" then return route(ctx.paths, k) end
  local rem, path, best, count, same, tries = costsTo(board, mover, mode, k), {}, nil, nil, 0, 0
  local function go(at)
    if tries > 400 then return end
    if at == k then
      tries = tries + 1
      local n = #alongside(board, mover, path)
      if not count or n < count then count, same = n, 0 end
      if n == count then
        same = same + 1
        if same == 1 or chance(same) then
          best = {}
          for i, x in ipairs(path) do best[i] = x end
        end
      end
      return
    end
    for d = 1, 6 do
      local n, c = step(board, mover, mode, at, d)
      if n and rem[n] and rem[at] == rem[n] + c + (n == k and landing(mode, board.hex[n]) or 0) then
        path[#path + 1] = n
        go(n)
        path[#path] = nil
      end
    end
  end
  if rem[mover.k] then go(mover.k) end
  return best or route(ctx.paths, k)
end

--- Stoßen (pull = false) oder Ziehen einer Figur um n Felder: jeder Schritt führt genau ein Feld weiter weg bzw. näher heran.
--- Rückgabe: Liste der möglichen Endfelder { k, path } mit der größten erreichbaren Schrittzahl, sie steht in steps. Führen mehrere Wege auf dasselbe
--- Feld, gilt der mit den wenigsten Fallen
function E.forced(board, source, fig, n, pull)
  local dist, best, ends, known = E.rangeFrom(board, source), 0, {}, {}
  local slides = not (fig.stats and fig.stats.fly)
  local function walk(k, path, steps)
    if steps > 0 and steps >= best and (not board.occ[k] or board.occ[k] == fig) and not board.hex[k].obst then
      if steps > best then best, ends, known = steps, {}, {} end
      local copy, pain = {}, 0
      for i, p in ipairs(path) do
        copy[i] = p
        if slides and (board.hex[p].trap or board.hex[p].hazard) then pain = pain + 1 end
      end
      if not known[k] then
        known[k] = { k = k, path = copy, pain = pain }
        ends[#ends + 1] = known[k]
      elseif pain < known[k].pain then known[k].path, known[k].pain = copy, pain end
    end
    if steps == n or not dist[k] then return end
    for d = 1, 6 do
      local nk = (board.geo.nb[k] or {})[d]
      if nk and dist[nk] == dist[k] + (pull and -1 or 1) then
        local h, o, length = board.hex[nk], board.occ[nk], #path
        if not h.blocked and not h.obst and (not o or o.team == fig.team and not o.thing) then
          path[#path + 1] = nk
          -- auf Eis rutscht die Figur in derselben Richtung weiter
          while h.ice and slides do
            local on = (board.geo.nb[nk] or {})[d]
            local x, there = on and board.hex[on], on and board.occ[on]
            if not x or x.blocked or x.obst or (there and there ~= fig) then break end
            nk, h = on, x
            path[#path + 1] = nk
          end
          walk(nk, path, steps + 1)
          for i = #path, length + 1, -1 do path[i] = nil end
        end
      end
    end
  end
  walk(fig.k, {}, 0)
  ends.steps = best
  return ends
end

--- Nächste freie Felder neben einer Figur (für einen Teleport). Steht fig schon daneben, ist es das eigene Feld.
function E.beside(board, fig, target)
  local dist, best, list = E.rangeFrom(board, fig.k), BIG, {}
  for d = 1, 6 do
    local k = (board.geo.nb[target.k] or {})[d]
    local h = k and board.hex[k]
    if h and not h.obst and (k == fig.k or not board.occ[k]) then
      -- bei gleicher Entfernung lieber ein Feld ohne Falle
      local far = (dist[k] or BIG - 1) + ((h.trap or h.hazard) and k ~= fig.k and 0.5 or 0)
      if far < best then best, list = far, {} end
      if far == best then list[#list + 1] = k end
    end
  end
  return list
end

--- Leere Nachbarfelder einer Figur, die einem Gegner am nächsten liegen (für Beschwörungen und gelegte Fallen).
--- around: stattdessen alle leeren Nachbarfelder dieses Feldes, wet: nur Felder mit Wasser
function E.emptyNear(board, fig, around, wet)
  local best, list = BIG, {}
  for d = 1, 6 do
    local k = (board.geo.nb[around or fig.k] or {})[d]
    local h = k and board.hex[k]
    if h and not h.blocked and not h.obst and not h.trap and not h.hazard and not h.ice and not h.token and not board.occ[k] and (wet and h.water or not wet and not h.diff) then
      local dist, near = E.rangeFrom(board, k), BIG - 1
      for _, f in ipairs(around and {} or board.figs) do
        if f.team ~= fig.team and not f.dead and f.team ~= "N" and dist[f.k] and dist[f.k] < near then near = dist[f.k] end
      end
      if near < best then best, list = near, {} end
      if near == best then list[#list + 1] = k end
    end
  end
  return list
end

--- Die leeren Felder, die einem Feld am nächsten liegen (es selbst, falls dort niemand mehr steht)
function E.emptyAround(board, k)
  local best, list = BIG, {}
  for n, dist in pairs(E.rangeFrom(board, k)) do
    local h = board.hex[n]
    if dist <= best and not h.blocked and not h.obst and not h.trap and not h.hazard and not h.ice and not h.token and not h.diff and not board.occ[n] then
      if dist < best then best, list = dist, {} end
      list[#list + 1] = n
    end
  end
  table.sort(list)
  return list
end

--- Ziele eines Angriffs vom aktuellen Standort aus (Fokus bleibt, solange er angreifbar ist).
--- rank: Rangfolge der Gegner zu Beginn der Bewegung; sie entscheidet, wer als Zusatzziel gewählt wird.
function E.targets(board, mover, att, focus, rank)
  local ctx = { board = board, mover = mover, att = att, rank = {}, enemies = {} }
  local start = E.rangeFrom(board, mover.k)
  for _, f in ipairs(board.figs) do
    if foes(mover, f) then
      ctx.enemies[#ctx.enemies + 1] = f
      ctx.rank[f] = rank and rank[f] or { cost = 0, dist = start[f.k] or BIG, ini = f.ini or BIG }
    end
  end
  local o = focus and not focus.dead and ctx.rank[focus] and E.option(ctx, mover.k, focus)
  if o then return focus, o end
  local best, bo = nil, nil
  for _, e in ipairs(ctx.enemies) do
    if not best or rankLess(ctx.rank[e], ctx.rank[best]) then
      local x = E.option(ctx, mover.k, e)
      if x then best, bo = e, x end
    end
  end
  return best, bo
end

--- Gegner, an denen eine Figur auf ihrem Weg vorbeigekommen ist (auf einem der Felder oder direkt daneben), der Fokus zuerst.
--- Rückgabe wie bei E.targets
function E.passed(board, mover, path, focus, rank)
  local list, start = alongside(board, mover, path), E.rangeFrom(board, mover.k)
  local function of(f) return rank and rank[f] or { cost = 0, dist = start[f.k] or BIG, ini = f.ini or BIG } end
  table.sort(list, function(a, b)
    if a == focus or b == focus then return a == focus and b ~= focus end
    return rankLess(of(a), of(b))
  end)
  local first = table.remove(list, 1)
  if first then return first, { focusDis = 0, extras = list, extraDis = 0 } end
end
