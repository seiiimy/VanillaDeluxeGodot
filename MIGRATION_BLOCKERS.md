# Estado de la reconstrucción de campaña

Se localizaron los recursos extraídos y el código de referencia del port nativo en `decomp` y `rom_extract_private`.

La conversión automática completa todavía está bloqueada por el formato propietario de los cursos y gráficos de Nintendo DS. Los cursos requieren decodificación de estructuras binarias antes de poder generar TileMaps y escenas Godot. El código C++ localizado describe la ejecución nativa de melonDS, pero no exporta escenas Godot.

La base preparada incluye catálogo de 381 cursos, recursos extraídos y las mecánicas jugables de Super Hoja y Flor de Hielo.
