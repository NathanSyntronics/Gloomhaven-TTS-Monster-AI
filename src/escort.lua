-- ============================================================================
-- BEGLEITER UND ZIELE EINES SZENARIOS
-- ============================================================================
-- Manche Szenarien stellen Figuren auf den Plan, die weder Monster noch Helden sind: Begleiter, die ihr beschützt, und Gegenstände, auf die es die
-- Monster abgesehen haben. Für die Monster sind sie Gegner wie die Helden. Alles andere nimmt nur sein Feld ein. Wo der Würfel sich irrt oder der Mod
-- nur eine Marke hinlegt, hilft ein Eintrag im Kontextmenü.
do -- eigener Block: Lua erlaubt nur 200 lokale Namen auf einmal

-- Frosthaven Enhanced: Name auf dem Tisch -> Initiative, mit der sie für den Fokus zählen. Von den Zielen gelten nur diese als Gegner der Monster;
-- bei Figuren steht hier nur, was der Mod selbst nicht verrät. Aus den Szenariodaten von Gloomhaven Secretariat
local LISTED = {
  ["fh-19"] = { ["Cave Door"] = 1 }, ["fh-30"] = { ["Ice Pillar"] = 99, ["Ice Core"] = 99 }, ["fh-50"] = { ["Metal Cabinet"] = 99 }, ["fh-63"] = { ["Crain"] = 99 },
  ["fh-64"] = { ["Tree"] = 1 }, ["fh-65"] = { ["Elemental Anchor"] = 99 }, ["fh-67"] = { ["Ice Pillar"] = 1 }, ["fh-70"] = { ["Tree"] = 1 }, ["fh-71"] = { ["Artificer"] = 99 },
  ["fh-94"] = { ["Flaming Bladespinner"] = 99 }, ["fh-116"] = { ["Caravan Wagon"] = 50 }, ["fh-126"] = { ["Helper"] = 50 }, ["fh-Deathwalker"] = { ["Glowing Orb"] = 99 },
  ["fh-Shattersong"] = { ["Stalagmites"] = 99 }, ["fh-Snowdancer"] = { ["Rune Worker"] = 99 }, ["fh-Frozen Fist"] = { ["Altar"] = 99 },
}

--- Gibt der Würfel dieser Figur oder Marke des Szenarios eine Seite? Rückgabe: "P" = Gegner der Monster wie die Helden, "M" = auf Seiten der Monster,
--- "N" = nimmt nur ihr Feld ein; dazu ihre Initiative für den Fokus und ob sie ein Gegenstand ist, der keine Zustände bekommt
function ALLY.side(o)
  local side, ini, thing = "N", nil, hasTag(o, "Token")
  local piece = FH.piece(o)
  if piece then
    local name = trim(o.getName())
    local list = LISTED[FH.notes().scenario or ""] or {}
    local _, card = FH.deckOf(name)
    ini, thing = tonumber(card and card.initiative) or list[name], piece.type == "objective"
    if thing then side, ini = list[name] and "P" or "N", ini or 99
    -- wer keine Trefferpunkte hat, lässt sich auch nicht angreifen; ohne blaues Plättchen gehört die Figur zu den Monstern
    elseif readState(o).health then side = FH.ally(o) and "P" or "M" end
  elseif not thing then
    -- Gloomhaven Enhanced: blaue Basis, oder die Figur handelt mit einer eigenen Initiative. Das tun dort nur Verbündete
    if not FH.on() and hasTag(o, "Has Initiative") then ini = tonumber(o.getDescription():match("^%s*(%d+)%s*:")) end
    side = (isAlly(o) or ini) and "P" or "N"
  end
  return state.sides[o.getGUID()] or side, ini, thing
end

local known, at = {}, -99
--- Namen der Szenariofiguren, die im Tracker wie Monster aussehen
function ALLY.names()
  if Time.time - at < 2 and Time.time >= at then return known end
  known, at = {}, Time.time
  for _, o in ipairs(getObjectsWithTag("Has Initiative")) do if o.memo then known[o.memo] = true end end
  for _, o in ipairs(FH.on() and getObjectsWithTag("Terrain") or {}) do if FH.piece(o) then known[trim(o.getName())] = true end end
  return known
end

local menus = {} -- Kennung -> Teil, das den Eintrag schon hat
local function toggle(o)
  if o == nil then return end
  local side = ALLY.side(o) == "P" and "N" or "P"
  state.sides[o.getGUID()] = side
  say(tx(side == "P" and "side_ally" or "side_none", { name = o.getName() ~= "" and o.getName() or "?" }), GOLD)
end
--- Regelmäßig nachsehen: Welche Marke oder Szenariofigur auf dem Plan hat den Eintrag im Kontextmenü noch nicht?
function ALLY.menus()
  if resting() then return end
  for _, tag in ipairs({ "Token", "Has Stats", "Figure", "Terrain" }) do
    for _, o in ipairs(getObjectsWithTag(tag)) do
      local guid = o.getGUID()
      if menus[guid] ~= o and not o.spawning and not isContainer(o) and o.getPosition().y > MIN_Y and (tag ~= "Terrain" or FH.piece(o)) then
        menus[guid] = o
        if not hasTag(o, "Enemy") and not hasTag(o, "Character") and not hasTag(o, "Summon") then
          pcall(function() o.addContextMenuItem(tx("side_menu"), function() try(toggle, o) end) end)
        end
      end
    end
  end
end

end
