# Validación y entrega de la Fase 5 — Mazmorras, cartas, reliquias y progresión

**Estado:** Fase 5 entregada, pendiente de aprobación (Fase 4 aprobada).
Sobre la base de las Fases 1–4 se añaden mazmorras jugables con interior,
cartas con draft, reliquias permanentes, renombre/objetivos, XP de
unidades y puerta de muralla, con la presentación integrada (exterior,
interior, panel de cartas/reliquias/objetivos y 33 sprites nuevos de
`docs/15-sprites-fase5.md`). **Sin campaña completa y sin dragón.**

**Honestidad de pruebas:** en esta máquina no hay Godot. La lógica se
probó de verdad con la implementación espejo en Python
(`tests/reference/`, 246 pruebas ejecutadas) y la estructura, catálogos
espejados, sprites e iconos mapeados y auditoría estática de
presentación con `tools/validate_fase5.py` (conteo real abajo). La
sintaxis de los 47 archivos `.gd` se comprobó además con un parser
GDScript externo (gdtoolkit, fuera del proyecto): parsea, pero eso **no**
es ejecutar en motor ni sustituye la primera apertura en Godot 4.x.

## Qué se implementó

- **Mazmorras:** 4 tipos con entradas deterministas según semilla, bioma
  y distancia (3/5/8 entradas según área; peligro/nivel 1–5). Interior
  determinista y persistente (20×16 a 28×24 según nivel), expedición de
  hasta 6 unidades, una activa, entrada a radio Chebyshev ≤2. El
  exterior sigue tickeando durante la expedición.
- **Interior:** suelo/muro, visible/explorado/no visto, enemigos
  visibles, cofres, trampas reveladas y números exactos de trampas
  activas en las 8 casillas adyacentes (misma verdad que el buscaminas
  exterior), salida y guardián con fases, llamada de refuerzos y golpe
  de área telegrafiado. Primera limpieza al matar al guardián:
  recompensa + reliquia única + draft; reentrada persistente sin
  recompensa repetida.
- **Cartas:** 12 cartas (6 comunes, 4 raras, 2 épicas), mazo de 28,
  mano inicial 2, límite 5, draft 1 de 3 con cola (oleada, campamento,
  mazmorra, jefe y dos objetivos). Jugar o descartar roba reemplazo;
  robar desde la UI cuando mano y mazo lo permiten.
- **Reliquias:** 8 únicas permanentes, sin duplicados; con el relicario
  agotado, la recompensa sustituta es 60 oro + 5 cristales.
- **Progresión:** renombre y nivel de reino 1–6 (umbrales
  0/50/120/220/350/520), 8 objetivos verificables con recompensa y
  renombre (dos dan draft).
- **XP:** unidades niveles 1–5 (umbrales acumulados 0/30/80/150/240),
  visible en selección e insignia `Nv2`–`Nv5` en el mapa.
- **Puerta de muralla:** duodécimo edificio tras la muralla; construida
  deja pasar solo al jugador (enemigos/fauna la atacan), en obra bloquea
  a todos, y no se construye sobre una entrada de mazmorra.

## Mazmorras y guardianes

| Tipo | Nombre | Guardián | Vida/daño base | Enemigos | Bonus de cofre |
|---|---|---|---|---|---|
| `cripta_bosque` | Cripta del Bosque | Guardián de Raíces | 260 / 18 | trasgo, araña, esqueleto | 15 alimentos |
| `mina_abandonada` | Mina Abandonada | Capataz de la Mina Muerta | 320 / 20 | orco, trasgo, troll | 10 hierro |
| `templo_pantano` | Templo del Pantano | Sacerdotisa Ahogada | 240 / 16 | araña, esqueleto, bestia | 2 cristales |
| `tumba_desierto` | Tumba del Desierto | Rey de Arena | 300 / 22 | esqueleto, bestia, orco | 20 oro |

Trampas: pinchos, brea (ralentización) y veneno. El número interior
cuenta solo trampas **activas** adyacentes; una desactivada por el
explorador deja de contar y el número se recalcula exacto.

Ejemplo de expedición: descubres una Cripta del Bosque de peligro 2,
acercas 4 unidades a radio 2, la inspeccionas (nombre, peligro, estado)
y pulsas **Entrar**. Dentro avanzas por suelo explorado leyendo los
números de trampas, pisas un cofre (aviso con botín exacto), el guardián
entra en fase 2 y llama refuerzos, esquivas el círculo rojo de su golpe
telegrafiado y al matarlo recibes recompensa, una reliquia y un draft
1 de 3 en el panel derecho. Sales con `T` en la entrada y la cámara
exterior vuelve tal cual estaba; si cae la expedición (wipe), también
vuelves fuera con aviso.

## Cartas (ejemplos y objetivo)

| Carta | Rareza | Coste | Efecto exacto |
|---|---|---|---|
| Cosecha Negra | común | 5 oro | Gana 40 de alimentos y 20 de madera. |
| Paso de Niebla | común | 5 oro | Revela las casillas seguras ocultas en radio 2 de la casilla objetivo. Nunca revela peligros. |
| Filo Consagrado | rara | 10 hierro, 10 oro | Durante 900 ticks tus unidades hacen +4 de daño bruto. |
| Lluvia de Flechas | rara | 15 madera, 10 oro | 25 de daño físico a todos los enemigos descubiertos del mapa principal. |
| Corazón del Reino | épica | 10 cristales, 30 oro | Cura 80 a tus unidades, repara 150 a tus edificios y +3 de armadura a tus unidades durante 1200 ticks. |
| Juicio del Velo | épica | 12 cristales | 60 de daño mágico a enemigos descubiertos en radio 3 del objetivo y revela seguras en ese radio. Nunca revela peligros. |

Solo Paso de Niebla y Juicio del Velo piden objetivo de casilla: al
jugarlas se entra en modo objetivo sobre el mapa exterior (cuadrado de
radio exacto bajo el cursor), con cancelación por `Esc`, clic derecho o
botón. Desde dentro de una mazmorra la vista sale a apuntar y vuelve al
interior al jugar o cancelar. Si el objetivo es inútil
(`no_safe_cells`/`no_valid_target`), la carta no se consume y puedes
elegir otra casilla. Los modificadores activos se listan con magnitud y
segundos restantes. Todo rechazo se traduce a mensaje claro
(«No se pudo: …»).

## Reliquias y objetivos (ejemplos)

| Reliquia | Efecto exacto |
|---|---|
| Corazón de Piedra | Capacidad de almacenamiento +100 permanente. |
| Filo de Ceniza | Tus unidades hacen +3 de daño bruto (tope con cartas: +10). |
| Moneda del Cuervo | El oro de botín aumenta en la mitad, redondeada hacia arriba. |
| Ojo del Explorador | Botín de cofres/guardián +mitad; daño y duración de trampas a la mitad. |
| Campana de Vigía | Aviso de oleada 300 ticks antes, alcance de torre +1000 milésimas, revelado de atalaya +2. |

Objetivos: Primera oleada (+20 renombre, 30 oro), Bajo la tierra
(limpiar una mazmorra; +50, 5 cristales), Relicario del reino (3
reliquias; +80, 8 cristales y draft), Señor de las profundidades (3
mazmorras; +90, 100 oro, 10 cristales y draft), Vorath ha caído (+100,
80 oro), entre los 8. Avisos al adquirir reliquia, completar objetivo,
subir nivel de reino y subir nivel una unidad.

## XP y puerta

- XP por enemigo y asistencia están espejados y probados; el nivel se
  ve en el panel de selección (`Nv3 · 95 XP`) y como insignia junto a la
  unidad en exterior e interior, sin taparla.
- Puerta: coste 15 piedra + 5 hierro, vida 180, armadura de edificio 2,
  requiere Muralla construida. En el panel de construcción aparece tras
  la muralla con su icono y fantasma válido/inválido; al seleccionarla
  explica si deja pasar a los tuyos y bloquea al enemigo (construida) o
  bloquea a todos (en obra). La muralla y la puerta se orientan 90° si
  la fila corre norte-sur.

## Presentación y controles exactos

### Exterior
- Entradas **descubiertas** con sprite por tipo (64 px), pips de
  peligro 1–5, marca ✓ y tinte si está limpiada; rombo en el minimapa
  (morado, dorado si limpiada) solo si está descubierta. Nada de
  entradas no descubiertas en vista, minimapa ni info de casilla.
- Clic en entrada: inspecciona (nombre, peligro, estado, descripción)
  conservando el ejército seleccionado. Botón **Entrar con N
  unidad(es)** solo si hay unidades válidas a radio 2 (máximo 6); si
  no, el panel explica el motivo exacto y no hay botón muerto.
- Info de casilla: entrada descubierta, puerta pasa/bloquea y unidad
  con nivel/XP.

### Interior
- Vista bloqueada al interior mientras hay expedición (salvo apuntar
  una carta con objetivo); cámara/zoom/arrastre adaptados al tamaño
  interior, ajuste inicial al entrar y restauración exacta de la
  cámara exterior al salir o en wipe. El minimapa sigue mostrando el
  exterior con su rectángulo de cámara guardada.
- No visto = niebla sin filtrar suelo/muro; explorado no visible
  atenuado y sin números; visible con suelo/muro (sprites opacos o
  respaldo por código), números de trampa, cofres visibles, trampas
  reveladas en zona explorada, salida, enemigos visibles, unidades con
  insignia de nivel, proyectiles y marcadores de orden. El guardián
  (sprite 108 px, barra, placa de fase y telegrafía) solo se expone si
  su casilla es visible.
- Controles: clic en unidad propia selecciona (Mayús+clic grupo,
  Ctrl+arrastre selección en grupo), clic en suelo explorado ordena
  mover, clic en enemigo ataca (sin selección, lo inspecciona), clic
  derecho mueve/ataca, `H` mantener, `R` retirarse a la entrada, `T`
  salir en la entrada; botones equivalentes en el panel de selección.
  Construir desde dentro avisa de salir/retirarse primero.
- Avisos de botín, trampa, desactivación, fase/llamada/golpe del
  guardián, limpieza, wipe y salida; los avisos de oleada/ataque
  exterior se ven también dentro. Varios hechos en el mismo lote de
  ticks se concatenan en la línea de estado en vez de pisarse.

### Cartas, reliquias y objetivos
- Panel derecho colapsable con scroll (no tapa minimapa ni barra
  superior; ancho/alto responsivos y usable en ventana baja con
  scroll) y pestañas Cartas / Reliquias / Objetivos.
- Mano con icono, nombre, rareza, coste y descripción exacta; botones
  Jugar / Jugar (objetivo…) / Descartar, mazo/descarte/mano,
  modificadores con tiempo y **Robar carta** (deshabilitado con motivo
  visible si mano llena o mazo vacío).
- Draft como panel prominente sobre la mano (no modal que bloquee la
  defensa): fuente del draft, 3 opciones con icono/nombre/rareza/coste/
  descripción y **Elegir esta**. Con mano llena primero se elige
  qué descartar; Elegir queda deshabilitado con explicación hasta
  hacerlo. Un draft nuevo descolapsa el panel.
- Reliquias poseídas con icono, nombre y efecto exacto; renombre/nivel
  de reino y objetivos con progreso, estado y recompensa. El nivel de
  reino también va en la barra superior de recursos.

### Auditoría de entrada
- Paneles y minimapa consumen clics (`MOUSE_FILTER_STOP`); controles
  `FOCUS_NONE` para que Espacio no reactive botones. Emulación
  ratón/táctil desactivada en `project.godot` (sin doble disparo).
- `Esc`: cancela objetivo de carta, luego orden pendiente,
  construcción, selección, y solo después pausa. `Espacio`: pausa.
  Órdenes en pausa (incluidas cartas, draft, entrada y expedición)
  rechazadas con mensaje; la selección sí se puede inspeccionar.
- Cámara con límites en exterior e interior, zoom con rueda/pinch,
  arrastre y WASD/flechas; resize recalcula paneles y límites.
- Selección no sobrevive a muerte, salida de la mazmorra ni nueva
  partida; nueva partida limpia selección, modo objetivo, draft
  visual, interior, paneles, cámaras y temporizadores. Las 23 señales
  Fase 5 se conectan/desconectan simétricamente y se reenvían a
  `EventBus` sin duplicados tras nueva partida.
- Sin botones sin función: cada botón visible ejecuta su orden o está
  deshabilitado con el motivo a la vista.

## Sprites e iconos integrados y mapeo

33 piezas de `docs/15-sprites-fase5.md` integradas: 4 entradas 384×384
(dibujo 64 px), suelo/muro opacos 256×256 (1×1 casilla), cofre 44 px,
trampa 1×1, salida 60 px, 4 guardianes 512×512 (108 px), 12 iconos de
carta y 8 de reliquia 256×256 en el panel. Puerta: sprite existente
`edificio_muralla_puerta.png` (56 px). Total del set: **107 piezas**
(61 + 13 + 33), más hojas de contacto y escenas de prueba. Todo sprite
tiene respaldo por código si el PNG faltara.

Los ids lógicos no coinciden literalmente con los nombres de icono; el
mapeo es semántico, está en `src/ui/hud.gd` (`CARD_ICON_PATHS` /
`RELIC_ICON_PATHS`), lo exige `tools/validate_fase5.py` y no renombra
lógica:

| Carta (id) | Icono | Reliquia (id) | Icono |
|---|---|---|---|
| `cosecha_negra` | `carta_cosecha_negra` | `corazon_de_piedra` | `reliquia_corazon_piedra` |
| `veta_menor` | `carta_cantera_viva` | `filo_de_ceniza` | `reliquia_colmillo_sombraulla` |
| `vendaje_de_campo` | `carta_raciones_ceniza` | `escudo_del_umbral` | `reliquia_velo_ceniza` |
| `paso_de_niebla` | `carta_ojos_cuervo` | `moneda_del_cuervo` | `reliquia_moneda_rey_muerto` |
| `manos_incansables` | `carta_tala_urgente` | `ojo_del_explorador` | `reliquia_llave_profundidades` |
| `reparacion_urgente` | `carta_remiendos_guerra` | `campana_de_vigia` | `reliquia_campana_niebla` |
| `filo_consagrado` | `carta_juramento_hierro` | `manto_de_niebla` | `reliquia_ojo_vorath` |
| `muro_de_sombras` | `carta_muro_espinas` | `frasco_antiveneno` | `reliquia_corona_raices` |
| `lluvia_de_flechas` | `carta_flechas_tejo` | | |
| `marcha_de_ceniza` | `carta_marcha_vigilia` | | |
| `corazon_del_reino` | `carta_corazon_mina` | | |
| `juicio_del_velo` | `carta_amanecer_sangriento` | | |

Guardianes por tipo de mazmorra: `cripta_bosque` → `guardian_cripta`,
`mina_abandonada` → `guardian_mina`, `templo_pantano` →
`guardian_pantano`, `tumba_desierto` → `guardian_tumba`.

## Arquitectura y archivos

- Lógica pura: `src/dungeons/` (catálogo, generador, interior,
  expedición, enemigos/trampas/cofres), `src/cards/card_catalog.gd`,
  `src/relics/relic_catalog.gd`, `src/progression/progression_catalog.gd`
  y la orquestación en `src/world/settlement_sim.gd`, con espejo en
  `tests/reference/progression_reference.py` y
  `settlement_reference.py`.
- Presentación: `src/world/game.gd` (coordinación, snapshots filtrados,
  cámaras exterior/interior, órdenes y señales), `src/world/board_view.gd`
  (exterior + interior), `src/ui/hud.gd` (panel Fase 5, draft, mano,
  reliquias, objetivos, barra de guardián) y `src/ui/minimap.gd`
  (entradas descubiertas). La vista no decide reglas: recibe snapshots
  ya filtrados por descubrimiento/visibilidad.
- Validador: `tools/validate_fase5.py` (basado en el de Fase 4).

## Pruebas reales (ejecutadas)

- Suite Python directa: `python3 -m unittest discover -s tests/reference`
  → **246 pruebas, OK** (194 de Fases 1–4 + 52 de Fase 5: entradas e
  interiores alcanzables en muchas semillas, expedición
  completa/retirada/wipe, trampas exactas, cofres, guardián/fases, las
  12 cartas con efecto exacto y rechazos, draft/mano/descarte/robo, 8
  reliquias/apilado/duplicado, progresión/objetivos, XP/niveles, puerta
  pasa/bloquea/asedio, determinismo con órdenes).
- Validador: `python3 tools/validate_fase5.py` →
  **925 comprobaciones, 0 fallos** (estructura/docs Fases
  0–5, GD esperados, lógica pura, catálogos y constantes espejados de
  mazmorras/guardianes/trampas/cartas/reliquias/objetivos/renombre/XP/
  modificadores/puerta, sprites de Fases 4–5 con dimensiones y alfa
  real decodificada —suelo/muro con alfa mínimo 255—, rutas e iconos
  mapeados en código, auditoría estática UI/interior/draft/reliquias/
  puerta, referencias `res://` existentes y suite por subprocess).
- Sintaxis GDScript: parser externo sobre los 47 `.gd` → sin errores de
  sintaxis. No es ejecución en Godot.
- Tres ajustes a pruebas previas solo por cambio de reglas (registrados
  en `tests/README.md`): catálogo con `gate`, oro de oleada 1
  (35→65 por objetivo) y de Vorath (120→240 por objetivos).

## Errores encontrados y corregidos en la integración

1. **Filtración del guardián**: `active_dungeon_info()` expone
   vida/fase/celda/telegrafía del guardián aunque no sea visible. La
   presentación solo lo expone si está entre los enemigos visibles y la
   telegrafía solo si su casilla es visible; nunca usa `guardian_cell`.
2. **Unidades dentro visibles fuera**: sin filtrar `in_dungeon`, la
   expedición seguiría dibujándose/seleccionándose en exterior y
   minimapa. Snapshots exteriores, minimapa, selección e info usan solo
   unidades exteriores; dentro, solo las de la expedición.
3. **Prerrequisito de puerta**: el HUD de construcción solo comprobaba
   Casa; la puerta exige Muralla y ahora el botón lo dice
   («requiere Muralla») y se deshabilita sin ella.
4. **Entrada no descubierta**: `dungeon_info` oculta tipo/nombre/nivel
   pero trae `cleared`; vista, minimapa, selección e info filtran por
   `discovered` antes de mostrar nada.
5. **Avisos que se pisaban**: limpieza + reliquia + draft + objetivo
   caen en el mismo lote de ticks y solo se veía el último. Los avisos
   Fase 5 se concatenan en la línea de estado (con tope).
6. **Descarte de draft obsoleto**: si la mano cambiaba tras elegir
   descarte, el id quedaba huérfano; se limpia si ya no está en mano.
7. **Conflictos de modo**: objetivo de carta contra construcción, orden
   pendiente y teclas de orden; `Esc` cancela el objetivo antes que
   pausar y construir/ordenar lo cancela de forma coherente.
8. **Sintaxis GDScript**: el parser externo cazó concatenaciones de
   cadena multilínea sin continuación y una doble barra invertida en el
   código nuevo; corregidas hasta parsear los 47 `.gd`.

No se cambiaron reglas de lógica en la integración; solo presentación,
filtrado de snapshots y mensajes.

## Limitaciones reales

- **Sin Godot en la máquina**: el GDScript no se ejecutó en motor, la
  escena no se corrió y no hay exportación probada. Escala/pivote de
  sprites, layout real del panel en ventana baja/Android y rendimiento
  quedan para la primera apertura en Godot 4.x.
- Sin animación por frames: poses únicas con balanceo/desplazamiento
  por código, como en fases anteriores.
- Sin guardado todavía (Fase 7), sin campaña completa ni dragón, sin
  tutorial progresivo y sin audio nuevo (Fase 6).
- El draft es panel prominente, no modal: a propósito, para no bloquear
  la defensa mientras el exterior sigue tickeando.

## Cómo ejecutar y jugar

1. Instala Godot 4.x, importa `project.godot` y pulsa **Ejecutar** (F5).
2. Explora hasta descubrir una entrada de mazmorra (rombo morado en el
   minimapa), recluta en el cuartel y acerca hasta 6 unidades a radio 2.
3. Clic en la entrada → **Entrar**. Dentro: clic suelo mover, clic
   enemigo atacar, `H`/`R`/`T` mantener/retirarse/salir; lee los
   números de trampas y esquiva el círculo rojo del guardián.
4. Panel derecho: juega/descarta/roba cartas, elige en el draft,
   revisa reliquias y objetivos. Puerta tras la muralla en el panel de
   construcción. `Espacio` pausa; `Esc` cancela antes que pausar.

## Qué sigue en Fase 6 (sin implementar)

Interfaz y presentación: pantallas completas (principal, nueva partida,
dificultad, pausa, victoria/derrota), animaciones y efectos, audio
completo y verificación de UI en PC y Android. No se ha implementado
nada de eso en esta entrega.
