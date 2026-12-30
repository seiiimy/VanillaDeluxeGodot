class_name PlayerLook
## The four players of the campaign: Mario, Luigi, Yellow Toad and Blue Toad, as in the later games. Players 1 and 2 can be the other way
## round. A look is 0 for one of the brothers, 1 for player 3 (Yellow Toad), 2 for player 4 (Blue Toad).
##
##   PlayerLook.of(3)                   look of player 4 (players count from 0)
##   PlayerLook.icon(0, 1)              name of the picture of his face, for MenuDraw.icon
##   PlayerLook.name_of("head", 0, 1)   the same for a family of pictures: "head0", "head1", then "head_toad1", "head_toad2"
##
## Who draws them: toad_figure.gd in the menus, core/coop/coop_toad.cpp in the DS picture, scripts/core/hd/wii/players.gd (TOAD in table.gd)
## when the player has the files of the Wii U game.

const COLOURS := [Color8(226, 44, 44), Color8(52, 176, 60), Color8(244, 178, 20), Color8(48, 120, 230)]      # of the players, as in the minigames
const FACES := ["im_marioIcon_01", "im_luijiIcon_01"]
const TOADS := ["im_toadIcon_01", "im_toadIcon_02"]


static func of(player: int) -> int: return clampi(player - 1, 0, 2)


## The figures by number, as the game counts them (coop_figure): 0 Mario, 1 Luigi, 2 Yellow Toad, 3 Blue Toad.
const NAMES := ["name.mario", "name.luigi", "name.yellow", "name.blue"]
static func figure_of(character: int, look: int) -> int: return look + 1 if look > 0 else character & 1
static func character_of(figure: int) -> int: return figure if figure < 2 else figure & 1
static func look_of(figure: int) -> int: return 0 if figure < 2 else figure - 1


## Who the player of this PC likes to be: the one he chose the last time he played alone. Online he asks for that one and gets him when he is free.
static func wish() -> int: return clampi(UiSettings.num("crew"), 0, 3)


## Whose bones and movements. first: the brother of player 1
static func figure(player: int, first := 0) -> int: return first ^ (player & 1)


static func icon(character: int, look := 0) -> String: return FACES[character] if look == 0 else TOADS[look - 1]


static func name_of(family: String, character: int, look := 0) -> String: return "%s%d" % [family, character] if look == 0 else "%s_toad%d" % [family, look]
