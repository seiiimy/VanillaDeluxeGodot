# PROGRESS

## Plan para las próximas sesiones (8 dic 2026)
Reglas de trabajo: modo ancho primero (DS después), tandas pequeñas, comprobar con números
(diferencias de píxeles, `regresion.sh` 14/14, `niveles.sh N`), capturas/vídeo solo al final de cada tanda.
Herramientas listas: `tools/emu/intro_track.py`, `port_tests/map_hud_shot.tscn` (NODE, WIDE, WII, WHO),
`map_mario.tscn`, `map_video.tscn`, `intro_shot.tscn` (RS = resolución).

1. **Cerrar el mapa del mundo 1** — HECHO (casas Toad por tipo, mapa pequeño que se abre, moneda llena aprox.)
   - Colores de las casas Toad (preguntar al usuario o medir con el arnés en una partida avanzada).
   - Mapa pequeño de abajo: quitar la máscara por tramos al abrir caminos.
   - Hueco de Moneda Estrella lleno (gráfico real en `UI_O_1P_course_select_u_ncg`).
   - Tablas junto a la casa Toad en modo ancho: confirmar con el usuario si se ocultan.
2. **Marcador del mapa con diseños del Wii en modo ancho** (1-2 tandas)
   - `Layout/corseSelectMenu`, `corseSelectUIGuide`, `worldCollectionCoin` (U8 + TPL ya soportados).
3. **Guardar el poder de Mario entre niveles** — HECHO (carry_power, guardado en el archivo).
4. **Efectos de la intro** (2-3 tandas, la más cara)
   - Ampliar el arnés para volcar los polígonos 3D de las partículas por fotograma y reproducirlos
     con las texturas del archivo SPA de la ROM (rayo, nube, humo, pájaros, polvo).
5. **Mundos 2-8** — en curso: 15 enemigos generic_enemy (8 dic). Lo que queda son sobre todo
   mecánicas con clase propia: interruptores ?/!, ascensores giratorios, eventos, efectos de primer plano,
   lanzadores (Bill Blaster, Spike Bass), Boo, Whomp, Skeeter, Blockhopper.
   (la mayor parte del trabajo; por amplitud, cola `generated/priorities.csv`)
   - Plantillas `generic_spawner`, `generic_hazard`, `generic_shooter` primero; luego actores por
     frecuencia (`python3 tools/mundo.py N`). Al acabar cada mundo: `niveles.sh N` + regresión + commit.
   - Mapa de cada mundo: reutilizar world_map.gd con wN.nsbmd/wN_move.nsbca y su tabla de casillas
     (RAM 0x20E79C4), cámara y marcadores ya generales.
6. **Mario vs. Luigi y minijuegos** y borrar la rama vieja de GitHub.

Para ahorrar: no repetir mediciones ya guardadas en GUIA_RAPIDA.md; una captura de control por tanda.

## Estado actual (2026-12-01)
- 1-1 verificado contra melonDS (5 partidas: posiciones, puntuación, cámara, sonido, fondos, final).
- Cargador universal: las 190 zonas de la ROM se importan con el mismo código (190/190, ~110 ms/zona).
- Selector de niveles (F1) y modo desarrollador (F3: FPS, tiempos, nodos, memoria, actores sin hacer;
  F2 reinicia; F4 colisiones).
- Inventario automático `tools/inventory.py` (0,4 s, incremental por hash): zonas, actores con su clase
  original (tabla del overlay 0), variantes, estado por zona y cola de prioridades.
- Registro de actores por datos (`data/actor_registry.json`).
- Herramientas del original (melonDS, solo desarrollo): `tools/emu/orig_shots.py` (captura de cualquier
  zona/actor) y `tools/emu/visible_test.py` (visible/invisible automático).

- Clasificación automática en el original: 217 actores medidos (122 visibles al cargar, 95 invisibles);
  recortes de cada actor en `generated/actor_crops/`, archivos que carga cada uno en
  `generated/actor_files.json` (en curso, incremental). 11 actores identificados por nombre.
- Benchmark CPU sin gráficos (10 zonas, 600 fotogramas): < 1 ms por fotograma de media, p99 < 1,5 ms,
  memoria 50–70 MB, carga 150–380 ms (`benchmarks/2026-12-01_cpu_headless.csv`). GPU sin medir (no hay
  GPU aquí): falta medirlo en el i3 / UHD 630.
- Zonas: 2 verificadas, 45 jugables (todos sus actores bloqueantes hechos), 143 importadas.
  Niveles con todas sus zonas jugables: 1-3 (A03), 1-4 (A04), 2-3 (B03) — sin partida completa automatizada aún.
- Actores nuevos (medidos en melonDS, estado "jugable"): Koopa Paratroopa (150, los 3 modos),
  anillo rojo (34) y monedas rojas (106), muelle de salto (95, coincide fotograma a fotograma).
  276 (controlador de cámara) y 310 (niebla) quedan como no bloqueantes, pendientes de efecto.

## Verificado
- 1-1 completo (A01_1) y su sala (A01_3).

## Bloqueos
- Sin red en este entorno: no se puede exportar el .exe (faltan plantillas de exportación de 4.7.2)
  ni descargar herramientas (AssetRipper/ILSpy). Exportar en el PC: Proyecto → Exportar → Windows.
- Nombres de actores: no hay base de datos de nombres offline; se identifican con capturas del original.
- Marcador del mundo en la pantalla inferior: siempre "W1-1".

## Próxima tarea
- Siguiente lote: cañón de mundo (128, desbloquea 5 niveles; secuencia medida: Mario baja 0,5 px/f 32 px,
  el cañón sube 38 px, apunta ~186 f, dispara a (2, −2,828) px/f, fundido en ~586 y salida en ~657),
  enredadera (315) y plataformas de nube (323) para la sala de 1-1, Wiggler (90), 301.
- Antes: implementar por lotes los actores de la cola `generated/priorities.csv`: Koopa Paratroopa (150), Lakitu (95),
  anillo y monedas rojas (34/106), Bob-omb (28), Pokey (136), plataformas (68, 323).

## Comandos
- Inventario: `python3 tools/inventory.py ROM.nds`
- Importar todas las zonas (Godot): `OUT=/tmp/i.csv FIXTURE=ROM godot --headless --path . res://port_tests/import_all.tscn`
- Benchmark: `ZONES=A01_1,A02_1 FRAMES=600 OUT=b.csv FIXTURE=ROM godot --headless --path . res://port_tests/bench.tscn`
- Captura de una zona: `LEVEL=A02_1 DEV=1 SCENE=res://scenes/port/world_1_1.tscn FRAMES=90 OUT=x.png FIXTURE=ROM godot --path . res://port_tests/shot_scene.tscn`
- Pruebas 1-1 contra melonDS: `bash /home/claude/test/verify_all.sh`
- Original (melonDS, desarrollo): `tools/emu/orig_shots.py`, `tools/emu/visible_test.py`, `tools/emu/actor_files.py`,
  `tools/emu/actor_trace.py` (trayectoria de un actor), `tools/emu/oam_anim.py` (piezas 2D por fotograma)
- Ver un actor en el port: `MARIO=x,y [MARIO_DX=2] [MARIO_HOLD=n] [JUMP_AT=f] [ACTORS=1] LEVEL=A03_1 ... shot_scene.tscn`
