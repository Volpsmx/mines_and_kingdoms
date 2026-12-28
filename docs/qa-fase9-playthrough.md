# QA Fase 9 — Partidas completas simuladas, fuzzing y balance

Fecha: 2026-12-24. Alcance: jugador guionizado sobre el espejo Python
(`tests/reference/`), fuzzing con órdenes aleatorias legales y ajustes
de balance medidos. Sin Godot en la máquina: nada de esto valida
presentación, controles, audio ni rendimiento en motor.

## Resumen

- **Campaña completa I→VI: victoria en las 6 regiones**, llevando
  reliquias y cartas entre regiones como hace el juego, hasta derrotar
  a Vharok. Total: 31 805 ticks = 53,0 min de juego.
- **Partida libre Estándar 40×30 (semilla 20261223): victoria** en
  18 197 ticks = 30,3 min, con 5 oleadas (Vorath derrotado),
  3 campamentos y 3 mazmorras limpiadas.
- **Fuzzing: 15 partidas, 94 580 ticks, 4 256 órdenes, 534 248
  invariantes comprobados, 30 guardados ida-y-vuelta, 0 violaciones.**
- **Suite espejo: 280 tests OK.** Validador Fase 8: 475 checks,
  0 fallos.
- Dos ajustes de balance (región I trivial, región VI imposible) y dos
  errores reales corregidos (bonus anti-dragón ausente en el espejo;
  soft-lock de aparición de oleadas en bolsa desconectada).

Comandos:

```bash
python3 tools/qa_playthrough.py            # campaña + libre
python3 tools/qa_playthrough.py --json     # datos completos
python3 tools/qa_fuzz.py                   # plan completo
cd tests/reference && python3 -m unittest discover -s . -p "test_*.py"
python3 tools/validate_fase8.py
```

## El jugador guionizado (`tools/qa_playthrough.py`)

Heurísticas documentadas en el propio archivo. Lo esencial:

- **Ritmo humano impuesto:** decide cada 10 ticks (1 s de juego) y
  hace como máximo 3 clics de revelar/bandera por decisión. Sin esto
  revelaba casi todo el mapa en el tick 0.
- **Buscaminas:** deducción exacta de una restricción y de
  subconjuntos; marca peligros deducidos y revela seguras deducidas.
  Solo adivina la fronteriza de menor riesgo estimado y solo con
  protección de emboscada (radio 3, 5 explorador, +2 con Manto de
  Niebla). Nunca lee peligros ocultos ni usa `spawn_*`.
- **Economía:** auto-asignación del juego más órdenes prioritarias de
  recolección para recursos escasos, con reserva de madera/piedra
  hasta poder pagar el cuartel; caza fauna pacífica cercana si falta
  alimento/cristal; entrena trabajadores hasta el objetivo del
  perfil; evacúa trabajadores con enemigos de oleada a ≤6 casillas.
- **Construcción:** casa → cuartel (ahorrando si no puede pagarlo) →
  granja → vivienda solo cuando la población aprieta → almacén bajo
  presión → mina/taller/herrería/atalaya → segundo cuartel si el
  ejército objetivo es grande → torres defensivas en anillo.
  Corredores cardinales libres para no encerrar al ejército entre
  edificios. No levanta murallas/puertas: defiende con ejército y
  torres (la colocación de murallas queda para el fuzzing).
- **Combate:** recluta por déficit contra una composición objetivo;
  defiende enfocando al jefe o al enemigo no-campamento más cercano
  al centro; ataca campamentos solo con ventaja de potencia ≥1,35×;
  esquiva los círculos telegrafiados (aliento de Vharok, golpe de
  Vorath/guardián). Contra Vharok en vuelo solo atacan arqueros y
  magos; en tierra, todos.
- **Mazmorras:** entra con ejército ≥10, sin oleada en 1 200 ticks,
  potencia suficiente y grupo equilibrado de 6 con vida media ≥60 %;
  dentro esquiva el golpe del guardián, ataca al visible de menos
  vida, va a cofres y explora con objetivo comprometido 600 ticks;
  vigilancia de expedición: si lleva >1 800 ticks dentro sin limpiar,
  se retira y reintenta.
- **Cartas:** draft por preferencia táctica y juego según contexto
  (economía, curación, combate, revelado).
- **Brecha de barrera:** si el enemigo objetivo es inalcanzable tras
  banderas, abre paso revelando el peligro embanderado que bloquea
  con el ejército protegiendo la emboscada.

## Resultados por región (ejecución final)

| Región | Resultado | Ticks | Min | Centro | Oleadas | Camp. | Mazm. | Unidades | Trab. | Bajas U/T | Enemigos muertos | Revelado |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| I. Nace la Vigilia | victoria | 2 611 | 4,4 | 500/500 | 0 | 0 | 0 | 1 | 4 | 0/0 | 0 | 100 % |
| II. El Bosque de Ceniza | victoria | 3 718 | 6,2 | 500/500 | 1 | 0 | 0 | 7 | 8 | 0/0 | 4 | 100 % |
| III. El Pantano del Velo | victoria | 4 175 | 7,0 | 500/500 | 1 | 0 | 1 | 10 | 9 | 1/0 | 5 | 100 % |
| IV. La Marca de Piedra | victoria | 7 307 | 12,2 | 500/500 | 2 | 1 | 0 | 16 | 10 | 0/2 | 20 | 100 % |
| V. La Nieve de la Vigilia | victoria | 11 021 | 18,4 | 500/500 | 3 | 1 | 0 | 16 | 11 | 2/1 | 42 | 100 % |
| VI. La Corona de Ceniza | victoria | 2 973 | 5,0 | 356/500 | 0 | 0 | 0 | 13 | 9 | 3/0 | 5 | 59 % |
| Libre Estándar 40×30 | victoria | 18 197 | 30,3 | 500/500 | 5 | 3 | 3 | 20 | 8 | 2/4 | 92 | 100 % |

Recursos finales (madera/piedra/hierro/oro/alimento/cristal,
capacidad, población):

| Región | Recursos finales | Cap. | Población |
|---|---|---:|---:|
| I | 77/5/75/0/198/18 | 400 | 6/9 |
| II | 6/157/129/200/68/27 | 200 | 15/21 |
| III | 46/70/200/200/124/46 | 200 | 24/25 |
| IV | 73/210/139/315/191/13 | 600 | 30/33 |
| V | 17/40/158/398/256/26 | 600 | 34/37 |
| VI | 12/177/137/200/170/36 | 200 | 29/29 |
| Libre | 101/1200/310/1200/1200/9 | 1200 | 37/41 |

Edificios y unidades al terminar:

- **I:** centro, casa, granja, cuartel, almacén; 1 arquero.
- **II:** centro, 2 casas, granja, cuartel; 3 guerreros, 2 arqueros,
  1 lancero, 1 explorador.
- **III:** centro, 2 casas, granja, cuartel; 3 guerreros, 3 arqueros,
  2 lanceros, 1 caballería, 1 explorador. Reliquia:
  `ojo_del_explorador` (arrastrada el resto de la campaña).
- **IV:** centro, 7 casas, 2 granjas, 2 cuarteles, 2 torres
  defensivas, herrería, mina, 2 almacenes, taller; 16 unidades.
- **V:** centro, 8 casas, 2 granjas, 1 cuartel, 3 torres defensivas,
  herrería, mina, 2 almacenes; 16 unidades. La reliquia exigida ya
  venía de la región III, así que no hizo falta limpiar mazmorra.
- **VI:** centro, 6 casas, 1 cuartel; 6 arqueros, 3 lanceros,
  2 guerreros, 2 magos. Vharok derrotado; reliquia
  `manto_de_niebla` además del ojo arrastrado. Centro al 71 %,
  madera casi agotada (12) y población al límite (29/29): margen
  razonable, no sobrado.
- **Libre:** centro, 9 casas, 2 granjas, 2 cuarteles, 5 almacenes,
  mina, herrería, 3 torres defensivas, taller; 20 unidades.
  Reliquias: `escudo_del_umbral`, `campana_de_vigia`,
  `ojo_del_explorador`, `filo_de_ceniza`.

Observaciones de ritmo: II y III terminan con el centro intacto y
sin bajas propias relevantes — para un jugador con deducción perfecta
son cómodas, aunque están temporalmente cerradas por la primera
oleada (6 min). V es la región larga (18,4 min, objetivo de 3
oleadas). VI dura 5,0 min porque el dragón despierta por revelado
(50 %) con el ejército ya listo; es corta para ser el final, pero el
margen de centro/madera/población no es trivial. No se tocó más
balance: con un solo jugador guionizado no hay evidencia para afinar
más fino sin jugarlo una persona.

## Ajustes de balance (antes/después medido)

### Región I: trivial → tutorial

- **Antes:** objetivos revelar 35 % y completar 2 edificios. Al nacer
  ya había 68 % revelado: el objetivo de revelado venía cumplido.
  Victoria en **77 ticks** (7,7 s) construyendo 2 casas, sin oleada
  ni ejército.
- **Después:** revelar **75 %** y completar **4 edificios**.
  Victoria en **2 611 ticks (4,4 min)** en la ejecución final, con
  casa, granja, cuartel, almacén y 1 arquero.
- Archivos: `tests/reference/campaign_reference.py` y
  `src/progression/campaign_catalog.gd` (paridad exacta); test
  `test_objectives_evaluation` y
  `test_level_victory_unlocks_next_and_carries` actualizados al nuevo
  balance.

### Región VI: imposible → completable con margen

- **Antes:** Vharok llegaba a los **3 000 ticks** o al revelar
  **35 %**. La madera del desierto es escasísima (268 en todo el
  mapa; ningún depósito descubierto al 34 % revelado en la sonda).
  Con guardián de revelado y ahorro de madera el ejército quedaba en
  ~8–9 y el centro caía hacia el tick **2 803** en los intentos
  optimizados; revelando sin guardián, derrota en 1 003 ticks.
- **Después:** llega a los **5 400 ticks (9 min)** o al revelar
  **50 %**. En solitario sin reliquias/cartas arrastradas: victoria
  en 5 309 ticks, centro 269/500. En campaña real con lo arrastrado:
  victoria en 2 973 ticks, centro 356/500, 3 bajas de unidades.
- Archivos: `tests/reference/campaign_reference.py`,
  `src/progression/campaign_catalog.gd` (constantes y texto de
  introducción «Llega a los 9 minutos o cuando reveles el 50 %…») y
  `src/bosses/README.md`.

## Errores encontrados y corregidos

1. **Bonus anti-dragón y furia ausentes en el espejo Python.** El
   GDScript aplicaba lancero +18 en tierra, arquero +8 y mago +6
   contra Vharok, y furia +12 contra personas en fase 3; el espejo
   tenía las constantes pero `SettlementSim` no las aplicaba.
   Corregido en `tests/reference/settlement_reference.py`. No es un
   cambio de balance frente al diseño: es paridad del espejo.
2. **Soft-lock de aparición en bolsa desconectada.** Las celdas de
   aparición de oleada/campamento/dragón solo exigían «transitable y
   lejos». En la partida libre (semilla 20261223) un orco de la
   oleada 5 nació en una bolsa revelada rodeada de banderas y agua:
   inalcanzable para el ejército y sin camino al centro. Con el
   tablero ya ganado las banderas no se pueden revelar
   (`reveal_cell` → `game_over`), así que la oleada no podía
   limpiarse nunca. Corregido en espejo y GDScript
   (`_spawn_candidates` en `tests/reference/settlement_reference.py`
   y `src/world/settlement_sim.gd`): solo celdas con camino hostil
   hasta el centro, mismo orden de candidatas. Test de regresión
   nuevo: `test_spawn_candidates_require_path_to_center`. Tras el
   arreglo, la partida libre se completa (victoria, 18 197 ticks).
   Nota: el GDScript no se ha ejecutado en motor; la equivalencia es
   por lectura y por el validador de paridad.

Torpezas del guion corregidas antes de tocar balance (no eran
problemas del juego): vivienda antes que cuartel; gasto de madera sin
reserva para el cuartel; reserva insuficiente de madera/piedra en la
región I; obra parada para siempre porque todos los trabajadores
estaban en recolección/granja perpetuas y la auto-asignación solo
reparte ociosos (el guion ahora libera un trabajador); grupo de
mazmorra desequilibrado; oscilación de exploración en mazmorra por
reordenar cada segundo; revelado que despertaba al dragón demasiado
pronto; ejército encerrado entre edificios en anillo; orden de grupo
rechazada entera por destinos de formación inalcanzables junto a una
barrera (órdenes individuales de brecha).

## Fuzzing (`tools/qa_fuzz.py`)

Plan por defecto: libres 24×18, 40×30 y 64×48 × semillas 11,
20261223 y 777, más las 6 regiones de campaña; 12 000 ticks objetivo
por partida (o hasta victoria/derrota), órdenes aleatorias legales
cada 20 ticks con RNG propio sembrado, invariantes cada 250 ticks y
2 guardados ida-y-vuelta por partida en puntos aleatorios tempranos.

Resultado final: **15 partidas, 94 580 ticks, 4 256 órdenes,
534 248 invariantes, 30 guardados ida-y-vuelta, 0 violaciones.**

Órdenes ejercidas (conteo): construir 183 (+953 sin celda válida),
recolectar 351, revelar seguras 331, banderas 217, entrenar
trabajador 248, reclutar 71, jugar carta 294, elegir carta 2, cazar
176, zona de caza 79, mejorar 91, reparar 73, demoler 36, priorizar
obra 35, mover/parar trabajadores 314, órdenes de unidades 30
(ataque, attack-move, mover, hold, patrulla).

Invariantes comprobados:

1. Números del buscaminas exactos en todo el tablero y
   `danger_count` coherente; números de trampa de mazmorras
   generadas exactos.
2. Recursos ≥0 y ≤ capacidad, salvo la regla documentada de bajada
   de capacidad (si se pierde almacén/centro, lo almacenado se
   conserva; se usa allowance histórico). `bank.space()` coherente.
3. Población ≤ límite, salvo perder vivienda (nadie es expulsado,
   pero no se crece por encima del nuevo límite; allowance
   histórico).
4. Tareas: sin trabajadores duplicados, asignados ≤ `max_workers`,
   un trabajador en máximo una tarea, coherencia `worker.task_id`,
   una tarea de recolección por depósito y una por edificio y tipo
   para construir/reparar/trabajar.
5. Entidades dentro del mapa (trabajadores, unidades, enemigos,
   criaturas, proyectiles vivos; expedición dentro del interior).
6. Vida coherente en trabajadores/unidades/enemigos/edificios.
7. Edificios sin solapar, estado `OCCUPIED`, máximo un centro.
8. Mano de cartas ≤5.
9. Guardado ida-y-vuelta con `save_reference`: estado idéntico tras
   cargar y tras avanzar 120 ticks en original y cargada.

Cobertura honesta del fuzzing: con órdenes aleatorias el centro
suele caer hacia el tick 4 000 (11 de 15 partidas terminan así; 1
victoria de campaña I al azar, 3 completan los 12 000 ticks). Solo se
limpió 1 oleada y ninguna mazmorra: las órdenes interiores de
mazmorra apenas se ejercieron en fuzzing (la cobertura de mazmorra
viene del playthrough: 1 en campaña III y 3 en la libre). El sesgo a
casa/cuartel y los puntos de guardado tempranos se añadieron tras
medir que la primera pasada reclutaba 0 unidades y solo hacía 7 de
30 guardados.

## Suite y validación

- `cd tests/reference && python3 -m unittest discover -s . -p
  "test_*.py"`: **280 tests OK** (279 previos + 1 de regresión de
  aparición). Dos tests de campaña actualizados donde el nuevo
  balance es la verdad (objetivos de la región I).
- `python3 tools/validate_fase8.py`: **475 checks, 0 fallos**,
  suite Python 280 tests OK. Confirma paridad de catálogos
  GDScript↔Python tras los cambios.

## Limitaciones honestas

- El jugador guionizado **no es un humano**: deducción perfecta,
  reacción exacta cada segundo, sin errores de clic ni de lectura.
  Que él complete la campaña demuestra que es completable con margen
  para un jugador razonable y metódico; no demuestra que la
  dificultad sea la correcta para una persona. Hace falta una
  partida humana, sobre todo en II/III (cómodas para el guion), V
  (larga) y VI (corta pero con margen justo de recursos).
- Una sola semilla por región (la de campaña) y una libre Estándar.
  No se jugó la libre Grande ni otras semillas de libre con el
  guion; el fuzzing sí cubre 3 tamaños × 3 semillas + campaña.
- El guion no usa murallas/puertas ni mejoras de forma sistemática;
  esas rutas quedan cubiertas por tests y fuzzing, no por partida
  completa.
- Sin Godot: el arreglo de `_spawn_candidates` en GDScript y los
  cambios de catálogo no se han ejecutado en motor.

## Archivos creados/modificados

Creados:

- `tools/qa_playthrough.py`
- `tools/qa_fuzz.py`
- `docs/qa-fase9-playthrough.md` (este informe)

Modificados:

- `tests/reference/campaign_reference.py` — objetivos región I;
  llegada de Vharok en región VI.
- `src/progression/campaign_catalog.gd` — mismos cambios de balance
  y texto de introducción de la región VI.
- `src/bosses/README.md` — llegada de Vharok 9 min / 50 %.
- `tests/reference/settlement_reference.py` — paridad de bonus
  anti-dragón/furia; `_spawn_candidates` con camino al centro.
- `src/world/settlement_sim.gd` — `_spawn_candidates` equivalente.
- `tests/reference/test_campaign_reference.py` — tests de objetivos
  de la región I al nuevo balance.
- `tests/reference/test_combat_reference.py` — test de regresión de
  aparición con camino al centro.

No se editaron archivos `.gd` de presentación ni assets.
