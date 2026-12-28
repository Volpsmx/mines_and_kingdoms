# Fase 8 — Campaña, tutorial y clímax: entrega y validación

Estado: entregada, pendiente de aprobación. Fases 0–7 aprobadas.
Fase 9 (QA y entrega final) no está implementada.

## Qué se implementó

### Campaña (6 regiones en orden)

Lógica pura en `src/progression/campaign_catalog.gd` (catálogo) y
`src/progression/campaign_state.gd` (progreso), espejada en
`tests/reference/campaign_reference.py`. Cada región fija semilla,
tamaño, sesgo de bioma, densidad de peligros, fuerza/ritmo de
oleadas y campamentos, número de mazmorras, bonus de fauna,
recursos iniciales, edificios/unidades desbloqueados, objetivos
verificables en la sim y recompensa. La dificultad medida
(área × densidad × oleadas + urgencia de primera oleada) crece de
forma estrictamente creciente: 2592 → 7732 → 15180 → 18900 →
32820 → 34056.

| # | Región | Mapa | Peligros | Oleadas | Mazmorras | Objetivos |
|---|--------|------|----------|---------|-----------|-----------|
| I | Nace la Vigilia (Valle de la Vigilia) | 24×18 | 10 % | 60 %, 1ª a 12 min | 1 | Revelar 35 % · completar 2 edificios |
| II | El Bosque de Ceniza | 32×24 | 12 % | 80 %, 1ª a 6 min | 2 | Revelar 45 % · limpiar 1 oleada |
| III | El Pantano del Velo | 40×30 | 13 % | 95 %, 1ª a 6 min | 4 | Limpiar 1 mazmorra · revelar 40 % |
| IV | La Marca de Piedra | 40×30 | 14 % | 110 %, 1ª a 5 min | 4 | Limpiar 1 campamento · limpiar 2 oleadas |
| V | La Nieve de la Vigilia | 48×36 | 15 % | 125 %, 1ª a 5 min | 6 | Limpiar 3 oleadas · poseer 1 reliquia |
| VI | La Corona de Ceniza | 48×36 | 15 % | 130 %, 1ª a 6 min | 5 | Derrotar a Vharok |

- Desbloqueos progresivos: I casa/almacén/granja/cuartel y
  guerrero/arquero; II añade mina/taller/atalaya y
  explorador/lancero; III torre defensiva/muro/puerta y
  caballería; IV herrería y mago (desde ahí, todo). Lo bloqueado
  se rechaza en la sim con motivo `locked_by_campaign` y el HUD lo
  muestra como «se desbloquea en otra región».
- Sesgo de bioma real en generación (`bias` en miliunidades de
  elevación/humedad/temperatura, aplicado antes de clasificar;
  sin sesgo el mundo libre es idéntico). Medido sobre 10 semillas:
  bosque 22→35 %, pantano 2→8 % (con más agua), montaña 10→15 %,
  nieve 6→22 %, desierto 12→28 %. Las 6 regiones con su semilla
  generan partida resoluble por deducción (probado).
- Progresión entre niveles: las reliquias viajan siempre, viajan
  hasta 3 cartas de la mano, los recursos no viajan salvo la
  recompensa del nivel, que entra como bonus inicial del siguiente.
  Completar desbloquea la siguiente región; repetir una región
  actualiza lo que viaja. La derrota conserva los desbloqueos.
- Historia mínima original (Vigilia/Velo/Ceniza): texto breve de
  intro y cierre por región, visible en el mapa de campaña y en la
  pantalla de fin de nivel.
- La partida libre sigue intacta junto a la campaña (menú:
  Continuar · Campaña · Partida libre · Cargar · Opciones ·
  Créditos · Salir).

### Tutorial progresivo y ayudas

10 pasos integrados en la campaña que avanzan solo con la acción
real: revelar (números exactos), bandera, recolectar, casa,
cuartel, reclutar, cazar, carta, mazmorra, oleada. Saltable desde
el HUD. Las acciones hechas fuera de orden se acreditan en cascada
cuando llega su paso (nadie repite una casa ya construida); el paso
de revelar no se acredita en cascada porque fundar el campamento ya
revela casillas. El HUD muestra paso actual y un marcador dorado
pulsa sobre la casilla objetivo (oculta, depósito, sitio válido,
cuartel, criatura o entrada descubierta), con caché de 10 ticks
para no escanear el mapa cada frame.
Ayudas contextuales de una sola vez por campaña: primera emboscada,
primer jefe (Vorath), primera reliquia, llegada del dragón y
primer aliento, en español y con la táctica concreta.

### El dragón: Vharok, la Corona de Ceniza

- 2400 PV, daño 38 mágico, armadura 7, alcance 5,2 casillas.
  Llega en la región VI a los 5 minutos o al revelar el 35 %, lo
  que ocurra antes, desde la casilla de aparición más lejana del
  centro de mando. Banner, música de jefe, sacudida y aviso con
  sus debilidades.
- Ciclo vuelo 120 ticks / tierra 180 ticks. En vuelo vuela en línea
  recta ignorando muros y terreno y escupe fuego al centro de
  mando; al aterrizar hace daño de área (25 físico, radio 1,8).
- Aliento en área telegrafiado: cada 150 ticks (90 en furia) elige
  la casilla con más unidades/trabajadores en radio 2,6, telegrafía
  25 ticks con círculo rojo y arco dorado de cuenta atrás, e
  impacta 55 mágico a personas y 45 a edificios.
- Fases: al 60 % llama 2 trasgos + orco + esqueleto; al 30 % llama
  orco + araña + bestia y entra en furia (+12 daño, aliento más
  frecuente). Si salta de fase 1 a 3, ambas llamadas ocurren.
- Debilidades tácticas reales: en vuelo el cuerpo a cuerpo
  (guerrero/explorador/lancero/caballería) no lo alcanza y su
  armadura física sube +3 (la magia entra con armadura efectiva 3);
  en tierra su armadura baja −3 y los lanceros hacen +18; arqueros
  +8 y magos +6 siempre. El HUD de jefe muestra «en vuelo» /
  «en tierra».
- Recompensa: botín 60 hierro / 300 oro / 80 comida / 30 cristales,
  100 de renombre (doble que Vorath), reliquia y draft como todo
  jefe; su muerte completa el objetivo final y cierra la campaña
  con pantalla «LA CORONA HA CAÍDO» y estadísticas.
- Sprite `assets/sprites/jefe_dragon_ceniza.png` 768×768 RGBA,
  alas extendidas sin recorte, escamas de ceniza/obsidiana,
  membranas rojo sangre, grietas de brasa; se dibuja a 152 px
  (Vorath 108) con Y-sort, elevación y sombra en vuelo. Mapa de
  campaña `assets/ui/fondo_mapa_campana.webp` 1920×1080 sin texto e
  icono de región `assets/sprites/icono_region_campana.png`
  256×256. Limitación honesta del arte: el dragón es cenital alto
  con bastante frente (pecho y cara visibles), más «jefe que mira
  al jugador» que cenital puro de estrategia; a 150 px la silueta
  es inconfundible.

### Guardado v3 y perfil de campaña

Formato sube a v3 (`SAVE_VERSION = 3` en GDScript y espejo):
`CampaignState` entra en la lista blanca, el estado dentro de nivel
(objetivos, tutorial, ayudas, dragón) viaja en ranuras y
autoguardado, y el progreso entre niveles se guarda aparte en
`user://saves/campaign.json` con la misma escritura atómica
`.tmp` + rotación `.bak`. Migración v1→v2→v3 probada: una partida
v2 carga como modo libre con defectos seguros. Autosave también al
completar nivel y al llegar el dragón. Prueba reina también en
campaña: guardar a mitad, cargar y seguir = estado exacto sin
guardar.

### Presentación

Pantalla de mapa de campaña dark con las 6 regiones (✓ completada,
◆ desbloqueada, 🔒 bloqueada), detalle con intro, objetivos, mapa,
bioma, densidad, oleadas, mazmorras y desbloqueos antes de fundar.
HUD con objetivos de región y paso de tutorial con botón de saltar.
Fin de nivel con siguiente región / reintentar / mapa de campaña.
En campaña, reiniciar reintenta la región y el selector de
dificultad no abandona la campaña en silencio.

## Pruebas ejecutadas (números reales)

- Suite espejo Python completa: **279 tests OK** (256 de Fases 1–7
  + 23 nuevos de campaña en `test_campaign_reference.py`:
  dificultad creciente, desbloqueos, las 6 regiones resolubles con
  su número exacto de mazmorras, sesgo de bioma medido, orden de
  desbloqueo y lo que viaja, objetivos, tutorial en orden/cascada/
  salto/ayudas una vez, modificadores aplicados de verdad, victoria
  y derrota de nivel, fases/debilidades/aliento/llamadas del
  dragón, perfil de campaña con recuperación `.bak`, prueba reina
  en campaña y migración v2→v3).
- `tools/validate_fase8.py`: **475 checks, 0 fallos** (
  0 fallos; incluye catálogo y constantes espejados GDScript ↔
  Python, arte, integración, API de guardado y referencias
  `res://` existentes, y corre la suite completa).
- Parser externo de GDScript (gdtoolkit 4.8.0): 54 archivos `.gd`,
  0 errores de sintaxis. No sustituye a Godot.

## Errores encontrados y corregidos

- **API latente de guardado de Fase 7**: `game.gd` llamaba métodos
  inexistentes de `SaveManager` (`save_to_slot`/`load_from_slot`),
  trataba `delete_slot` como StringName, conectaba señales
  inexistentes al adoptar una partida cargada y asignaba campos
  inexistentes del minimapa. Corregido a la API real
  (`save_slot`/`load_slot`/`delete_slot -> bool`,
  `minimap.setup(...)`, reconexión de señales reales); el
  validador comprueba que los nombres viejos no vuelven.
- Sintaxis GDScript: continuación de línea en el sesgo de bioma,
  indentación de la ayuda de emboscada y lambda multilínea en el
  marcador de tutorial (detectados por el parser, corregidos).
- Espejo Python: faltaban hooks de tutorial/contadores (casa,
  cuartel, reclutar, cazar, carta, recolectar, mazmorra, revelar,
  emboscada, primer jefe/reliquia) que el GDScript sí tenía;
  añadidos para paridad real, no solo de catálogo.
- `total_safe` es propiedad en Python y método en GDScript; el
  espejo lo llamaba como método.
- Tutorial: acciones fuera de orden podían dejar pasos imposibles
  de acreditar sin repetir; resuelto con cascada por estado real.
- Reiniciar/cambiar dificultad dentro de campaña salía a partida
  libre en silencio; ahora reintenta la región / avisa.
- Arte: el fondo magenta de generación venía rosado (B≈227) y el
  icono traía sombra fantasma hasta los bordes; recorte recalibrado
  con despill y suelo alfa, verificado en esquinas transparentes.

## Limitaciones reales

- **No hay Godot en esta máquina**: nada se ejecutó en motor.
  Importación, escenas, controles, layout del mapa de campaña y
  del HUD a 1280×720 y tamaños móviles, mezcla de audio,
  rendimiento, `FileAccess` en `user://` y exportaciones quedan
  por verificar en la primera apertura en Godot 4.x. Si Godot
  marca un error, pásame el mensaje exacto y lo corrijo desde ahí.
- El balance de campaña está medido en la sim (dificultad creciente,
  objetivos completables, modificadores reales), pero no jugado de
  principio a fin por una persona; el ajuste fino es Fase 9.
- Al morir el dragón se concede reliquia/draft como a todo jefe,
  pero la pantalla de fin de campaña puede hacer el draft
  inaccesible; queda documentado para Fase 9.
- Versión subida a 0.8.0 en presets; ninguna exportación ejecutada.

## Cómo abrir

1. Godot 4.x estable → Importar → `project.godot` de esta carpeta.
2. F5 → menú → **Campaña** → funda en la región I (el tutorial
   enseña jugando) o **Partida libre** como antes.
3. Controles: los de siempre (clic revelar/ordenar, clic derecho
   bandera o mover/atacar con ejército, WASD/rueda cámara, Espacio
   pausa, Esc cancela). Guardar/cargar en pausa; el progreso de
   campaña se guarda solo.

## Qué sigue (Fase 9, sin implementar)

QA y entrega final: jugar la campaña completa en motor y ajustar
balance, verificar layout/audio/rendimiento en PC y Android,
corregir lo que salga, exportaciones Windows/Linux/macOS/Android
con sus requisitos, y paquetes finales con criterios de
«terminado» verificados en builds exportadas.
