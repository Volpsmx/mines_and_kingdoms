# QA Fase 9 — Auditoría completa de código GDScript + textos

Fecha: 2026-12-24. Alcance: los 54 archivos `.gd` de `src/` (25 490
líneas), la única escena `src/world/game.tscn`, `project.godot` y
`export_presets.cfg`. Sin Godot en la máquina; Python 3.12 sí.
Herramienta nueva y repetible: `tools/qa_gdscript_audit.py`
(`python3 tools/qa_gdscript_audit.py [--full]`, exit 1 si hay errores;
~2 s). No se tocaron constantes de balance ni assets; la única
corrección de código es el alias de audio del §3. La paridad de
constantes GDScript↔espejo Python no se duplica aquí: la siguen
comprobando `tools/validate_fase1.py` … `validate_fase8.py`
(re-ejecutado el de Fase 8 tras los cambios de texto: 475 checks,
279 tests, 0 fallos).

## 1. Qué comprobó la auditoría (números de la pasada final)

| Comprobación | Resultado |
|---|---|
| Archivos `.gd` / líneas | 54 / 25 490 |
| `class_name` registrados (sin duplicados) | 50 |
| Autoloads (`EventBus`, `GameState`, `AudioManager`) existentes | 3/3 |
| Referencias `res://` en `.gd`/`.tscn`/`project.godot`/`export_presets.cfg` (literales y prefijos dinámicos con `%`/concatenación) | 191, todas con destino existente |
| Llamadas con receptor | 3 337 = 1 209 resueltas contra clase del proyecto (con herencia) + 2 087 nativas + 41 dinámicas (ver §4) |
| Llamadas sin receptor (propias/heredadas/globales/nativas) | 6 689, todas resueltas |
| Constructores `Tipo.new()` | 174, clases conocidas |
| Accesos a miembros/constantes | 2 776 resueltos + 1 542 nativos + 703 dinámicos |
| Accesos a valores de enum (`Clase.Enum.VALOR`) | 386, todos válidos |
| Señales declaradas | 161 |
| `.connect(` | 106 (81 señal resuelta en clase del proyecto, 23 nativa, 3 por string, 1 por pares dinámicos) |
| Destinos de connect/is_connected/disconnect verificados | 152 (121 método resuelto, 25 lambda, 4 `Callable` por parámetro, 2 dinámicos justificados) |
| Emisiones `.emit(` con aridad comprobada | 184/184 resueltas y con nº de argumentos correcto |
| Pares literales `[&"señal", _on_handler]` | 32, señal y handler existentes |
| `is_connected`/`disconnect` sobre señal | 47 verificados |
| API por string (`has_method`/`has_signal`/`call("…")` sobre receptor tipado) | 10, todas existentes (sin ramas muertas silenciosas) |
| Botones creados en código (`Button`/`CheckBox`/`OptionButton`/…) | 19/19 con conexión `pressed`/`toggled`/`item_selected` |
| Botones vía helper que conecta el `Callable` (`make_button`/`_make_button`/`_make_check`/`_make_option`/`_make_slider`) | 28 |
| Otros controles (`HSlider`/`LineEdit`) | 2/2 conectados o leídos (`.text`) |
| Botones en escena `.tscn` | 0 (la escena solo tiene Game/BoardView/Camera2D/Hud/Minimap) |
| Claves de audio literales contra tablas del `AudioManager` | 80 (4 dinámicas); 1 error encontrado y corregido (§3) |
| Claves de tablas HUD (hints/iconos) contra ids de catálogos | 50, sin claves huérfanas ni ids sin icono/pista |
| Claves de sprite por prefijo+id (`building_`/`military_`/`enemy_`/`boss_`/`creature_`/`dungeon_`) | 34/34 presentes en `SPRITE_PATHS` |
| Acciones de Input contra `project.godot` | 6, todas declaradas |
| Rutas `$Nodo` contra `game.tscn` | 4/4 existentes |
| Identificadores `_privados` usados sin declarar | 0 de 5 662 usos |
| Funciones duplicadas al mismo nivel | 0 de 1 021 definidas |
| TODO/FIXME/XXX/HACK | 0 |
| `print` de depuración | 0 |
| Funciones nunca llamadas ni conectadas | 19 avisos (§4) |

Además, fuera del auditor propio:

- **gdparse (gdtoolkit 4.8.0)**: instalado en `/tmp` solo para esta
  QA (no forma parte del proyecto); parseo limpio de los 54 `.gd`,
  exit 0. `gdlint`: 176 avisos, todos de estilo
  (`class-definitions-order` 99, `max-returns` 35, `max-line-length`
  21, `unused-argument` 9, `max-file-lines` 5,
  `max-public-methods` 4, `function-arguments-number` 2,
  `trailing-whitespace` 1); ninguno de corrección (sin
  variables/funciones sin usar). No se reordenó código por estilo.
- **Señales de HUD/pantallas**: las 28 de `GameHud` y las 13 de
  `GameScreens` se emiten y tienen oyente en `game.gd` (ningún botón
  mudo por ese lado). Los helpers `DarkTheme.make_button` y
  `GameHud._make_button` conectan `pressed` siempre.
- **EventBus**: se emite desde `game.gd` pero nadie se conecta a él
  (bus de salida por diseño); una señal nunca se emite (§4).

## 2. Patrón de la Fase 8 buscado sistemáticamente

La Fase 8 encontró API latente rota (métodos/señales/campos
inexistentes llamados desde `game.gd`). Esta pasada buscó ese patrón
en todo el proyecto: llamadas y accesos sobre receptores tipados
(declaración, parámetro, `Tipo.new()`, `as Tipo`, retorno tipado,
cadenas de miembros tipados, clase interna `MatchGenerator.MatchData`),
autoloads, clases del proyecto, señales conectadas/emitidas con
aridad, destinos `Callable`, API por string con guardas
`has_method`/`has_signal` (una guarda sobre un método inexistente es
una rama muerta silenciosa: las 10 existen, incluidos
`order_hunt`/`order_hunt_zone` y las señales `creature_spawned`/
`creature_hunted`/`worker_died`), claves StringName contra tablas
(audio, iconos, sprites) e identificadores privados sin declarar.
Resultado: **0 errores** tras la única corrección del §3. Lo dinámico
no se fingió verificado: queda listado en §4.

## 3. Errores encontrados y corregidos

1. **`play_sfx(&"ui_confirm")` sin clave en `SFX_PATHS`** (silencio
   sin error al guardar y al cargar partida):
   `src/world/game.gd:4960` y `:5097` pedían `ui_confirm`, que no
   existía en `src/audio/audio_manager.gd`. Corrección mínima, mismo
   patrón que los alias `order`/`error` ya existentes: añadida la
   línea `&"ui_confirm": "res://assets/audio/sfx_ui_click.ogg"` a
   `SFX_PATHS`. Sin cambio de reglas ni de assets. El auditor ahora
   comprueba las 80 claves literales de
   `play_sfx`/`play_ui`/`set_music_state`/`set_ambience` contra las
   tablas, así que esta clase de error no vuelve en silencio.

No se encontraron referencias `res://` rotas, señales mal conectadas,
métodos inexistentes sobre receptores resolubles, botones sin función
ni textos que prometan sistemas inexistentes (los 2 avisos de
«texto-promesa» restantes son falsos positivos: «ahoga el suelo en
fase 3» es la fase 3 del guardián, y `font_placeholder_color` es una
clave de tema de Godot, no texto de jugador).

## 4. Avisos restantes, justificados (70)

- **41 llamadas dinámicas** (`llamada-dinamica`): receptor `Variant`
  procedente de colecciones sin tipar o colisión de nombre entre
  ámbitos (`enemy`, `target`, `state`, `entity`, `dropoff`, `best`,
  `interior`, `sim` en `save_codec.gd:98`). Verificado a mano que
  los métodos existen en sus clases candidatas (`EnemyUnit.is_boss/
  definition`, `DungeonEnemy.definition`, `BuildingInstance.is_built`,
  `SettlementSim.kingdom_level`, `Dictionary.get/is_empty`,
  `Array.is_empty/remove_at` sobre `path`). El auditor además exige
  que todo método dinámico exista en alguna clase del proyecto o sea
  builtin; si no, lo marca error.
- **703 accesos dinámicos** a miembros (misma causa; no se listan uno
  a uno, `--full` lista las llamadas).
- **19 funciones muertas evidentes** (`funcion-muerta`): 18 son API
  pública de catálogos/sim documentada como tal en el código
  (`spawn_unit`/`spawn_enemy`/`spawn_creature`/`damage_building` son
  «API de prueba documentada» y tienen espejo en
  `tests/reference/`; el resto son accesores de catálogo sin uso
  actual: `production_period_for_level`, `display_name`,
  `has_dungeon_type`, `speed_of`, `flee_speed_of`,
  `spawn_weight_of`, `is_blocking`, `enter_cost`, `is_idle`,
  `has_free_slot`, `is_assigned`, `training_queue_count`,
  `gather_ticks`, `can_place_building`). La única privada es
  `game.gd:_presentation_data()` (línea 4927), duplicada en línea en
  la ruta de guardado; inofensiva, candidata a borrado cuando se
  toque ese archivo, no se borró en esta pasada para no mezclar
  cambios con el trabajo paralelo sobre `game.gd`.
- **4 connect dinámicos**: `game.gd:732` conecta los 32 pares
  literales de `_phase5_signal_pairs()` (verificados aparte: señal y
  handler existen) y `save_codec.gd:316-318` reconecta
  `sim.bank.resources_changed` tras cargar (emisor y handler existen:
  `ResourceBank.resources_changed`, `SettlementSim.
  _on_bank_resources_changed`; el auditor no resuelve `sim` por
  colisión de nombre entre funciones del archivo).
- **3 señales sin oyente** en `SettlementSim` (`enemy_spawned`,
  `boss_slam`, `explorer_revealed`): emitidas, informativas; el
  efecto visual/sonoro equivalente va por otras señales
  (`boss_slam_telegraphed`, refresco de presentación). Cablearlas es
  decisión de diseño, no error.
- **1 señal nunca emitida**: `EventBus.region_unlocked`. El desbloqueo
  real vive en `CampaignState.unlocked_level_index` y la UI lo lee al
  abrir el mapa; la señal queda como API prevista del bus.
- **2 textos-promesa**: falsos positivos explicados en §3.

## 5. Revisión de textos en español (jugador)

Revisados HUD, menús/pantallas, créditos, tutorial y ayudas
contextuales, cartas, reliquias, regiones/campaña, objetivos,
unidades, enemigos, jefes, fauna, edificios y mazmorras (~900
cadenas). Ortografía y acentos correctos en general; nombres propios
consistentes (Vigilia, Velo, Ceniza, Marca, Vharok, Vorath, Brumol,
Barrocolmillos, Sombraúlla, Cristaluna). El tutorial es claro y
avanza con acciones reales. Correcciones aplicadas (solo errores e
inconsistencias, sin reescribir estilo; con su espejo en
`tests/reference/` cuando el validador exige paridad literal de la
descripción, para que `validate_fase8.py` siga en verde):

1. `src/ui/screens.gd` — nota de pausa «Fase 8 · Campaña, tutorial y
   la Corona de Ceniza» → «Campaña, tutorial y la Corona de Ceniza»
   (etiqueta de fase de desarrollo visible al jugador y ya obsoleta).
2. Cartas (`src/cards/card_catalog.gd` + espejo): duraciones en
   «ticks» → segundos exactos a 10 ticks/s (600→60 s, 900→90 s,
   1200→120 s; «recolectan 3 ticks antes» → «0,3 s antes») y
   `50%`/`40%`/`25%` → `50 %`/`40 %`/`25 %` (consistencia con el
   resto de textos).
3. Reliquia Campana de Vigía (`src/relics/relic_catalog.gd` +
   espejo): «Aviso de oleada 300 ticks antes, alcance … +1000
   milésimas» → «Aviso de oleada 30 s antes, alcance … +1 casilla»
   (1000 milésimas = 1 casilla en el sistema de posiciones).
4. Roles (`src/military/unit_catalog.gd`, `src/enemies/
   enemy_catalog.gd` + espejo): «tras 15 ticks» → «tras 1,5 s»,
   «tras 12 ticks» → «tras 1,2 s».
5. Jefes (`src/bosses/boss_catalog.gd` + espejo): `60%`/`30%` →
   `60 %`/`30 %`; «golpe de área» → «golpe en área» (forma usada en
   el resto del juego).
6. Objetivo (`src/progression/progression_catalog.gd` + espejo):
   «La marca resiste» → «La Marca resiste» (nombre propio de región).
7. HUD (`src/ui/hud.gd`): pista del Taller «Con un taller en pie» →
   «Con un Taller en pie» (nombre de edificio, como Casa/Muralla en
   las demás pistas).
8. Modificadores activos (`src/world/game.gd`): «% velocidad de
   unidades» → «velocidad de unidades (%)» (ídem trabajadores) y
   «recolección más rápida (ticks)» → «recolección más rápida
   (décimas de s)» (la magnitud mostrada es 3 ticks = 3 décimas).

Sin cambios: «draft» se usa de forma consistente en todo el juego;
los créditos mencionan «por fases aprobadas» (veraz, decisión de
presentación); el README sigue describiendo el estado de Fase 8
(actualizarlo es parte de la entrega de Fase 9, no de esta QA).

## 6. Limitaciones

- Análisis estático ≠ ejecución en motor: no se comprobó que la
  escena arranque, que los `@onready` resuelvan en tiempo de
  ejecución, layout real, mezcla de audio, rendimiento ni exports.
  Eso sigue pendiente de la primera apertura en Godot.
- Receptores nativos de Godot se cuentan «resueltos nativos» sin
  verificar el método contra la API completa del motor (lista
  conocida de señales/miembros nativos; una señal nativa desconocida
  sobre receptor nativo se avisa, no se marca error).
- Tipos inferidos solo de declaración/parámetro/`Tipo.new()`/`as`/
  retorno tipado/cadena de miembros; lo demás es «dinámico» (§4).
- Las clases internas se mezclan con la externa salvo sus miembros
  (solo existe `MatchGenerator.MatchData`).
- gdparse valida sintaxis, no semántica de Godot; gdtoolkit se
  instaló en `/tmp` para esta QA y no queda en el proyecto.
- Otros agentes trabajaban en paralelo (playthrough/balance y
  arte/audio): los números son de la pasada final de esta QA; si
  esos cambios tocan `.gd`, re-ejecutar
  `python3 tools/qa_gdscript_audit.py` antes de entregar.
