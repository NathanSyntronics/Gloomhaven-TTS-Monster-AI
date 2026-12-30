-- ============================================================================
-- KLEMMENDE LEISTE
-- ============================================================================
-- Warum Tabletop Simulator 2.0 nach manchen Zügen keine Klicks auf der Leiste einer Figur mehr annimmt, lässt sich von außen nicht sehen. Deshalb gibt
-- es mehrere Mittel dagegen, und der Würfel merkt selbst, ob das jetzige hilft: Hebt jemand ein gezogenes Monster an, stellt es an dieselbe Stelle
-- zurück und klickt gleich darauf auf die Leiste, hat sie geklemmt. Dann kommt das nächste Mittel dran.
-- state.tend.level: 0 = nur sauber absetzen, 1 = das Spiel trägt die Figuren, nichts wird Bild für Bild gesetzt, 2 = dazu bekommt jede nach ihrem Zug
-- einen neuen Körper, 3 = nichts half: laufen wie bei 0, dafür stehen die Trefferpunkte im Kontextmenü
local LAST = 3
local TELL = { [0] = "cure_0", "cure_1", "cure_2", "cure_3" }
local turns, helped = {}, {} -- Kennung -> { x, z = Platz nach dem Zug, at, up, back = dort wieder abgestellt }; Kennung -> Figur mit Einträgen im Menü

--- Figuren nur vom Spiel selbst bewegen lassen?
function F.gentle() return state.tend.level == 1 or state.tend.level == 2 end

local function note(what)
  local facts = state.facts.bar or {}
  state.facts.bar = facts
  facts.log = ((facts.log or "") .. what .. state.tend.level .. " "):sub(-120)
end

--- Das nächste Mittel. name = Monster, dessen Leiste gerade geklemmt hat, nil = jemand hat es im Menü verlangt
function F.nextCure(name)
  local t = state.tend
  t.level, t.fine, t.fails = (t.level + 1) % (LAST + 1), 0, 0
  note("->")
  if name then say(tx("cure_why", { name = name }), GOLD) end
  say(tx(TELL[t.level]), GOLD)
end

--- Ein Monster steht nach seinem Zug auf seinem Platz
function F.arrived(o)
  if not hasTag(o, "Enemy") then return end
  local p = o.getPosition()
  turns[o.getGUID()] = { x = p.x, z = p.z, at = Time.time }
end
function F.raisedBy(o)
  local t = turns[o.getGUID()]
  if t then t.up, t.back = true, nil end
end
function F.putBack(o)
  local t, p = turns[o.getGUID()], o.getPosition()
  if t then t.back = (p.x - t.x) ^ 2 + (p.z - t.z) ^ 2 < 0.6 and Time.time or nil end
end

--- Ein Spieler hat die Trefferpunkte eines Monsters geändert
function F.counted(o)
  local guid, tend = o.getGUID(), state.tend
  local t = turns[guid]
  if not t or tend.level == LAST or Time.time - t.at < 2 then return end
  if not t.up then
    if not t.fine then
      t.fine, tend.fine = true, tend.fine + 1
      note("+")
    end
  elseif t.back and Time.time - t.back < 25 then
    turns[guid], tend.fails = nil, tend.fails + 1
    note("-")
    -- hat es mit diesem Mittel schon mehrmals ohne Anheben geklappt, war es vielleicht nur ein Zufall
    if tend.fails > (tend.fine > 1 and 1 or 0) then F.nextCure(o.getName()) end
  end
end

--- Nach dem Zug ein neuer Körper, den danach kein Skript mehr verschiebt (nur in der Coroutine)
function F.anew(guid)
  if state.tend.level ~= 2 then return end
  local o, limit = getObjectFromGUID(guid), Time.time + 3
  while o ~= nil and F.unsettled(o) and Time.time < limit do pause() end
  if o == nil or o.held_by_color ~= nil or state.down[guid] or state.perched[guid] then return end
  local kind, notes = kindFor(o, sheetInfo()), notesOf(o)
  exchange(o, kind, notes and wanted(o, kind, notes) or nil, "soft")
  local new = getObjectFromGUID(guid)
  if new ~= nil then F.arrived(new) end
end

--- Letzte Rettung: die Trefferpunkte im Kontextmenü der Monster. Der Würfel ruft dafür dieselbe Funktion wie die Leiste
function F.helpers()
  if state.tend.level ~= LAST or resting() then return end
  for _, o in ipairs(getObjectsWithTag("Enemy")) do
    local guid = o.getGUID()
    if helped[guid] ~= o and not o.spawning and not isContainer(o) and o.getPosition().y > MIN_Y then
      helped[guid] = o
      pcall(function()
        o.addContextMenuItem(tx("hp_less"), function() if o ~= nil then pcall(function() o.call("sub") end) end end, true)
        o.addContextMenuItem(tx("hp_more"), function() if o ~= nil then pcall(function() o.call("add") end) end end, true)
      end)
    end
  end
end
