# Test tool: the original next to the port

**This is not part of the game.** Vanilla Deluxe is a source port: its own C++ compiled for PC, with no emulator inside. Nothing in this
folder is built, downloaded or needed to play. It runs the original ROM in melonDS on a developer's PC and writes down what the original does
(position, timer, pictures), so that the port can be compared with it. melonDS is a separate program and is not in this repository.

The notes below are for developers, in Spanish.

## Arnés melonDS sin pantalla (BIOS libre, sin archivos de Nintendo)
Compila el núcleo de melonDS (`cmake -S melonDS -B build -DBUILD_QT_SDL=OFF -DENABLE_OGLRENDERER=OFF -DENABLE_GDBSTUB=OFF`)
y luego: `g++ -std=gnu++20 -O2 -fwrapv -DARCHITECTURE_x86_64=1 -DJIT_ENABLED -I melonDS/src -I melonDS/build/src harness.cpp
melonDS/build/src/libcore.a melonDS/build/src/teakra/src/libteakra.a -lpthread -lz -o harness`.
Comandos de script: run n | press K [n] | hold K | release K | touch x y [n] | poke addr val [bytes] | peek addr [bytes]
| dump f addr len | until addr val [max] | log f addr nwords nframes | shot f.ppm | save f | load f | frame.
Mario: 0x21b6a3c (x, y en fx32/4096). Temporizador: 0x20ca8b4 (baja 0x5c por fotograma).
`map.state` (estado en el mapa del mundo 1, archivo nuevo) se genera: título → A → A → ~40×START (intro) → A.
`replay_orig.py ROM entradas.txt N salida.txt` repite una partida; validado: X/Y de Mario idénticas en 2300 fotogramas.
