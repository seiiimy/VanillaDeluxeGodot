# Inventario de recursos para la migración

La extracción local contiene 1,957 archivos de la ROM suministrada, incluyendo cursos, mapas, fondos, enemigos, jugadores, modelos y scripts.

- Cursos detectados en `rom_extract_private/course`.
- Modelos de Mario y Luigi en `rom_extract_private/player`.
- Enemigos en `rom_extract_private/enemy`.
- Fondos en `rom_extract_private/BG_ncl`, `BG_ncg`, `BG_unt` y `BG_chk`.
- Mapas en `rom_extract_private/map`.

Los archivos `.bin`, `.ncl`, `.ncg` y `.nsc` son formatos internos de Nintendo DS. La siguiente fase debe convertirlos a TileMaps, SpriteFrames, colisiones y escenas Godot.
