# Migración completa a Godot

Godot será el runtime principal de esta versión. Los recursos extraídos de
MMIM y Mario vs Luigi están copiados en `assets/` y pueden importarse como OBJ,
PNG y sprites.

## Sistemas incluidos

- jugador y movimiento 2D
- Super Hoja con planeo y cola
- Flor de Hielo con proyectil
- enemigos congelables y bloque de hielo
- estado serializable de power-ups
- campaña base de mundos 1 a 8
- modelos y sprites importados

## Sistemas en migración

- escenas de niveles y colisiones de Mundo 1 a Mundo 8
- menú Vanilla Deluxe y selección de personajes
- HUD e inventario de power-ups
- salas online, sincronización y reconexión
- guardado de campaña y opciones

La ROM se mantiene como referencia de datos del juego original. Godot ejecuta
la lógica migrada con nodos propios y no depende de los hooks de melonDS.
