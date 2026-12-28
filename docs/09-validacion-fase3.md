# 09 — Validación y entrega de la Fase 3 (trabajadores, construcción y fauna cazable)

**Fecha:** 2026-12-24 · **Base:** Fase 2 aprobada por el usuario (zip corregido) · **Estado:** entregada, pendiente de aprobación para pasar a Fase 4.

Instrucciones del usuario incorporadas en esta fase, textuales: «Oye pero si rifate en los gráficos.. que no se vean genéricos..», «Un estilo obsucuron, dark.. y no me refiero a la iluminación.. si no el estilo... You know?» y «Y que sean creaturas extrañas y puedas cazarlas». La identidad visual es fantasía oscura/grimdark y la fauna cazable es ampliación de alcance dentro de la fase, sin invadir el combate militar de la Fase 4.

## Qué se implementó

### Economía (`src/economy/resource_bank.gd`)
- 6 recursos (madera, piedra, hierro, oro, alimentos, cristales), cantidades enteras, capacidad por recurso (base 200, almacén +200/nivel), gasto atómico validado, ingreso con clamp a capacidad y exceso reportado/perdido, nunca negativos. Si la capacidad cae bajo lo almacenado, lo almacenado se conserva pero no entra más hasta bajar de la capacidad.
- Arranque: madera 60, piedra 30, hierro 0, oro 20, alimentos 40, cristales 0. Cada recurso tiene fuente y uso en esta fase: madera/piedra/hierro de depósitos y mina; alimentos de depósitos, granja y caza; oro de depósitos, herrería y botín; cristales de depósitos y Cristaluna, gastados en la torre de vigilancia (uso mágico mayor: Fase 4/5, documentado).
- Alimentos: 1 por trabajador cada 600 ticks; escasez = hambruna (el progreso de trabajo solo avanza en ticks pares hasta pagar completo).

### Edificios (`src/buildings/`)
- Catálogo de 11 edificios 1×1 (huella provisional documentada): centro de mando (precolocado en el campamento, entrena trabajadores por alimentos 20 + oro 5, no construible ni demolicionable), casa, almacén, granja, mina, cuartel (estructura construible; reclutar es Fase 4), torre defensiva (defensa activa Fase 4), muralla (bloquea rutas), taller (recolección más rápida), herrería (hierro+madera→oro), torre de vigilancia (revela casillas seguras en radio 3 sin tocar números). Balance provisional, en datos.
- Colocación validada con motivos exactos en orden: `unknown_building`, `not_buildable`, `out_of_bounds`, `not_discovered`, `not_revealed`, `blocked_terrain`, `deposit_present`, `occupied`, `invalid_terrain`, `missing_prereq`, `cannot_afford`, `blocks_path` (la obra no puede encerrar depósitos descubiertos, edificios ni puntos de entrega). No se construye sobre peligro sin revelar ni sobre depósito; la casilla ocupada no altera los números del buscaminas.
- Obra progresiva con constructores (hasta 3), efectos solo al completar, mejoras niveles I-III con coste escalado, reparación con consumo de madera, demolición con reembolso mitad, destrucción por daño vía API (`damage_building`; el daño enemigo llega en Fase 4) y derrota si cae el centro de mando.

### Trabajadores y tareas (`src/workers/`, orquestados por `src/world/settlement_sim.gd`)
- Simulación por tick fijo determinista (10 ticks/s, todo entero, posiciones en milésimas de casilla), desacoplada del framerate: misma semilla + mismas órdenes = mismo resultado exacto.
- A* propio 4-direccional con coste por bioma y desempate determinista; transitable = descubierto + revelado + no bloqueado + sin edificio. «Adyacente» = 4 direcciones (la mina mira hierro en 8 y la torre de vigilancia usa Chebyshev 3, documentado).
- Tareas con prioridad (órdenes del jugador 10, obra/producción automática 5, auto-recolección 0) y topes sin duplicados: recolectar 2/depósito, construir 3, reparar 1, trabajar en productor 1, cazar 2. Auto-asignación a depósitos descubiertos alcanzables (activada por defecto, conmutable).
- Ciclo completo real: recolectar depósitos de la Fase 2 → transportar → entregar en centro/almacén → pagar construcción → obra → producción → alimentos para población. Población: centro +5, casa +4/nivel; entrenar trabajadores con coste y tiempo.

### Fauna cazable (`src/enemies/fauna_catalog.gd`, `creature.gd`)
- 4 criaturas extrañas originales: **Brumol** (presa pacífica, pradera/bosque, botín alimentos 8), **Barrocolmillos** (presa dura, pantano/bosque, alimentos 14 + oro 3), **Sombraúlla** (depredador, bosque/nieve/montaña, no huye, hiere 4 hp cada 20 ticks a trabajadores adyacentes cacen o no, botín alimentos 10 + oro 6 + cristales 1), **Cristaluna** (rara y escurridiza, desierto/nieve, cristales 3 + alimentos 4; más rápida que el cazador: se escapa si no la acorralas).
- Aparición y regeneración deterministas por semilla cada 300 ticks, solo en bioma válido descubierto/revelado y a distancia ≥6 del campamento, con tope según zona descubierta (máx. 12). Deambulan y huyen casilla a casilla por terreno descubierto.
- Orden de caza a criatura (clic) o a zona (Mayús+clic, radio 6, con retarget); persecución con pathfinding, golpe 5 hp cada 15 ticks de adyacencia siguiendo a la presa; botín real a la economía (sin recursos nuevos: pieles/colmillos se mapean a oro; el exceso sobre capacidad se pierde, documentado). El cazador con hp ≤8 abandona y huye al centro; puede morir (carga perdida, población baja); hp se regenera +1 cada 50 ticks sin cazar ni huir. Nada de combate por turnos ni ejército: eso es Fase 4.

### Presentación jugable (dark/grimdark, arte por código provisional)
- Nada de rectángulos planos: edificios con silueta propia por tipo (tejas y cumbrera, piedra oscura con hiladas, madera oscura con tablones, ventanas/antorchas de luz cálida, chimeneas con humo, sombra sureste consistente, rojo sangre y dorado viejo como acentos), obra con cimientos, esqueleto de vigas, andamio de dos niveles, escalera y materiales; daño con grietas/humo; nivel con marcas.
- Trabajadores como personitas con balanceo de piernas/brazos, herramienta en mano según tarea, casco en obra, carga visible con la forma del recurso, ropa sombría por estado, sombra elíptica e interpolación visual entre ticks. Criaturas con silueta extraña por tipo (cuernos/colmillos, ojos brillantes, cristales), sombra, barra de vida si están dañadas e indicador de peligro; si existe `assets/sprites/creatures/<type_id>.png` se usa, si no, respaldo por código sin errores.
- Terreno sombrío desaturado: verdes musgosos profundos, bosque en capas con volumen, agua oscura azul-verdosa animada con espuma de orilla, ríos con corriente, mezcla suave entre biomas solo desde vecinos descubiertos (no filtra niebla), niebla casi negra azulada con losas agrietadas y borde orgánico, senderos de tierra donde caminan los trabajadores (solo presentación), viñeta suave que no captura clics. Números sobre placa clara con tonos joya oscuros, bandera rojo sangre con calavera (forma, no solo color), selección dorado viejo pulsante: legibilidad primero.
- HUD dark de piedra/madera oscura, texto hueso, botones oscuros con borde latón viejo: barra de recursos cantidad/capacidad y población, panel de construcción con coste y motivo de deshabilitado, entrenar con motivo, auto-asignación, panel de selección (mejorar/reparar/trabajar/demoler con reembolso; trabajador con estado/tarea/carga/detener; criatura con vida/peligro/botín y botón Cazar). Fantasma de colocación verde/rojo con ✓/✗ y motivo; Mayús coloca varias; Esc cancela modo → selección → pausa; Espacio pausa de verdad (la sim se detiene y las órdenes se rechazan con mensaje); la sim se detiene al ganar/perder o caer el centro.
- Separación presentación/lógica estricta: dibujantes por tipo (`_draw_building_<tipo>`, `_draw_worker`, `_draw_biome_detail`, criaturas), paleta y anclas centralizadas y documentadas en `board_view.gd`.
- **Sprites integrados (misma entrega):** el set dark de `assets/sprites/` (manifiesto en `docs/10-sprites.md`) es el arte principal de la vista — edificios, tiles de terreno, decoración, recursos, personajes por rol y criaturas por tipo, precargados y con Y-sort por base; el dibujo por código queda como respaldo pieza por pieza y como overlay (niebla, obra, daño, barras). Detalle completo, mapa tipo→sprite, respaldos y limitaciones en `docs/11-integracion-sprites.md`.

## Arquitectura y archivos
Lógica pura sin nodos en GDScript tipado (`src/economy/`, `src/buildings/`, `src/workers/`, `src/enemies/`, `src/world/settlement_sim.gd`) + espejo Python exacto en `tests/reference/` (`settlement_reference.py`, `fauna_reference.py`) con constantes, redondeos, motivos y orden de tick idénticos. Presentación en `src/world/game.gd`, `src/world/board_view.gd`, `src/ui/hud.gd`, `src/ui/minimap.gd`. Contratos de módulos actualizados (economy, buildings, workers, enemies, world, ui, tests) y marcador de fase en `docs/04-fases-y-entregables.md`.

## Pruebas ejecutadas (resultados reales)
- Suite espejo completa: **149 pruebas OK** (46 de Fases 1-2 + 79 de asentamiento + 24 de fauna), ejecutada con `python3 -m unittest discover -s tests/reference`. Cobertura: economía (ingreso/gasto/capacidad/nunca negativos), colocación válida/inválida por cada motivo, obra progresiva, recolección y transporte con cantidades exactas tras N ticks, asignación sin duplicados, pathfinding (ruta/coste/sin ruta con motivo), población/límite, producción y hambruna, mejoras/reparación/demolición, torre de vigilancia sin romper números, aparición de fauna por bioma/topes, deambulación y caza deterministas, botín exacto con clamp, depredador que hiere/mata, huida y regeneración del cazador, caza en zona con retarget, determinismo de simulación completa por semilla (2.000 ticks con fauna) y regresión de las 46 anteriores.
- Validador estructural `tools/validate_fase3.py`: **355 comprobaciones, 0 fallos** tras la integración de sprites (224 originales + sección de sprites: 61 PNG con firma/dimensiones, precarga/Y-sort/respaldo en la vista, iconos en HUD, filtrado lineal y referencias `res://` de cada sprite; estructura, docs, contratos, lógica pura sin nodos, constantes/catálogo/motivos/fauna espejados entre GDScript y Python, auditoría estática de presentación/entrada y suite ejecutada).
- El pathfinder GDScript se contrastó además contra Dijkstra en 3.000 rejillas aleatorias (0 fallos, comprobación desechable de desarrollo, no forma parte de la suite).

## Errores encontrados y corregidos
1. **Torre de vigilancia pisaba edificios:** el flood fill de revelado convertía casillas `OCCUPIED` en reveladas e inflaba el contador de seguras. Lo encontró el espejo Python ejecutado; corregido restaurando ocupación y descontando del contador (con vuelta a partida en curso si correspondía).
2. **Adyacencia ambigua:** el GDScript usaba 8 direcciones donde la spec ejecutada usa 4 (solo mina-hierro usa 8). Alineado a la verdad del espejo.
3. **Presa incazable:** con el cazador quieto en adyacencia, cualquier presa que huye rompía el contador de golpe y nunca recibía daño (comprobado en el espejo). El cazador ahora sigue a la presa mientras el contador corre; la Cristaluna (más rápida) sigue escapando, como pide su diseño.
4. **Casilla de criatura asimétrica:** derivarla de la posición la cambiaba a mitad de cruce; ahora es el último centro alcanzado, igual que el trabajador.
5. **Auditoría de presentación/entrada:** soltar el ratón sobre el HUD dejaba el arrastre de cámara activo; origen de interpolación sin reiniciar por frame; info de casilla obsoleta tras ticks. Corregidos. Compromiso conocido: en ventanas muy bajas (~360 px) el panel izquierdo puede solapar el superior; los controles siguen alcanzables.
6. **Ruta de sprites de criatura inexistente:** el validador marcó `res://assets/sprites/creatures/` sin carpeta en disco; creada con su README de respaldo.

## Limitaciones reales
- **Sin Godot en esta máquina:** el GDScript no se parseó ni ejecutó en motor y la escena no se corrió. Todo lo probado es el espejo Python y la estructura; la primera apertura en Godot 4 puede revelar errores de sintaxis/API no detectables aquí (registro de `class_name`, constantes compuestas, conversiones Variant→tipado, mutación de arrays empaquetados, anclajes de paneles creados por código). Si aparece un error en motor, se corrige desde el mensaje exacto.
- Arte en pantalla: sprites dark integrados (ver `docs/11-integracion-sprites.md`), sin animación por frames ni autotiles; la huella lógica sigue 1×1 y el sprite sobresale visualmente con Y-sort. Escala/pivotes/rendimiento a verificar en la primera apertura en motor.
- Rendimiento: un solo Node2D con recorte a lo visible y nivel de detalle por zoom; redibujo por frame solo con trabajadores en movimiento, ~8 fps con agua/humo/obra visibles, si no, al cambiar. El repintado completo visible en 64×48 con zoom alejado es el coste a vigilar en la primera prueba real; no se midió en motor.
- Balance provisional (costes, tiempos, botines, densidades) a ajustar jugando. Botín de caza entra directo al banco con clamp (transporte abstracto en esta fase). Sin guardado todavía (Fase 7), sin audio (Fase 6), sin ejército/enemigos/oleadas (Fase 4), sin mazmorras/cartas/reliquias (Fase 5).

## Cómo ejecutar
Godot 4.x → Importar → `project.godot` de esta carpeta → Ejecutar (F5). Controles y reglas en el README raíz. Validación sin motor: `python3 tools/validate_fase3.py` y `python3 -m unittest discover -s tests/reference`.

## Qué sigue (Fase 4, sin implementar)
Ejército y combate: unidades reclutables en el cuartel, enemigos e IA, oleadas, defensas activas (torre/muralla cobran sentido completo), primer jefe y daño real a edificios usando la API ya preparada. No se avanza sin aprobación del usuario.

## Salidas de validación (extracto real, 2026-12-24)
```
$ python3 -m unittest discover -s tests/reference
Ran 149 tests in 30.864s
OK
$ python3 tools/validate_fase3.py
Comprobaciones: 355 · Fallos: 0
RESULTADO: OK
```
