# Reglas permanentes — NSMB DS Vanilla Deluxe (Godot 4.7.2)

- Motor: Godot 4.7.2, GDScript. No cambiar de motor. Escena principal: `scenes/port/rom_loader.tscn`.
- Todos los recursos salen de la ROM del jugador en tiempo de ejecución (`scripts/port/rom_store.gd`).
  Nada de la ROM ni extraído de ella va al repositorio ni a builds públicas (`generated/` está ignorado).
- Un solo cargador para todas las zonas: `NsmbLevelBuilder.config_for(zona)` + `world_1_1.gd`.
  Nunca programar un nivel a mano.
- Actores por número de sprite original en `data/actor_registry.json` (kind + params) y
  `scripts/port/actors/actor_registry.gd`. Estados: pendiente / importado / jugable / verificado.
  Un actor desconocido no se sustituye por otro: se marca.
- Prioridad por amplitud: la cola `generated/priorities.csv` manda. Verificar a fondo solo sistemas
  base y actores frecuentes.
- Antes de dar algo por hecho: ejecutarlo (`tools/regresion.sh` 14/14, `tools/niveles.sh N`).
- Flujo y herramientas: GUIA_RAPIDA.md. Plan: PLAN_OPTIMIZACION.md. Código: INDICE.md.
- Solo recursos dados por el usuario (ROM, MMIM, Wii, MvL); MMIM manda en animaciones.
- `legado/`: prototipo anterior, Godot lo ignora; no usar.
- Commits pequeños. Respuestas cortas en español.
