-- ============================================================================
-- FALLEN UND GEFÄHRLICHES GELÄNDE
-- ============================================================================
-- Betritt ein Monster ein solches Feld, wirkt es zuerst. Erst danach geht der Zug weiter, falls das Monster dann noch kann.
do -- eigener Block: Lua erlaubt nur 200 lokale Namen auf einmal

--- Wirkung einer Falle, wie der Mod sie auf ihr vermerkt: Liste aus { name, n }, der Schaden zuerst. Leer: die Falle verrät nichts
local function effectsOf(o)
  local list = {}
  for k, v in pairs(readState(o).conditions or {}) do
    local name, n = k, 0
    if type(v) == "table" then
      -- Gloomhaven Enhanced: Name -> { current, max }, Frosthaven Enhanced: Liste aus { name, value }
      if type(v.name) == "string" then name, n = v.name, tonumber(v.value) or 0 else n = tonumber(v.current) or 0 end
    elseif v == true then n = 1 end
    if n > 0 and type(name) == "string" and not name:find("^Tracker") then list[#list + 1] = { name = name, n = n } end
  end
  table.sort(list, function(a, b)
    if (a.name == "Damage") ~= (b.name == "Damage") then return a.name == "Damage" end
    return a.name < b.name
  end)
  return list
end

--- Schaden durch gefährliches Gelände auf dieser Szenariostufe: in Gloomhaven die Hälfte einer Falle
local function hazard()
  if FH.on() then return FH.damage("terrain") end
  local n = FH.damage("trap")
  return n and math.floor(n / 2) or nil
end

--- Die ausgelöste Falle kommt vom Plan, "Rückgängig" legt sie wieder hin. Die Figur stand darauf und sinkt um ihre Dicke ab
local function remove(o, stands)
  local p = stands.getPosition()
  local before = groundAt(stands, p.x, p.z, p.y)
  local data = o.getData()
  local ok, text = pcall(function() return o.call("onSave") end)
  if ok and type(text) == "string" and text ~= "" then data.LuaScriptState = text end
  destroyObject(o)
  journal[#journal + 1] = { own = true, undo = function()
    local new = spawnObjectData({ data = data })
    local limit = Time.time + 2
    pause()
    while new ~= nil and new.spawning and Time.time < limit do pause() end
  end }
  pause()
  pause()
  local after = stands ~= nil and groundAt(stands, p.x, p.z, p.y)
  if before and after and before - after > 0.01 then
    local q = stands.getPosition()
    if q.y > p.y - (before - after) / 2 then stands.setPosition({ q.x, p.y - (before - after), q.z }) end
  end
end

--- Gefährliche Felder auf einem Weg: Wer geht, spürt jedes, wer springt nur das letzte, wer fliegt keines
function TRAP.on(board, path, i, mode)
  local h = board.hex[path[i]]
  return h ~= nil and (h.trap or h.hazard) and (mode == "walk" or mode == "jump" and i == #path) or false
end

--- Das Monster hat gerade diese Felder betreten. Rückgabe: true, wenn die Spieler die Wirkung erst eintragen müssen
function TRAP.spring(board, fig, list)
  local wait = false
  for _, k in ipairs(list) do
    local h = board.hex[k]
    if h.hazard and not fig.dead then
      local n = hazard()
      if n and state.effects then
        if n > 0 then hurt(fig, n, tx("hazard_why")) end
      else
        broadcastToAll(tx("hazard_hand", { name = fig.name, list = n and tx("damage_n", { n = n }) or "?" }), GOLD)
        wait = true
      end
    end
    if h.trap and not fig.dead then
      local pieces, any = h.pieces or {}, false
      for _, o in ipairs(pieces) do
        if o ~= nil and not fig.dead then
          local effects, names, odd = effectsOf(o), {}, false
          for i, e in ipairs(effects) do
            names[i] = e.name == "Damage" and tx("damage_n", { n = e.n }) or e.name .. (e.n > 1 and " x" .. e.n or "")
            if e.name ~= "Damage" and not IS_CONDITION[e.name] then odd = true end
          end
          any = any or #effects > 0
          if #effects > 0 and state.effects and not odd then
            broadcastToAll(tx("trap_on", { name = fig.name, list = table.concat(names, ", ") }), GOLD)
            remove(o, fig.obj)
            for _, e in ipairs(effects) do
              if fig.dead then break end
              if e.name == "Damage" then hurt(fig, e.n, tx("trap_why"))
              else
                local done = spread({ fig }, { e.name }, e.n)
                if done ~= "" then say("   " .. e.name .. done, GREY) end
              end
            end
          elseif #effects > 0 then
            broadcastToAll(tx("trap_hand", { name = fig.name, list = table.concat(names, ", ") }), GOLD)
            wait = true
          end
        end
      end
      if not any and not fig.dead then
        broadcastToAll(tx("trap_unknown", { name = fig.name }), GOLD)
        wait = true
      end
      h.trap, h.pieces = nil, nil
    end
  end
  return wait
end

end
