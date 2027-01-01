-- ============================================================================
-- BESCHWORENE MONSTER
-- ============================================================================
-- Das "S" neben den Trefferpunkten sagt dem Mod, dass ein Monster beschworen ist: Es lässt dann keine Münze fallen. Bis Version 1.3.9 steht es nur
-- in der laufenden Anzeige. Nach dem Laden, dem Zurückspulen und nach "Reload" ist es weg. Version 1.3.10 speichert es, vergisst es dafür aber beim
-- Beschwören über das Kontextmenü. In diesen Versionen merkt es sich der Würfel an Stelle des Mods, ab 1.3.11 hält er sich heraus.
local SIGN = "summonIcon"
local FIXED = 1003011  -- 1.3.11
local forgets = {}     -- Monsterart -> muss der Würfel einspringen?
local seen = {}        -- Kennung -> { o = Figur, n = vergebliche Versuche, ... }
local lost = {}        -- Kennung -> { name, x, z, at }: gerade vom Tisch verschwunden

--- Aus welcher Version des Mods stammt diese Figur? Das steht in ihrem Skript, und das ist bei allen einer Art gleich
local function forgetful(o)
  local kind = o.memo or ""
  if forgets[kind] == nil then
    local ok, text = pcall(function() return o.getLuaScript() end)
    local a, b, c = (ok and type(text) == "string" and text or ""):match("Version = {%s*(%d+),%s*(%d+),%s*(%d+)")
    forgets[kind] = a ~= nil and tonumber(a) * 1000000 + tonumber(b) * 1000 + tonumber(c) < FIXED
  end
  return forgets[kind]
end

local function show(o, on) pcall(function() o.UI.setAttribute(SIGN, "active", on) end) end
--- Hat der Mod die Figur fertig eingerichtet? Nach dem Laden kann das dauern
local function ready(o)
  local ok, loaded = pcall(function() return o.call("isOnLoadFinished") end)
  return not ok or loaded == true
end
--- S wieder einschalten: ein paarmal gleich, danach nur noch alle zehn Sekunden
local function again(s)
  if s.n >= 5 and Time.time < s.at + 10 then return end
  s.n, s.at = s.n + 1, Time.time
  show(s.o, true)
end

--- Weiß der Würfel, dass dieses Monster beschworen ist?
function F.summoned(guid) return state.summons[guid] == true end

--- Neuer Körper für ein beschworenes Monster: Im XML allein genügt das S nicht, der Mod vergleicht beim Besiegen genau mit "True"
function F.signed(o) show(o, true) end
--- Der Würfel selbst hat dieses Monster beschwören lassen
function F.raised(o)
  if not forgetful(o) then return end
  state.summons[o.getGUID()] = true
  show(o, true)
end

--- Eine Figur verschwindet vom Tisch: besiegt, neu geladen oder vom Würfel getauscht
function F.left(o)
  local guid = o.getGUID()
  if state.seen[guid] or state.age[guid] or state.summons[guid] ~= nil then
    local p = o.getPosition()
    lost[guid] = { name = o.getName(), x = p.x, z = p.z, at = Time.time }
  end
end
function F.stayed(guid) lost[guid] = nil end

--- Das nächste Monster aus demselben Beutel bekommt oft die Kennung eines besiegten. Mit ihm hat es sonst nichts gemein
local function drop(guid)
  for _, t in ipairs({ state.seen, state.age, state.marks, state.icons, state.boost, state.perched, state.summons, state.young, state.veil, state.steps, seen }) do t[guid] = nil end
  for _, c in ipairs(state.called) do c.old[guid] = nil end
end
local function sweep()
  for guid, was in pairs(lost) do
    local o, late = getObjectFromGUID(guid), Time.time - was.at
    if o ~= nil and late > 0.5 then
      -- neu geladen steht sie unter demselben Namen am selben Platz
      local p = o.getPosition()
      if o.getName() ~= was.name or (p.x - was.x) ^ 2 + (p.z - was.z) ^ 2 > 1 then drop(guid) end
      lost[guid] = nil
    elseif late > 3 then
      drop(guid)
      lost[guid] = nil
    end
  end
end

--- Eine Karte beschwört etwas. Was danach neben dem Beschwörer (oder neben seinem Ziel) neu auftaucht, gehört dazu
function F.calls(world, fig, text, target)
  if not text:find("^Beschwören") or not forgetful(fig.obj) then return end
  local at = text:find("an das Ziel angrenzend") and target or fig
  local x, z = hexToWorld(world.lat, E.unkey(at.k))
  local call = { by = fig.guid, text = text, x = x, z = z, old = {}, kinds = {} }
  for _, o in ipairs(getObjectsWithTag("Enemy")) do call.old[o.getGUID()] = true end
  -- derselbe Zug noch einmal ("Anderes Feld"): Es zählt, wer vor dem ersten Mal schon da war
  for i, c in ipairs(state.called) do
    if c.by == call.by and c.text == text then
      call.old = c.old
      table.remove(state.called, i)
      break
    end
  end
  for part in (text:match("^Beschwören: (.+)$") or ""):gmatch("[^,]+") do call.kinds[trim((part:gsub("%s*%(.*$", ""):gsub("^%s*%d+ x ", "")))] = true end
  -- steht die Art nur auf der Statuskarte, kommt jede in Frage
  if next(call.kinds) == nil then call.kinds = nil end
  state.called[#state.called + 1] = call
  record(function() for i, c in ipairs(state.called) do if c == call then table.remove(state.called, i) break end end end)
end
local function calledHere(o, guid, kind)
  local p = o.getPosition()
  if p.y < MIN_Y or o.held_by_color ~= nil or o.isSmoothMoving() then return false end
  for _, c in ipairs(state.called) do
    if not c.old[guid] and (not c.kinds or c.kinds[kind]) and (p.x - c.x) ^ 2 + (p.z - c.z) ^ 2 < (1.3 * HEX_W) ^ 2 then return true end
  end
  return false
end

--- Rechtsklick auf ein beschworenes Monster: Marker aus und wieder an
local function toggle(o)
  if o == nil then return end
  local guid = o.getGUID()
  local on = not F.summoned(guid)
  state.summons[guid] = on
  if seen[guid] then seen[guid].n, seen[guid].off, seen[guid].wait = 0, not on, Time.time + 1.5 end
  show(o, on)
  say(tx(on and "sign_on" or "sign_off", { name = o.getName() }), GREY)
end

--- Einmal je Sekunde: Wer trägt das S, wer hat es verloren, wer ist gerade beschworen worden?
function F.signs()
  if resting() then return end
  sweep()
  local back, new, sheets = {}, {}, nil
  for _, o in ipairs(getObjectsWithTag("Enemy")) do
    local guid = o.getGUID()
    -- eben verschwunden und schon wieder da: erst muss klar sein, ob es noch dasselbe Monster ist
    if not lost[guid] and not isContainer(o) and not o.spawning and forgetful(o) then
      local text = uiText(o.UI, SIGN, "active")
      local on, known, s = text:lower() == "true", state.summons[guid], seen[guid]
      if not s or s.o ~= o then
        s = { o = o, n = 0, at = 0 }
        seen[guid] = s
      end
      if s.wait and Time.time < s.wait then
        -- eben erst umgeschaltet, die Anzeige braucht einen Moment
      elseif on and known == false and not s.off then
        -- vor dem Speichern von Hand ausgeschaltet, im XML steht es aber noch
        s.off = true
        show(o, false)
      elseif on then
        state.summons[guid], s.off = true, nil
        if text == "True" then s.n = 0 else again(s) end
      elseif known then
        if ready(o) then
          again(s)
          if not s.told then back[#back + 1] = o.getName() end
          s.told = true
        end
      elseif known == false then
        s.off = true -- taucht es jetzt wieder auf, hat ein Spieler es gesetzt
      elseif text ~= "" and #state.called > 0 then
        sheets = sheets or sheetInfo()
        if calledHere(o, guid, kindOf(o, sheets)) then
          state.summons[guid], s.told = true, true
          show(o, true)
          new[#new + 1] = o.getName()
        end
      end
      if state.summons[guid] and not s.menu then
        s.menu = true
        pcall(function() o.addContextMenuItem(tx("sign_menu"), function() try(toggle, o) end) end)
      end
    end
  end
  table.sort(back)
  if #back > 0 then say(tx("sign_back", { list = table.concat(back, ", ") }), GREY) end
  for _, name in ipairs(new) do say(tx("sign_new", { name = name }), GREEN) end
end
