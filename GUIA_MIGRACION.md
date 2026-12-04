# Guía para continuar el port (para otra IA o persona)

Port de **NSMB DS "Vanilla Deluxe" a Godot 4.7.2**, fiel al original, con poderes y modelos de
**Mario vs Luigi (MvL)** y **MiiBumm's Mega Item Mod (MMIM)**. Este paquete solo trae código y
herramientas: **ni la ROM ni los recursos de los mods van incluidos** y no deben distribuirse.

## Qué necesita el usuario (de su propia copia)
- ROM de NSMB (USA). Se carga en ejecución (`scenes/port/rom_loader.tscn`, escena principal);
  en pruebas con la variable `FIXTURE=/ruta/rom.nds`.
- Recursos de los mods en `mod_assets/` (con un `.gdignore` dentro), generados con
  `python3 tools/import_mod_assets.py <carpeta MvL> <carpeta MMIM> mod_assets`
  (UnityPy; los sonidos FSB5 Vorbis se decodifican con `tools/fsbvorbis.py` usando libvorbis del sistema).
  También se buscan en `$MOD_ASSETS` o `user://mod_assets`. Sin ellos el juego usa lo del DS.
- Opcional: archivos de NSMB Wii en `WII_DIR` (iconos de reserva estilo Wii).

## Dónde está cada cosa (`scripts/port/`)
- `mario.gd`: física de Mario (medida 1:1 contra melonDS), poderes `fire`, `ice`, `leaf`, `blue`
  (caparazón azul), reserva, coletazo, planeo, caparazón (`_shell_step`).
- `mario_model_view.gd`: modelo 3D. Base = modelo y animaciones de MvL (`PortUnityAnim`,
  `unity_anim.gd`); tanuki = modelo de MMIM con bufanda, guantes y cola; fundidos del tanuki con los
  tiempos del Animator de MMIM; parpadeo y ojos de muerte de MvL; caparazón en el hueso `spin`.
- `iceball.gd`, `ice_block.gd`: flor de hielo con valores de MvL (velocidad 4,25 vs 6,5, gravedad ½,
  bloque 3 s, el fuego no lo rompe).
- `items.gd`, `wide_hud.gd`, `world_1_1.gd` (tecla E: cambia el objeto de reserva).
- `nds_sound.gd`: sonido del DS (SSEQ/SWAR) y `mod_se()` para efectos de los mods.
- `mod_assets.gd`: carga de `mod_assets/`.
- Conversión de unidades MvL/MMIM → DS: 1 unidad = 32 px, 60 fps.

## Herramientas (`tools/`)
- `import_mod_assets.py`: extrae modelos, animaciones, texturas, sprites y sonidos de los mods.
- `fsbvorbis.py`: FSB5 Vorbis → WAV sin paquetes extra (algunos clips a baja frecuencia no se pueden).
- `ildump.py`: desensamblador IL mínimo para leer constantes del código de MMIM
  (`python3 tools/ildump.py Assembly-CSharp.dll PlayerController [filtro]`).

## Pruebas
- `port_tests/power_test.tscn`: hielo, tanuki y (con `SHELLTEST=1`) caparazón azul. Ejecutar con
  `FIXTURE=rom.nds xvfb-run godot --path . res://port_tests/power_test.tscn`.
- `pruebas_melonds/verify_all.sh`: comparación 1:1 con trazas grabadas en melonDS (rutas absolutas
  `/home/claude/test`: ajustarlas). Resultado esperado:
  `run1 scores equal True`, `run2 final` iguales, `mario diff frames [] 0 of 1100`,
  `run5 first diff [1280, ...]`. Cualquier cambio debe mantener esto.

## Reglas que pidió el usuario
- Fidelidad al original; usar recursos originales, no pintar texturas; no inventar resultados.
- Recursos de Wii, MvL y MMIM solo desde la copia del usuario, nunca empaquetados.
- Verificar que todo funcione antes de entregar. Respuestas en español y breves.

## Pendiente
- Vuelo estilo NSMB2 (decidir si con la copia de NSMB2 del usuario o con animaciones existentes).
- Bloque de hielo: ahora al romperse mata al enemigo; en MvL lo suelta vivo (el usuario elige).
- Espera entre coletazos de MMIM (0,5 s o 0 según el caso, sin confirmar); volumen de efectos a oído;
  giro del caparazón a ojo; icono de reserva del caparazón aún es el modelo del DS.
- Sonidos no decodificables: `tanookichange` y otros a baja frecuencia.
- Escenas antiguas (`scenes/level1.tscn`, `character_select`, `mario_preview`…) usaban carpetas de
  recursos que no van en este paquete; el port real es `scenes/port/` + `port_tests/`.
