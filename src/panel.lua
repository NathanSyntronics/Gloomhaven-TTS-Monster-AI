-- ============================================================================
-- BEDIENFELD
--
-- Das Fenster selbst ist die XML-Oberfläche des Würfels (tools/panel_xml.py), mit Schrift, Rahmen und Symbolen des Mods.
-- Hier werden nur Texte, Häkchen und Bilder eingetragen. Die Nummern auf dem Spielplan sind echte 3D-Knöpfe.
-- ============================================================================

local ROWS, WIDE, KINDS = 8, 12, 12             -- Zeilen für Gruppen, lange Antworten und Figurenarten
local TOP_PART, FOOT = 728, 176                 -- Höhe über den Seiten und der Hilfezeile darunter
local BUTTON_COLOR = { go = "#1D3B22", ask = "#4A3515", busy = "#262626" }
local NORMAL, FADED = "#CDAE88", "#6E5D4B"
-- Erklärungen in der Hilfezeile
local HELP = { next = "t_next", undo = "t_undo", other = "t_other", new = "t_new", grid = "t_grid", looks = "t_looks", language = "t_language", auto = "t_auto", helpers = "t_helpers",
  effects = "t_effects", random = "t_random", figures = "t_figures", paper = "t_paper", motion = "t_motion", calm = "t_calm", group = "t_group", more = "t_more", back = "t_back", kind = "t_kind", l_figure = "t_l_figure", l_color = "t_l_color",
  l_size = "t_l_size", l_part = "t_l_part", l_attack = "t_l_attack", l_turn = "t_l_turn", l_mode = "t_l_mode", l_own = "t_l_own", l_reset = "t_l_reset" }

local page, listed, first, at = "main", {}, 0, nil -- offene Seite, Arten in der Liste, wie viele davon weitergeblättert sind, gerade bearbeitete Art
local shown, pictures, help, ready = {}, {}, nil, false

local function set(id, attribute, value)
  local key = id .. "/" .. attribute
  value = tostring(value)
  if shown[key] == value then return end
  shown[key] = value
  self.UI.setAttribute(id, attribute, value)
end
local function show(id, on) set(id, "active", on and "true" or "false") end
local function put(id, text, color)
  set(id, "text", text)
  if color then set(id, "color", color) end
end
local function tick(id, on)
  show(id .. "_on", on)
  show(id .. "_off", not on)
end

--- Symbol des Mods für eine Monsterart, Klasse oder Beschwörung; ohne passendes Bild bleibt der Platz leer
local function icon(id, kind)
  local found = nil
  for _, prefix in ipairs(kind and { "Enemy-Icon-", "Tracker", "Summon-" } or {}) do if not found and pictures[prefix .. kind] then found = prefix .. kind end end
  if found then set(id, "image", found) end
  show(id, found ~= nil)
  return found
end

--- Nummern direkt auf dem Spielplan: anklicken statt am Bedienfeld antworten.
--- Achtung: Knöpfe zählen x gespiegelt zu positionToLocal
local function drawFields()
  self.clearButtons()
  for i, f in ipairs(prompt and prompt.fields or {}) do
    if i <= ANSWERS then
      local p = self.positionToLocal({ f.x, f.y, f.z })
      self.createButton({
        click_function = "kiAnswer" .. i, function_owner = self, label = tostring(i), tooltip = f.name or "",
        position = { -p.x, p.y, p.z }, rotation = { 0, 0, 0 }, width = 330, height = 330, font_size = 260,
        color = { 0.1, 0.45, 0.15 }, font_color = WHITE,
      })
    end
  end
end

local function drawBig()
  local label, color, kind, start = nil, "go", nil, nil -- start: So steht es auf dem Knopf in der Oberfläche des Mods
  if prompt then
    label, color = tx("p_answer"), "ask"
  elseif busy then
    label, color = "…", "busy"
  elseif run then
    local nxt = run.queue[run.index + 1]
    label, kind = nxt and tx("p_next", { name = nxt.name .. (nxt.elite and tx("elite") or "") }) or tx("p_finish", { kind = run.group.kind }), run.group.face or run.group.kind
  else
    local g = nextGroup()
    label, kind = g and string.format("%02d", g.ini) .. " " .. g.kind or tx("p_monsters"), g and (g.face or g.kind)
    start = g and tx("b_start", { name = label }) or tx("b_none")
  end
  B.draw(start or busy and not prompt and "..." or label, start and not kind and "busy" or color)
  put("main_t", label)
  set("main_c", "color", BUTTON_COLOR[color])
  if icon("main_i", kind) then set("badge", "image", shown["main_i/image"]) end
end

local function drawMain()
  put("h_set", tx("h_set"))
  for id, on in pairs({ auto = state.auto, helpers = state.helpers, effects = state.effects, random = state.random, figures = state.figures, paper = state.paper, motion = state.motion, calm = state.idle }) do
    put(id .. "_t", tx(id == "motion" and on and not state.limbs and "s_motion_whole" or "s_" .. id))
    tick(id, on)
  end
  put("h_groups", tx(state.helpers and "h_round" or "h_groups"))
  local n = math.min(#groupsShown, ROWS)
  for i = 1, ROWS do
    local g = groupsShown[i]
    show("g" .. i .. "_g", g ~= nil)
    if g then
      local over = g.done or g.marked
      icon("g" .. i .. "_i", g.face or g.kind)
      put("g" .. i .. "_n", g.ini and string.format("%02d", g.ini) or "--", over and FADED or "#F0C36D")
      put("g" .. i .. "_t", g.kind .. (g.ally and tx("ally") or ""), over and FADED or NORMAL)
      put("g" .. i .. "_c", "× " .. g.count)
      show("g" .. i .. "_on", over and true or false)
    end
  end
  return 828 + n * 96
end

local function drawAsk()
  put("ask_t", prompt.text)
  local small = prompt.fields ~= nil and prompt.fields[1] ~= nil and not prompt.fields[1].name
  local n = math.min(#prompt.options, small and ANSWERS or WIDE)
  for i = 1, WIDE do
    show("a" .. i .. "_g", not small and i <= n)
    if not small and i <= n then put("a" .. i .. "_t", prompt.options[i]) end
  end
  for i = 1, ANSWERS do show("n" .. i .. "_g", small and i <= n) end
  return 178 + (small and math.ceil(n / 6) * 122 or n * 106)
end

local function drawLooks()
  put("h_looks", tx("h_looks"))
  listed = F.kinds()
  if first >= #listed then first = 0 end
  local n = math.min(#listed - first, KINDS)
  put("looks_none", n == 0 and tx("looks_none") or "")
  show("more_g", #listed > KINDS)
  if #listed > KINDS then put("more_t", math.floor(first / KINDS + 1) .. " / " .. math.ceil(#listed / KINDS)) end
  for i = 1, KINDS do
    local k = listed[first + i]
    show("k" .. i .. "_g", i <= n)
    if i <= n then
      icon("k" .. i .. "_i", k.kind)
      put("k" .. i .. "_t", k.kind)
      put("k" .. i .. "_m", F.modelName(k.kind, k.look))
    end
  end
  return 80 + math.max(1, n) * 96
end

local function drawLook()
  local look = F.chosen(at)
  put("h_look", at)
  icon("look_i", at)
  for _, id in ipairs({ "figure", "color", "size", "part" }) do put("l_" .. id, tx("l_" .. id)) end
  put("d_figure", F.modelName(at, look))
  -- an der Figur des Mods lässt sich nichts verstellen
  put("d_color", look.model and tx("c_" .. look.color) or "–")
  put("d_size", look.model and look.size .. " %" or "–")
  put("d_part", look.model and F.partName(look) or "–")
  for _, id in ipairs({ "attack", "turn", "mode", "own", "reset" }) do put("d_" .. id .. "_t", tx("l_" .. id)) end
  return 934
end

drawPanel = function()
  drawFields()
  if not ready then return end
  put("title", tx("ai"))
  put("version", VERSION)
  put("status", auto.status)
  drawBig()
  local free = not prompt and not busy
  put("undo_t", #history > 0 and tx("undo_n", { n = #history }) or tx("undo"), free and #history > 0 and NORMAL or FADED)
  put("other_t", tx("other"), free and lastMove and #lastMove.alternatives > 1 and NORMAL or FADED)
  put("round_t", tx(prompt and "cancel" or "new_round"))
  put("grid_t", tx(gridOn and "grid_off" or "grid_on"))
  put("looks_t", tx("looks"), prompt and FADED or NORMAL)
  put("lang_t", tx("language"))
  if page == "look" and not at then page = "main" end
  local now = prompt and "ask" or page
  for _, name in ipairs({ "main", "ask", "looks", "look" }) do show("page_" .. name, name == now) end
  local height = now == "ask" and drawAsk() or now == "looks" and drawLooks() or now == "look" and drawLook() or drawMain()
  set("back", "height", TOP_PART + height + FOOT)
  put("help", help and tx(HELP[help]) or tx("t_idle"))
end

--- Alles neu eintragen, zum Beispiel nach dem Laden
function P.redraw()
  shown, ready = {}, true
  pcall(function() for _, a in ipairs(self.UI.getCustomAssets() or {}) do pictures[a.name or a.Name or ""] = true end end)
  drawPanel()
end

function P.start()
  Wait.condition(P.redraw, function() return not self.UI.loading end, 15, P.redraw)
  -- was die Oberfläche beim Aufbauen verschluckt hat, kommt hier noch einmal
  Wait.time(function() if ready then P.redraw() end end, 4)
end

-- ---------------------------------------------------------------- Klicks

function uiPress(player, name)
  local fn = _G[name]
  if type(fn) == "function" then fn(self, player and player.color) end
end

function uiHelp(_, key)
  help = HELP[key] and key or nil
  put("help", help and tx(HELP[help]) or tx("t_idle"))
end

--- Figuren aussuchen: Liste öffnen und wieder schließen
function kiLooks()
  if prompt then return end
  page = page == "main" and "looks" or "main"
  drawPanel()
end
function kiMore()
  first = first + KINDS
  drawPanel()
end
function kiLookBack()
  page = "looks"
  drawPanel()
end
for i = 1, KINDS do
  _G["kiKind" .. i] = function()
    if not listed[first + i] then return end
    page, at = "look", listed[first + i].kind
    drawPanel()
  end
end
function uiLook(_, what)
  if not at or prompt then return end
  F.change(at, what)
  drawPanel()
end
