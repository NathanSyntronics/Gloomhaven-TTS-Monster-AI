-- Spezialaktionen der Bosse, so wie Statuskarte und Szenario sie zusammen vorschreiben. Diese Liste ist von Hand geschrieben und ersetzt, was die
-- beiden erzeugten Kartensätze dafür enthalten. S = Aktion aus special.lua, N = Wert wird ausgerechnet
for name, list in pairs({
  ["Bandit Commander"] = { { S("door", { order = "abcd" }) }, { X("Beschwören: Living Bones (je nach Spielerzahl: n/e/e)") } },
  ["Merciless Overseer"] = { { S("encore", { kind = "Vermling Scout" }) }, { X("Beschwören: Vermling Scout (je nach Spielerzahl: nn/ne/ee)") } },
  ["Prime Demon"] = { { S("altar", { ranks = "n/e/e" }), M(2), A(-1) }, { S("altar", { ranks = "n/n/e" }), M(2), A(-1) } },
  ["Elder Drake"] = { { A(0, { area = "sxtt_xtt_ett_et" }) }, { S("perch", { order = "abc" }) } },
  ["Winged Horror"] = { { A(-1, { all = 1 }), A(0, { r = 3 }), S("hatch") }, { M(-1), A(0), S("eggs") } },
  ["The Gloom"] = { { M(9), A(9) }, { S("jump", { order = "abc" }), A(1, { r = 5, cond = { "Poison", "Wound", "Stun" } }) } },
  ["The Betrayer"] = { { X("Beschwören: Giant Viper (je nach Spielerzahl: e/ne/ee)"), S("flee", { n = 4 }) }, { S("gather"), S("mind") } },
  ["Human Commander"] = { { M(0), A(0), X("Beschwören: City Guard (je nach Spielerzahl: n/e/e)") },
    { X("Beschwören: City Archer (je nach Spielerzahl: n/n/e)"), M(-1), N(X("Schild # (alle angrenzenden Verbündeten)"), function(l) return 1 + (l + 1) / 4 end) } },
  ["Valrath Commander"] = { { X("Beschwören: Valrath Tracker (je nach Spielerzahl: n/e/e)"), M(-1), N(H(0, { who = "alle angrenzenden Verbündeten" }), function(l) return math.ceil(0.35 * l + 1.65) end) },
    { M(0), A(0), X("Beschwören: Valrath Savage (je nach Spielerzahl: n/n/e)") } },
}) do D.boss[name] = list end

-- Frosthaven. Was Karten und Gegenstände der Helden betrifft, sagt der Würfel nur an
local spikes = { kind = "hazardous-terrain", name = "Ice Spikes", hurt = true, use = { { el = "fire" } } }
local slick = { kind = "icy-terrain", name = "Ice Corridor" }
for name, list in pairs({
  ["Algox Stormcaller"] = { { A(-1, { r = 5, push = 2, t = "C" }), X("Beschwören: Wind Demon (je nach Spielerzahl: n/n/e)") }, { S("spikes"), X("Beschwören: Frost Demon (je nach Spielerzahl: n/e/e)") } },
  ["Elder Ooze"] = { { M(1), A(-1, { note = "Das Ziel verliert einen Gegenstand" }), X("Jeder angrenzende Held bekommt 1 Schleim") }, { F("far"), A(1, { r = 8 }), X("Stoßen 2 (alle angrenzenden Gegner)") } },
  ["Fish King Scenario 77"] = { { M(0), A(-1, { all = 1, push = 2 }), X("Beschwören: Piranha Pig (je nach Spielerzahl: n/e/e)") }, { M(0), F("far"), A(0, { r = 5, pull = 4, cond = { "Poison" } }), S("pig") } },
  ["Fracture of the Deep"] = {
    { X("Stoßen 1 (alle angrenzenden Gegner)"), S("mix", { el = "ice", s = "Beschwören: Lurker Clawcrusher (je nach Spielerzahl: n/e/e)" }), S("mix", { el = "dark", s = "Beschwören: Lurker Mindsnipper (je nach Spielerzahl: n/n/e)" }) },
    { M(0, { use = { { el = "air", jump = true } } }), A(0, { use = { { el = "fire", atk = "C" } } }), S("mix", { el = "light", s = "Beschwören: Lurker Wavethrower (je nach Spielerzahl: n/n/e)" }) } },
  ["Frozen Fist"] = { { M(0), A(1, { cond = { "Stun" } }), X("Erzeugt Eis") }, { N(X("Schild #"), function(l) return math.ceil(l / 3 + 1) end), M(1), A(0, { t = 3 }) } },
  ["Harbinger of Shadow"] = { { S("only", { n = 1 }), M(0), A(-1), X("Beschwören: Black Imp (normal)") }, { S("only", { n = 2 }), M(0), A(1, { cond = { "Curse" } }) } },
  -- zwei Begleiter der Helden, die nicht laufen können und sich abwechseln
  ["Human Captive"] = { { S("letter", { who = "ab" }), A(0) }, { S("letter", { who = "b" }), H(2, { who = "alle Verbündeten in Reichweite 2" }) } },
  ["Hungry Maw"] = { { M(1), A(1, { t = 2 }), X("Stoßen 2 (alle angrenzenden Gegner)"), X("Erzeugt Eis") },
    { X("Schild 1"), M(0, { use = { { el = "fire", mv = 2 } } }), X("Verbraucht Feuer: Erleidet selbst 1 Schaden"), A(0), X("Verbraucht Eis: Stoßen 2 + Brittle (alle angrenzenden Gegner)") } },
  ["Lord of Chaos"] = { { S("sparks", { name = "Chaos Spark", at = { "b", "b", "ab" } }), A(-2, { r = 5, cond = { "Immobilize" }, t = "C" }) }, { S("sparks", { name = "Chaos Spark", at = { "a", "ab", "ab" } }), S("drift") } },
  ["Orphan"] = { { S("orb") }, { M(0, { jump = true }), A(0, { r = 6, cond = { "Brittle" } }) } },
  ["Prince of Frost"] = {
    { X("Ein Held holt eine verlorene Karte zurück"), N(H(0, { r = 5, t = "C" }), function(l) return math.ceil(l / 2 + 2) end), X("Beschwören: Snow Imp (je nach Spielerzahl: n/e/e)") },
    { X("Ein Held verliert eine Karte aus der Hand oder zwei aus der Ablage"), N(X("Stoßen 2 + Brittle (# Gegner in Reichweite 1)"), function(_, c) return c - 1 end), X("Beschwören: Snow Imp (je nach Spielerzahl: n/n/e)") } },
  ["Program Director"] = { { F("gap"), T(), A(0, { t = 2 }), S("plates") }, { F("next"), T(), A(-2, { all = 1 }) } },
  ["Render"] = { { S("warp"), A(2, { r = 5, push = 2 }) }, { S("crush"), N(X("Ziehen 2 (# Gegner in Reichweite 5)"), function(_, c) return c end), A(-1, { all = 1 }), N(X("Heilung # (selbst)"), function(_, c) return c end) } },
  ["Seeker of the Abyss"] = { { M(0), A(-2), X("Jedes Ziel verliert eine Karte aus der Hand oder der Ablage") },
    { X("Falle (Immobilize) in ein angrenzendes freies Hex legen, möglichst nah an einem Gegner"), X("Alle Verbündeten: +1 Angriff auf alle Angriffe diese Runde") } },
  ["The Collector"] = {
    { M(0), A(1, { use = { { el = "fire", cond = { "Wound" } }, { el = "ice", cond = { "Disarm" } }, { el = "air", t = 2 } } }), X("Verbraucht Dunkelheit: Curse (alle angrenzenden Gegner)"), X("Erzeugt Feuer"), X("Erzeugt Luft"), X("Erzeugt Erde"), X("Erzeugt Licht") },
    { M(1), A(0, { use = { { el = "fire", cond = { "Wound" } }, { el = "air", t = 2 } } }), N(X("Verbraucht Erde: Heilung # (selbst)"), function(_, c) return c end), N(X("Verbraucht Licht: Schild #"), function(l) return math.ceil((1 + l) / 6) end),
      X("Erzeugt Feuer"), X("Erzeugt Eis"), X("Erzeugt Luft"), X("Erzeugt Dunkelheit") } },
  ["Tormentor"] = {
    { M(0), N(A(0, { r = 4, use = { { el = "earth", cond = { "Immobilize" } } } }), function(_, c) return c - 4 end), S("tiles", spikes), X("Erzeugt Licht") },
    { M(-1), N(A(0, { cond = { "Curse" }, use = { { el = "air", t = 2 } } }), function(_, c) return c - 5 end), S("tiles", slick), X("Stoßen 1 (alle angrenzenden Gegner) [mit Eis: Stoßen 3]"), X("Erzeugt Dunkelheit") } },
  ["Vestige of the Imprisoned God"] = { { A(0, { area = "ett_ttt_ett" }) }, { S("ground"), X("Schild 3"), X("Stoßen 2 (alle Gegner in Reichweite 3)") } },
}) do D.fh.boss[name] = list end
-- Wer sich nicht stoßen und ziehen lässt
D.fh.firm = { ["Human Captive"] = true }
