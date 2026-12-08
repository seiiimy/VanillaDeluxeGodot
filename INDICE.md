# Índice del código (generado: python3 tools/indice.py)

## scripts/port/actors/actor_registry.gd  `PortActors`  (346 líneas)
Registro universal de actores por número de sprite original (data/actor_registry.json).
- 11 `registry` 
- 26 `entry` 
- 31 `is_implemented` 
- 36 `spawn` Crea el actor del sprite `s` ({type, cell, data}) dentro de `world`. Devuelve true si lo c
- 132 `_red` Anillo rojo y monedas rojas: se emparejan por el byte 0 (grupo), en cualquier orden.
- 157 `nybble` Nybble `i` (0-11) de los datos del sprite tal y como los numera la Sprite DB de NSMBHD (y
- 166 `_hidden_respawn` Bloque oculto reaparecible (sprite 45): invisible hasta golpearlo desde abajo; entonces qu
- 177 `_model_decor` Decorado con modelo 3D del ROM (alga 96 `obj_wakame`, cartel con flecha 93 `yajirusi_l/r`)
- 196 `_platform` Plataformas y objetos (sprites 33, 66, 68, 75, 76, 88, 117, 128, 142, 162, 174, 189, 228, 
- 293 `_enemy` Enemigos y jefes del agente ENEMIGOS (scripts/port/actors/: enemy_base.gd y siguientes).

## scripts/port/actors/bounce_bubble.gd  `PortBounceBubble`  (50 líneas)
Burbuja rebotadora bajo el agua (sprite 268): Mario rebota al tocarla. Modelo original
- 16 `setup` 
- 24 `_ready` 
- 35 `_physics_process` 

## scripts/port/actors/bowser.gd  `PortBowser`  (363 líneas)
Bowser, jefe del castillo del mundo 1 (sprite 58), con el controlador del jefe del castillo
- 32 `_setup` 
- 51 `current_hit_box` 
- 55 `_face_mario` 
- 65 `_step` 
- 146 `fall` El puente se ha roto bajo sus pies: cae.
- 160 `_spit` 
- 171 `_star_kill` Estrella o Mega Mario: Bowser no se inmuta (APROXIMADO) y tampoco hace daño.
- 175 `debug_state` 
- 180 `class Fire` 
- 215 `class Controller` 
- 221 `class BridgeSwitch` 

## scripts/port/actors/bowser_jr.gd  `PortBowserJr`  (210 líneas)
Bowser Jr., jefe de la torre (sprite 220). Modelo `enemy/koopa_jr.nsbmd` con las animaciones de
- 35 `setup` 
- 40 `_setup` 
- 57 `_jumps` 
- 61 `_speed` 
- 65 `current_hit_box` 
- 73 `_face_mario` 
- 83 `_step` 
- 160 `_run` 
- 169 `_stomped` 
- 186 `_pound` 
- 192 `_star_kill` Estrella o Mega Mario: cuenta como un golpe (APROXIMADO).
- 198 `_beaten` 
- 208 `debug_state` 

## scripts/port/actors/bubble_current.gd  `PortBubbleCurrent`  (81 líneas)
Corriente de burbujas bajo el agua (sprite 48 hacia arriba, 49 hacia abajo): una columna que
- 15 `setup` 
- 35 `texture` 
- 43 `btx_from_bmd` Textura `name` de la sección TEX0 de un NSBMD.
- 57 `_physics_process` 
- 75 `_draw` 

## scripts/port/actors/cam_zones.gd  `PortCamZones`  (125 líneas)
Controladores de cámara del nivel (sprites invisibles). Los sprites se apuntan aquí al crearse y,
- 17 `of` 
- 27 `_physics_process` 
- 38 `_install` 
- 78 `_n` Autoscroll: el sprite elige camino (nybbles 10-11), nodo inicial (4-5) y si vale al empeza
- 82 `_setup_scroll` 
- 99 `_step_scroll` 

## scripts/port/actors/checkpoint_v.gd  `PortCheckpointV`  (17 líneas)
Punto intermedio vertical (sprite 131, torres que se suben): invisible, como el horizontal del DS.
- 10 `_physics_process` 

## scripts/port/actors/cheep_cheep.gd  `PortCheepCheep`  (65 líneas)
Cheep Cheep (sprite 31). Modelo `enemy/pukupuku.nsbmd`, animación `swim` (pukupuku.nsbca).
- 18 `setup` 
- 23 `_setup` 
- 32 `_on_activate` 
- 37 `_step` 
- 63 `debug_state` 

## scripts/port/actors/dry_bones.gd  `PortDryBones`  (162 líneas)
Dry Bones (sprite 53) y Super Dry Bones (sprite 193, el grande).
- 27 `_setup` 
- 45 `_on_activate` 
- 50 `current_hit_box` 
- 56 `_step` 
- 104 `_ground_ahead_db` 
- 110 `_shell_hits` Un caparazón pateado (PortWalker) lo derriba.
- 121 `_collapse` 
- 130 `_stomped` 
- 143 `_pound` 
- 155 `_on_defeat` 
- 160 `debug_state` 

## scripts/port/actors/enemy_base.gd  `PortEnemy`  (289 líneas)
Base de los enemigos y jefes añadidos por número de sprite (Planta Piraña de tubería, Cheep Cheep,
- 31 `_ready` 
- 43 `_setup` Cada subclase crea aquí sus gráficos.
- 48 `_step` Lógica de un fotograma (solo si está activo y vivo).
- 52 `world` 
- 56 `mario` 
- 62 `cam_left` 
- 67 `on_screen` 
- 72 `_refresh_mode` 
- 77 `_vulnerable` Las subclases dicen si ahora se le puede dar con proyectiles (p. ej. la Piraña fuera del t
- 81 `_physics_process` 
- 105 `_on_activate` 
- 110 `touch_test` Choque con Mario (lo llama PortMario cada fotograma tras moverse).
- 131 `current_hit_box` 
- 135 `_mario_touch` 
- 151 `_is_stomp` Estrella o Mega Mario: +200 y fuera (como PortWalker). Devuelve false si no le afecta.
- 156 `_star_kill` 
- 164 `_pound` 
- 169 `_stomped` 
- 175 `_hurt_mario` 
- 180 `knock_out` Lo llaman los proyectiles de Mario, el caparazón, el coletazo y el golpe desde un bloque.
- 187 `defeat` Derribado: sale despedido girando y cae fuera de la pantalla (como PortWalker.knock_out).
- 200 `_on_defeat` 
- 204 `_dead_step` 
- 215 `add_model` Modelo 3D del ROM como sprite (escala 1:1 salvo `scale_k`). Devuelve null si no carga.
- 237 `grow_view` Agranda el encuadre del modelo `px` píxeles hacia arriba (para piezas unidas que sobresale
- 244 `attach_model` Une otro modelo del ROM al hueso `bone` del modelo de la vista (antes de añadirla al árbol
- 257 `ground_below` Fondo de la casilla bajo un punto (rayo contra el terreno), o INF si no hay.
- 266 `finish_boss_level` Fin de un combate de jefe: fanfarria de jefe vencido (BGM_BOSS_CLEAR del ROM), Mario deja 
- 287 `debug_state` 

## scripts/port/actors/fg_effect.gd  `PortFgEffect`  (73 líneas)
Efectos de primer plano: 316/317 "Water FG effect" (reflejos del agua, `evf_sea1_a/b`) y
- 22 `setup` 
- 36 `_ready` 
- 44 `_process` 
- 48 `_draw` 

## scripts/port/actors/flying_block.gd  `PortFlyingBlock`  (65 líneas)
Sprite 117 «Map Flying ? Block» (en el nivel, bloque ? con alas): modelo del ROM
- 21 `_ready` 
- 42 `_physics_process` 
- 61 `_give` 

## scripts/port/actors/generic_enemy.gd  `PortGenericEnemy`  (150 líneas)
Enemigo configurable solo con datos (kind "generic_enemy" en data/actor_registry.json).
- 36 `configure` 
- 41 `_setup` 
- 55 `_face` 
- 60 `_on_activate` 
- 64 `_turn` 
- 69 `_wall_ahead` 
- 75 `_gravity_step` 
- 86 `_step` 
- 137 `_stomped` 
- 143 `_on_defeat` 
- 148 `debug_state` 

## scripts/port/actors/jump_spring.gd  `PortJumpSpring`  (76 líneas)
Muelle de salto (sprite 95). Medido en A03_1 (tools/emu):
- 19 `_ready` 
- 36 `_top` 
- 40 `_depth` 
- 47 `_physics_process` 
- 72 `_sync` 

## scripts/port/actors/lift.gd  `PortLift`  (224 líneas)
Plataformas que se mueven por un camino fijo (gráficos del ROM, formato de nsmbhd.net/spritedb):
- 28 `_ready` 
- 79 `_generic` Plataforma configurable solo con datos (kind "generic_platform" en actor_registry.json):
- 124 `_build_lift` 
- 141 `_build_wall` 
- 192 `_physics_process` 
- 211 `_spike_hits` 

## scripts/port/actors/liquid.gd  `PortLiquid`  (98 líneas)
Agua (sprite 231) y lava (sprite 234). La superficie está en la Y del sprite y el líquido llena hacia
- 18 `setup` 
- 33 `_frames` 
- 49 `_body_tex` 
- 65 `_physics_process` 
- 77 `_draw` 

## scripts/port/actors/mushroom_lift.gd  `PortMushroomLift`  (169 líneas)
Plataformas champiñón (gráficos `enemy/I_kinoko_ashiba*` y tallos `enemy/I_kinoko_kuki*` del ROM).
- 31 `_ready` 
- 118 `_fit_stem` El tallo baja hasta el primer suelo sólido (si no hay, se queda con el alto de los datos).
- 130 `_physics_process` 
- 153 `_bouncy` 

## scripts/port/actors/p_switch.gd  `PortPSwitch`  (146 líneas)
Sprite 66 «P Switch» (y el que sale del ladrillo del sprite 88). Gráfico OBJ del ROM
- 20 `_ready` 
- 44 `hit_from_below` 
- 49 `_physics_process` 
- 63 `press` 
- 76 `activate` Cambia ladrillos vacíos <-> monedas en todo el nivel y lo deshace al acabar el tiempo.

## scripts/port/actors/p_switch_brick.gd  `PortPSwitchBrick`  (15 líneas)
Sprite 88 «Brick Block containing P Switch»: ladrillo del tileset del nivel que al golpearlo
- 7 `_give` 

## scripts/port/actors/paratroopa.gd  `PortParatroopa`  (188 líneas)
Koopa Paratroopa (sprite 150). Al pisarlo pierde las alas y sigue como Koopa normal (PortWalker).
- 43 `setup` 
- 50 `_ready` 
- 66 `_physics_process` 
- 126 `_on_body` 
- 143 `_lose_wings` 
- 152 `_update_views` 
- 176 `_respawn_reset` 

## scripts/port/actors/pipe_cannon.gd  `PortPipeCannon`  (53 líneas)
Sprite 189 «Pipe Cannon»: tubería del nivel que dispara a Mario al entrar por arriba.
- 17 `_physics_process` 
- 32 `_shoot` 

## scripts/port/actors/pipe_generator.gd  `PortPipeGenerator`  (97 líneas)
Generador de enemigos en tubería (sprite 287). Datos (spritedb de NSMBHD): nibble 10 (byte 2 alto)
- 20 `setup` 
- 44 `_physics_process` 

## scripts/port/actors/pipe_piranha.gd  `PortPipePiranha`  (94 líneas)
Planta Piraña de tubería hacia arriba (sprite 23). Modelo `enemy/pakkun.nsbmd` con su animación
- 24 `_setup` 
- 36 `_vulnerable` 
- 40 `current_hit_box` 
- 47 `_apply` 
- 56 `_step` 
- 82 `_on_defeat` 
- 87 `_hurt_mario` 
- 92 `debug_state` 

## scripts/port/actors/plat_util.gd  `PortPlatUtil`  (85 líneas)
Utilidades comunes de las plataformas y objetos de sprites (todo el gráfico sale del ROM).
- 11 `nyb` Nybble `i` (0-11) de los datos del sprite con la numeración de NSMBe / nsmbhd.net/spritedb
- 15 `signed4` 
- 20 `btx` Texturas de un NSBTX (o de la sección TEX0 de un NSBMD) del ROM: nombre -> ImageTexture.
- 39 `first_tex` 
- 44 `sub` 
- 51 `mario_of` 
- 60 `stands_on` ¿Mario está de pie sobre este cuerpo (último move_and_slide)?
- 78 `block_textures` Texturas de bloque del nivel (las del tileset que ya usan los bloques ? y ladrillos).

## scripts/port/actors/podoboo.gd  `PortPodoboo`  (95 líneas)
Podoboo (sprite 54). Gráfico 2D del ROM `obj/I_bubble256_ncg.bin` (paleta 0 de
- 25 `_setup` 
- 47 `current_hit_box` 
- 51 `_step` 
- 82 `_star_kill` 
- 88 `_on_defeat` 
- 93 `debug_state` 

## scripts/port/actors/red_ring.gd  `PortRedRing`  (93 líneas)
Anillo rojo (sprite 34) y sus monedas rojas (sprite 106), unidos por el byte 0 de los datos.
- 24 `_ready` 
- 34 `_physics_process` 
- 57 `class RedCoin` 

## scripts/port/actors/roulette_block.gd  `PortRouletteBlock`  (56 líneas)
Sprite 228 «Roulette Block»: bloque que va mostrando objetos (champiñón, flor de fuego, estrella
- 18 `_ready` 
- 37 `_show` 
- 41 `_physics_process` 
- 50 `_give` 

## scripts/port/actors/scale_lift.gd  `PortScaleLift`  (116 líneas)
Sprite 76 «Scale lift» (balanza): dos plataformas colgadas de una polea; la que pisa Mario baja y
- 21 `_ready` 
- 72 `_strip` 
- 89 `_place` 
- 97 `_physics_process` 

## scripts/port/actors/seesaw.gd  `PortSeesaw`  (53 líneas)
Sprite 75 «Seesaw lift»: tabla de 256 px (medida del modelo `enemy/seesaw.nsbmd`, que es un
- 13 `_ready` 
- 42 `_physics_process` 

## scripts/port/actors/sushi.gd  `PortSushi`  (110 líneas)
Sushi, el tiburón (sprite 67), y su generador (sprite 247, clase interna Spawner).
- 19 `setup` 
- 24 `_setup` 
- 31 `_face` 
- 36 `_on_activate` 
- 40 `_speed` 
- 45 `_step` 
- 69 `_on_defeat` 
- 73 `debug_state` 
- 81 `class Spawner` 

## scripts/port/actors/tightrope.gd  `PortTightrope`  (71 líneas)
Sprite 142 «Tightrope»: cuerda floja de N4 casillas de largo y N5 (con signo) de desnivel.
- 18 `_ready` 
- 35 `_physics_process` 
- 49 `_draw` 
- 67 `_notification` 

## scripts/port/actors/trampoline.gd  `PortTrampoline`  (65 líneas)
Sprite 33 «Trampoline (portable springboard)», modelo `enemy/jump_step.nsbmd` (16×16).
- 18 `_ready` 
- 36 `_physics_process` 
- 61 `_set_depth` 

## scripts/port/actors/vine.gd  `PortVine`  (47 líneas)
Planta trepadora (sprite 315). Mario la agarra pulsando arriba y sube/baja por ella (Animator del
- 12 `_ready` 
- 19 `grab_rect` Zona agarrable en coordenadas globales (la base de la planta es `position`, crece hacia ar
- 26 `_rom_tex` 
- 36 `_draw` 

## scripts/port/actors/warp_cannon.gd  `PortWarpCannon`  (59 líneas)
Sprite 128 «Warp Cannon»: cañón (modelo del ROM `enemy/w_cannon.nsbmd`) que dispara a Mario a
- 16 `_ready` 
- 34 `_physics_process` 
- 45 `_fire` 

## scripts/port/actors/warp_zone.gd  `PortWarpZone`  (36 líneas)
Salida especial (sprite 155, "Special exit controller (warp entrance)"): zona invisible que lleva a
- 17 `setup` 
- 26 `_physics_process` 

## scripts/port/background.gd  `PortBackground`  (71 líneas)
Fondo de la DS medido en melonDS (scroll por línea del motor A):
- 26 `_ready` 
- 44 `_physics_process` 
- 48 `_chunk_src` 
- 55 `_process` 

## scripts/port/block.gd  `PortBlock`  (176 líneas)
Bloque "?", ladrillo o bloque oculto. Las texturas vienen del ROM del jugador.
- 20 `setup` 
- 26 `_ready` 
- 47 `_process` 
- 58 `hit_from_below` 
- 76 `hit_from_above` 
- 83 `_give` 
- 105 `smash` Golpe de Mega Mario: los ladrillos se rompen y los bloques con contenido lo sueltan.
- 113 `_coin_pop` 
- 124 `_break` 
- 154 `_bump_coin_on_top` Medido (partida 5, sala secundaria): una moneda justo encima del bloque golpeado salta y s
- 171 `_hit_enemies_on_top` 

## scripts/port/bottom_screen.gd  `PortBottomScreen`  (197 líneas)
Pantalla inferior de la DS durante el nivel, con los gráficos originales:
- 32 `_ready` 
- 86 `wall_strip` Pared de ladrillos de la pantalla inferior repetida a lo ancho de la ventana (relleno late
- 103 `_draw_bg` 
- 127 `_obj` 
- 132 `_put` 
- 146 `set_level_label` Rótulo "W<mundo>-<nivel>" del original: los dígitos amarillos 1-8 están en la hoja de obje
- 159 `_head` 
- 174 `show_midway` Banderín del punto intermedio en el mapa (OBJ 16×32, tile 488, paleta 1; medido: x 133 par
- 183 `set_values` Medido: el icono va de x = 19 (Mario en 231,9) a x = 166 (Mario en 2975,6).

## scripts/port/catalog.gd  `PortCatalog`  (57 líneas)
Catálogo unificado de recursos (res://data/catalogo.json, generado por tools/catalogo/catalogo.py):
- 10 `data` 
- 22 `sfx` Reproduce el sonido de un evento: el wav del MMIM si está en los recursos (si no, su alter
- 38 `textura` Textura del cuerpo de una forma ("grande", "fuego", "hielo"…), o `fallback` si no está.
- 44 `sustituir_clips` Aplica las sustituciones de clips del catálogo a un diccionario de clips del MMIM (devuelv

## scripts/port/clear_text.gd  `PortClearText`  (91 líneas)
Letrero "Mario Clear" de la meta: `obj/A_text_marioclear_ncg.bin` (4 bpp, tres OBJ de 64×32 y
- 24 `_ready` 
- 43 `_build` 
- 66 `step` `t`: fotogramas de la cámara de la meta en la fase en el suelo; `leave_t` > 0 mientras Mar
- 89 `hide_text` 

## scripts/port/coin.gd  `PortCoin`  (61 líneas)
Moneda colocada en el nivel (gráfico del ROM del jugador).
- 11 `setup` 
- 19 `_process` 
- 24 `_ready` 
- 38 `touch_test` Medido: el original recoge la moneda en el mismo fotograma en que Mario la toca (se

## scripts/port/death_wipe.gd  `PortDeathWipe`  (78 líneas)
Cortina al morir con la silueta original de Bowser: textura A3I5 de 64×128 del modelo
- 39 `_mask` 
- 59 `_ready` 
- 71 `_process` 

## scripts/port/dev_overlay.gd  `PortDevOverlay`  (77 líneas)
Modo desarrollador (F3). Con F3 apagado no dibuja ni procesa nada.
- 13 `is_implemented` 
- 17 `_ready` 
- 40 `_apply` 
- 46 `_process` 
- 63 `_unhandled_key_input` 

## scripts/port/effect.gd  `PortEffect`  (47 líneas)
Efectos con los gráficos originales: humo `obj/I_kemuri_l_ncg.bin` (4 fotogramas de 32×32,
- 14 `smoke` 
- 22 `sparkle` 
- 32 `_ready` 
- 39 `_physics_process` 

## scripts/port/fireball.gd  `PortFireball`  (114 líneas)
Bola de fuego de Mario. Medido en melonDS (1-1, bloque 172):
- 26 `_ready` 
- 45 `_physics_process` 
- 70 `_enemy_hit` 
- 87 `_die` 
- 94 `_spark` 
- 100 `class Spark` 

## scripts/port/follow_camera.gd  `PortCamera`  (241 líneas)
Cámara con el comportamiento medido en el original (melonDS, posición real de la cámara en RAM):
- 46 `ds_left` Borde izquierdo que tendría la cámara de la DS (pantalla de 256 px) en este momento.
- 50 `_ready` 
- 62 `snap_to_target` Coloca la cámara de golpe sobre Mario (inicio de zona y herramientas de prueba).
- 86 `_goal_camera` 
- 115 `_physics_process` 

## scripts/port/hammer.gd  `PortHammer`  (138 líneas)
Martillo del Traje de Martillo del MMIM (prefabs `Hammer` / `HammerUp`, script FireballMover).
- 29 `_ready` 
- 79 `_pose` 
- 92 `_physics_process` 
- 119 `_solid` 
- 135 `_flip` Cambio de mano (Unity → Godot): S·M·S con S = diag(1, 1, −1).

## scripts/port/hud.gd  `PortHud`  (70 líneas)
Marcador superior del juego original, con sus gráficos del ROM:
- 16 `obj4` 
- 34 `_ready` 
- 52 `_add` 
- 61 `set_values` 

## scripts/port/ice_block.gd  `PortIceBlock`  (98 líneas)
Enemigo congelado por una bola de hielo (como en Mario vs Luigi / NSMB Wii): bloque de hielo sólido
- 17 `freeze` 
- 35 `_ready` 
- 55 `_physics_process` 
- 69 `hit_from_below` 
- 73 `hit_from_above` 
- 77 `shatter` 
- 88 `release` 

## scripts/port/iceball.gd  `PortIceball`  (108 líneas)
Bola de hielo del MMIM (prefab `IceBall`, script FireballMover; gráficos iceball_0..3 de la copia del
- 30 `_ready` 
- 52 `_physics_process` 
- 91 `_enemy_hit` 
- 104 `_die` 

## scripts/port/items.gd  `PortItem`  (268 líneas)
Superchampiñón que sale de un bloque y camina. Sprite original del ROM
- 37 `_ready` 
- 107 `_physics_process` 
- 199 `_on_body` 
- 252 `_leaf_fall` Super Hoja: cae despacio balanceándose de lado a lado (como en SMB3 / MMIM), atraviesa el 

## scripts/port/level_select.gd  ``  (86 líneas)
Selector de mundos, niveles y zonas: lista todos los cursos del ROM y los carga con el mismo
- 11 `_ready` 
- 54 `_pretty` 
- 61 `_show` 
- 73 `_load` 
- 83 `_unhandled_key_input` 

## scripts/port/mario.gd  `PortMario`  (1930 líneas)
Mario con física estilo NSMB DS (1 bloque = 16 px, valores en px/s a 60 FPS).
- 136 `add_meter` Medido (partida 4, leyendo el medidor de la ROM fotograma a fotograma): cada cosa rota o e
- 140 `_meter_tick` 
- 166 `_ready` 
- 184 `mega_scale` Multiplicador de tamaño del modelo respecto a su tamaño normal (1 fuera de Mega).
- 192 `_apply_hitbox` 
- 217 `height` 
- 224 `_physics_process` 
- 535 `_move_horizontal` 
- 644 `_wall_at_low_sensor` Medido (triple salto, rozando el lado de un ?): la pared solo frena la caída si toca la pa
- 669 `_update_water` 
- 690 `_swim_step` 
- 711 `_belly_step` Deslizarse de barriga: agachado con velocidad en el suelo; sigue en el aire hasta aterriza
- 729 `_gravity_and_jumps` 
- 875 `_after_move` 
- 918 `_blocked_above` 
- 930 `is_pounding` 
- 938 `stomp_points` 
- 951 `spring_jump` 
- 965 `get_flower` 
- 1003 `_dec` QuantumUtils.Decrement: resta 1 si es mayor que 0; devuelve si ha quedado en 0.
- 1011 `_propeller_step` Física de la hélice como PlayerController.HandleMovement del MMIM. `vy` en px/f (positivo 
- 1067 `power` 
- 1071 `get_power` 
- 1109 `_spawn_fireball` 
- 1120 `shown_power` Medido: durante la pausa de 43 fotogramas los colores alternan: 5 fotogramas los nuevos, l
- 1127 `shows_fire_palette` 
- 1134 `stomp_bounce` 
- 1146 `grow` 
- 1157 `mega` 
- 1175 `_start_mega_shrink` 
- 1189 `is_mega` 
- 1194 `_late_score` Medido (partida 4): el original suma los 10 puntos del bloque roto 2 fotogramas después de
- 1201 `_mega_smash` 
- 1259 `star` Estrella: invencible 10 s (por defecto). Los enemigos que toca mueren (ver walker.gd).
- 1264 `is_star` 
- 1270 `knock` Retroceso (`Knockback` del MMIM: knockback = true, knockbackTimer = 0,5 s): salto corto ha
- 1285 `damage` 
- 1329 `kill_pit` Caída al vacío (medido, partida 5): muere cuando los pies pasan 54 px del fondo del nivel 
- 1337 `kill` 
- 1373 `start_goal` 
- 1383 `_goal_step` 
- 1416 `start_pipe` Entra o sale de una tubería: espera `wait` fotogramas y luego se mueve `dist` px en `dir`.
- 1433 `end_pipe` 
- 1442 `_pipe_step` 
- 1476 `_step_up` 
- 1504 `_floor_probe` 
- 1526 `_on_slope_edge` ¿Está Mario sobre el final de una pendiente? (ahí el escalón es solo de la aproximación)
- 1544 `_slope_normal` Normal de la pendiente bajo el centro de Mario (o cero si está en llano).
- 1553 `_push_head_down` 
- 1605 `_shell_step` Caparazón azul: corriendo a toda velocidad se mete en el caparazón y se desliza a velocida
- 1630 `_leaf_input` 
- 1647 `_tail_hits` El coletazo golpea enemigos y bloques a los lados (zona baja del cuerpo).
- 1676 `_drill_sound` 
- 1698 `_hammer_input` 
- 1755 `_twirl_input` 
- 1770 `_propeller_input` Hélice (StartPropeller del MMIM): pulsar la acción la lanza si no se ha usado en este salt
- 1796 `_mini_gravity` 
- 1824 `_vine_at` 
- 1832 `_try_climb` 
- 1852 `_climb_step` 
- 1894 `_end_climb` 
- 1902 `pick_up` Un objeto agarrable (caparazón parado) se coge pulsando correr; al soltar se lanza.
- 1910 `drop_held` 
- 1920 `_carry_step` 

## scripts/port/mario_model_view.gd  `PortMarioView`  (1742 líneas)
Dibuja a Mario con su modelo 3D y animaciones originales, extraídos del ROM del jugador,
- 33 `load_assets` 
- 73 `_ready` 
- 207 `is_active` 
- 228 `_xfade_time` Duración del fundido (s) según las transiciones del Animator de Mario en MMIM: caer → plan
- 251 `_ds_angle` 
- 258 `_turn` 
- 268 `_make` 
- 345 `_find` 
- 373 `_pick_animation` Animación según el estado, con las reglas medidas en el juego original (campo de animación
- 489 `_process` 
- 791 `_make_tail` 
- 809 `_mod_mesh` Malla de MMIM (`<name>.json` + `<name>.png`, vértices en el espacio del modelo de la DS re
- 836 `_mod_arrays` 
- 861 `_tail_pose` 
- 906 `_mm_eyes_tex` 
- 918 `mmim_body_available` True si están los recursos del Mario grande y pequeño propios del MMIM (mmim_large/small.j
- 924 `_use_mvl` 
- 1084 `_eyes_shader` 
- 1106 `_blink` Parpadeo como en MvL (MarioPlayerAnimator): cada 3–9 s, entornados, cerrados y entornados 
- 1130 `_mirror_shader` 
- 1156 `_slash_update` 
- 1184 `_mvl_params` Parámetros del Animator como los pone MarioPlayerAnimator.UpdateAnimatorVariables (MvL), a
- 1242 `_mvl_poses` 
- 1267 `_mvl_sample` 
- 1277 `_mvl_props` Objetos de cada poder (AdditionalGameObjects de PowerupVisuals en MvL) y la capa "Addition
- 1307 `_mvl_facing` 
- 1377 `_mmim_params` 
- 1468 `_mmim_poses` 
- 1500 `_mmim_shear` 
- 1511 `_apply_shear` Aplica la cizalla de la pose (K por hueso) en las pieles del modelo: piel = K · global · r
- 1530 `_mmim_sample` 
- 1553 `_mmim_facing` 
- 1616 `c_skid` `skidding` / `turnaround` del PlayerController del MMIM sobre el derrape del port (física 
- 1620 `c_turn` 
- 1633 `_mm_facing_right` 
- 1648 `_mmim_drive_on` 
- 1655 `_mmim_props` Objetos por estado (UpdateAnimatorStates del MMIM) y aspas: propellerVelocity =
- 1682 `_compose` 
- 1690 `_smooth_switch` 
- 1716 `_smooth_flush` 

## scripts/port/mega_meter.gd  `PortMegaMeter`  (87 líneas)
Medidor de Mega Mario con los gráficos originales de `uiStudio/UI_O_1P_game_in_u_ncg.bin`
- 23 `_ready` 
- 38 `_add` 
- 47 `set_value` 
- 60 `show_award` Medido (partida 4): terminado el Mega, el medidor deja paso a un 1-UP por casilla llena du
- 75 `tick` 

## scripts/port/mod_assets.gd  `PortModAssets`  (54 líneas)
Recursos de la copia del jugador de Mario vs Luigi y de MiiBumm's Mega Item Mod (flor de hielo y
- 11 `root` 
- 23 `available` 
- 27 `tex` 
- 41 `sfx` Sonido de los mods (sfx/<nombre>.wav), o null si no está.
- 49 `json` 

## scripts/port/nds_rom.gd  `NdsRom`  (177 líneas)
Lector mínimo de ROM de Nintendo DS: cabecera, FNT (nombres) y FAT (posiciones).
- 13 `u16` 
- 17 `u32` 
- 21 `open` 
- 34 `_walk_dir` 
- 55 `has_file` 
- 59 `get_file` 
- 69 `lz77` Descompresión LZ77 (tipo 0x10) usada por los gráficos de NSMB DS.
- 111 `get_overlay` Overlay del ARM9 (descomprimido si viene con BLZ, como en NSMB).
- 128 `blz` Descompresión "backward LZ" de los binarios de DS (overlays/ARM9).
- 164 `path_of` Nombre de un archivo a partir de su id (para las tablas del juego, que guardan id − 131).
- 171 `list_dir` 

## scripts/port/nds_sound.gd  `PortSound`  (944 líneas)
Sonido del juego original sacado de la ROM del jugador (`sound_data.sdat`): secuencias SSEQ
- 31 `se` 
- 37 `mod_se` Efecto de Mario vs Luigi / MMIM si el jugador tiene sus recursos; si no, el del DS.
- 60 `wii_se` Efecto que solo existe en NSMB Wii (`wii_name`), tocado con la prioridad y el reproductor 
- 66 `bgm` 
- 89 `_u8` 
- 90 `_u16` 
- 91 `_u32` 
- 92 `_s16` 
- 97 `ensure_loaded` 
- 123 `_str` 
- 130 `_info` 
- 139 `_file` 
- 146 `_wave` 
- 214 `_psg` 
- 250 `_octave` 
- 263 `_bank` 
- 284 `_region` 
- 296 `_read_instr` 
- 318 `_pick` 
- 333 `_ready` 
- 352 `play_bgm` 
- 361 `stop_bgm` 
- 378 `stop_se` Detiene un efecto con liberación (como el juego), no con un corte.
- 389 `play_se` 
- 398 `play_se_at` Efecto por (archivo SSAR, índice), también los que no tienen nombre en el SDAT.
- 451 `_start_seq_by_name` 
- 462 `_start_seq` 
- 470 `_new_track` 
- 477 `_stop_seq` 
- 486 `_process` 
- 502 `_sound_frame` 
- 562 `_tick` 
- 586 `_varlen` 
- 597 `_command` 
- 754 `_vars` 
- 761 `_var_op` 
- 783 `_exec_value` Ejecuta un comando cuyo último argumento viene dado (prefijos aleatorio/variable).
- 806 `_skip_command` 
- 827 `_release_track` Las notas ligadas (tie) se sueltan al acabar la pista o al quitar la ligadura.
- 838 `_note_on` 
- 885 `_fall` 
- 892 `_free_voice` 
- 909 `_apply_voice` 

## scripts/port/nitro_anim.gd  `NitroAnim`  (166 líneas)
Animaciones de huesos de Nintendo DS (NSBCA / JNT0) leídas del ROM del jugador.
- 9 `parse` 
- 58 `has` 
- 62 `frames` 
- 66 `_index` 
- 77 `_pos` Posición fraccionaria en los datos de una pista: [muestra, siguiente, fracción]. Las pista
- 91 `_scalar_at` 
- 98 `_scalar` 
- 108 `_rot` 
- 132 `sample` Transform local de cada hueso en el fotograma dado (usa el reposo si no hay curva).

## scripts/port/nitro_model.gd  `NitroModel`  (643 líneas)
Lector de modelos 3D de Nintendo DS (NSBMD: MDL0 + TEX0) leídos del ROM del jugador.
- 12 `fx` 
- 16 `s16` 
- 21 `s32` 
- 26 `sx` 
- 32 `namelist` Lista de nombres de Nitro: devuelve [[nombre, offset_de_datos]].
- 45 `basis_from_rows` 
- 50 `pivot_basis` Matriz "pivote" comprimida (ya transpuesta a la convención correcta).
- 76 `parse` 
- 246 `parse_btx` Texturas de un archivo NSBTX (BTX0): nombre -> Image (primera paleta disponible o la indic
- 258 `_parse_object` 
- 283 `_rest_world` 
- 297 `_run_dl` 
- 383 `_parse_tex` 
- 404 `_pal` 
- 414 `ice_skin` Mario de hielo (Mario vs Luigi) y traje de tanuki (MMIM): sus texturas juntan las de la DS
- 454 `_cd` 
- 458 `_decode_texture` 
- 522 `_mirror_image` 
- 542 `_sphere_shader` 
- 561 `posed_bounds` Caja que ocupa el modelo con una pose (transformaciones locales por hueso), para colocar
- 585 `build` 

## scripts/port/nitro_sprite.gd  `PortNitroSprite`  (121 líneas)
Muestra un modelo 3D de NSMB DS (del ROM del jugador) como sprite 2D animado.
- 30 `setup` px <= 0: escala 1:1 (1 unidad del modelo = 1 píxel), que es como el juego dibuja la mayorí
- 50 `play` 
- 60 `_ready` 
- 93 `set_facing` 
- 97 `_process` 

## scripts/port/nsmb_level_builder.gd  `NsmbLevelBuilder`  (719 líneas)
Convierte un curso de NSMB DS (archivos del ROM del jugador) en datos para Godot:
- 62 `config_for` 
- 147 `_init` 
- 151 `_u16` 
- 155 `_file` 
- 159 `build` 
- 328 `_load_tilesets` 
- 350 `_colors` 
- 358 `_parse_objects` 
- 385 `_m16_entry` 
- 395 `_behavior` 
- 405 `_kind` 
- 420 `_subtile` 
- 448 `_map16_image` 
- 462 `_map16_image_over` Igual que _map16_image pero sustituyendo los datos de algunos tiles (animaciones).
- 489 `_render_object` 
- 513 `_fill` Reparte inicio / parte repetible / final para llenar n posiciones (como NSMB).
- 536 `_render_slope` 
- 596 `_merge_rects` 
- 640 `_pipe_groups` Cada tubería (grupo de casillas de tubería conectadas) va aparte del terreno para que Mega
- 671 `_paint_pipes` Las tuberías de NSMB DS no están en los tiles del nivel: el juego las dibuja como polígono
- 687 `_render_background` 

## scripts/port/pause_handler.gd  `PortPauseHandler`  (13 líneas)
Pausa con Esc / Start. Sigue funcionando mientras el árbol está en pausa.
- 6 `_ready` 
- 10 `_process` 

## scripts/port/pipe_body.gd  `PortPipe`  (47 líneas)
Tubería del nivel como cuerpo propio (dibujo: texturas originales de `polygon_unit/I_dokan.nsbtx`).
- 10 `setup` 
- 26 `smash` 

## scripts/port/pipe_wipe.gd  `PortPipeWipe`  (51 líneas)
Cortina negra de las transiciones de tubería del original: un borde ondulado que baja
- 25 `_ready` 
- 37 `_apply` 
- 45 `run` Recorre la cortina fotograma a fotograma (a 60 Hz).

## scripts/port/rom_loader.gd  ``  (74 líneas)
Pantalla inicial: el jugador elige su propio ROM de New Super Mario Bros. (USA).
- 10 `_ready` 
- 53 `_refresh` 
- 67 `_play` 
- 71 `_unhandled_input` 

## scripts/port/rom_store.gd  ``  (354 líneas)
Autoload "RomStore": recibe el ROM del propio jugador, extrae solo los
- 78 `_ready` 
- 84 `is_ready` 
- 91 `get_file` 
- 96 `get_model` Modelo 3D del ROM (se decodifica una vez y se reutiliza).
- 107 `get_obj_sprite` Sprite 2D de objeto (OBJ, 8 bpp) a partir de tiles del ROM y una paleta de 256 colores.
- 133 `get_anim` 
- 140 `forget_rom` 
- 148 `open_picker` 
- 164 `_open_web_picker` 
- 193 `_on_web_file` 
- 199 `_on_files_dropped` 
- 217 `load_rom_path` 
- 227 `load_rom_bytes` 
- 262 `save_cache` 
- 269 `load_cache` 
- 282 `_register_inputs` 
- 323 `_level_tables` 
- 339 `level_table` Archivo del tileset/fondo número `index` según las tablas del juego ("" si no hay).
- 346 `course_names` 

## scripts/port/score_popup.gd  `PortScorePopup`  (68 líneas)
Puntos que salen al pisar enemigos, con los gráficos del juego (`obj/I_score_l_ncg.bin`,
- 20 `glyph` points = -1: cartel "1UP" (glifos 8 y 9 de I_score_l, uno al lado del otro).
- 45 `_ready` 
- 51 `_physics_process` 

## scripts/port/star_coin.gd  `PortStarCoin`  (35 líneas)
Moneda estrella (sprite 235): modelo original `enemy/coin.nsbmd`, girando.
- 11 `_ready` 
- 32 `_process` 

## scripts/port/tile_anim.gd  `PortTileAnim`  (17 líneas)
Reloj global de animaciones de tiles (como en el DS, todo el nivel va sincronizado).
- 5 `frame_for` 

## scripts/port/unity_anim.gd  `PortUnityAnim`  (248 líneas)
Animaciones del Mario de Mario vs Luigi (importadas por tools/import_mod_assets.py) sobre el esqueleto
- 17 `setup` 
- 27 `short_name` Clips del MMIM: también se registran con su nombre corto de la ROM ("mmim:mario_model_mg|r
- 36 `add_short_names` 
- 43 `has` 
- 47 `frames` 
- 53 `_locals` 
- 99 `shear_native` Corrección de cizalla por hueso (matrices K) del clip en el fotograma `frame` (tiempo prop
- 121 `lerp_k` 
- 133 `_d` Matriz de cambio (12 floats del clip) → Transform3D.
- 158 `_fix_table` 
- 168 `_arm_fix` 
- 189 `_flail_right` 
- 206 `_flail_fix` 
- 217 `sample` 
- 241 `sample_native` Muestra el clip en su propio tiempo (fotograma = segundos × 60), sin estirarlo a la duraci

## scripts/port/unity_animator.gd  `PortUnityAnimator`  (323 líneas)
Intérprete del Animator `LargeMario` de Mario vs Luigi, leído tal cual de la copia del jugador
- 36 `setup` 
- 53 `use_size` 
- 58 `play` Animator.Play(nombre): salta al estado sin fundido (HandleDeathAnimation: Play("deadstart"
- 67 `set_trigger` 
- 71 `state_name` 
- 77 `_clip_of` Clip (clave corta) y si repite, del estado `i`.
- 86 `_length` Duración del estado en segundos (Unity: un clip de longitud 0 o un estado vacío cuenta com
- 92 `_speed` 
- 102 `_cond_ok` 
- 116 `_exit_ok` 
- 127 `_has_trigger` 
- 134 `_check` 
- 167 `update` Avanza `dt` segundos. `pose_now` devuelve la pose mezclada actual (para congelarla si una
- 221 `layers_to_draw` Lo que hay que dibujar: [{key, frame (60/s), loop}] del destino, el origen (o pose congela
- 229 `_sample_info` 
- 245 `toggles` Valores de m_IsActive de la capa de objetos para el estado actual (nombre de objeto -> boo
- 268 `_resolve` Destinos >= 30000 son nodos de entrada/salida de submáquinas (selectores): su primera tran
- 287 `short_name` Nombre corto de un clip (sin prefijos del FBX ni "mmim:"), para casar con los nombres de l
- 295 `xfade` Duración en segundos del fundido que el Animator usa al pasar de un estado cuyo clip es `f

## scripts/port/walker.gd  `PortWalker`  (466 líneas)
Enemigo caminante genérico. "goomba": se aplasta. "koopa": se vuelve caparazón
- 49 `_ready` 
- 102 `_build_views` 
- 120 `_physics_process` 
- 205 `_shell_step` 
- 238 `_update_views` 
- 255 `_dummy_big` 
- 263 `_ground_ahead` 
- 286 `touch_test` 
- 310 `_on_body` 
- 373 `_award` 
- 389 `_squash` 
- 399 `knock_out` 
- 422 `_respawn_reset` 
- 444 `_carried_step` Llevado por Mario: sigue sus manos (o su cabeza con `head_carry`).
- 457 `released` Mario lo suelta: lanzado sale como una patada, si no se queda parado.

## scripts/port/wide_hud.gd  `PortWideHud`  (349 líneas)
HUD de la vista ancha, al estilo de New Super Mario Bros. Wii, con texturas de la copia del
- 28 `_ready` 
- 52 `_icon` 
- 63 `_mip` 
- 72 `_shadowed` Sombra suave debajo de cada pieza para que se lea sobre fondos claros.
- 86 `_text` Texto con las cifras del Wii. Como en la maqueta (hud_wii_v3): `pos` es el borde de la tin
- 121 `_build_box` 
- 163 `set_values` 
- 188 `item_icon` Textura del icono de reserva para `kind` (null si no hay).
- 219 `mega_recolor` Rojo del sombrero → amarillo-naranja; manchas blancas del sombrero → rojo. La cara (blanca
- 264 `_render_model` Icono de un objeto que el Wii no tiene: su modelo 3D original de la DS dibujado una vez, c
- 315 `_wii_style` Contorno oscuro (20, 14, 14) de `r` px alrededor de lo opaco.
- 329 `_outlined` 

## scripts/port/wii_assets.gd  `PortWiiAssets`  (221 líneas)
Lee recursos de la copia del jugador de New Super Mario Bros. Wii (carpeta extraída con Dolphin:
- 12 `root` 
- 26 `available` 
- 31 `_u32` 
- 35 `_u16` 
- 40 `arc` Archivos de un .arc (U8): nombre -> bytes.
- 63 `texture` Textura de un .tpl dentro de un .arc (primera imagen).
- 80 `_c565` 
- 84 `decode` 
- 148 `glyph` Glifo de la fuente de números/letras del HUD (mj2d01_marioFont_64_IA4.brfnt).
- 180 `_find` 
- 188 `_cmap` 
- 215 `_find_from` 

## scripts/port/wii_sound.gd  `PortWiiSound`  (352 líneas)
Efectos de sonido "modernizados" con New Super Mario Bros. Wii, leídos de la copia del jugador
- 23 `_default_enabled` 
- 45 `_u32` 
- 49 `_u16` 
- 53 `_ref` 
- 57 `available` 
- 92 `wants` 
- 99 `_file` Bytes de un archivo del BRSAR: [datos, ondas] (primer grupo que lo contiene).
- 116 `seq` Secuencia traducida a SSEQ (little-endian) para el motor de DS.
- 135 `_convert` 
- 201 `_swap24` 
- 208 `bank` Banco sintético con el formato de PortSound: {"instr": {n: {...}}, "wars": []}.
- 229 `_be32` 
- 233 `_region` 
- 241 `lazy_wave` 
- 248 `_inst` 
- 273 `_sub` 
- 280 `wave` Onda de un RWAR (PCM8, PCM16 o DSP-ADPCM) como AudioStreamWAV.

## scripts/port/world_1_1.gd  ``  (824 líneas)
Escena del 1-1 construida en tiempo de ejecución a partir del ROM del jugador.
- 57 `_ready` 
- 87 `_area_bgm` Música de la zona. 1-1 y su sala están medidas; el resto se elige por tileset (provisional
- 106 `_default_bottom` 
- 116 `_place_bottom` 
- 135 `_use_reserve` 
- 154 `_unhandled_input` 
- 159 `_unhandled_key_input` 
- 170 `_cycle_reserve` E: elige el objeto de la reserva (flor de hielo y Super Hoja solo si están los recursos de
- 179 `_build_ui` 
- 222 `_reveal` 
- 229 `_tex` 
- 233 `_build_world` 
- 370 `spawn_star_coin` Bandera de la meta: modelo 3D original (`obj_goal_flag`) colgado a la izquierda del mástil
- 380 `set_midway` 
- 386 `set_goal` 
- 394 `_add_goal_flag` 
- 420 `_add_block` 
- 429 `_spawn_item` 
- 442 `add_score` Puntos medidos en el original: moneda 100, moneda estrella 1000, pisotón 200 en cadena.
- 453 `_on_star_coin` 
- 464 `spawn_coin_at` Moneda en una celda (las del tileset y el sprite 57 "Coin"): mismo gráfico animado del ROM
- 474 `_add_coin` 
- 483 `_physics_process` 
- 518 `_entrance` 
- 527 `_check_pipes` Entradas de tubería: tipo 3 = boca hacia arriba (pulsar abajo encima), tipo 5 = boca later
- 553 `_go_through` 
- 586 `_reach_goal` 
- 609 `_freeze_world` Pausa del mundo mientras Mario se transforma en Mega (o vuelve); Mario sigue con su animac
- 623 `_on_shrunk` 
- 649 `_on_dying` En el original todo el nivel se congela mientras Mario está quieto al morir (30 fotogramas
- 661 `_on_died` 
- 684 `_update_hud` 
- 699 `_goal_frame` Tras aterrizar del mástil (medido): a los 112 fotogramas el reloj baja 3 unidades por foto
- 747 `_end_level` 
- 772 `_add_goal_base_edge` Medido: la base del mástil para a Mario 1 px antes que una casilla normal (a x = base − 8)
- 783 `_reload` 
- 792 `warp_to` Salida especial (sprite 155): misma transición que una tubería, sin animación de tubería.
- 811 `_arrive_on_vine` Llegada trepando (entrada tipo 21, destino de la planta del 1-1): Mario aparece agarrado a


## scripts/port/game.gd  (autoload PortGame, clase VDGame)
- Ajustes de Options (OPTS, `user://vd_settings_v2.json`) y partidas (`user://vd_saves.json`): `apply()` (pantalla,
  filtro, resolución, vsync, FPS, volumen de música/efectos por separado, HUD, silencio en segundo plano,
  controles reasignados, Run Toggle, vibración), `level_cleared()` (Monedas Estrella por nivel, vidas, monedas,
  puntos; Auto Save), `store_progress()`, `NEXT_LEVEL` (1-1 … 1-4 encadenados hasta que haya mapa).
- `menu/pause_menu.gd` (PortPauseMenu: Continue / Exit) y `menu/game_over.gd` (PortGameOver).
- Luigi: `PortMarioView.character` ("mario"/"luigi", o `PLAYER=luigi`): modelos luigi_* y pl_luigi (L_wait, L_walk,
  L_run); voces SE_VOC_LU_; las mallas de MvL/MMIM solo para Mario (sus animaciones sí).

## scripts/port/menu/  (menú principal: el concepto aprobado v17, estilo NSMB Wii)
- `main_menu.gd` (escena `scenes/port/main_menu.tscn`): Título (el del DS en panorámico) → Select a Game →
  Archivos → Choose a Player → juego; Mario Vs. Luigi, Minigames (pendiente) y Options. Cada pantalla se
  compone en una Image de 1280×720 con las mismas piezas y medidas del concepto (diferencia media ≈ 1/255);
  las piezas animadas van encima como nodos (`_spr`), sin cambiar nunca de tamaño: entrada deslizándose, botón elegido que brilla, moneda
  que gira, flechas, "Ready!"/cuenta que saltan, personajes 3D con su animación de espera y salto al elegirlos,
  fundido entre pantallas. Título por capas: nubes desplazándose a su velocidad del DS, flores meciéndose
  (h1_breeze) y logo que cae rebotando. `MENU_STILL=1` para las animaciones continuas (comparar con v17).
  Guarda `user://vd_saves.json` y `user://vd_settings_v2.json`. `NOMENU=1` (o sin archivos del Wii) salta el menú.
  Vistas previas: capturas propias del jugador en `user://menu_captures/` (mario_game, mvl, minigames, map:
  PNG 256×384, las dos pantallas del DS); si faltan, las hace el port (1-1 con su marcador y pantalla inferior).
- `menu_kit.gd`: letra y barras del Wii, fondos del título (capas demo_castle con la posición de cada franja
  de nubes medida en melonDS), flores 3D s_hana, logo y © (OBJ de la OAM del título), base común (se guarda en
  `user://menu_cache/`).
- `menu_paint.gd`: operaciones de dibujo como las del concepto (mezcla por alfa, Lanczos premultiplicado,
  tinte por luminancia, desenfoque gaussiano de 3 cajas, rectángulos redondeados).
- Prueba: `port_tests/menu_shot.tscn` (xvfb; FIXTURE, WII_DIR, OUT, MENU_TEST=1 con datos de ejemplo): guarda
  cada pantalla con el nombre de su concepto (v17_*) para compararlas.
