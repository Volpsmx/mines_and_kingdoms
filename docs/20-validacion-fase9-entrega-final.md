# 20 — Validación Fase 9 y entrega final (v1.0.0)

Informe final de QA sobre las Fases 0–8 aprobadas. Todo lo de este
documento se ejecutó de verdad en esta máquina (Python 3.12, sin
Godot). Lo que solo el motor/dispositivo puede verificar está en
`docs/21-primera-apertura-godot.md`, sin afirmarlo hecho.
Informes de detalle: `docs/qa-fase9-playthrough.md`,
`docs/qa-fase9-gdscript.md`, `docs/qa-fase9-arte-audio.md`.
Validación completa repetible: `python3 tools/validate_fase9.py`.

## 1. Partidas completas simuladas

Jugador guionizado razonable (decide cada 1 s de juego, máx. 3
clics de revelado/bandera por segundo, deducción solo con números
revelados, sin leer peligros ocultos ni usar spawns de depuración;
heurísticas completas en `tools/qa_playthrough.py`).

**Campaña I→VI: victoria en las 6 regiones**, 31 805 ticks
(53,0 min de juego), llevando reliquias/cartas entre regiones y
derrotando a Vharok. **Partida libre Estándar 40×30**
(semilla 20261223): victoria en 18 197 ticks (30,3 min), 5 oleadas
con Vorath derrotado, 3 campamentos y 3 mazmorras.

| Región | Ticks | Min | Centro | Oleadas/Camp/Mazm | Bajas U/T | Enemigos |
|---|---:|---:|---:|---|---:|---:|
| I Nace la Vigilia | 2 611 | 4,4 | 500/500 | 0/0/0 | 0/0 | 0 |
| II Bosque de Ceniza | 3 718 | 6,2 | 500/500 | 1/0/0 | 0/0 | 4 |
| III Pantano del Velo | 4 175 | 7,0 | 500/500 | 1/0/1 | 1/0 | 5 |
| IV Marca de Piedra | 7 307 | 12,2 | 500/500 | 2/1/0 | 0/2 | 20 |
| V Nieve de la Vigilia | 11 021 | 18,4 | 500/500 | 3/1/0 | 2/1 | 42 |
| VI Corona de Ceniza | 2 973 | 5,0 | 356/500 | 0/0/0 | 3/0 | 5 |
| Libre Estándar | 18 197 | 30,3 | 500/500 | 5/3/3 | 2/4 | 92 |

La región VI termina con el centro al 71 %, madera 12 y población
29/29: margen razonable, no sobrado. El jugador guionizado no es
humano (deducción perfecta, reacción exacta): demuestra que la
campaña es completable con margen, no que la dificultad sea la
correcta para una persona. II/III salen cómodas, V larga, VI corta
pero justa de recursos. Recomendación: partida humana antes de
afinar más.

## 2. Fuzzing y estrés

15 partidas (libres 24×18/40×30/64×48 × 3 semillas + 6 regiones),
**94 580 ticks, 4 256 órdenes aleatorias legales, 534 248
invariantes comprobados, 30 guardados ida y vuelta** con estado
idéntico tras cargar y seguir 120 ticks, **0 violaciones**.
Invariantes: números exactos (incluidas trampas de mazmorra),
recursos y población dentro de reglas, tareas sin duplicados
incompatibles, entidades dentro del mapa, edificios sin solapar,
mano de cartas ≤ 5. Cobertura honesta: con órdenes al azar el
centro suele caer hacia el tick 4 000; solo 1 oleada limpiada y
ninguna mazmorra en fuzzing (esa cobertura viene del playthrough).

Suite espejo completa: **280 tests OK** (279 anteriores + regresión
del soft-lock de aparición). Validador Fase 8 re-ejecutado tras los
cambios: 475 checks, 0 fallos.

## 3. Balance ajustado (antes/después medido)

1. **Región I trivial**: objetivos 35 % revelado / 2 edificios →
   victoria en 77 ticks (el arranque ya revelaba 68 %). Ahora
   **75 % / 4 edificios** → victoria en 2 611 ticks (4,4 min).
2. **Región VI imposible**: Vharok a los 3 000 ticks o 35 %
   revelado, con solo 268 de madera en todo el mapa → el centro
   caía hacia el tick 2 803 en intentos optimizados. Ahora
   **5 400 ticks (9 min) / 50 %** → victoria en solitario en
   5 309 ticks (centro 269/500) y en campaña real en 2 973 ticks
   (centro 356/500).

Cambios en espejo Python y GDScript en paridad exacta.

## 4. Errores encontrados y corregidos en QA

1. **Soft-lock de aparición en bolsa desconectada**: oleada,
   campamento o dragón podían nacer en celdas reveladas sin camino
   al centro; medido un orco de oleada 5 inalcanzable tras
   banderas, con el tablero ya ganado la oleada nunca se limpiaba.
   La aparición ahora exige camino hostil al centro (espejo +
   `settlement_sim.gd`, con test de regresión).
2. **Bonus anti-dragón y furia ausentes en el espejo Python**
   (lancero +18 en tierra, arquero +8, mago +6, furia +12): el
   GDScript los aplicaba y el espejo no. Alineados.
3. **Sonido `ui_confirm` inexistente**: guardar/cargar sonaba a
   nada. Añadido alias al clic de interfaz; el auditor vigila las
   claves de audio para que no vuelva.
4. **Reinicio de partida incompleto**: eventos de autoguardado
   pendientes y caché del tutorial sobrevivían a una partida
   nueva. `_new_game` ahora los reinicia (con `_last_autosave_tick`,
   sacudida e impactos). `screens.is_blocking()` no incluía los
   paneles de nueva partida y créditos: completado.
5. **Objetivos táctiles bajo 40 px** (slider 34, check 38, botones
   de selección/órdenes/cartas ~35, toggle 30): todos a 40 px.
6. **Textos**: nota de pausa con etiqueta de fase obsoleta fuera;
   cartas/reliquias/roles en segundos en vez de ticks; «La Marca»
   con mayúscula; porcentajes y nombres consistentes (~900 cadenas
   revisadas, con espejo donde el validador exige paridad).

Varias derrotas iniciales del playthrough fueron torpeza del
guion, corregidas antes de tocar balance y documentadas en el
informe de playthrough.

## 5. Auditoría GDScript

54 `.gd`, 25 490 líneas: 50 `class_name` sin duplicados, 3/3
autoloads, 191 referencias `res://` con destino, 3 337 llamadas
con receptor (1 209 resueltas en clases del proyecto con herencia,
2 087 nativas, 41 dinámicas verificadas a mano), 6 689 llamadas
sin receptor resueltas, 161 señales declaradas con 184/184
emisiones de aridad correcta, 19/19 botones en código con conexión
(+28 vía helpers), 0 TODO/FIXME, 0 `print`, gdparse limpio en los
54 archivos. 70 avisos justificados en el informe (llamadas
dinámicas, API pública sin uso interno, señales informativas).

## 6. Auditoría de arte, audio e interfaz

0 errores, 12 avisos justificados. 162 referencias `res://`
únicas sin roturas; 109/109 sprites del manifiesto con lienzo y
alfa exactos; ningún halo grave (máx. 135 px semitransparentes,
0,092 % del lienzo); mapeos completos de cartas, reliquias,
unidades, enemigos, jefes, criaturas, guardianes, edificios y
recursos. 36/36 OGG decodifican, sin clipping (peak máx.
−1,13 dBFS), silencio inicial ≤ 0,003 s, loops con salto
0,0017–0,0428. Fuentes Noto válidas con licencia OFL. Interfaz:
paneles que consumen clics, 23 interactivos `FOCUS_NONE`,
emulación ratón/táctil desactivada, escala UI y contraste alto
conectados de verdad. Arte no usado inventariado: originales
52,05 MB + revisión 19,26 MB, excluidos de los paquetes;
criaturas futuras e iconos sin uso (0,86 MB) también excluidos de
los presets en esta fase, con patrones por subdirectorio.

## 7. Entrega final

- Versión **1.0.0** en `project.godot` y preset Android
  (version/code 10).
- `README.md` de jugador, `README-TECNICO.md`, `CHANGELOG.md`
  completo Fases 0–9 y `docs/21-primera-apertura-godot.md`.
- Paquete `mines-and-kingdoms_v1.0.zip`: proyecto completo jugable
  sin originales no usados ni `__pycache__`, verificado archivo
  por archivo con SHA-256 contra el proyecto. Tamaño y hash en el
  mensaje de entrega de la fase.
- `tools/validate_fase9.py` corre estructura, versión, ambas
  auditorías, suite, playthrough y fuzzing hasta 0 fallos.

## 8. Limitaciones restantes y verificación pendiente

Sin Godot en esta máquina: **no** se ejecutó importación, escena,
controles, layout real, mezcla de audio, rendimiento en
dispositivo ni ninguna exportación. El balance está medido en
simulación con jugador guionizado, no jugado por una persona de
principio a fin. Animación procedural sobre pose única, sin frames
ni autotiles completos. La lista exacta de verificación en motor,
con criterios para declarar el juego terminado tras ella, está en
`docs/21-primera-apertura-godot.md`.
