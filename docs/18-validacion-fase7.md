# Fase 7 — Guardado, optimización y compatibilidad: entrega y validación

Estado: entregada, pendiente de aprobación. Fases 0–6 aprobadas.
Sin campaña completa ni dragón final (Fase 8). Sin Godot en la
máquina de desarrollo: la lógica de guardado se probó de verdad en
el espejo Python con ida y vuelta exacta; lo que solo el motor
puede probar (FileAccess real, rendimiento en dispositivo,
exportación) queda documentado como limitación, no afirmado.

## 1. Guardado completo versionado

### Formato (v2)
Archivo JSON por ranura en `user://saves/`:

```json
{"format": "mines-and-kingdoms-save", "save_version": 2,
 "metadata": {...}, "checksum": "<sha256 del payload canónico>",
 "payload": {"sim": <grafo codificado>, "presentation": {...}}}
```

- **Códec de grafo controlado** (`src/save_system/save_codec.gd`,
  espejo `tests/reference/save_reference.py`): serializa el estado
  completo de la sim — semilla, mundo, tablero
  (revelado/banderas/peligros), economía, edificios con
  nivel/obra/daño, trabajadores y tareas, ejército con experiencia,
  enemigos y oleadas, fauna, mazmorras (estado, interiores,
  expedición activa), cartas (mazo/mano/descarte/draft), reliquias,
  progresión/objetivos/renombre, tick y RNG de simulación — con
  lista blanca de clases (nada de deserializar tipos arbitrarios),
  identidad compartida preservada (`$id`/`$ref`: `sim.grid` sigue
  siendo `game.grid` tras cargar), claves enteras de diccionario
  preservadas, `StringName`/arrays empaquetados/`Rect2i` con
  etiquetas propias.
- **Transitorios excluidos** y reconstruidos al cargar: eventos
  pendientes, cachés de celdas de edificio/puerta, oyentes del
  banco de recursos, vecinos del tablero. `elevation`/`moisture`
  del mundo (solo presentación tras generar) se cuantizan a
  millonésimas; ninguna regla los lee.
- **Integridad**: SHA-256 sobre el JSON canónico del payload
  (claves ordenadas, sin espacios). Rechazo con motivo legible:
  `corrupt_json`, `unknown_format`, `version_future`,
  `version_unsupported`, `invalid_structure`,
  `checksum_mismatch`, `unknown_class`, `invalid_reference`,
  `slot_empty`, `invalid_slot`. Nunca se inventan datos.
- **Migración v1→v2 probada**: un guardado v1 simulado (sin
  metadatos/checksum y sin los campos posteriores de la sim) se
  migra rellenando valores por defecto documentados, se marca
  `migrated_from: 1` en metadatos y la partida continúa idéntica.
- **Escritura atómica con copia**: se escribe `.tmp`, el archivo
  anterior rota a `.bak` y el temporal se renombra. Si el
  principal está corrupto pero la copia es válida, cargar recupera
  la copia y la UI lo dice («recuperada de la copia de seguridad»).

### Ranuras, autosave y UI
- 3 ranuras manuales + autoguardado (`slot_1..3.json`,
  `autosave.json`), metadatos visibles en el panel: fecha,
  dificultad, semilla, tiempo de juego, oleada siguiente, nivel de
  reino y si está en mazmorra.
- **Autosave** cada 600 ticks (60 s de juego) y en eventos clave:
  inicio/fin de oleada, entrar/limpiar mazmorra, cambio de fase y
  derrota del jefe, objetivo completado y subida de nivel de reino.
  Se escribe fuera del tick (tras el lote de simulación), nunca a
  mitad de paso. También al fundar el reino, al perder el foco de
  la ventana y al cerrar el juego.
- **UI**: menú → «Cargar partida», pausa → «Guardar / cargar»,
  panel con Guardar/Sobrescribir/Cargar/Borrar por ranura;
  sobrescribir y borrar piden confirmación con segundo clic.
  **Continuar** del menú carga el autoguardado real si existe.
  Guardar dentro de una mazmorra está permitido y probado.
- Tamaño medido: partida Grande tras 600 ticks = **95 478 bytes**
  JSON; codificar 0,005 s y decodificar 0,016 s en el espejo.

### Prueba reina (ida y vuelta exacta)
`tests/reference/test_save_reference.py` (10 pruebas): simular con
órdenes, guardar a mitad, cargar y seguir = mismo estado exacto
que simular sin guardar, en los tres tamaños (24×18, 40×30,
64×48), incluida partida con expedición activa dentro de
mazmorra; identidad compartida verificada tras cargar; metadatos;
corrupción/checksum/versión futura/clase desconocida rechazados
con motivo; migración v1; ranuras/autosave/borrado/recuperación
desde `.bak`; política de autosave por periodo y eventos.

## 2. Optimización (sin cambiar reglas)

Perfilado del espejo Python, escenario de estrés Grande (todo lo
seguro revelado, 30 trabajadores, 36 enemigos):

| Medida | Antes | Después |
|---|---|---|
| Primeros 600 ticks | 2,019 s (3,37 ms/tick) | 1,309 s (2,18 ms/tick) |
| Segundos 600 ticks | 1,083 s con profiler (1,80 ms/tick) | 0,313 s (0,52 ms/tick) |
| Estrés con ejército (30 trab. + 30 unidades + 36 enemigos) | sin medida comparable | 1,191 s / 600 ticks (1,98 ms/tick) |

Cuellos de botella medidos (cProfile): actualización de enemigos,
búsqueda de rutas A* (94 074 llamadas a `is_transitable`, 57 881 a
la propiedad `building_cells`) y separación entre entidades.

Optimizaciones reales aplicadas en espejo y GDScript, con la misma
semántica exacta (orden de vecinos N/E/S/O, desempate
`(f, h, índice)`, solo mejora estricta reescribe el padre; la
suite completa sin regresión lo respalda):

- Caché de celdas de edificio y de puerta con invalidación al
  colocar/retirar/completar (antes se reconstruían por llamada).
- A* con referencias locales, transitable en línea, vecinos
  manuales y coordenadas de destino precalculadas
  (`src/workers/pathfinder.gd` y espejo).
- Separación con listas locales de posiciones y pre-chequeo por
  eje, mismo orden de pares y secuencia de empuje.
- Tabla de coste de entrada por bioma como tupla constante.

Partida temprana (generación + 600 ticks): 24×18 → 0,050 s +
0,017 s; 40×30 → 0,149 s + 0,021 s; 64×48 → 0,456 s + 0,025 s.

Presentación: culling por cámara y presupuestos por calidad de
Fase 6 verificados estáticamente (partículas 0/90/220, ambiente
0/20/48, textos flotantes ≤36; calidad baja sin partículas/
fantasmas/textos/sacudida). Fondos de pantalla y emblema PNG →
**WebP calidad 90**: 9,45 MB → 1,30 MB (menú 2,84→0,41 MB,
victoria 2,49→0,31 MB, derrota 2,75→0,37 MB, emblema
1,37→0,21 MB), sin pérdida visible a pantalla completa; los PNG
originales se conservan en
`assets/sprites/originales/ui_fase6_png/`.

Tamaño: proyecto 92 MB en disco. El zip de entrega y los presets
de exportación excluyen lo que el juego no usa y no se borra:
`assets/sprites/originales/` (48 MB, 164 archivos: descartados,
fuentes y PNG de UI) y hojas de contacto/escena/composición
(19 MB). Contenido jugable ≈ 25 MB sin comprimir.

## 3. Compatibilidad

- **Entrada**: ratón completo, teclado reasignable (cámara/pausa,
  Fase 6), táctil (toque, toque largo bandera, arrastre, pinch);
  emulación ratón↔táctil desactivada para no duplicar eventos.
  Viewport 1280×720, stretch `canvas_items`, aspecto `expand`,
  landscape en handheld.
- **Foco/cierre**: al perder foco se autoguardada y se pausa; al
  cerrar, autoguardado seguro antes de salir
  (`auto_accept_quit = false` + `NOTIFICATION_WM_CLOSE_REQUEST`).
- **Accesibilidad**: escala de interfaz 85/100/115/130 %
  (`content_scale_factor`), números con contraste alto (placa
  casi blanca, dígito casi negro, fuente mayor), y las opciones
  existentes de reducir sacudida/partículas/textos flotantes
  verificadas. Todo persiste en `user://settings.cfg`.
- **Iconos**: `icono_app_512.png` (proyecto), 192 y adaptativo
  432 (Android), derivados del emblema.

### Requisitos de exportación (no ejecutada: sin Godot aquí)
Presets revisados en `export_presets.cfg` para las 4 plataformas,
con `exclude_filter` de originales/contactos y versión 0.7.0.
Para exportar de verdad hace falta, con la **misma versión de
Godot 4.x** que abra el proyecto:

- **Plantillas de exportación** de esa versión exacta
  (Editor → Administrar plantillas de exportación → Descargar).
- **Windows/Linux**: solo las plantillas; salida
  `build/windows/MinesAndKingdoms.exe` /
  `build/linux/MinesAndKingdoms.x86_64`. Sin firma, Windows
  SmartScreen puede avisar la primera vez.
- **macOS**: plantillas; para distribuir fuera de tu máquina,
  firma con certificado Developer ID y notarización de Apple
  (cuenta de desarrollador), o el usuario deberá autorizar la app
  manualmente en Gatekeeper.
- **Android**: Android SDK (platform-tools, build-tools,
  platforms;android-34 o el que pida tu versión de Godot),
  **JDK 17**, rutas configuradas en Editor → Ajustes → Exportación
  → Android, y un **keystore** propio para firmar
  (`package/signed=true`, paquete
  `com.moontauk.minesandkingdoms`, arm64-v8a). Sin keystore de
  release no hay APK instalable de producción; el de debug no
  sirve para publicar. Guardar el keystore: perderlo impide
  actualizar la app en tiendas.

## 4. Pruebas ejecutadas

- Suite espejo Python completa: **256 pruebas OK** (246 de Fases
  1–6 sin regresión + 10 nuevas de guardado), 34,9 s.
- `tools/validate_fase7.py`: estructura, constantes de guardado
  espejadas GDScript↔Python, lista blanca, integración UI/flujo,
  accesibilidad, activos WebP/iconos, presets, referencias
  `res://` y suite por subprocess.
- Parser GDScript externo (gdtoolkit/gdparse 4.8.0): **52 archivos
  .gd, 0 errores de sintaxis**. No sustituye a Godot: no valida
  tipos en motor, señales, escena ni FileAccess real.

## 5. Errores encontrados y corregidos en esta fase

- La primera preparación de la prueba de mazmorra no revelaba el
  entorno de la entrada y la expedición no podía formarse; se
  corrigió la preparación (la expedición usa lógica real).
- El escenario de estrés inicial usaba ids de unidad en inglés y
  spawneaba 0 unidades; ids correctos en español (`guerrero`,
  `arquero`, `explorador`, `lancero`, `caballeria`, `mago`).
- Una línea errónea al adoptar la sim cargada conectaba una señal
  antes de desconectar; retirada.
- Las capturas de posiciones al cargar llamaban funciones
  inexistentes; corregidas a las reales
  (`_capture_combat_positions`, `_capture_dungeon_positions`).

## 6. Limitaciones reales

- Sin Godot en esta máquina: importación del proyecto, parseo/
  ejecución GDScript en motor, FileAccess real en `user://`,
  layout del panel de ranuras, escala de UI en pantalla,
  rendimiento en dispositivo y exportaciones quedan por verificar
  en la primera apertura en Godot. Si el motor marca errores,
  pásalos literales y se corrigen sobre esta misma base.
- El códec GDScript espeja el formato probado en Python, pero su
  ejecución en motor (propiedades de script, arrays tipados,
  Marshalls/HashingContext) no está probada hasta abrirlo.
- `elevation`/`moisture` se guardan cuantizados a millonésimas
  (solo presentación); todo lo demás es exacto.
- Animación procedural sobre pose única y audio sintetizado, como
  en Fase 6. Algunos botones densos del HUD (~40 px) necesitan
  prueba táctil real.

## 7. Qué sigue (Fase 8, no implementada)

Campaña/regiones progresivas con tutorial integrado y el dragón
como clímax, sobre esta base con guardado. No se avanza sin tu
aprobación de la Fase 7.
