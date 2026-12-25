-- Spielbare Hexfelder jedes Kartenteils, relativ zum Mittelpunkt des Objekts: {Reihe, von, bis[, von, bis]}
-- "f" = Hexfelder mit flacher Oberseite, "p" = mit Spitze oben (bei Drehung 0)
D.shapes = {
  A = {"f", {-1,-2,1}, {0,-2,2}},
  B = {"f", {-1,-2,1}, {0,-1,1}, {1,-2,1}, {2,-1,1}},
  C = {"f", {-1,-1,0}, {0,-1,1}, {1,-2,1}, {2,-1,1}},
  D = {"p", {-2,-1,1}, {-1,-2,1}, {0,-2,2}, {1,-2,1}, {2,-1,1}},
  E = {"p", {-1,-2,1}, {0,-2,2}, {1,-2,1}, {2,-2,2}, {3,-2,1}},
  F = {"p", {-4,-1,1}, {-3,-1,0}, {-2,-1,1}, {-1,-1,0}, {0,-1,1}, {1,-1,0}, {2,-1,1}, {3,-1,0}, {4,-1,1}},
  G = {"f", {-1,-4,3}, {0,-3,3}, {1,-4,3}},
  H = {"f", {-2,-2,3}, {-1,-3,3}, {0,0,1}, {1,-1,1}, {2,0,1}, {3,-1,1}, {4,0,1}},
  I = {"f", {-2,-3,2}, {-1,-3,1}, {0,-3,2}, {1,-3,1}, {2,-3,2}},
  J = {"f", {-3,-1,3}, {-2,-2,3}, {-1,-3,3}, {0,-3,-1}, {1,-4,-2}, {2,-4,-2}, {3,-3,-3}},
  K = {"p", {-3,-2,1}, {-2,-2,2}, {-1,-3,2}, {0,-3,-1,1,3}, {1,-4,-2,1,3}, {2,-3,-2,2,3}},
  L = {"f", {-3,-2,2}, {-2,-1,2}, {-1,-2,2}, {0,-1,2}, {1,-2,2}, {2,-1,2}, {3,-2,2}},
  M = {"f", {-3,-2,1}, {-2,-2,2}, {-1,-3,2}, {0,-2,2}, {1,-3,2}, {2,-2,2}, {3,-2,1}},
  N = {"f", {-3,-4,3}, {-2,-3,3}, {-1,-4,3}, {0,-3,3}, {1,-4,3}, {2,-3,3}, {3,-4,3}},
}
-- Geländeteile des Mods: Name -> { Art, Zahl der Hexfelder }. Das zweite Feld liegt in lokaler +Z-Richtung, das dritte 60° daneben.
-- Art: obst = Hindernis, trap = Falle, hazard = gefährlich, diff = schwierig, conn = Korridor, door = Tür, wall = Wand, none = ohne Einfluss
D.terrain = {}
do
  local function add(kind, size, ...) for _, n in ipairs({ ... }) do D.terrain[n] = { kind, size } end end
  add("obst", 1, "Altar", "Altar Horizontal", "Altar Vertical", "Barrel", "Boulder", "Boulder 1", "Bush", "Bush 1", "Cabinet", "Crate A", "Crate B", "Crystal",
    "Fountain", "Nest", "Rock Column", "Rock Wall", "Stalagmites", "Stone Pillar", "Stump", "Totem")
  add("obst", 2, "Bookcase", "Boulder 2", "Dark Pit", "Large Rock Wall", "Rock Wall 2", "Obsidian Glass", "Sarcophagus", "Sarcophagus1", "Sarcophagus A",
    "Sarcophagus B", "Shelf", "Table", "Wall Section")
  add("obst", 3, "Boulder 3", "Huge Rock Wall", "Rock Wall 3", "Tree")
  add("trap", 1, "Bear Trap", "Spike Trap", "Poison Gas")
  add("hazard", 1, "Hot Coals 1", "Thorns")
  add("hazard", 2, "Hot Coals 2")
  add("hazard", 3, "Hot Coals 3")
  add("diff", 1, "Rubble", "Stairs Horizontal", "Stairs Vertical", "Water 1")
  add("diff", 2, "Log", "Water 2")
  add("diff", 3, "Water 3")
  add("conn", 1, "Stone Corridor 1", "Man Stone Corridor 1", "Earth Corridor 1", "Wooden Corridor 1")
  add("conn", 2, "Stone Corridor 2", "Man Stone Corridor 2", "Earth Corridor 2", "Wooden Corridor 2")
  add("door", 1, "Stone Door Horizontal", "Stone Door Vertical", "Wooden Door Horizontal", "Wooden Door Vertical", "Dark Fog", "Light Fog", "LIght Fog", "Dark Corridor")
  add("wall", 1, "Iron Wall")
  add("none", 1, "Pressure Plate", "Start Area", "Treasure Chest Horizontal", "Treasure Chest Vertical", "Mirror")
end
-- Beschwörungen: Name -> Klasse (sie handeln direkt vor ihr)
D.summonOf = {}
for class, list in pairs({
  ["Beast Tyrant"] = { "Green Adder", "Monolith", "Red Falcon", "Spirit Banner", "Swamp Alligator", "Tattered Wolf", "Wind Totem" },
  ["Bladeswarm"] = { "Angry Wasps", "Bloat Maggot", "Creeping Beetles", "Lightning Moths", "Rage Hornets", "Rust Vermin", "Soul Leeches", "Steel Scarabs" },
  ["Diviner"] = { "Ghost Falcon", "Twilight Archon" },
  ["Doomstalker"] = { "Battle Boar", "Giant Toad", "Spitting Cobra", "Vicious Jackal", "War Hawk" },
  ["Elementalist"] = { "Doppelganger", "Mana Sphere" },
  ["Mindthief"] = { "Monstrous Rat", "Rat King", "Rat Swarm" },
  ["Spellweaver"] = { "Burning Avatar", "Mystic Ally" },
  ["Summoner"] = { "Bat Swarm", "Black Unicorn", "Healing Sprite", "Iron Beast", "Lava Golem", "Living Bomb", "Nail Sphere", "Rock Colossus", "Shadow Wolf", "Slime Spirit", "Thorn Shooter", "Void Eater" },
  ["Tinkerer"] = { "Battle Bot", "Decoy", "Kill Bot" },
}) do for _, n in ipairs(list) do D.summonOf[n] = class end end
