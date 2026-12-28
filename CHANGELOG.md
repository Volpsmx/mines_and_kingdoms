# Changelog — MINES & KINGDOMS

## 1.0.1 — Menú visible: arreglo de textos envueltos
- Causa raíz encontrada en motor real (Godot 4.2.2, Xvfb/llvmpipe,
  captura 1280×720 del 2026-12-25): en Godot 4, un `Label` con
  autowrap combinado con `clip_text` o con overrun de elipsis
  reporta tamaño mínimo (1, 1); el contenedor le asigna 1 px de
  alto y el texto queda recortado por completo. `make_label` y el
  `_make_label` del HUD ponían clip+elipsis siempre, y cada texto
  envuelto añadía autowrap encima: título y subtítulo del menú
  invisibles, y el mismo bug en títulos de pantalla (Nuevo reino,
  Opciones, Créditos, Pausa, Campaña, Guardar/cargar, fin de
  partida, banner) y en etiquetas envueltas del HUD (selección,
  cartas, reliquias, objetivos, ayuda, tutorial).
- Arreglo de raíz: nuevo `DarkTheme.wrap_label()` (autowrap sin
  clip ni elipsis) y los 29 sitios que asignaban autowrap a mano
  pasan por él. Las etiquetas de una línea conservan clip+elipsis.
- Menú principal redimensionado para caber en 720 px con margen:
  panel medido de 673 px (23,5 px arriba y abajo), título
  «MINES & / KINGDOMS» en dorado con contorno, subtítulo, 7
  botones de 44 px y nota inferior ya sin caer sobre el marco
  dorado (márgenes del panel texturizado 32/38). La sombra
  izquierda pasa de rectángulo duro al 58 % a degradado que se
  desvanece hacia la escena; el fondo completo se lee sin perder
  legibilidad. Sin cambios de funcionalidad ni de textos.
- Paneles centrados: el scroll interno ya no fuerza 716 px en una
  ventana de 720 (tope 596 + márgenes = 672) y se ajusta al
  contenido cuando este es más bajo (Créditos 557 px, Pausa
  530 px medidos). Barra de scroll en latón oscuro en vez de la
  gris por defecto del motor.
- Verificado con capturas reales de Godot 4.2.2 a 1280×720
  (menú, créditos, opciones, pausa y partida en curso) y con la
  suite existente; importación y arranque desde extracción limpia
  del zip sin errores de script. Sin verificar aún: ventana real
  con GPU, audio de oído, rendimiento y exportaciones firmadas.

## 1.0.0 — Fase 9: QA y entrega final
- Campaña completa y partida libre simuladas hasta la victoria con
  jugador guionizado; fuzzing con 534 248 invariantes y guardado
  ida y vuelta sin violaciones.
- Balance corregido con antes/después medido: región I (objetivos
  75 % revelado / 4 edificios; antes se ganaba en 77 ticks) y
  región VI (Vharok llega a los 9 min o al 50 % revelado; antes era
  imposible con los recursos del mapa).
- Soft-lock corregido: oleadas, campamentos y el dragón ya no
  pueden aparecer en bolsas sin camino al centro de mando.
- Espejo Python alineado con el GDScript en bonus anti-dragón y
  furia; alias de sonido `ui_confirm` que faltaba; reinicio de
  partida limpia también eventos de autoguardado y caché del
  tutorial; objetivos táctiles a 40 px; textos en español pulidos
  (segundos en vez de ticks, nombres consistentes).
- Versión 1.0.0, README de jugador y técnico, lista de verificación
  de primera apertura en Godot y paquete final verificado por
  hashes. Informe: `docs/20-validacion-fase9-entrega-final.md`.

## 0.8.0 — Fase 8: campaña, tutorial y clímax
- Campaña de 6 regiones desbloqueables con objetivos, modificadores
  y sesgo de bioma reales; tutorial progresivo por acciones y
  ayudas contextuales.
- Vharok, la Corona de Ceniza: dragón con vuelo, aliento
  telegrafiado, llamadas, furia y debilidades tácticas.
- Guardado v3 con migración v1→v2→v3 y perfil de campaña.

## 0.7.0 — Fase 7: guardado, optimización y compatibilidad
- Guardado completo versionado: 3 ranuras + autoguardado, checksum,
  migración, ida y vuelta exacta probada.
- Optimización medida sin cambiar reglas; fondos WebP;
  accesibilidad (escala UI, contraste alto); presets de exportación
  revisados con requisitos exactos.

## 0.6.0 — Fase 6: interfaz y presentación
- Menú, nueva partida, opciones, créditos, pausa y victoria/derrota
  con estadísticas reales; ajustes persistentes y controles
  reasignables.
- Animación procedural, efectos con presupuesto por calidad y
  audio original completo por estados (36 OGG).

## 0.5.0 — Fase 5: mazmorras, cartas y reliquias
- 4 tipos de mazmorra con interior jugable, trampas con números
  exactos, cofres y guardianes con fases.
- 12 cartas con mazo/mano/draft, 8 reliquias únicas, renombre y
  objetivos, experiencia de unidades y puerta de muralla.

## 0.4.0 — Fase 4: ejército y combate
- 6 unidades reclutables con coste y manutención, órdenes y
  formación; 6 enemigos con IA por estados, oleadas, campamentos y
  Vorath como primer jefe.
- Emboscada al revelar un peligro con ejército en radio; números
  siempre exactos.

## 0.3.0 — Fase 3: trabajadores, construcción y fauna
- Economía de 6 recursos con almacenamiento, 11 edificios con obra
  progresiva y mejoras, trabajadores con tareas y rutas.
- Fauna extraña cazable conectada a la economía; identidad visual
  dark/grimdark y set de sprites integrado.

## 0.2.0 — Fase 2: mundo y exploración
- Generación procedural por semilla: 9 biomas, ríos, depósitos por
  bioma, campamento seguro, niebla y descubrimiento, minimapa.

## 0.1.0 — Fase 1: núcleo jugable
- Buscaminas estratégico jugable: números exactos, flood fill,
  banderas, primera casilla segura y tableros resolubles por
  deducción sin adivinar.

## 0.0.0 — Fase 0: especificación y arquitectura
- Visión, diseño completo, arquitectura por módulos, plan de
  pruebas, fases y dirección artística.
