# Validación y entrega de la Fase 4 — Ejército y combate

Fecha de preparación: 2026-12-24. Estado: **entregada con la
integración final cerrada, pendiente de aprobación del usuario**.
No se avanza a Fase 5 sin su visto bueno. Sin mazmorras, cartas ni
reliquias (Fase 5), sin campaña y sin dragón (clímax de campaña,
no va en esta fase). Integración final (2026-12-24): los 13
sprites nuevos de `docs/13-sprites-fase4.md` están conectados con
sus tamaños de dibujo, el choque de nombre del explorador está
resuelto (cazador aldeano restaurado como `personaje_cazador.png`),
el manifiesto principal `docs/10-sprites.md` está actualizado, el
validador exige los sprites en disco y el proyecto completo va
empaquetado en `mines-and-kingdoms_fase4.zip` (321 archivos, sin
`__pycache__`, verificado archivo por archivo con hashes contra el
proyecto). Ninguna regla de juego cambió en la integración: solo
presentación, documentación, validador y empaquetado.

Balance **provisional** en todo lo numérico de esta fase: costes,
tiempos, estadísticas, composición de oleadas y recompensas están
pensados para ser jugables y verificables, no ajustados con
partidas reales en motor (ver Limitaciones).

## Qué se implementó

Ejército reclutable en el cuartel conectado a la economía de
Fase 3 (coste real, cola, población, manutención y hambruna
militar), 6 unidades con rol táctico distinto, órdenes de mover /
atacar objetivo / atacar-mover / mantener posición / patrullar /
detener con selección individual y en grupo y separación entre
combatientes; combate en tick determinista entero (10 ticks/s,
posiciones en milésimas de casilla) con mitigación por armadura,
enfriamientos, proyectiles simulados en lógica, daño a
edificios/murallas, muerte y botín a la economía; torre defensiva
que dispara proyectiles de verdad; muralla que bloquea rutas y
recibe el asedio (sin puerta, ver abajo); emboscada al revelar un
peligro con ejército en radio en vez de derrota instantánea;
6 enemigos con IA por máquina de estados verificable; oleadas
anunciadas y escaladas; campamentos enemigos en zona descubierta;
primer jefe menor, **Vorath, el Troll de Guerra**, con barra de
vida, tres fases y recompensa real. Presentación completa con
sprites contratados si existen o respaldo por código dark
detallado si faltan, barras de vida, selección y órdenes visibles,
proyectiles e impactos, aviso de oleada, HUD militar y panel de
reclutamiento funcional.

## Unidades (cuartel)

Formato: vida / daño / armadura / alcance (casillas) /
enfriamiento (ticks) / velocidad (milésimas/tick) / vista
(Chebyshev). Coste al ordenar; entrenamiento en ticks (10/s);
población y manutención (alimentos por periodo de 600 ticks).

| Unidad | Rol | Stats | Coste | Entrena | Pob./manut. |
|---|---|---|---|---|---|
| Guerrero de la Vigilia | Línea de frente | 90/12/4/1.2/10/220/5 | 20 alim., 10 hierro, 5 oro | 100 | 1/1 |
| Arquero de Tejo Negro | Daño a distancia frágil (proyectil 600) | 55/10/1/4.5/14/230/6 | 15 alim., 15 madera, 5 oro | 120 | 1/1 |
| Explorador de Niebla | Revela seguras adyacentes sin riesgo; protege de emboscada en radio 5 | 60/7/1/1.4/8/320/7 | 15 alim., 10 madera | 80 | 1/1 |
| Lancero de la Marca | Anti-bestias: +10 daño bruto contra bestia/araña | 80/10/3/1.6/12/230/5 | 20 alim., 15 madera, 10 hierro | 120 | 1/1 |
| Caballería de Ceniza | Carga: +12 daño tras ≥15 ticks en movimiento | 110/16/3/1.3/12/380/6 | 30 alim., 15 hierro, 15 oro | 180 | 2/2 |
| Mago del Velo | Daño mágico en área (radio 1.5, salpicadura mitad), cuesta cristales | 50/14/0/4.2/20/210/6 | 20 alim., 8 cristales, 20 oro | 200 | 2/1 |

- Reclutamiento: solo cuartel construido; cola máxima 5 por
  cuartel; coste cobrado al ordenar con gasto atómico; no se
  recluta si población + coste de población supera el límite. La
  población total incluye trabajadores vivos, cola de
  trabajadores, población militar viva y en colas.
- Tiempo según nivel del cuartel:
  `ceil(train_ticks * 100 / (100 + 25*(nivel-1)))` (guerrero en
  cuartel nivel 3: 67 ticks). Cada cuartel procesa su cola en
  paralelo, FIFO, solo avanza la cabeza. Al completar, la unidad
  aparece en la adyacente ortogonal transitable de menor índice;
  sin hueco espera con el temporizador a 0.
- Cancelar cancela la última encolada con reembolso completo. Si
  el cuartel se demuele o cae, su cola se cancela con reembolso de
  la mitad (floor) por recurso y unidad encolada.
- Manutención: en el mismo tick de alimentos cada 600 ticks se
  paga en un único pago 1 por trabajador vivo más la manutención
  militar. Si no alcanza el total se consume todo el alimento,
  hay hambruna general y, si hay ejército, hambruna militar hasta
  el siguiente pago completo: daño militar bruto reducido a
  `max(1, bruto//2)` antes de armadura y velocidad militar a la
  mitad (acumulable con la ralentización de la araña).
- Explorador: cada 20 ticks revela casillas ocultas **seguras**
  en Chebyshev ≤1 de su posición; nunca revela peligros ni
  marcadas. Es la forma de explorar con menos riesgo.
- Sin experiencia de unidades en esta fase (documentada para
  después, para no inflar la fase). Sin regeneración de vida
  militar.

## Órdenes y movimiento

- `idle`: auto-defensa dentro de vista; persigue y tras matar
  vuelve a su ancla. `move`: va al destino ignorando enemigos.
  `attack_move`: avanza y pelea con lo que entre en vista, luego
  reanuda. `attack`: objetivo concreto; si muere, queda en
  guardia donde está. `hold`: ataca solo en alcance, no persigue.
  `patrol`: ida y vuelta entre ancla y destino adquiriendo
  enemigos en vista. `stop`: en guardia en su casilla.
- Adquisición automática: enemigo vivo dentro de vista Chebyshev;
  prioridad menor distancia², luego menor vida, luego menor id.
- Grupo: destinos distintos en formación alrededor del centro
  (radio Chebyshev 3, orden `(chebyshev, dy, dx)`, solo
  transitables; si faltan casillas se reutiliza el centro). Se
  validan todas las rutas antes de aplicar: si una unidad no
  tiene ruta, no se ordena a ninguna (`no_path`).
- Movimiento A* 4-direccional existente sobre casillas
  descubiertas, reveladas, no bloqueadas y sin edificio; centros
  de casilla, eje x primero, sobrante de velocidad descartado.
  Repath al cambiar la casilla objetivo, cada 20 ticks o sin ruta.
- Separación tras proyectiles: pares de combatientes a <600
  milésimas se empujan 40 milésimas cada uno en el eje dominante
  (mismo punto: el de menor orden a −x, el otro a +x); nunca a una
  casilla no transitable distinta.

## Combate exacto

- Daño: `mitigado = max(1, bruto − armadura_efectiva)`;
  armadura efectiva = armadura contra físico, `armadura//2`
  contra mágico. Contra edificios:
  `max(1, bruto + bonus_asedio − armadura_edificio)` con armadura
  de edificio: centro de mando 2, casa 0, almacén 1, granja 0,
  mina 1, cuartel 2, torre defensiva 2, muralla 3, taller 0,
  herrería 1, torre de vigilancia 1.
- Enfriamiento: en la actualización de la entidad primero se
  decrementa si es >0; si puede atacar y vale 0, ataca y se fija
  al valor del catálogo (cooldown 10 ataca en ticks 1, 11, 21… si
  ya estaba en alcance).
- Proyectiles simulados en lógica (arquero, mago, esqueleto,
  torre): persiguen la posición actual del objetivo vivo; si
  muere, siguen a su última posición e impactan allí. Movimiento
  entero con raíz cuadrada entera y división truncada hacia cero.
  Si la distancia ≤ velocidad, impactan ese tick. El mago salpica
  `max(1, daño//2)` bruto mágico a otros enemigos en radio 1500.
  El proyectil del esqueleto contra edificios ya incluye el bonus
  de asedio al disparar (no se cuenta dos veces).
- Muerte y botín: el botín enemigo entra directo al banco por
  recurso en orden ascendente de índice, con clamp de capacidad
  (como la fauna). La unidad muerta libera población y
  manutención. El trabajador muerto por enemigo pierde la carga y
  libera su tarea. Edificio dañado emite `structure_under_attack`;
  si cae el centro de mando, derrota del asentamiento.
- Torre defensiva construida: nivel 1 alcance 5000, daño 18,
  enfriamiento 15, proyectil 700; por nivel extra alcance +500,
  daño +6, enfriamiento −3. Objetivo: enemigo en alcance con
  menor distancia², luego menor vida, luego menor id.
- Muralla: bloquea rutas y recibe el asedio; un enemigo sin ruta
  a su objetivo elige el edificio bloqueante con adyacente
  alcanzable de menor coste de ruta (empate: menor id) y lo
  ataca. **Puerta: no implementada.** El catálogo lógico no tiene
  edificio puerta (existe el sprite
  `edificio_muralla_puerta.png`, sin autotile ni regla); las
  unidades rodean la muralla o el jugador demuele un tramo.
- La fauna no es objetivo de enemigos ni de unidades militares;
  cazar sigue siendo tarea de trabajadores.

## Enemigos e IA

| Enemigo | Rol | Stats (vida/daño/arm./alc./enfr./vel./vista/asedio) | Botín |
|---|---|---|---|
| Trasgo de Ceniza | Enjambre rápido débil; huye con poca vida | 35/6/0/1.1/8/300/5/0 | 4 oro, 2 alim. |
| Orco Desollador | Infantería dura | 95/12/3/1.2/11/220/5/2 | 10 oro, 4 hierro |
| Esqueleto Arquero | A distancia; retrocede si le acortan | 50/9/1/4.2/15/210/6/0, proyectil 550, distancia mínima 1.8 | 8 oro |
| Troll de Asedio | Tanque lento anti-edificios/murallas | 260/22/4/1.5/18/170/5/18 | 25 oro, 10 piedra, 10 alim. |
| Araña de Velo | Rápida; ralentiza y envenena | 60/8/1/1.2/9/340/6/0 | 8 oro, 1 cristal |
| Bestia de Guerra | Carga brutal: +10 tras ≥12 ticks corriendo | 140/16/2/1.3/13/330/6/4 | 16 alim., 12 oro |

- Araña: al golpear unidad o trabajador aplica ralentización de
  40 ticks (mitad de velocidad) y veneno de 40 ticks (1 daño cada
  10 ticks). Refrescar el veneno no reinicia su contador.
- Estados verificables (`ai_state`): `patrol`, `chase`, `attack`,
  `flee`, `siege`, `return`. Objetivos: `wave`, `camp`,
  `ambush`, `boss_call`, `debug` (este último, API de prueba).
- Priorización: 1) trasgo con vida ≤25 % huye hacia su ancla y al
  llegar escapa sin botín (cuenta para despejar oleada o
  campamento); sin ruta de huida, pelea acorralado. 2) Troll y
  Vorath: unidad ya dentro de alcance+500 primero; si no,
  edificio en Chebyshev ≤6 más cercano (empate menor id).
  3) Resto: unidad militar dentro de vista; trabajador dentro de
  Chebyshev ≤3; guardia de campamento sin intrusos patrulla (no
  va al centro); si no, centro de mando, o el edificio más
  cercano si no hay centro. 4) Edificio objetivo sin ruta a
  adyacente: asediar el bloqueante alcanzable más barato.
  5) Esqueleto con objetivo a <1800 milésimas retrocede a la
  vecina ortogonal transitable que más lo aleja (orden N, E, S, O
  en empate). 6) Campamento: correa de 8 Chebyshev desde el
  ancla (`return` si se aleja más); patrulla a casilla transitable
  aleatoria determinista en radio 3 del ancla, reobjetivo al
  llegar o cada 100 ticks (`combat_rng`).

## Oleadas (regla exacta)

- Primera oleada en el tick 3600 (6 minutos); intervalo 3600
  ticks desde el inicio de la anterior; aviso 600 ticks antes
  (60 s) con cuenta atrás en el HUD. No empieza otra mientras la
  anterior siga activa; al despejar, la siguiente no antes de
  `tick + 601`, garantizando aviso completo.
- Aparición solo en casillas descubiertas transitables a
  Chebyshev ≥10 del centro de mando (o de la casilla inicial si
  no hay centro), elegidas por enemigo con `combat_rng`
  (semilla `world.seed ^ 0xC04BA7`) entre candidatas ordenadas
  por índice; pueden repetir casilla y la separación los
  dispersa. Sin candidatas, la oleada se retrasa con reintento
  cada 100 ticks y evento `wave_delayed`: nunca aparece en
  niebla. Si el jugador no expande, las oleadas se retrasan.
- Composición base de la oleada n: trasgos `3+2n`, orcos
  `max(0, n−1)`, esqueletos `max(0, n−2)`, trolls
  `max(0, (n−2)//2)`, arañas `max(0, n−2)`, bestias
  `max(0, n−2)`; la oleada 5 añade 1 Vorath al final. Cada cuenta
  salvo Vorath escala `ceil(base * dificultad% / 100)` con la
  dificultad de mapa: pequeña 80 %, estándar 100 %, grande 130 %.
  Orden de aparición: orden del catálogo enemigo y Vorath al
  final. Ejemplos: oleada 1 = 5 trasgos; oleada 3 al 130 % =
  12 trasgos; al 80 % = 8 trasgos.
- Recompensa al despejar: `10 + 5n` de oro, además del botín
  individual (oleada 1 despejada: 20 de botín + 15 de bonus).

## Campamentos enemigos

- Primer intento en el tick 5400, luego cada 5400 desde la
  aparición; solo si no hay campamento sin despejar. Casilla
  descubierta transitable a Chebyshev ≥8 del centro/inicio; sin
  candidatas, reintento cada 100 ticks.
- Composición del campamento n: trasgos `2+n`, 1 orco, esqueleto
  desde el campamento 2, araña desde el 3. Guardias en la casilla
  del campamento y adyacentes transitables ordenadas; patrullan
  con correa 8 y solo atacan intrusos en vista (trabajador en
  radio 3). Al morir o huir todos: recompensa 30 oro + 15
  alimentos y evento `camp_cleared`. Marcador en tablero y
  minimapa solo si la casilla está descubierta.

## Vorath, el Troll de Guerra (primer jefe menor)

- Vida 900, daño 30, armadura 5, alcance 1.7, enfriamiento 16,
  velocidad 185, vista 7, asedio 25. Recompensa: 120 oro,
  10 cristales, 40 alimentos, 30 hierro. Aparece liderando la
  oleada 5 (condición de aparición documentada). Barra de vida
  con nombre y fase en el HUD y barra mayor sobre el sprite.
- Fase 1: >60 % de vida. Fase 2: ≤60 % llama una sola vez hasta
  4 trasgos en adyacentes transitables ordenadas por índice (si
  hay oleada activa se suman a ella). Fase 3: ≤30 % furia:
  enfriamiento mitad (8), velocidad +60 antes de
  ralentizaciones, y golpe de área telegrafiado cada 120 ticks
  de fase 3 si hay unidad o trabajador dentro de vista+2: aviso
  de 20 ticks sobre la casilla del objetivo más cercano (círculo
  rojo en el tablero), el jefe se planta durante el telegrafiado
  y al impactar hace 35 de daño bruto físico a unidades y
  trabajadores en radio 2000 milésimas del centro marcado
  (armadura mitiga en unidades; trabajadores reciben completo).
- Eventos: `boss_phase_changed`, `boss_slam_telegraphed`,
  `boss_slam`, `boss_defeated`.

## Emboscada de peligro (regla exacta)

Al revelar una casilla oculta con peligro (`SettlementSim.
reveal_cell`, que es lo que usa ahora la presentación):

- Casilla marcada, bloqueada, revelada u ocupada: rechazo sin
  revelar (`flagged`/`blocked`/`already_revealed`).
- Protectores: unidades militares vivas a Chebyshev ≤3 de la
  casilla; el explorador protege a Chebyshev ≤5.
- **Sin protectores: la regla anterior se mantiene, derrota
  inmediata.**
- **Con protectores: no hay derrota.** El peligro se convierte
  en emboscada: nacen 2 trasgos y 1 orco en la casilla del
  peligro y adyacentes transitables ordenadas por índice (si
  faltan, repiten la casilla del peligro). La unidad protectora
  más cercana (distancia², empate menor id) recibe 15 de daño
  bruto físico mitigado por su armadura. La casilla queda
  revelada y descubierta; el peligro sale del tablero
  (`danger_count −1`) y **todos los números se recalculan**:
  siguen siendo exactamente los peligros adyacentes reales
  restantes, sin romper la resolubilidad del resto. La casilla
  cuenta como segura revelada y puede cerrar la victoria.
  Evento `ambush`.
- El revelado seguro por `reveal_cell` restaura las casillas de
  edificio tocadas por el flood fill (como la torre de
  vigilancia), corrigiendo también para el jugador ese caso.

## Orden exacto de tick

1 contador · 2 alimentos + manutención (cada 600) · 2b fauna ·
2c oleadas y campamentos · 3 entrenamiento de trabajadores ·
3b reclutamiento · 4 limpieza de tareas · 5 auto-gather ·
6 asignación · 7 trabajadores · 7b unidades · 7c torres ·
7d enemigos/jefe · 7e proyectiles · 7f separación y estados
(ralentización/veneno) · 8 fauna · 9 regeneración de
trabajadores · 10 oleada/campamento despejados.

## Presentación y controles

- Sprites de Fase 4 conectados (`unidad_guerrero.png`,
  `unidad_arquero.png`, `unidad_explorador.png`,
  `unidad_lancero.png`, `unidad_caballeria.png`,
  `unidad_mago.png`, `enemigo_trasgo.png`, `enemigo_orco.png`,
  `enemigo_esqueleto.png`, `enemigo_troll.png`,
  `enemigo_arana.png`, `enemigo_bestia.png`, `jefe_vorath.png`;
  manifiesto en `docs/13-sprites-fase4.md` y resumen en
  `docs/10-sprites.md`); si alguno faltara en disco, respaldo por
  código dark detallado por tipo (escudo y espada, arco, farol,
  lanza, caballo con jinete, bastón con cristal; trasgo con
  orejas, orco con hacha, esqueleto con costillas, troll/Vorath
  con cuernos y maza, araña de 8 patas, bestia con cuernos). El
  guerrero sin sprite propio reutilizaría el guardia del set de
  Fase 3.
- **Choque del explorador resuelto:** `unidad_explorador.png` es
  el explorador militar (ballesta, bufanda rojo sangre) y el
  cazador aldeano de Fase 3 (capucha verde, arco a la espalda) se
  restauró desde `originales/unidad_explorador.webp` como
  `personaje_cazador.png` (256×256 RGBA, normalización de
  personajes: contenido 230 px, base en y=248, sombra integrada,
  esquinas con alfa 0). La tarea de caza usa el cazador
  (`unit_hunter`); la unidad militar y su icono HUD usan el
  explorador. Ningún rol comparte sprite.
- **Tamaños de dibujo de `docs/13` aplicados** en
  `UNIT_SPRITE_SIZE`/`ENEMY_SPRITE_SIZE` de `board_view.gd`:
  guerrero/arquero/explorador 36 px, lancero/mago 38, caballería
  54; trasgo 27, esqueleto 36, orco 46, araña 54, troll/bestia
  58, Vorath 108 (rango 100–115). Antes de la integración el
  explorador iba a 34, la caballería a 50, el trasgo a 30, el
  orco a 42, la araña a 42, la bestia a 54 y Vorath a 78: la
  diferencia de tamaño ahora es la del manifiesto (la escala la
  da el tamaño de dibujo, no el lienzo). Y-sort por la base
  dibujada (unidades centro+13, enemigos +13,5 de desempate,
  trabajadores y criaturas en su base, edificios/decoración en la
  base de su casilla); barras de vida escaladas con el sprite
  (ancho `clamp(size*0,62, 22, 64)`, jefe 64×5) justo sobre el
  contenido, sin taparlo; selección con anillo elíptico en la
  base a escala de cada sprite (radio `clamp(size*0,46, …)`,
  hasta 44 en Vorath) en vez de un círculo fijo de 13/15 px que
  quedaba dentro del cuerpo de caballería, troll/bestia y jefe;
  resplandor de Vorath e indicador de huida del trasgo también a
  escala. El margen de recorte de entidades (3 casillas) cubre el
  sprite de Vorath a 108 px.
- Barras de vida al estar dañado (jefe siempre, más ancha),
  selección pulsante, marcadores de orden, proyectiles con
  estela, impactos, círculo de telegrafiado del golpe de Vorath,
  campamento enemigo con tiendas y estandarte, Y-sort unificado.
- HUD militar: población militar, manutención por periodo, cola
  total y aviso de hambruna; aviso de oleada con cuenta atrás y
  estado de oleada activa; barra de Vorath con nombre, fase y
  vida. Panel de reclutamiento al seleccionar un cuartel
  construido: 6 botones con nombre, coste, tiempo,
  población/manutención y rol en tooltip, deshabilitados con
  motivo (sin recursos / población máxima / cola llena), cola
  visible y cancelar última con reembolso. Panel de selección de
  unidades con botones de orden y de enemigo/jefe con vida, rol,
  botín y botón de atacar si hay ejército seleccionado.
- Minimapa: unidades propias, enemigos descubiertos,
  campamentos y Vorath con anillo; nada se filtra desde la
  niebla.
- Controles: clic izquierdo en unidad propia selecciona
  (Mayús+clic añade/quita del grupo; Ctrl+arrastre selecciona en
  grupo con rectángulo, sin mover la cámara). Con ejército
  seleccionado: clic izquierdo en enemigo ataca, clic izquierdo
  en casilla revelada transitable mueve, clic derecho
  ataca/mueve (sin selección militar sigue siendo bandera).
  Teclas sin choque con WASD: `M` mover, `F` atacar-mover,
  `P` patrullar, `H` mantener, `X` detener; el siguiente clic
  fija el destino de M/F/P. Esc cancela orden pendiente, luego
  modo construcción, luego selección, antes que pausa. Espacio
  pausa; órdenes en pausa rechazadas con mensaje. Táctil: toque
  selecciona unidad/enemigo/destino según selección, toque largo
  bandera, arrastre cámara, pinch zoom (sin arrastre de grupo en
  táctil). Prioridad de clic documentada en `game.gd`: ningún
  gesto revela y mueve cámara/selecciona a la vez; paneles y
  minimapa consumen clics; controles `FOCUS_NONE`; emulación
  ratón/táctil desactivada; reinicio limpio de selección militar,
  arrastre, modos de orden, snapshots y aviso/jefe; redibujo cada
  frame con combatientes/proyectiles en movimiento y a ~8 fps
  con animación visible. Ningún botón sin función.

## Arquitectura y archivos

- Lógica pura GDScript tipado: `src/military/unit_catalog.gd` y
  `military_unit.gd`; `src/enemies/enemy_catalog.gd` (con
  composición de oleadas/campamentos), `enemy_unit.gd`,
  `enemy_camp.gd`; `src/bosses/boss_catalog.gd`;
  `src/combat/combat_system.gd` (constantes y fórmula de daño) y
  `projectile.gd`. La orquestación por tick extiende
  `SettlementSim` (como la fauna en Fase 3), no una segunda
  simulación desconectada. `Worker` gana estados de araña.
  `spawn_unit`/`spawn_enemy` son API de prueba documentada, no
  usada por la presentación en juego normal.
- Presentación: `src/world/board_view.gd`, `src/world/game.gd`,
  `src/ui/hud.gd`, `src/ui/minimap.gd`; señales nuevas en
  `SettlementSim` y en `EventBus` (`wave_warning`, `enemy_died`,
  `camp_spawned/cleared`, `ambush`, además de las ya declaradas).
- Espejo Python ejecutado de verdad:
  `tests/reference/combat_reference.py` (catálogos, constantes,
  reglas puras, entidades), extensión de
  `tests/reference/settlement_reference.py` (orquestación) y
  `tests/reference/test_combat_reference.py` (45 pruebas).
  Constantes idénticas GDScript ↔ espejo, comprobadas por el
  validador.
- `tools/validate_fase4.py`: estructura, clases únicas, lógica
  pura, constantes espejadas completas, motivos y estados,
  auditoría de presentación/entrada, **sprites obligatorios**
  (los 13 de Fase 4 + `personaje_cazador`: existencia, firma PNG,
  lienzo exacto 256/512, RGBA y alfa real decodificada con
  stdlib — esquinas transparentes, contenido opaco —, rutas en
  código, cazador ≠ explorador militar y tamaños de dibujo de
  `docs/13`), referencias `res://` sin excepciones y suite
  completa.

## Pruebas reales (ejecutadas)

Suite espejo completa:

```text
$ python3 -m unittest discover -s tests/reference
Ran 194 tests in 31.070s
OK
```

149 de Fases 1–3 sin regresión + 45 nuevas de combate, entre
ellas: reclutamiento coste/tiempo/cola/límite de población y
cancelación con reembolso; cuartel nivel 3 entrena guerrero en 67
ticks; manutención exacta (3 trabajadores + guerrero +
caballería = 6 alimentos, de 100 quedan 94) y hambruna militar
(guerrero contra orco: bruto 6, mitigado 3); daño/armadura/
alcance exactos y enfriamiento (ticks 1, 11, 21); proyectiles con
impacto y AoE de mago; torre exacta (torre en (5,10), esqueleto
en (7,10): impactos en ticks 3, 18, 33 de 17 de daño, muerte en
el tick 33, botín +8 oro, centro 500→486 por dos disparos de 7);
muralla que bloquea y cae en corredor (primer golpe tick 10:
12+2−3=11, muralla 250→239, luego el orco cruza); IA por estados
(patrulla, persecución, ataque, huida del trasgo, asedio,
retorno, retroceso del esqueleto, prioridad del troll);
oleadas escaladas (composición, dificultad 80/130, aviso exacto
en tick 100 con spawn en 700, retraso sin zona válida, recompensa
20+15=35); campamentos y su recompensa; jefe por fases (llamada
de trasgos al 60 %, furia al 30 %, telegrafiado tick 120 y golpe
tick 140 con 31 de daño al guerrero: 35−4); emboscada con y sin
ejército (sin ejército derrota; guerrero a Chebyshev 2: vida
90→79, 2 trasgos + 1 orco, peligro retirado y números exactos en
todo el tablero; a Chebyshev 4 no protege; explorador a
Chebyshev 5 protege); separación de dos guerreros en la misma
casilla; determinismo de batalla guionizada de 400 ticks (foto de
estado y secuencia de eventos idénticas en dos ejecuciones).

Validador de Fase 4 ejecutado de verdad:

```text
$ python3 tools/validate_fase4.py
Sprites obligatorios presentes: 14/14 (13 de Fase 4 + cazador aldeano)
Ran 194 tests in 31.364s
Comprobaciones: 458 · Fallos: 0
RESULTADO: OK — Fase 4 estructuralmente válida y combate
probado en referencia Python
```

Salida de la integración final: 458 comprobaciones (419 antes de
exigir los sprites; +39 de existencia/firma/dimensiones/alfa,
cazador≠explorador, tamaños de dibujo y presentación a escala),
0 fallos, y la suite completa de 194 pruebas en verde ejecutada
por el propio validador. El validador histórico de Fase 3 sigue
siendo histórico; solo se le actualizó el nombre de la pieza
aldeana (`unidad_explorador`/`unit_explorer` →
`personaje_cazador`/`unit_hunter`, 61 piezas intactas) para que
no quedara una referencia rota.

## Errores encontrados y corregidos

1. **Veneno ineficaz**: la araña golpea cada 9 ticks y refrescaba
   el contador de veneno a 0, así que el daño cada 10 ticks nunca
   ocurría. Corregido conservando el contador si ya había veneno.
2. **Carga inalcanzable**: la caballería necesitaba 30 ticks
   corriendo, pero el primer contacto en prueba real ocurrió tras
   16 y nunca activaba. Se bajó a 15; la bestia de 25 a 12.
3. **Tests con helper inválido**: uso de un helper antes de crear
   la sim en argumentos de construcción; corregido. Explorador de
   prueba colocado sobre el centro de mando; movido a casilla
   válida.
4. **Generador de catálogos GD**: un primer intento con heredoc
   falló por sintaxis de comillas antes de crear archivos; se
   escribió el generador aparte y los catálogos GD se generaron
   desde el espejo Python para garantizar constantes idénticas.
5. **Nombre en conflicto**: la variable de jefe derrotado chocaba
   con la señal `boss_defeated`; renombrada a `vorath_defeated`.
6. **Flood fill sobre edificios**: el revelado del jugador ahora
   restaura las casillas de edificio tocadas, como ya hacía la
   torre de vigilancia.
7. **Choque de nombre `unidad_explorador`** (integración final):
   el sprite militar sustituyó al cazador aldeano de Fase 3 y la
   caza habría usado el explorador militar, con dos roles
   indistinguibles. Resuelto restaurando el aldeano como
   `personaje_cazador.png` y apuntando la caza a él; el validador
   exige ambos PNG y que sean archivos distintos.

## Limitaciones reales

- **Sin Godot en la máquina**: el GDScript no se parseó ni
  ejecutó en motor y la escena no se corrió. Escala/pivotes de
  los sprites nuevos, rendimiento y controles reales quedan por
  verificar en la primera apertura en Godot 4.x. Lo probado de
  verdad es el espejo Python (194 pruebas) y la estructura con el
  validador.
- Balance provisional, sin partidas reales de ajuste.
- Sin experiencia de unidades, sin puerta de muralla, sin
  regeneración de vida militar.
- Botín directo al banco con clamp, como la fauna. Enemigos y
  unidades no atacan fauna.
- Oleadas y campamentos solo aparecen en zona descubierta
  válida; si el jugador no expande, se retrasan (con aviso).
- Los 13 sprites de Fase 4 y el cazador aldeano están exigidos
  por el validador (existencia, firma, lienzo 256/512, alfa real)
  y sus tamaños de dibujo de `docs/13` están aplicados como
  constantes, pero escala/pivote/legibilidad en motor no se
  verificaron (sin Godot en esta máquina): quedan para la primera
  apertura en Godot 4.x. El respaldo por código funciona si un
  PNG faltara en disco.
- Sin guardado, audio, mazmorras, cartas, reliquias, campaña ni
  dragón.

## Cómo ejecutar y jugar

1. Instala Godot 4.x, importa el `project.godot` de esta carpeta
   y pulsa Ejecutar (F5).
2. Construye una Casa y luego el Cuartel; selecciónalo para
   reclutar. La primera oleada llega a los 6 minutos con aviso de
   60 s; explora para dar zona de aparición y botín, pero no
   reveles peligros sin ejército cerca (radio 3, explorador 5) o
   perderás: con ejército, el peligro se convierte en emboscada.
3. Controles de ejército en la sección de presentación. Vorath
   lidera la oleada 5: prepara lanceros contra bestias/arañas,
   arqueros y mago detrás de guerreros, y sal del círculo rojo
   cuando telegrafíe su golpe.

## Qué sigue en Fase 5 (sin implementar)

Mazmorras, cartas y reliquias según el diseño (docs/01 §7 en
adelante), y lo que el usuario apruebe tras esta entrega. La
experiencia de unidades y la puerta de muralla quedan como
candidatas documentadas si encajan en una fase posterior. El
dragón sigue reservado como clímax de campaña.
