-- ============================================================================
-- GRÜNER KNOPF IM FELD "ENEMY INTERFACE" DES MODS
--
-- Beide Mods blenden auf Wunsch ein Feld für die Monster ein (Menü oben rechts). Unten daran hängt der Würfel seinen grünen Knopf, dann kann er
-- selbst irgendwo am Tischrand liegen. Fragen, auf die man nicht auf dem Spielplan antworten kann, erscheinen in einem kleinen Fenster daneben.
-- Geändert wird nur die laufende Oberfläche, so wie der Mod es auch macht: Tabelle lesen, ergänzen, zurückschreiben. In den Spielstand kommt davon
-- nichts, der Würfel hängt den Knopf nach jedem Laden neu ein.
-- ============================================================================

local PANEL, BUTTON, WINDOW, ANSWER, LINES_, TITLE = "MonsterInterface", "monsterAiNext", "monsterAiAsk", "monsterAiAnswer", "monsterAiRows", "monsterAiTitle"
local ROOM, MOST = 60, 12                                   -- so viel höher wird das Feld; so viele Antworten passen ins Fenster
local COLOR = { go = "#3F8F45", ask = "#A8701C", busy = "#5E5E5E" }
local PAPER, INK = "#F6EFD9", "#141414"
local quiet, tries, hooked, known = 0, 0, false, {}         -- Sekunden ohne Ladevorgang, Versuche, Knopf hängt, zuletzt gesetzte Werte
local label, color = "...", "busy"

local function set(id, attribute, value)
  local key = id .. "/" .. attribute
  value = tostring(value)
  if known[key] == value then return end
  known[key] = value
  pcall(function() modUI().setAttribute(id, attribute, value) end)
end

--- Element mit dieser Kennung, die Liste, in der es steht, und seine Nummer darin
local function find(list, id)
  for i, e in ipairs(list or {}) do
    if e.attributes and e.attributes.id == id then return e, list, i end
    local found, where, at = find(e.children, id)
    if found then return found, where, at end
  end
end

--- Was sich seit dem Laden verändert hat (Zeilen des Trackers, offene Fenster), muss in der Tabelle stehen, sonst ginge es beim Zurückschreiben verloren
local function freshen(ui, root)
  local count, all = {}, {}
  local function walk(list)
    for _, e in ipairs(list or {}) do
      local id = e.attributes and e.attributes.id
      if id then count[id], all[#all + 1] = (count[id] or 0) + 1, e end
      walk(e.children)
    end
  end
  walk(root)
  for _, e in ipairs(all) do
    -- manche Kennungen gibt es mehrfach, da ist nicht zu sagen, wessen Werte das sind
    if count[e.attributes.id] == 1 then
      local ok, now = pcall(function() return ui.getAttributes(e.attributes.id) end)
      if ok and type(now) == "table" then
        -- dasselbe Attribut darf nicht zweimal in verschiedener Schreibweise dastehen
        local names = {}
        for k in pairs(e.attributes) do names[tostring(k):lower()] = k end
        for k, v in pairs(now) do
          if type(k) == "string" and (type(v) == "string" or type(v) == "number" or type(v) == "boolean") then e.attributes[names[k:lower()] or k] = tostring(v) end
        end
      end
    end
  end
end

local function pair(text) -- "0 255"
  local x, y = tostring(text or ""):match("(%-?[%d%.]+)[ ,]+(%-?[%d%.]+)")
  return tonumber(x) or 0, tonumber(y) or 0
end
--- Maße des Felds mit (r = ROOM) oder ohne Platz (r = -ROOM) für den Knopf. Die Knöpfe des Mods bleiben dabei, wo sie sind: Das Feld wächst nach unten.
--- get(Kennung, Attribut) liest, put schreibt
local function resize(get, put, r)
  local x, y = pair(get(PANEL, "offsetXY"))
  local place = get(PANEL, "rectAlignment") or ""
  put(PANEL, "height", (tonumber(get(PANEL, "height")) or 165) + r)
  put(PANEL, "offsetXY", x .. " " .. y - (place:find("^Lower") and r or place:find("^Upper") and 0 or r / 2))
  local left, right, top, bottom = tostring(get(LINES_, "padding") or "0 0 0 0"):match("(%d+) (%d+) (%d+) (%d+)")
  if left then put(LINES_, "padding", left .. " " .. right .. " " .. top .. " " .. math.floor(tonumber(bottom) + r)) end
  local a, b = pair(get(TITLE, "offsetXY"))
  put(TITLE, "offsetXY", a .. " " .. b + r / 2)
end

local function button(id, attributes)
  -- ohne "Wrap" liefe ein langer Text über den Rand hinaus
  local a = { id = id, class = "interface", fontSize = "16", resizeTextForBestFit = "true", resizeTextMinSize = "11", resizeTextMaxSize = "20", horizontalOverflow = "Wrap" }
  for k, v in pairs(attributes) do a[k] = v end
  return { tag = "Button", attributes = a }
end

--- Knopf und Fragefenster in die Oberfläche einfügen. Rückgabe: Gibt es das Feld des Mods überhaupt?
local function build(ui)
  local ok, root = pcall(function() return ui.getXmlTable() end)
  if not ok or type(root) ~= "table" then return false end
  local panel, siblings, at = find(root, PANEL)
  if not panel or type(panel.children) ~= "table" then return false end
  if find(root, BUTTON) then return true end
  freshen(ui, root)
  local rows, title = nil, nil
  for _, e in ipairs(panel.children) do if e.tag == "VerticalLayout" and not rows then rows = e end end
  for _, e in ipairs(rows and rows.children or {}) do if e.tag == "Text" and e.attributes and e.attributes.ignoreLayout and not title then title = e end end
  if rows then rows.attributes = rows.attributes or {} rows.attributes.id = rows.attributes.id or LINES_ end
  if title then title.attributes.id = title.attributes.id or TITLE end
  local own = { [PANEL] = panel, [LINES_] = rows, [TITLE] = title }
  resize(function(id, k) return own[id] and own[id].attributes[k] end, function(id, k, v) if own[id] then own[id].attributes[k] = tostring(v) end end, ROOM)
  local me = self.getGUID()
  table.insert(panel.children, button(BUTTON, { onClick = me .. "/uiModNext", text = label, color = COLOR[color], textColor = PAPER, rectAlignment = "LowerCenter", offsetXY = "0 10",
    width = "250", height = "50" }))
  local list = { { tag = "Text", attributes = { id = WINDOW .. "Text", class = "interfaceInverse", color = PAPER, text = "", minHeight = "56", preferredHeight = "56", resizeTextForBestFit = "true",
    resizeTextMinSize = "12", resizeTextMaxSize = "20", horizontalOverflow = "Wrap" } } }
  for i = 1, MOST do list[#list + 1] = button(ANSWER .. i, { onClick = me .. "/uiModAnswer", text = "", active = "false", minHeight = "36", preferredHeight = "36" }) end
  list[#list + 1] = button(WINDOW .. "Cancel", { class = "interfaceInverse", onClick = me .. "/uiModCancel", text = tx("cancel"), minHeight = "30", preferredHeight = "30" })
  table.insert(siblings, at + 1, { tag = "Panel", attributes = { id = WINDOW, class = "drag", active = "false", rectAlignment = "LowerRight", offsetXY = "-285 195", width = "420", height = "160",
    color = "rgba(0,0,0,0.95)" }, children = { { tag = "VerticalLayout", attributes = { padding = "12 12 10 12", spacing = "8", childForceExpandHeight = "false" }, children = list } } })
  known = {}
  return pcall(function() ui.setXmlTable(root) end)
end

--- Beschriftung des Knopfs und eine offene Frage eintragen
function B.draw(text, kind)
  label, color = text or label, kind or color
  if not hooked then return end
  local q = prompt and not (prompt.fields and prompt.fields[1]) and prompt or nil
  local shown = label
  if prompt then shown = tx(q and "b_ask" or "b_board") end
  set(BUTTON, "text", shown)
  set(BUTTON, "color", COLOR[color] or COLOR.go)
  if q then
    local n = math.min(#q.options, MOST)
    set(WINDOW .. "Text", "text", q.text)
    set(WINDOW .. "Cancel", "text", tx("cancel"))
    for i = 1, MOST do
      if i <= n then set(ANSWER .. i, "text", q.options[i]) end
      set(ANSWER .. i, "active", i <= n)
    end
    set(WINDOW, "height", 22 + 56 + n * 44 + 38)
  end
  set(WINDOW, "active", q ~= nil)
end

--- Der Knopf hängt: von jetzt an gehört er diesem Würfel
local function take()
  hooked, known = true, {}
  B.draw()
end

--- Jede Sekunde: Hängt der Knopf noch? Der Mod schreibt seine Oberfläche nach dem Laden einmal ganz neu, deshalb kommt der Würfel erst danach
function B.tick()
  if resting() or not state.bar or state.demo then return end
  local ui = modUI()
  local ok, loading = pcall(function() return ui.loading end)
  if not ok or loading then
    quiet = 0
    return
  end
  quiet = quiet + 1
  if quiet < (hooked and 3 or 6) or quiet % 3 ~= 0 then return end
  if uiText(ui, BUTTON, "text") ~= "" then
    if quiet > 90 then tries = 0 end
    if hooked then return end
    -- von einem früheren Würfel
    local me = self.getGUID()
    known = {}
    set(BUTTON, "onClick", me .. "/uiModNext")
    set(WINDOW .. "Cancel", "onClick", me .. "/uiModCancel")
    for i = 1, MOST do set(ANSWER .. i, "onClick", me .. "/uiModAnswer") end
    if not uiOn(ui, BUTTON) and uiText(ui, BUTTON, "active") ~= "" then
      resize(function(id, k) return uiText(ui, id, k) end, set, ROOM)
      set(BUTTON, "active", "true")
    end
    take()
  elseif tries < 5 then
    hooked, tries, quiet = false, tries + 1, 0
    if build(ui) then
      -- Änderungen nimmt das Spiel erst wieder an, wenn alles geladen ist
      Wait.frames(function() Wait.condition(take, function() return not modUI().loading end, 15, take) end, 5)
      Wait.time(function() if hooked then take() end end, 4)
    end
  end
end

--- Knopf wegnehmen: der Würfel wird gelöscht oder soll das Feld des Mods in Ruhe lassen
function B.stop()
  if not hooked then return end
  local ui = modUI()
  hooked, known = false, {}
  set(WINDOW, "active", "false")
  set(BUTTON, "active", "false")
  resize(function(id, k) return uiText(ui, id, k) end, set, -ROOM)
end

-- ---------------------------------------------------------------- Werte über den Figuren

--- Ein Wert wie "3+X" ist breiter als der Platz, den der Mod dafür vorsieht, und bricht dann mitten im Wert um: Das "X" rutscht in den Balken
--- darunter. Der Würfel gibt dem Feld mehr Platz und setzt die Schrift etwas kleiner, damit der Wert in einer Zeile bleibt
function B.headers()
  for _, o in ipairs(getObjectsWithTag("Enemy")) do
    for _, part in ipairs(isContainer(o) and {} or { "move", "attack", "range" }) do
      local n = #uiText(o.UI, part .. "Val", "text")
      if n > 2 and uiText(o.UI, part .. "Val", "horizontalOverflow") ~= "Overflow" then
        pcall(function()
          o.UI.setAttribute(part .. "Val", "fontSize", tostring(math.max(40, math.min(60, math.floor(190 / n)))))
          o.UI.setAttribute(part .. "Val", "minWidth", tostring(40 * n))
          o.UI.setAttribute(part .. "Panel", "minWidth", tostring(40 * n + 90))
          o.UI.setAttribute(part .. "Val", "horizontalOverflow", "Overflow")
        end)
      end
    end
  end
end

-- ---------------------------------------------------------------- Marken für diese Runde

-- Schild, Vergeltung und Angriffsbonus von Monsterkarten gelten bis zum Ende der Runde. Marken dafür hat der Mod nur mit einer Erweiterung. Ohne sie
-- zeigt der Würfel den Bonus in der Zeile, in der auch die festen Werte der Figur stehen: dasselbe Bild, daneben "+1".
local PICTURE = { ["Xtra Shield"] = "Shield", ["Xtra Retaliate"] = "Retaliate", ["Xtra Attack"] = "Attack" }
local SLOTS, WIDE = 10, 70 -- so viele Plätze hat die Zeile, und so breit rechnet der Mod jeden Eintrag
local pictures = {}

--- Name des Bildes, unter dem der Mod es kennt
local function pictureOf(name)
  if not pictures[name] then
    local ok, e = pcall(function() return Global.call("api_condition_getEffect", { PICTURE[name] }) end)
    pictures[name] = ok and type(e) == "table" and type(e.image) == "table" and e.image.name or "Effect-" .. PICTURE[name]
  end
  return pictures[name]
end

--- Zeile einer Figur auf den Stand von state.icons bringen. Rückgabe: steht es da?
local function draw(o, list)
  local ui, want, base, shown = o.UI, {}, 0, 0
  for name, n in pairs(list or {}) do if n > 0 then want[#want + 1] = { pictureOf(name), "+" .. n } end end
  table.sort(want, function(a, b) return a[1] < b[1] end)
  -- was dem Mod gehört, steht vorn; die eigenen Einträge erkennt der Würfel am Plus
  local row, right = {}, true
  for i = 1, SLOTS do
    local id = "attack-effect-" .. i
    local e = { id = id, pic = uiOn(ui, id), val = uiOn(ui, id .. "-value"), image = uiText(ui, id, "image"), text = uiText(ui, id .. "-value", "text") }
    e.own = e.val and e.text:sub(1, 1) == "+"
    row[i] = e
    if (e.pic or e.val) and not e.own then base, shown = i, shown + (e.pic and 1 or 0) + (e.val and 1 or 0) end
  end
  local function set(id, k, v) ui.setAttribute(id, k, v) end
  for i = base + 1, SLOTS do
    local e, w = row[i], want[i - base]
    if w then
      if not e.pic or not e.val or e.image ~= w[1] or e.text ~= w[2] then
        right = false
        pcall(function()
          set(e.id, "image", w[1])
          set(e.id, "active", "true")
          set(e.id .. "-value", "text", w[2])
          set(e.id .. "-value", "active", "true")
        end)
      end
      shown = shown + 2
    elseif e.own then
      right = false
      pcall(function()
        set(e.id, "active", "false")
        set(e.id .. "-value", "active", "false")
        set(e.id .. "-value", "text", "")
      end)
    end
  end
  if not right then
    pcall(function()
      set("attackEffectsPanel", "active", shown > 0 and "true" or "false")
      set("attackEffectsPanel", "preferredWidth", tostring((shown + 1) * WIDE))
    end)
  end
  return #want == 0 or uiOn(ui, "attack-effect-" .. (base + 1)) and uiOn(ui, "attackEffectsPanel")
end

--- Bonus an einer Figur um n ändern. Rückgabe: steht er jetzt da?
function B.icon(o, name, n)
  if o == nil or not PICTURE[name] then return false end
  local guid = o.getGUID()
  local list = state.icons[guid] or {}
  local before = list[name] or 0
  list[name] = before + n > 0 and before + n or nil
  state.icons[guid] = next(list) and list or nil
  if draw(o, list) then return true end
  list[name] = before > 0 and before or nil
  state.icons[guid] = next(list) and list or nil
  return false
end

--- Regelmäßig nachsehen: Baut der Mod die Zeile neu auf, fehlen die eigenen Einträge
function B.icons()
  for guid, list in pairs(state.icons) do
    local o = getObjectFromGUID(guid)
    if o ~= nil and not o.spawning then draw(o, list) end
  end
end

--- Runde vorbei: alle wieder wegnehmen. Rückgabe: war etwas da?
function B.clear()
  local old, any = state.icons, false
  state.icons = {}
  for guid in pairs(old) do
    local o = getObjectFromGUID(guid)
    if o ~= nil then
      draw(o, nil)
      any = true
    end
  end
  return any
end

-- ---------------------------------------------------------------- Klicks

function uiModNext() _G.kiNext() end
function uiModAnswer(_, _, id)
  local fn = _G["kiAnswer" .. (tostring(id or ""):match("(%d+)$") or "")]
  if fn then fn() end
end
function uiModCancel() if prompt then _G.kiNewRound() end end

--- Rechtsklick auf den Würfel: Knopf im Feld des Mods an oder aus
function kiBar()
  state.bar = not state.bar
  if state.bar then tries, quiet = 0, 5 else try(B.stop) end
  say(tx(state.bar and "bar_on" or "bar_off"), GOLD)
end
