# Paquete de proyecto para continuar en Claude

Este ZIP contiene el proyecto Godot y los recursos que estaban en uso, incluidos los recursos importados de MMIM y Mario Vs. Luigi, además de la extracción local de recursos del ROM bajo `assets/rom_extract_private/`. El archivo ROM original no está incluido.

## Abrir

1. Descomprime el ZIP.
2. En Godot 4.7.2, importa/abre `project.godot` dentro de esta carpeta.
3. Ejecuta la escena principal configurada en el proyecto.

Godot reconstruirá su caché de importación al abrir el proyecto. No se incluyó `.godot/` ni un PCK compilado.

## Estado real

- Es un prototipo/migración en progreso, no una conversión completa de la campaña.
- La escena `scenes/level1.tscn` contiene una prueba de plataformas con power-ups y recursos provisionales.
- Se prepararon GLB de Mario y Luigi para mostrarlos desde `scripts/player_visual.gd`. La visualización final en la campaña aún necesita revisión en ejecución.
- `MIGRATION_STATUS.md`, `MIGRATION_BLOCKERS.md` y `MIGRATION_ALL.md` documentan alcance y pendientes.
- La carpeta `assets/rom_extract_private/` contiene archivos de recursos extraídos, no el ROM original.

## Controles anotados en el proyecto

A/D o flechas para moverse, Espacio para saltar, J para lanzar hielo y K para el ataque de cola.
