extends RefCounted
## What each world map of the Wii U style is made of: DS world 1 to 8, see wiiu_map.gd. Lengths in DS pixels, z grows towards the viewer.
##
## layers   lowest first: DS ground higher than "above" becomes level land at height y, with cliffs down to "low"
##          top: [picture, DS pixels for one picture], wall: [picture, width, height], rim: what hangs over the edge
## ponds    wide holes in the DS land stay open, and the sea is seen in them
## path     picture of the paths ("_spm" beside it: its bright edge), closed: how much a path shows that is not open yet
## sea      what lies below: [kind, height, colour, second colour]
## things   [names, how many tries, room around it, size, from z, to z, sink]. They only stand where they hide no path, mark or house
## mirror   every second picture of the ground is turned round, dim: brightness of the things
## bright   the ground compared with its picture, measured against the running Wii U game, then towards the colours of the DS map. A layer can have its own.
##          rows: only so much of its picture from the top on
## plants   what stands where the DS has its large mushrooms or palms ("tree") and its bushes ("bush"): a name. way: like bright, for the paths

const SCALE := 0.36              # DS pixels for one unit of the Wii U map: marks and paths have the same size in both then

const WORLDS := [
	{"layers": [{"above": -8.0, "y": 0.0, "low": -46.0, "top": ["Grass_alb", 150.0], "wall": ["Gake_alb", 40.0, 46.0], "rim": "grass"},
			{"above": 18.0, "y": 26.0, "low": 0.0, "top": ["Grass_alb", 150.0], "wall": ["Gake_alb", 40.0, 46.0], "rim": "grass"}],
		"path": "RouteW1", "ponds": true, "closed": 0.25, "sea": [0, -26.0, Color("#1a30d0"), Color("#5a7cf6")], "bright": Color(1.75, 1.40, 0.86), "edge": Color("#d4ff9a"), "dark": Color("#3f7a2e"), "way": Color(1.08, 1.0, 0.95), "plants": {"tree": "mushroom", "bush": "bush"},
		"things": [[["big_tree"], 6, 74.0, 0.62, -250, -128, 0], [["rocks"], 14, 46.0, 0.9, -230, -92, 34], [["rocks_side"], 10, 46.0, 0.8, -230, 120, 58], [["tree"], 120, 33.0, 0.85, -262, -96, 0], [["tree"], 12, 32.0, 0.72, -60, 130, 0],
			[["pipe_red"], 3, 24.0, 0.8, -60, 110, 0], [["pipe_yellow"], 4, 18.0, 0.8, -60, 110, 0], [["pipe_green"], 4, 18.0, 0.8, -60, 110, 0], [["pipe_blue"], 4, 18.0, 0.8, -60, 110, 0],
			[["bush", "bush_b"], 60, 20.0, 0.8, 40, 130, 0], [["bush", "bush_b"], 60, 20.0, 0.85, -140, -60, 0], [["kusa"], 170, 26.0, 0.8, -240, 130, 0], [["flower_a", "flower_b", "flower_c", "flower_d", "flower_e", "flower_f"], 420, 11.0, 0.92, -140, 130, 0]],
		"sea_things": [[["mushroom"], 10, 60.0, 0.8, 60, 200, 0]]},
	{"layers": [{"above": -8.0, "y": 0.0, "low": -44.0, "top": ["Sand_alb", 230.0], "wall": ["SandWall_alb", 44.0, 40.0], "rim": "sand"},
			{"above": 18.0, "y": 25.0, "low": 0.0, "top": ["Sand_alb", 230.0], "wall": ["SandWall_alb", 44.0, 40.0], "rim": "sand"}],
		"mirror": true, "path": "RouteW2", "ponds": true, "closed": 0.45, "way": Color(1.12, 1.2, 1.05), "sea": [0, -22.0, Color("#0c5c9e"), Color("#58b4e4")], "bright": Color(0.93, 0.77, 0.66), "edge": Color("#b88a3c"), "dark": Color("#c87018"), "plants": {"tree": "palm"},
		"things": [[["mesa_big"], 6, 90.0, 0.8, -262, -130, 0], [["mesa"], 14, 56.0, 0.9, -262, -100, 0], [["moai"], 12, 46.0, 0.7, -230, 110, 0], [["mesa"], 40, 26.0, 0.8, -250, 130, 0], [["palm"], 40, 26.0, 0.9, -230, 130, 0], [["palm_small"], 110, 22.0, 0.9, -230, 130, 0],
			[["kohaku"], 160, 15.0, 0.85, -200, 130, 0]],
		"sea_things": [[["mesa"], 12, 80.0, 0.7, 60, 200, 0]]},
	{"layers": [{"above": -16.9, "y": -16.0, "low": -44.0, "top": ["Sand_alb", 230.0, "w1"], "wall": ["SandWall_alb", 44.0, 40.0, "w1"], "rim": "", "bright": Color(0.95, 0.96, 1.18), "rows": 0.34},
			{"above": -8.0, "y": 0.0, "low": -44.0, "top": ["Grass_alb", 130.0], "wall": ["KaiganWall_alb", 60.0, 46.0], "rim": "grass"}],
		"path": "RouteW3", "closed": 0.5, "sea": [0, -24.0, Color("#12788c"), Color("#5cd0c8")], "bright": Color(1.0, 1.0, 1.0), "edge": Color("#fffbe0"), "dark": Color("#2a7040"), "plants": {"tree": "palm"},
		"things": [[["palm"], 200, 22.0, 0.85, -262, 130, 0]],
		"sea_things": [[["arch"], 6, 120.0, 0.7, -262, -120, 36], [["rock", "rock_wide"], 40, 44.0, 0.8, -262, 210, 40], [["rock_low"], 40, 34.0, 0.9, -262, 210, 36], [["coral_red", "coral_blue"], 60, 26.0, 0.8, -250, 210, 28],
			[["coral_orange", "coral_pink", "coral_purple"], 70, 24.0, 0.8, -250, 210, 30], [["coral_corn"], 40, 22.0, 0.8, -250, 210, 30], [["moss"], 60, 26.0, 0.7, -250, 210, 34]]},
	{"layers": [{"above": -8.0, "y": 0.0, "low": -46.0, "top": ["Grass_alb", 150.0], "wall": ["GakeW5_alb", 44.0, 40.0], "rim": "grass"},
			{"above": 18.0, "y": 30.0, "low": 0.0, "top": ["Grass_alb", 150.0], "wall": ["GakeW5_alb", 44.0, 40.0], "rim": "grass"}],
		"path": "RouteW5a", "closed": 0.4, "sea": [2, -38.0, Color("#6c1688"), Color("#cc50dc")], "bright": Color(1.0, 0.95, 1.0), "edge": Color("#ffe060"), "dark": Color("#0c5a34"),
		"things": [[["tree"], 130, 52.0, 0.62, -262, -96, 0], [["mushroom"], 10, 44.0, 0.55, -200, 120, 0], [["mushroom_purple"], 10, 40.0, 0.5, -200, 120, 0], [["fern"], 110, 32.0, 0.42, -230, 130, 0], [["kusa"], 130, 28.0, 0.75, -230, 130, 0], [["flower"], 260, 13.0, 1.0, -140, 130, 0]],
		"sea_things": [[["tree"], 14, 80.0, 0.6, 70, 230, 10]]},
	{"layers": [{"above": -8.0, "y": 0.0, "low": -48.0, "top": ["SnowGround_alb", 100.0], "wall": ["SnowWall_alb", 44.0, 60.0], "rim": "snow"},
			{"above": 18.0, "y": 30.0, "low": 0.0, "top": ["SnowGround_alb", 100.0], "wall": ["SnowWall_alb", 44.0, 60.0], "rim": "snow"}],
		"path": "RouteW4a", "closed": 0.5, "sea": [3, -44.0, Color("#2f86c8"), Color("#a8e8ff")], "bright": Color(0.96, 1.02, 1.08), "edge": Color("#ffffff"), "dark": Color("#9cc0e4"),
		"things": [[["snow_tree"], 260, 25.0, 0.8, -262, -92, 0], [["snow_tree"], 60, 28.0, 0.7, -70, 130, 0], [["ice_wide"], 30, 46.0, 0.6, -140, 120, 0], [["ice"], 60, 26.0, 0.7, -140, 130, 0], [["snow_ball"], 110, 24.0, 0.7, -220, 130, 0]],
		"sea_things": []},
	{"layers": [{"above": -8.0, "y": 0.0, "low": -70.0, "top": ["Stone_Yellow_alb", 130.0], "wall": ["RockWall_alb", 110.0, 110.0], "rim": ""},
			{"above": 10.0, "y": 16.0, "low": 0.0, "top": ["Stone_Yellow_alb", 130.0], "wall": ["RockWall_alb", 110.0, 110.0], "rim": ""},
			{"above": 24.0, "y": 34.0, "low": 16.0, "top": ["GroundPink_alb", 80.0], "wall": ["RockWall_alb", 110.0, 110.0], "rim": ""}],
		"path": "RouteW6", "closed": 0.4, "sea": [4, -52.0, Color("#ffffff"), Color("#dfe8f4")], "bright": Color(0.82, 0.83, 0.86), "edge": Color("#d8d0b8"), "dark": Color("#7c7860"),
		"things": [[["spire_green"], 8, 80.0, 0.55, -262, -120, 60], [["spire_pink"], 8, 84.0, 0.5, -262, -120, 150], [["stone_green"], 8, 90.0, 0.4, -262, -110, 100], [["shrub"], 160, 24.0, 1.0, -200, 130, 0]],
		"sea_things": [[["spire_green"], 10, 90.0, 0.4, 80, 230, 60], [["stone_green"], 10, 90.0, 0.35, 80, 230, 60]]},
	{"layers": [{"above": -8.0, "y": 0.0, "low": -40.0, "top": ["Cloud_White_alb", 100.0], "wall": ["Cloud_White_alb", 60.0, 60.0], "rim": "puffs"}],
		"dim": 0.84, "path": "RouteRainbow", "closed": 0.35, "sea": [5, -44.0, Color("#a8d4f0"), Color("#eef8ff")], "bright": Color(1.14, 1.09, 1.10), "edge": Color("#ffffff"), "dark": Color("#a8c4e0"),
		"things": [[["egg_blue", "egg_green", "egg_pink", "egg_yellow"], 90, 48.0, 0.62, -262, 130, 6], [["mushroom"], 24, 40.0, 0.36, -230, 130, 40], [["puff"], 120, 34.0, 0.8, -240, 130, 6]],
		"sea_things": [[["egg_blue", "egg_green", "egg_pink", "egg_yellow"], 30, 70.0, 0.62, -262, 230, 40]]},
	{"layers": [{"above": -8.0, "y": 0.0, "low": -50.0, "top": ["RockGround_alb", 90.0], "wall": ["YouganWall_alb", 70.0, 60.0], "rim": ""},
			{"above": 18.0, "y": 28.0, "low": 0.0, "top": ["RockGround_alb", 90.0], "wall": ["RockGray_alb", 90.0, 70.0], "rim": ""}],
		"path": "RouteW8", "closed": 0.45, "sea": [0, -42.0, Color("#456470"), Color("#a2bec4")], "bright": Color(1.0, 1.32, 1.75), "edge": Color("#b9b2c6"), "dark": Color("#2a2432"),
		"things": [[["column"], 30, 50.0, 0.8, -262, -100, 0]],
		"sea_things": [[["column"], 60, 60.0, 0.7, -262, 230, 30]]}]
