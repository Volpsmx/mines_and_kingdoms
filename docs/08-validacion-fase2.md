# 08 — Entrega y validación de la Fase 2 (mundo y exploración)

**Fecha:** 2026-12-23. **Alcance ejecutado:** terrenos, biomas, mapas, recursos en el mapa, descubrimiento/niebla y generación procedural completa con validaciones, sobre el núcleo aprobado de Fase 1. Sin trabajadores, edificios ni economía funcional: los depósitos existen en el mapa, nadie los recolecta todavía (Fase 3).

## Resumen de lo implementado

- **Generación procedural reproducible** (lógica pura, sin nodos): ruido de valor fractal propio con semilla (`ValueNoise`, hash entero de red, sin ruido global del motor) para elevación, humedad y temperatura; clasificación en 9 biomas —pradera, bosque, montaña, nieve, desierto, pantano, agua, costa y río— con prioridad documentada (agua/cumbre bloqueadas, costa, nieve por frío, montaña por altura, desierto cálido y seco, pantano húmedo y bajo, bosque, pradera), de modo que nieve y desierto no quedan pegados sin banda intermedia.
- **Ríos** por descenso más pronunciado desde fuentes altas hasta agua o borde; en depresión sin salida la casilla se vuelve lago. **Conectividad garantizada:** solo la componente jugable mayor queda jugable y las bolsas aisladas se sellan como bloqueadas, así todo lo jugable y todo depósito es alcanzable desde el campamento.
- **Depósitos de recursos por bioma** (madera, piedra, hierro, oro, alimentos, cristales) con probabilidades y cantidades configurables en tabla, máximo uno por casilla, nunca en bloqueadas ni solapados con peligros.
- **Zona inicial:** campamento elegido por puntuación (pradera/bosque sin depósito, básicos y agua/bosque cercanos, lejos del borde), con madera, alimentos y piedra garantizados a radio 6 (forzados en la casilla válida más cercana si faltan) y radio 2 sin peligros. El campamento arranca descubierto con apertura en cascada.
- **Integración con el buscaminas sin romper reglas:** densidad de peligros sobre casillas jugables (12/14/15 % según dificultad), peligros excluidos de bloqueadas, depósitos, río/costa y radio inicial, primera casilla (campamento) con número 0 y tablero **resoluble por deducción** desde el campamento verificado con el solver de Fase 1. Si un mundo agota 250 intentos de peligros se regenera el mundo con semilla derivada (hasta 8 mundos); si todo se agota, la presentación pide otra semilla sin inventar un tablero.
- **Descubrimiento y niebla:** lo no descubierto no muestra terreno ni contenido; al revelar se descubre terreno/bioma/recurso y también las bloqueadas adyacentes (orilla/cumbre vista sin poder entrar). `DiscoveryRegistry` acumula biomas y tipos de recurso vistos y emite señales reenviadas a `EventBus` (`world_generated`, `biome_discovered`, `resource_discovered`).
- **Presentación:** terreno por bioma dibujado por código con variación determinista y detalle procedural (árboles, picos, dunas, charcas, olas, cauce), niebla sobre lo oculto, números en placa de piedra, iconos de recurso por forma y color, marcador de campamento, **minimapa funcional** con solo lo descubierto y rectángulo de cámara, e información de la casilla bajo el cursor en el HUD (sin filtrar lo no descubierto). Arte provisional de fase, no pixel art final.
- **Rendimiento de dibujo:** un solo `Node2D` (sin un nodo por casilla), recorte a las casillas visibles y redibujo solo tras cambios reales (en Fase 1 se redibujaba cada frame; corregido).

### Reglas de convivencia terreno/buscaminas (decisión documentada)

El diseño de Fase 0 define bloqueada como «agua profunda, montaña». En Fase 2 se interpreta así: **agua profunda y cumbres** (elevación > 0.845, bioma montaña o nieve) son bloqueadas, sin peligro y no revelables, y no cuentan como seguras para la victoria; las **laderas de montaña** son transitables y contienen piedra/hierro. **Río y costa** son revelables y nunca contienen peligro. **Depósitos y radio inicial** tampoco. El resto de casillas jugables puede contener peligro y los números siguen siendo exactamente los peligros adyacentes reales: el terreno nunca altera las reglas numéricas.

## Arquitectura y archivos creados/modificados

| Archivo | Tamaño | Qué es |
|---|---|---|
| `src/generation/value_noise.gd` | 2180 B | Ruido de valor fractal con semilla |
| `src/generation/world_data.gd` | 2443 B | Enums de bioma/recurso y datos del mundo |
| `src/generation/world_generator.gd` | 16240 B | Biomas, ríos, conectividad, recursos, zona inicial, garantías |
| `src/generation/match_generator.gd` | 2624 B | Mundo + peligros resolubles (orquestación) |
| `src/generation/board_generator.gd` | 1956 B | + máscara de casillas prohibidas |
| `src/exploration/discovery_registry.gd` | 2146 B | Registro de descubrimiento con señales |
| `src/minesweeper/minesweeper_game.gd` | — | + `from_prebuilt()` para partidas generadas |
| `src/core/event_bus.gd` | — | + señales de mundo/exploración |
| `src/world/board_view.gd` | 14506 B | Terreno, niebla, recursos, culling |
| `src/world/game.gd` | 13080 B | Generación de partida, registro, minimapa, info de casilla |
| `src/world/game.tscn` | 879 B | + nodo Minimap |
| `src/ui/hud.gd` | 2325 B | + información de casilla |
| `src/ui/minimap.gd` | 2080 B | Minimapa de lo descubierto |
| `tests/reference/world_reference.py` | 24188 B | Espejo Python de la lógica de Fase 2 |
| `tests/reference/test_world_reference.py` | 15847 B | 20 pruebas nuevas |
| `tests/reference/minesweeper_reference.py` | 15448 B | + máscara prohibida y `from_prebuilt` |
| `tools/validate_fase2.py` | 8113 B | Validador estructural + suite |
| `README.md` | 3376 B | Estado Fase 2 |

Además: contratos actualizados en `src/generation`, `src/exploration`, `src/world`, `src/ui` y `tests/`; marcador de fase actual en `docs/04-fases-y-entregables.md`; descripción en `project.godot`.

## Funcionalidades operativas

Partida completa sobre mundo procedural: al abrir se genera el mundo de la semilla, el campamento arranca descubierto con su apertura, y se explora revelando casillas con las reglas exactas de Fase 1 sobre terreno con biomas, ríos, costas, montañas y depósitos visibles al descubrirlos. Minimapa e información de casilla funcionales; cámara, zoom, marcado, modo bandera, pausa, dificultad y nueva partida como en Fase 1. La escena y los controles están escritos para Godot 4 pero **no ejecutados en motor** (ver limitaciones).

## Pruebas ejecutadas y resultados reales

Estrategia obligatoria sin Godot: espejo Python exacto de los algoritmos (`tests/reference/world_reference.py`) y suite unittest ejecutada de verdad: **46 pruebas** (26 de Fase 1 + 20 de Fase 2). Cobertura nueva: hash/ruido deterministas y en rango, misma semilla = mismo mundo completo, semillas distintas = mundos distintos, garantías en los tres tamaños, distribución de biomas en rangos sanos (30 semillas), adyacencia nieve-desierto casi nula, ríos que llegan a agua/borde, reglas de depósitos, básicos cerca del inicio, alcanzabilidad total desde el campamento, integración de partida en los tres tamaños (conteo exacto de peligros, sin peligros en prohibidas/río/costa/depósitos/radio inicial, primera casilla 0, invariante numérico intacto, bloqueadas coherentes, resolubilidad reverificada), determinismo de partida completa, `from_prebuilt` sin regenerar y registro de descubrimiento.

Mediciones reales (referencia Python, esta máquina):

- Biomas en 30 semillas 40×30: bosque 27.7 %, agua 19.4 %, pradera 18.8 %, montaña 13.5 %, desierto 7.0 %, nieve 4.9 %, costa 4.3 %, pantano 4.1 %, río 0.4 %. Jugable promedio 78.8 % (mínimo 62.7 % tras garantías), bolsas selladas 0.9/mundo, casillas de río 5.3/mundo, intentos de mundo promedio 1.17 (máximo 3).
- Depósitos por mundo estándar: madera 66.5, piedra 32.3, alimentos 32.1, hierro 12.7, oro 2.6, cristales 1.8.
- Generación de partida completa, 20 semillas por tamaño: Pequeña 24×18, 40 peligros promedio, 2.2 intentos de peligro, 55 ms promedio (máximo 173 ms); Estándar 40×30, 131 peligros, 4.7 intentos, 178 ms (máximo 605 ms); Grande 64×48, 361 peligros, 8.9 intentos (máximo 46), 540 ms (máximo 2033 ms). Ningún mundo necesitó regeneración por peligros en la muestra (mundos promedio 1.00).

Salida completa de la suite y del validador: ver apéndice al final de este documento.

## Errores encontrados y corregidos

1. **Mundo inicial inviable en el prototipo:** con los primeros parámetros el agua ocupaba ~40 %, lo jugable ~50 % y había semillas con solo 12 % jugable. Corregido ajustando nivel del mar, contraste de elevación, caída de bordes y temperatura, y añadiendo la garantía de regeneración por semilla derivada (jugable ≥ 55 %, agua ≤ 40 %).
2. **Tablero grande irresoluble con la densidad de Fase 1:** al 18 % sobre jugables con terreno fragmentado, 3 de 10 semillas agotaban 1000 intentos de peligros sin tablero resoluble. Se probó reforzar el solver con enumeración exacta de frontera: apenas mejoraba la aceptación y encarecía cada intento, así que se descartó. La corrección adoptada: densidades 12/14/15 % sobre casillas jugables (medido: 0 fallos en 45 partidas de muestra) más regeneración de mundo como red de seguridad.
3. **Ríos que morían en mesetas:** el descenso estricto caía en mínimos locales y convertía la fuente en lago. Corregido con tolerancia de meseta y prohibición de revisitar casillas.
4. **Redondeo divergente Python/GDScript:** el `round()` de Python es bancario y el de GDScript mitad-hacia-arriba; el conteo de peligros usa `floor(x + 0.5)` en ambos espejos.
5. **Redibujo cada frame heredado de Fase 1:** la vista se redibujaba en cada `_process` por el hover; ahora solo al cambiar la casilla bajo el cursor o el estado, con recorte a lo visible.
6. **Auditoría posterior a la entrega (2026-12-23), corregida antes de Fase 3:** el recorte a lo visible dejaba franjas sin casillas al hacer zoom-out, arrastrar con touch o redimensionar la ventana (ahora la cámara redibuja al cambiar posición/zoom/viewport y hay handler de `size_changed`); el minimapa dejaba pasar clics y se podía revelar a ciegas la casilla tapada (ahora `MOUSE_FILTER_STOP`, `clip_contents` y rectángulo de cámara intersectado con el panel); la fila única del HUD podía expulsar «Nueva partida» de pantalla (ahora dos filas, info de casilla abajo, labels con recorte y elipsis); Espacio podía reactivar el control con foco en vez de pausar (controles con `FOCUS_NONE`); la pausa sobrevivía a «Nueva partida» sin aviso (se resetea en `_new_game`); la rama sin mundo resoluble dejaba el minimapa anterior (se limpia); la garantía de básicos a radio 6 no estaba impuesta si el forzado no encontraba candidato a radio 8 (ahora `generate_world` verifica básicos a radio 6 y regenera, en GDScript y en el espejo Python); y el hash del ruido dependía del desbordamiento int64 (ahora multiplicación módulo 2^32 por mitades de 16 bits, con vector de prueba `hash32(3, 7, 4) = 2518074431` en la suite). Sin cambios de reglas ni de resultados: misma semilla, mismo mundo.

## Limitaciones pendientes (honestas)

- **Sin Godot en la máquina:** el GDScript no se parseó ni ejecutó en motor, la escena no se corrió y no se probaron controles, cámara, HUD, minimapa ni táctil en ejecución real. Las pruebas validan los algoritmos vía espejo Python y la estructura/configuración vía validador; la primera apertura en Godot 4 puede revelar errores de sintaxis o de API no detectables aquí. La identidad bit a bit del ruido entre GDScript y Python se apoya en operaciones IEEE de doble precisión en el mismo orden (la parte entera ya no depende del desbordamiento: multiplicación por mitades con vector de prueba); no está verificada en motor.
- Arte provisional por código, sin pixel art, animaciones ni audio (Fases 6/8). Sin guardado (Fase 7). Sin trabajadores, edificios, economía, combate, mazmorras ni cartas (Fases 3-5): los depósitos se ven pero no se recolectan.
- La generación de partida en Grande tarda ~0.5 s promedio en Python (máximo medido ~2 s); en motor puede variar y la mitigación prevista si molesta es generar en hilo o precargar, a medir con Godot instalado. El perfil de rendimiento en Android que pide la salida de Fase 2 queda pendiente por la misma razón.
- Cueva y volcánico del diseño quedan para regiones posteriores; en esta fase hay 9 biomas.
- `export_presets.cfg` sigue sin probarse.

## Instrucciones para ejecutar

1. Instala Godot 4.x estable desde godotengine.org.
2. Importa `project.godot` de esta carpeta en el gestor de proyectos.
3. Pulsa Ejecutar (F5): se genera el mundo de la semilla y el campamento arranca descubierto. Clic izquierdo revelar, clic derecho marcar, arrastrar o WASD/flechas cámara, rueda zoom, Espacio/Esc pausa. Táctil: toque revelar, toque largo marcar, arrastre cámara, pinch zoom, o Modo bandera en el HUD. El minimapa muestra solo lo descubierto.
4. Pruebas sin motor: `python3 -m unittest discover -s tests/reference -v` y `python3 tools/validate_fase2.py`.

## Qué sigue (sin implementar)

Fase 3 — Trabajadores y construcción: trabajadores con órdenes y tareas, edificios con obra progresiva y economía completa con almacenamiento, sobre este mundo. No se avanza hasta aprobar esta entrega.

## Apéndice — salidas reales

```
$ python3 tools/validate_fase2.py
Validando Fase 2 en: .../mines-and-kingdoms
[OK ] estructura de módulos completa (20 módulos con README)
[OK ] documentos docs/00-08 presentes y con contenido
[OK ] scripts GDScript de Fases 1-2 presentes (15)
[OK ] class_name únicos (15)
[OK ] lógica pura sin aleatoriedad global (0 coincidencias)
[OK ] constantes de algoritmo espejadas (xorshift32, hash de ruido,
      umbrales de bioma, límites de generación: 19 comprobaciones)
[OK ] referencias res:// existentes en disco (7)

Ejecutando suite de referencia Python...
----------------------------------------------------------------------
Ran 46 tests in 28.845s

OK
[OK ] suite tests/reference pasa (unittest)

Comprobaciones: 107 · Fallos: 0
RESULTADO: OK — Fase 2 estructuralmente válida y algoritmos probados en referencia Python
Limitación: sin Godot instalado no se validó importación, parseo/ejecución GDScript en motor, escena en ejecución ni exportación.
```

Tiempos impresos por la prueba de medición de la suite (semilla 424242): Pequeña 69 ms (1 intento de peligros, 1 mundo), Estándar 209 ms (2 intentos, 1 mundo), Grande 730 ms (11 intentos, 1 mundo).
