# Port a Godot: Mario + nivel 1-1

## Cómo funciona
- El juego **no incluye recursos de Nintendo**. Al abrirlo, el jugador elige (o arrastra) su ROM de
  *New Super Mario Bros.* (EE. UU., código A2DE). El juego extrae en su equipo solo los 25 archivos
  que usa el 1-1 y los guarda en `user://` (en web, en el almacenamiento del navegador).
- `NsmbLevelBuilder` convierte en tiempo de ejecución el curso `A01_1` en: imagen del terreno
  (tilesets de 8 bpp + map16 + objetos con repetición y pendientes), colisiones (tablas
  `UnitChangeData` del ROM), bloques ?, ladrillos, bloques ocultos, monedas, enemigos, meta y fondos
  con paralaje.

## Escenas y scripts nuevos
- `scenes/port/rom_loader.tscn` (escena principal) y `scenes/port/world_1_1.tscn`.
- `scripts/port/`: `nds_rom.gd`, `rom_store.gd` (autoload `RomStore`), `nsmb_level_builder.gd`,
  `mario.gd`, `block.gd`, `walker.gd`, `items.gd`, `coin.gd`, `follow_camera.gd`, `pause_handler.gd`.

## Controles
Flechas/WASD mover · Espacio/Z saltar · Shift/X correr · Abajo agacharse (en el aire: golpe de
trasero) · Esc/Enter pausa. Mando: cruceta/stick, A saltar, X/B correr, Start pausa.

## Mario (modelo y animaciones del ROM)
`nitro_model.gd` lee los modelos 3D de Nintendo DS (NSBMD: huesos, mallas, materiales y texturas) y
`nitro_anim.gd` las animaciones de huesos (NSBCA). `mario_model_view.gd` arma a Mario con el cuerpo
(`mario_model` / `small_model`) y la cabeza con gorra correspondiente (`mario_head_cap` /
`small_head_cap`) en el hueso `face_1`, lo
renderiza en un SubViewport y lo muestra como sprite, igual que el DS. Animaciones usadas: `wait`,
`small_wait`, `walk`, `run`, `turn`, `jump`, `jump2`, `stoop`, `hipsr`, `hipat`, `wsld`, `dead`.
El ROM guardado de versiones anteriores se vuelve a pedir una vez (hacen falta archivos nuevos).

## Física, animaciones y cámara medidas en el original
Medidas fotograma a fotograma en melonDS (posición, velocidad y animación de Mario en RAM):
- Caminar máx. 1,5 px/f; correr máx. 3,0 px/f. Aceleración 0,0703 (hasta 0,5), luego 0,0352
  caminando, 0,043 corriendo hasta 1,5 y 0,03125 hasta 3,0. Rozamiento 0,0352; derrape 0,1875.
- Salto: 3,656 px/f parado, 3,906 con velocidad ≥ 1,5. Gravedad 0,0625 subiendo con salto
  pulsado y vy > 2,5; 0,25 pulsado con vy > 1,5 o cayendo con vy > −2; 0,344 en el resto;
  caída máx. 4. Alturas: 67,4 px parado y 82,4 px corriendo (el port da 67,45 y 82,45).
- Animaciones: `wait`, `walk` (velocidad máx(2; 2,45·v)), `run` (> 1,5 px/f; 1,5·v), `jump` y
  `jump2` a 0,5 fotogramas/tick, `jumped` al aterrizar parado, `squat_start` + `stoop`.
- Cámara: Mario a 96/256 del borde trasero caminando y 85/256 corriendo a tope; vertical apoyada
  abajo; scroll en píxeles enteros. Vista de 384×216 (algo más amplia que los 256×192 del DS),
  escalada por enteros; 60 fps fijos como el original.

- Animación de carrera: `run` por encima de 1,5 px/f (1,5·v − 0,045) y `b_dash` a la velocidad
  máxima de 3,0 px/f (4,5 fotogramas/tick); `walk` a máx(2; 2,5·v − 0,105).
- Tamaños medidos: Mario pequeño 22 px, grande 32 px; el resto de modelos se dibuja a 1 unidad =
  1 píxel (el Goomba mide 16×17 px en el original y 16,6 unidades en su modelo).
- Los enemigos se activan a ~32 px del borde de la pantalla de la DS (256 px), como el original,
  aunque la vista sea más ancha. Goomba a 0,5 px/f (medido).
- Muerte: Mario gira de frente a la cámara con la cabeza de muerte (`mario_deadhead`:
  `m_dead_head` / `s_m_dead_head`); 30 fotogramas quieto con `dead_pose` en bucle (1/tick) y luego
  salto de 3,25 px/f con `dead` a 1,5/tick y la gravedad medida.
- Bloque vacío tras golpearlo: pieza 24 del tileset común (comprobado píxel a píxel).
- Comparación: mismas pulsaciones en melonDS y en el port; Mario coincide al píxel durante los
  primeros 180 fotogramas y muere contra el mismo Goomba en el mismo fotograma.

## Mario (física estilo NSMB DS)
Caminar 1,5 px/f, correr 2,5 px/f, inercia y derrape, salto más alto con velocidad, gravedad
reducida manteniendo salto, coyote time y buffer de salto, salto de pared, golpe de trasero,
pisotón con rebote, Superchampiñón (pequeño ↔ grande), invulnerabilidad al recibir daño.
Las constantes están arriba de `mario.gd` para afinarlas.

## Pendiente / provisional
- Goombas: modelo y animación originales (`kuribo`). Caparazones verde y rojo: modelos originales.
- Koopa y caparazones son sprites 2D (OAM comprobada); el modelo 3D `nokonoko` ya no se usa.
- Superchampiñón: sprite original `obj/I_item_ncg.bin` (tiles 0-15) con la paleta 0 de
  `d_2d_A_J_jyotyu_ncl`, verificado contra la VRAM del juego en melonDS.
- Trozos de ladrillo: sprite original `obj/A_block_hahen_ncg.bin` con la misma paleta.
- El port ya no dibuja nada por su cuenta: no hay figuras de reserva ni textos propios.
- Marcador superior original: números, "×", moneda y reloj de `uiStudio/UI_O_1P_game_in_u_ncg.bin`
  con las paletas 0/3/6 de `UI_O_1P_game_in_o_ud_ncl.bin`, en las posiciones de la OAM del juego.
- La pantalla para elegir el ROM es la única interfaz propia (antes de tener el ROM no hay gráficos
  que usar); con el ROM guardado se salta y se entra directo al nivel.
- Monedas estrella (sprite 235, número en el nibble bajo del byte 3 de sus datos): modelo original
  `enemy/coin.nsbmd` con su mapeo de reflejo (generación de coordenadas por normales). Hay 3 en el
  1-1: dos en la zona principal y una en `A01_3`.
- Banderín de mitad de nivel (sprite 132): modelo y animación originales `enemy/s_flag`; fija el punto
  de control.
- Sprites 45, 117, 155, 198, 199 y 264: en el juego original no se ven (controladores invisibles).
- Animación de tiles (`BG_ncg/d_2d_TEN_A_J_jyotyu_ncg.bin`): monedas, bloques "?" y destello de los
  ladrillos con los tiempos medidos en el juego original (moneda 8-8-8-8, "?" 12-8-8-8, ladrillo
  56-6-6 fotogramas).
- Falta el parpadeo/expresiones de Mario (`mario_LZ.bin`, animación de textura BTP0) y el sonido.
- Tuberías: como en el DS, no son tiles del nivel sino polígonos con las texturas originales de
  `polygon_unit/I_dokan.nsbtx` (boca `I_do_lu/ru`, cuerpo `I_do_ld/rd`). Aún no llevan a la zona
  secundaria (`A01_2`).
- Bandera de la meta: modelo y animación originales (`obj_goal_flag`); baja cuando Mario toca el mástil.
- Contenido de bloques comprobado en el juego original (melonDS): "?" 64 = Superchampiñón,
  71 = moneda, 77 = Megachampiñón; ladrillos 84/85/86 = una moneda; bloques ocultos = moneda.
  Los ladrillos 81 y 83 no se pudieron alcanzar en la prueba y quedan como ladrillo normal.
- Megachampiñón: modelo original `enemy/obj_big_kinoko`, se queda sobre el bloque como en el DS.
- Mega Mario: modelo de Mario grande a ~150 px de alto, ~15 s (1,5 s de crecimiento, 3 s de parpadeo),
  invencible, rompe bloques y derriba enemigos al tocarlos (medido en el original).
- Punto de control: provisional a mitad del nivel. Monedas estrella, Megachampiñón y sonido: pendientes.
- El selector de archivo en web (JavaScript) no se ha probado en navegador; el de escritorio y
  arrastrar el archivo sí funcionan.

## Exportar
`export_presets.cfg` trae "Web (YouGame)" y "Linux" con `exclude_filter` que deja fuera
`assets/rom_extract_private`, `assets/MarioVsLuigi`, `assets/MMIM`, `assets/characters` y las escenas
viejas que los usan. Un PCK de prueba pesa ~170 KB y no contiene gráficos ni niveles del juego.

## Doble salto y congelación al morir (medido en melonDS)
- Doble salto: pulsar A ≤ ~10 fotogramas tras aterrizar con velocidad > 1,5 px/f.
  vy inicial 3,9375 px/f (misma gravedad que el salto normal); animaciones `2jump1`/`2jump2` a 0,5.
- Pulsar 12+ fotogramas después da un salto normal.
- Durante los 30 fotogramas de pausa al morir, todo el nivel queda congelado (enemigos, objetos, monedas).
- Triple salto: ventana de 7 fotogramas tras el aterrizaje (medido); ventanas de 8 y 9 fotogramas coinciden con el
  original en 330 fotogramas (arnés `tools/emu/harness`, `tj.py`). Con 7 fotogramas bajo el borde de un bloque ?
  (x ≈ 304, y ≈ 448) el original no golpea el techo y el port sí: pendiente (el sensor de la cabeza en reposo
  mide x−2..x+1, pero comprobarlo con la x nueva rompe las partidas 1 y 2).

## Tuberías y sala secundaria (medido en melonDS)
- Entradas del curso: +8 número, +9 zona destino, +12 entrada destino, +14 tipo, +15 ajustes (0x80 = solo salida).
- Tubería hacia abajo (tipo 3): Mario se centra a 1 px/f en x = entrada + 12 y baja 34 px a 0,75 px/f.
- Tubería lateral (tipo 5): avanza a 0,75 px/f hasta x = entrada + 16.
- Tras meterse: 3 fotogramas, cortina ondulada de 31 fotogramas, 39 en negro y cambio de zona.
- Al llegar: la pantalla se descubre en 31 fotogramas y Mario sale a los 73 (techo: baja 22 px; suelo: sube 34 px).
- Zona 3 (A01_3): tilesets jyotyu con paleta `_B` + `I_M_chika3`, fondo `back_chika3_R` (paletas comprobadas en VRAM).
  Ahí está la tercera moneda estrella (índice 1). La salida lleva a la entrada 5 de la zona 1.

## Otros valores medidos
- Reloj: baja 92/4096 por fotograma y se muestra redondeado hacia arriba.
- Puntos: moneda 100, moneda estrella 1000, pisotón 200 (cadena 400, 800, 1000, 2000, 4000, 8000).
  Cifras con `obj/I_score_l_ncg.bin` (16×16, paleta de objetos 0): 40 fotogramas, suben ~25 px.
- Pisotón: rebote de 3,9375 px/f con gravedad normal; el Goomba se pisa cuando los pies de Mario bajan de ~20 px sobre el suelo.
  El Goomba aplastado se queda ~40 fotogramas.
- Rotaciones de las animaciones (NSBCA): el bit bajo del quinto valor es el signo de la tercera componente
  (antes se adivinaba; ahora es exacto). Corrige las piernas del Koopa.
- Koopa: se apoya por su origen (pies), 1:1, ~27 px de alto como en el original.

## Qué es 2D y qué es 3D en el original (comprobado en la OAM de melonDS)
- Sprites 2D (OBJ 8 bpp): Goomba (`obj/I_kuribo256_ncg.bin`, 32×32, 8 fotogramas × 4), Koopa y caparazones
  (`obj/I_nokonoko256_ncg.bin`, 16×32, 16 fotogramas × 3; caparazón 16×16), paleta `obj/I_enemy_ncl.bin`
  (0 verde, 1 rojo, 2 azul). Puntos (`I_score_l`), marcador, champiñón, trozos de ladrillo.
- 3D: Mario, moneda estrella. Monedas y bloques son tiles del fondo.
- Pendiente de comprobar en la OAM: banderín de mitad, bandera de meta y Megachampiñón (ahora en 3D).

## Partida completa comparada fotograma a fotograma (noviembre)
Se grabó en melonDS una partida del 1-1 de inicio a meta (`port_tests`, entradas en el registro de pruebas)
y se repite en el port con las mismas entradas. Coincide al píxel hasta x ≈ 3020 (fotograma 1217 de ~1700).
Correcciones medidas en esa partida:
- Carrera: 0,0234375 px/f² de aceleración por encima de 2,25 px/f. Salto a velocidad máxima: 3,9375.
- Doble salto solo tras aterrizar de un salto (no de una caída).
- Cámara real (RAM 0x2085ab4): no se mueve hasta que Mario pasa de 128 px, lo alcanza a velocidad + ~1,34 px/f
  y lo mantiene a 96 px del borde. Límite izquierdo = vista del curso (48 en el 1-1).
- Enemigos: aparecen a 54 px del borde de la pantalla de la DS y no se mueven en ese fotograma.
- Mario pequeño: pie ±3 px (aterrizar, pendientes), ±5 px para seguir de pie en un borde, lados ±7 px entre 4 y
  12 px sobre los pies, cabeza ±3 px solo para el techo, alto 16 px.
- En el aire se mueve primero en vertical y luego en horizontal. Borde de bloque a ≤4 px de los pies: lo sube encima;
  si venía de debajo cayendo, anula la velocidad y la bloquea 6 fotogramas.
- Salir andando de un borde: baja 2,34375 px, luego 4 fotogramas a 0,34375 px/f y gravedad normal.
- Tras chocar con el techo, el primer paso de caída usa 0,34375.
- Pendientes: se siguen con el centro (superficies bajadas 3·pendiente px); cuesta arriba −0,1 px/f por fotograma
  y avance = velocidad·cos.
- Deslizar por pared: 2,5 px/f; dura 8 fotogramas más al acabarse la pared.
- Koopa rojo: da la vuelta cuando su centro llega al borde; los bloques ocultos no cuentan como suelo.
- Pisotón: se comprueba al principio del fotograma; caja del Goomba 14×16,25 px. Rebote 3,9375 con las reglas de salto.
- Monedas: se cogen en el mismo fotograma; la moneda de un bloque se cuenta 29 fotogramas después.
- Cabeza dentro de un bloque tras avanzar: baja a Mario hasta su parte de abajo y cuenta como golpe (sale la moneda).
- Enemigos: el choque se mira tras moverse Mario (puntos ese fotograma, rebote al siguiente).
- Monedas: sensores en los pies, centro de la cabeza, ±7 px a 11 px y ±8 px a 8 px sobre los pies.
- Meta: agarra el mástil con el centro a 6 px (se pega al siguiente fotograma), 120 fotogramas agarrado,
  salto 1,5/4,5 px/f con gravedad 0,25; a los 112 fotogramas de aterrizar el reloj baja 3 unidades por
  fotograma (50 puntos cada una); a los 183 anda a 1,5 px/f hasta la puerta (+216 px).
Resultado: la partida completa coincide con el original en posición (< 0,1 px) y en todos los puntos hasta el castillo.

## Segunda partida comparada: Mario grande (noviembre)
Champiñón, daño (encoge), cadenas de saltos y mástil cogido a media altura. Coincide en posición hasta el castillo
y la puntuación final es idéntica (21 350). Medido en esa partida:
- Champiñón: 14 fotogramas dentro del bloque, sale a 0,3125 px/f, anda a 1 px/f; +1000.
- Daño: grande → pequeño con 44 fotogramas de pausa del mundo; el reloj NO se para durante la pausa.
- Monedas con Mario grande: cabeza a 27 px de los pies y sensores laterales (±7) a 18 px.
- Mástil: en el aire se agarra con el centro a ~2 px (en la base, a 6). Se queda quieto 20 fotogramas y luego
  baja a 1,5 px/f. Puntos por franjas de 16 px desde la base: 100, 200 (medidos), luego 400, 800, 1000, 2000,
  4000, 8000 (serie del juego, sin medir).
Pendiente de afinar: algunos puntos de monedas/pisotones llegan 1–2 fotogramas antes o después (el total es igual)
y un salto en el fotograma 1641 sale con 3,84375 en vez de 3,90625 (deriva de < 1 px que se corrige al aterrizar).

## Partidas 3, 4 y 5 (caparazón, Mega Mario, tubería) — noviembre
Las cinco partidas grabadas en melonDS se repiten en el port con las mismas entradas:
1 (pequeño) y 3 (caparazón) coinciden en todo; 2 (grande) coincide en posición y puntuación final;
5 (tubería) coincide hasta caer al vacío en la sala secundaria; 4 (Mega) va muy cerca (ver abajo).

Medido y aplicado:
- Caparazón: tras pisarlo sigue 2 fotogramas a 0,5 px/f y luego la velocidad se divide entre 2 cada
  fotograma hasta < 1/16. Patada +200 (sale a 3,25 px/f el fotograma siguiente; caja ±6 px). Cae del
  borde por el centro (horizontal y luego vertical), gravedad 0,1875 (primer paso 0,8125), máx. 4.
  Sensor lateral bajo (pasa bajo ladrillos con los pies 9,2 px por debajo). Contra otro enemigo (cajas
  ±8/±7): +200 (cadena ×2) y sale despedido a 1 px/f con vy −3 y gravedad 0,1875.
- Koopa rojo: se para 10 fotogramas en el borde antes de girar.
- Enemigos: aparecen mirando hacia Mario; a más de 96 px fuera de la pantalla se congelan y 18
  fotogramas después desaparecen y su punto vuelve a estar disponible. Mientras Mario entra o sale de
  una tubería no se mueven.
- Cámara hacia la izquierda: deja a Mario a 160 px del borde izquierdo; velocidad que sube hasta la de
  Mario + 0,875 a 0,109375 px/f² (aproximación, error medio < 1 px); posición entera.
- Mario: soltar Y en el aire no frena; el fotograma del salto no frena como en el suelo; en el aire,
  empujar hacia el otro lado frena 0,0703 px/f. Empujando una pared la velocidad vuelve a 0. Cayendo
  contra una pared que solo toca la parte baja del sensor y en la que se metería > 1,5 px: velocidad
  0,0703 durante 6 fotogramas (no se pega). Deslizar por pared: frena 0,34375 px/f por fotograma hasta
  2,5; no se desliza con el suelo a menos de 16 px. Bajar de un borde: asimétrico (cae con el borde a
  4,5 px a su derecha). Rozar un bloque con la cabeza a < 1 px/f no lo golpea; una moneda encima de un
  bloque golpeado salta y se cuenta 30 fotogramas después.
- Megachampiñón: aparece encima del bloque 14 fotogramas después del golpe, espera 102 y salta a
  1 px/f (vy 2,0 al tocar suelo). Al cogerlo, 97 fotogramas de pausa (escala 1→7 a 0,08813/f), +1000
  al acabar; dura 840 fotogramas; vuelta a grande con 62 fotogramas de pausa (7→2 a 0,08325/f).
  Mega: caja 105×48, acelera 0,0703 hasta 0,5 y 0,04296875 hasta 3,0, salto 7,25 (7,28125 a 3,0),
  gravedad 0,25 subiendo con salto pulsado (vy > 2,5) y 0,34375 si no; rompe ladrillos (+10) y
  bloques, aplasta enemigos (+200) y rompe tuberías (trozos `obj/I_dokan_hahen_ncg.bin`). Al caer
  sobre bloques se apoya 3 px dentro y se hunde 0,34375 px/f 4 fotogramas.
  Pendiente: en el original también rompe la escalera del final; el medidor de la parte de arriba no
  se ha localizado en la ROM (no es OBJ; es una capa de fondo).
- Tubería: si Mario está a ≤ 3 px del centro no se centra; empieza a bajar 2 fotogramas después de
  pulsar abajo. Llega a la otra zona en el mismo fotograma que el original (la recarga de la escena
  gasta 2 de los 39 fotogramas en negro).
- Muerte: caída al vacío con los pies a 54 px bajo el fondo del nivel (se queda quieto). La cortina
  empieza 118 fotogramas después de morir por un enemigo (131 al caer), se cierra en 24 y la pantalla
  queda negra 78. Silueta de Bowser original: textura A3I5 de 64×128 en `enemy/window_LZ.bin`
  (LZ, NSBMD, byte 13212), espejada a 128×128, en un cuadrado centrado que mide 288 px y encoge
  12 px por fotograma (polígonos 3D del original capturados en melonDS); fuera, negro.

## Pantalla inferior
Debajo del juego, como en la DS (Tab la oculta o la muestra): fondo y panel de
`uiStudio/d_2d_UI_O_1P_game_in_*` y objetos de `UI_O_1P_game_in_d_ncg` (W1-1, vidas, progreso con la
línea del curso y el castillo, puntuación inclinada, caja de objeto). Posiciones de la OAM del juego.
El icono de progreso va de x = 19 (Mario en 231,9) a x = 166 (Mario en 2975,6).

## Sonido
`sound_data.sdat` de la ROM: música (SSEQ) y efectos (SSAR) con los bancos SBNK y las muestras SWAR
(PCM8/PCM16/IMA-ADPCM) y los canales PSG/ruido. Secuenciador como el del DS (≈191,76 Hz, ADSR y tabla
de decibelios, portamento, barridos, modulación, variables y condicionales); cada voz es un
AudioStreamPlayer con su panner.

Comprobado contra el original en melonDS (registros del SPU, mezcla antes de la captura y canales solos):
- La música del 1-1 es **BGM_CHIJOU_CONT** (tempo 200), no BGM_CHIJO (116, que sonaba lento y distinto):
  es la secuencia que el juego tiene cargada en RAM. Con ella el espectro medio coincide banda a banda.
- Meta: BGM_COURSE_CLEAR (no BGM_GOAL_FANFARE2). SE_SYS_GOAL_FLAG se suelta a los 71 fotogramas, la
  fanfarria entra a los 100 y la voz SE_VOC_MA_WIN a los 234. Al tocar la meta la música no se corta:
  se libera en ~11 fotogramas.
- Canales 1 y 3 del SPU: no es reverberación; el juego captura la mezcla y la reproduce tal cual (la
  respuesta es plana, solo ganancia). Nivel final ajustado con OUTPUT_DB (−5,2 dB).
- PSG: el SPU no interpola, así que la onda cuadrada de 8 pasos se guarda con cada paso repetido 32 veces;
  sin eso Godot la redondeaba y salía un zumbido grave bajo el sonido de la bandera.
- Notas de duración 0 (sin ligadura) suenan hasta el final de la muestra (la voz de Mario); las ligadas
  se sueltan al acabar la pista. Efectos que se detienen desde el juego se liberan, no se cortan.
- El salto (SE_PLY_JUMP) coincide en tono (barrido 672→880 Hz) y envolvente dB a dB con el canal solo
  del original.

## Efectos y estéreo
- Humo `obj/I_kemuri_l_ncg.bin` (4 imágenes 32×32, 8 bpp, paleta de objetos 1) al derribar enemigos;
  destellos `obj/I_obj_kira_ncg.bin` (paleta 3) al salir objetos, monedas de bloque y moneda estrella.
- Sonido con panorámica (pan de la pista + pan del instrumento), un bus con panner por voz.

- Pantalla inferior: monedas estrella recogidas con `UI_O_1P_game_in_d_ncg` (tiles 436+, 32×32, paleta 2) en los tres huecos.

- Medidor de Mega Mario con los objetos originales de `UI_O_1P_game_in_u_ncg` (32×16, paleta 1): fondo
  tiles 88/96, casillas tile 104 + 8·estado (21 estados) en x = 70 + 23·i, y = 3. Faltan los extremos
  redondeados con borde gris (no se han encajado). Ritmo de llenado sin medir (1 por cosa rota).

## Comprobado con el arnés melonDS (diciembre)
- Banderín de mitad: en el original no hay banderín en el nivel; el icono del mapa (bandera con champiñón rojo) aparece
  al pasar el punto y coincide con el del port. Bandera y castillo de la meta: coinciden visualmente (fotogramas 2150/2200).
- Rótulo de la pantalla inferior: ahora "W<mundo>-<nivel>" según la zona (dígitos 1-8: tile 26 + 4·(n-1), paleta 6).
  Torres, castillos y barcos conservan el rótulo anterior (sin comprobar en el original).
- Sala A01_2: no la referencia ninguna entrada del 1-1 (inventario: "no usada").
- Sin medir: escalera final del Megachampiñón, medidor, cadena de pisotones 800-8000 (el contador de 0x21b7194 no es
  el de la cadena), puntuaciones 4000 y 8000.

## Megachampiñón: partida grabada 4 (`pruebas_melonds/cmp_m4.py`)
Ahora coincide con la ROM en X/Y de Mario dentro de 3 px hasta el fotograma 1195 y de 8 px en los 1500 (antes se separaba en el 520). Medido:
- Frenado en el suelo contra el movimiento: 0,035 → 0,078 → 0,078 → 0,1875 px/f; al cambiar de lado 0,078 → 0,035 → 0,035. El salto usa la velocidad previa.
- El champiñón se registra 2 fotogramas después de tocarlo.
- Monedas: Mega las recoge con caja ±20 × 105; dan +100. Bloques rotos (ladrillo, ?, con contenido): +10, 2 fotogramas después; el bloque del propio Mega y los ocultos, 0. Enemigo tocado: +200, 1 fotograma después.
- Romper un bloque que está a la altura del cuerpo deja la velocidad en 2,75 px/f como máximo (3 fotogramas después).
- Caer sobre una tubería: se apoya 3,25 px dentro, luego +2,34375 ×2 y +0,34375 ×4 px/f.
- Medidor (leído de la ROM fotograma a fotograma): cada bloque o enemigo +1 paso, tubería de lado +10; se muestra 4 fotogramas después y sube 1 paso cada 2. Casilla llena = verde (paleta 3), en curso = naranja (paleta 1).
- Fin del Mega: el medidor se cambia por tantos 1-UP como casillas (redondeando hacia arriba, máx. 5) durante unos 150 fotogramas y Mario gana UNA vida (con 3 iconos, la ROM sube de ×5 a ×6).
- Mega pasa de largo la bandera de meta y se queda contra el muro del final (4271): no hay escalera en el 1-1.
Sin resolver: caída sobre bloques (en 1128 la ROM se apoya 4,7 px dentro y el port 3), subida del medidor en los últimos 60 fotogramas, las puntuaciones 4000/8000 y la cadena de pisotones.
Dirección útil: temporizador del Mega en 0x208b334 (baja 1 por fotograma desde 840).

## Parpadeo de Mario tras un golpe (partida b2, golpe en 635; mide la ROM con replay_orig.py y SHOTS fotograma a fotograma)
Tras la pausa del golpe: 3 fotogramas de espera, oculto 3, luego alterna 4 visible / 4 oculto durante 92 fotogramas y por último
2 / 2 hasta el fotograma 125 (en total 125 de parpadeo). El port coincide en los fotogramas 680–802 y se desvía unos 4 al final.
## Cadena de pisotones
La ROM guarda la tabla 100, 200, 400, 800, 1000, 2000, 4000, 8000 en 0x20c2078 (32 bits). El primer pisotón medido da 200, así que
el contador empieza en 1; el port ya usaba 200…8000 y ahora el siguiente pisotón de la cadena da un 1-UP (no medido, es el comportamiento
habitual de la serie). No encontré la dirección del contador (probé 174 candidatos).

## Poderes de Mario vs Luigi añadidos (Mini, Hélice, Martillo)
Valores leídos de los assets Quantum de MvL 2.2.0.1 (`datos_mods/MVL_VALORES.md`, ildump de `Projectile.InitializeHammer`
y `HandlePowerups`). Martillo: v0 (3,8822; 14,4888) u/s, g 37,512, volea de 2, 6 f de retardo, 75 f de pausa, máx. 6.
Hélice: lanzamiento 6 u/s (60 f; pleno hasta t=0,4 y luego lineal a 0), caída lenta 3,0762 u/s, taladro con ↓.
Mini: hitbox 9 px, escala 0,5, gravedad ×0,75, caída máx. ×0,6, muere de un golpe. Prueba: `port_tests/powers.tscn` (POWER=...).
Los sprites (mini_mushroom, hammer_suit, propeller_N, reserve_*) los importa `import_mod_assets.py` (requiere repetir GENERAR.bat);
sin ellos el objeto se ve sin gráfico. Reserva (tecla E) incluye los tres. Regresión melonDS idéntica.

### Modelos de Hélice, Martillo y Mini (extraídos de MvL)
`import_mod_assets.py` ahora saca de MvL: texturas `mvl_all_hammersuit/propellersuit`, piezas rígidas (casco y caparazón del Martillo en
`head`/`spin`, gorro y hélice en `head`), clips `propeller_up`/`propeller_flail`, la malla 3D del martillo lanzado y los sprites de
ítem/reserva. La vista (`mario_model_view.gd`) usa un modelo por poder; la hélice gira según el estado. Mini usa el Mario pequeño a escala 0,5.
Para leer los assets sin stripping se usó UnityPy moderno + `tpk_ar` (necesita `lzma.tpk` real, no el puntero LFS).

### Animaciones y sonidos de los poderes de MvL (Animator `LargeMario`)
Hélice: `drill`→`spin_jump2` (↓ en el aire), `propeller_up` (sube/gira), `propeller_flail` ×2,5 (cae). Mini: `mini-falling`→`zero_g_jump2`.
Martillo: agachado usa `crouch_hammersuit_timings` (HammerTuckShell visible; casco y caparazón de la espalda ocultos).
Sonidos extraídos: powerup, powerup_reserve_store/use, hammer_throw, hammersuit_bounce, propellermushroom_start/spin/drill/kick,
minimushroom_collect/jump/groundpound/waterwalk, drill, block_powerup. (`propellermushroom_spin` solo se decodifica con fmod en Windows.)

### Animator de MvL portado tal cual (sustituye la lógica propia)
`unity_animator.gd` interpreta `mvl_animator.json` (controlador LargeMario + override SmallMario): estados, Any State,
selectores de submáquina, condiciones, exit time, duración fija/normalizada, offset, interrupciones, velocidad por parámetro
y la capa "Additional Object Toggles". Parámetros como MarioPlayerAnimator.UpdateAnimatorVariables. Se usa con hielo,
caparazón, martillo, hélice y mini. Clips a su tiempo nativo (sin estirar a la DS).
Datos exactos de MvL (IL + assets): física de la hélice (HandlePowerups/HandleGravity/HandleTerminalVelocity/taladro),
gravedad, salto y caja del Mini, volea de proyectiles, bola de hielo (Projectile.Initialize/ProjectileSystem),
giro del martillo (Animator Hammer, HammerSwing ×2), aspas (PropellerSpinner −300/−2500 °/s, 1200 °/s²),
objetos por poder (PowerupVisuals.AdditionalGameObjects), escala del Mini 0,5. Constantes en datos_mods/mvl_physics.json.
Quitados por inventados: trozos de hielo, sonido de giro cada 20 f, gravedad/caja del Mini a ojo, gorro sin gorra.

### Orientación del modelo con los poderes de MvL (fuente pública de MvL, MarioPlayerAnimator.cs)
SetFacingDirection/InterpolateFacingDirection portados: ángulo 67,5° (90° caparazón, 78,75° Mega), giro continuo con la hélice
(−1200 − 1400·lanzamiento − 900 taladro + 700 al caer sin giro °/s), giro del caparazón (2010,9 × |vx|/5,625), media vuelta
instantánea al derrapar, y RotateTowards a 2000 °/s en el resto. Parámetros facingRight/inShell/velocityX revisados contra la fuente.
El importador avisa si no puede leer el Animator (antes fallaba en silencio y los poderes quedaban sin animación).

### MMIM como referencia (elegido por el usuario)
El importador saca del MMIM: su Animator `LargeMario` (68 estados) con todos sus clips horneados (grandes sobre
`mario_model_mg.001`, pequeños de su override SmallMario sobre `small_model.001`) → `mmim_animator.json` y anims
`mmim`/`mmim_small`; los objetos de cada poder (hammer_helmet, hammer_shell, PropellerHat polygon0.001 + aspas
polygon3.001, blue_shell, cloudhat, builderhat, superhammer, boomerang, beewings…) y los trajes `mmim_body_N.png`
(grupo de `mario_big` según PowerupState). La vista usa ese Animator para hielo, caparazón, martillo, hélice y mini,
con UpdateAnimatorStates / HandleAnimations del Assembly-CSharp del MMIM (ángulos 113/247, giro de hélice
−1200−2000·t−1100+800, aspas ±1800 °/s² entre −2500 y −300). Pendiente: física de esos poderes según el MMIM.
El repositorio de MMIM solo tiene README; el fork de MvL de MiiBumm es MvL normal (la rama 1.7.1.1 sirvió de guía).
