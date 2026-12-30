# Extra Power-Ups

On Select a File, choose **Extra Power-Ups** to play the original courses with the three existing extra items. This is the same save family previously labeled Deluxe. Its three slots still live in saves/deluxe. **Deluxe** in the graphics menu changes only the presentation. F8 leaves your save and power-ups alone.

| Power-up | What it does |
|---|---|
| Fire Flower | As in the original |
| Ice Flower | Run throws ice balls. What they hit is frozen for seven seconds. Touch it and it breaks. Bosses take an ice ball like a fire ball |
| Propeller Mushroom | Press jump again in the air to fly up. Hold jump to float down, press down to drill |
| Super Acorn | Hold jump to glide. Press run in the air for one push up, after it hold jump to fall slowly. Push against a wall to hold on to it, from there you can jump and push again |

**Spin:** R on the ground is a spin jump, as high as a jump but longer in the air. R in the air is one quick turn that holds you up for a moment, again after half a second. The camera does not move with R in this mode, L still does. Not with the Mega Mushroom, under water, or while you carry something.

**1-Up:** Mario and Luigi shout for joy, with the voice the game itself has for the goal.

Blocks that hold a Fire Flower in the original hold one of the four. Which one depends only on where the block is, so a level is the same every time. The reserve box keeps the kind.

You see which one it is before you take it: in the level, in the box and on the world map, in every style. The page Select a File says what the two modes are, and the first Deluxe file starts with a short note (once, `deluxe_told` in the settings).

## How it is made
`core/deluxe/deluxe_powers.cpp`. A new power is worn like the fire suit (power 2), so hits, doors, saves and the reserve box work as in the original. The hooks in `core/game` are marked `PORT: Deluxe mode` and do nothing in Vanilla. After loading a file, a new suit is a fire suit again, because the original's save has no place for it.

## The pictures of the items
`core/deluxe/deluxe_pictures.cpp`. In the DS picture the Ice Flower is the game's own Fire Flower in ice colours and the Propeller Mushroom its Super Mushroom in orange with a propeller on top: made from the player's ROM while the game runs. The propeller (it turns) and the Super Acorn are drawn in that file. Nothing is shipped from the ROM or from Wii U files.

The sprite memory of the DS is full in some levels, so these pictures are not in it. A sprite with the mosaic bit, which the game never uses, takes its tiles and colours from there (`gfx2d_own_tiles` in `core/hw/gfx2d.h`). In Vanilla there are none, and every dot is the original one. All ways to show a sprite (both DS screens, the wide picture, the lists for the 3D styles) read the same tiles. The display gets the three large ones with `LINK_ASK_ITEM_PIXELS`.

| Where | Without files | With Wii U files |
|---|---|---|
| DS picture, box on the lower screen, map | `deluxe_pictures.cpp` | the same |
| Deluxe and Wii U graphics | own shapes in `scripts/core/hd/wii/small_things.gd` | the models of the game |
| Display of the PC version | `scripts/port/menu/menu_icons.gd` | the pictures of the game (the acorn after the files are read again) |

What a player wears: in the DS picture cap and shirt are light blue, orange or brown in place of the white of the fire suit (`suit_cloth` in `core/hw/gfx3d_raster.inl`, bits 2 and 3 of `hw_paint`). Trousers, face and gloves stay, so everybody is still told apart, also players 3 and 4 in their own colours.

## Movements and sounds of the original
The core tells the display what a player in a suit does (`ExtraMove` in `core/deluxe/deluxe.h`, list `deluxe`). With the player's own Wii U files the display shows the original animation for it (`scripts/core/hd/wii/carry_pose.gd`, `suit_moves`) and plays the original sound (`scripts/core/suit_voice.gd`). The sounds are made once on the player's PC from `content/CAFE/sound/cafe_redpro_sound.bfsar` (`scripts/core/hd/wii/suit_sounds.gd`). Without the files the nearest DS sounds stay. Speeds and heights of the Super Acorn were measured in the original, see the numbers in `deluxe_powers.cpp`.

Test: `core/build/coop_test.exe ROM --mode campaign --deluxe N ...` (N = 1 ice, 2 propeller, 3 acorn), also with `--rollback`. `--flowers` goes through picking up, swapping, storing and losing them.
