# Migración Vanilla Deluxe a Godot

## Fuente analizada

La fuente usada es `revision14-Super-Hoja-fuentes`. Contiene el host melonDS, la edición `.nddelta`, los recursos RGBA de Super Hoja y Flor de Hielo, y el código del online YouGame.

## Integrado en Godot

- Estructura base del proyecto Godot 4.
- Recursos extraídos de MMIM y Mario Vs Luigi.
- Super Hoja con planeo y ataque de cola.
- Flor de Hielo con proyectil y congelamiento.
- Enemigo congelable y bloque de hielo.
- Escena jugable `scenes/gameplay_stage.tscn`.

## Pendiente para una migración completa

La edición `.nddelta` y el código C++ de melonDS no son escenas Godot ni datos de niveles directamente utilizables. Para migrar la campaña completa hay que convertir los mapas, colisiones, actores, cámaras, animaciones, audio y menús a escenas y recursos Godot. Por eso todavía no se debe presentar este estado como los ocho mundos terminados.
