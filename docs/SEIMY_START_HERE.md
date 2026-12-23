# Seimy: start here

Read this, then `docs/PLAN.md`. `docs/STATUS.md` always has the latest progress.

## What changed
A complete decompilation of the DS game exists, and we have permission to use it. The plan is to run the original game code inside Godot, so physics, enemies, bosses and all 8 worlds come from the real code.

## Please stop
- Adjusting Mario or enemy physics to match recordings.
- Adding enemies, platforms or bosses by hand for worlds 2 to 8.

The core is meant to replace that work. Everything you built for reading the ROM, drawing, sound, menus and saves stays.

## You do not have to do anything
Hero is taking all the open tasks, including the ones that were marked `seimy`. Pull whenever you want to see progress in `docs/STATUS.md`.

If you would like to help anyway, comment on an issue first so we never do the same thing twice. The best help later is playing the builds and saying what feels different from the DS.

## Set up
1. `git pull` on `avances-limpio`.
2. Use **Godot 4.8 stable**. Get the normal version for editing. The 32-bit version (`win32`) is needed once the core lands.
3. Open the project once so Godot rebuilds its cache.

## Working together
- Comment on an issue before starting it, so we never do the same thing twice.
- One branch per issue, small pull requests into `avances-limpio`.
- `core/` is mine, `scripts/port/` is yours. If you need something from the other side, open an issue.
- To pick up my work, use branch `core-source-port`. I push it after every step that works.

## Message for your agent
> Read `docs/STATUS.md` and `docs/PLAN.md`. Do not tune physics, do not add enemies by hand, and do not start any issue unless I ask you to. Tell me what changed since last time and how to try it.
