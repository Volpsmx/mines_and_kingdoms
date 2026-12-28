# 16 — Validación de Fase 6: interfaz y presentación

Fase 6 ejecutada sobre las Fases 0–5 aprobadas. Alcance respetado: pantallas,
HUD, animaciones/efectos y audio. No se implementó guardado completo de
partida, campaña completa ni dragón final; eso sigue fuera de esta compuerta.

La lógica de juego no cambió: buscaminas exacto, generación, economía,
trabajadores, fauna, ejército/combate, oleadas, Vorath, mazmorras, cartas,
reliquias, progresión, XP y puerta conservan reglas y constantes de Fase 5.
Lo nuevo vive en presentación, ajustes de preferencias y audio.

## Pantallas e interfaz

### Lenguaje visual

- `src/ui/dark_theme.gd` (`DarkTheme`) centraliza paleta, fuentes y estilos:
  hueso, dorado viejo/brillante, rojo sangre, brasa, musgo, cristal violeta,
  panel casi negro y bordes de latón.
- Paneles grandes con `panel_ui_oscuro.png` como nine-patch; HUD con
  StyleBoxFlat del mismo lenguaje para no deformar esquinas en paneles bajos.
- Tipografía Noto Serif Display para títulos y Noto Sans para HUD/texto, con
  licencia OFL incluida. Manifiesto en `docs/17-arte-audio-fase6.md`.
- Iconografía de recursos reutiliza los sprites reales `recurso_*.png`;
  pausa, velocidad y ajustes usan iconos UI nuevos de hierro/latón.

### Menú principal y nueva partida

- Fondo original 1920×1080, emblema, título, subtítulo y botones grandes:
  Continuar, Nueva partida, Opciones, Créditos y Salir.
- Continuar solo reanuda la partida que sigue en memoria durante la sesión.
  Si no hay partida activa se deshabilita y el tooltip explica que el guardado
  completo llega en Fase 7. No se promete persistencia que no existe.
- Nueva partida permite elegir Pequeña 24×18, Estándar 40×30 o Grande 64×48,
  ver su descripción, editar semilla, generar semilla al azar y fundar el
  reino. Semilla numérica se usa como entero; texto no numérico se convierte
  por hash determinista de presentación antes de crear la partida.
- Créditos funcionales con dirección, desarrollo por fases, originalidad,
  Godot, audio sintetizado y tipografía.

### Pausa, victoria y derrota

- Pausa completa: Continuar, Nueva partida, Opciones, Menú principal y Salir.
  La simulación y las órdenes quedan bloqueadas fuera del estado `playing`.
- Victoria/derrota con fondos propios, título, subtítulo y resumen real de la
  partida: tiempo, dificultad, semilla, oleadas superadas, campamentos,
  mazmorras limpiadas, reliquias x/8, renombre, nivel del reino, enemigos
  caídos, unidades/trabajadores perdidos, criaturas cazadas, edificios en pie
  y recursos totales. Desde ahí: Nueva partida o Menú principal.
- Banners superiores con tween para fundación, oleadas, campamentos, fases de
  Vorath, emboscada, mazmorras, draft/carta, reliquia, nivel y fin de partida.
- Fade de transición al fundar partida y al entrar/salir de mazmorra; el
  cambio visual ocurre en el punto medio.

### Ajustes funcionales

`src/core/game_state.gd` persiste solo preferencias en
`user://settings.cfg`. No serializa mundo, simulación ni progreso.

- Volúmenes independientes: música, efectos, ambiente e interfaz, con
  porcentaje visible y aplicación inmediata a buses.
- Silenciar todo.
- Velocidad de juego 0,5×, 1×, 2× y 3×; también ciclable desde el HUD.
- Calidad baja/media/alta.
- Sacudida de cámara, daño flotante y partículas ambientales activables.
- Controles reasignables: cámara izquierda/derecha/arriba/abajo y pausa.
  Captura de tecla, Esc o clic derecho cancela, una tecla no queda asignada a
  dos acciones reasignables y hay botón para restaurar controles.
- Opciones puede abrirse desde menú, pausa o HUD y regresa al origen correcto.

### HUD y minimapa

- Barra superior con iconos de recursos, población/manutención y estado del
  reino ya existentes, ahora con botones Pausa/Seguir, velocidad, Opciones y
  Menú, todos con tooltip.
- Se mantienen panel de construcción, selección, reclutamiento, cartas,
  reliquias, objetivos, draft, avisos de oleada y barras de jefe/guardián con
  el mismo tema dark y tooltips con información real.
- Minimapa con marco dorado doble, remaches, placa “REGIÓN” y norte “N”;
  sigue mostrando solo lo descubierto y consumiendo sus clics.
- Controles interactivos con `FOCUS_NONE` salvo edición de semilla, para que
  Espacio y atajos no reactiven botones con foco.

## Animaciones y efectos

No se generaron frames nuevos de personajes: la animación de entidades es
**procedural sobre los sprites de pose única** de Fases 3–5. Esto se documenta
así, sin venderlo como animación por frames.

- Trabajadores, unidades, enemigos y criaturas: balanceo e inclinación al
  moverse, orientación por dirección, embestida procedural al atacar,
  retroceso/destello al recibir daño cuando el snapshot lo permite, polvo de
  movimiento y fantasma que se desvanece/encoge al morir.
- Combate: impactos con chispas según calidad, proyectiles con estela,
  resplandor mágico, daño/curación flotante detectado por memoria de HP,
  muerte con partículas y telegrafía de golpe de área de Vorath/guardián más
  legible con círculo, pulso y aviso sonoro/visual.
- Mundo vivo: agua animada, humo, ventanas/antorchas parpadeantes, niebla en
  movimiento y ciclo de luz sutil ya presentes se integran con partículas
  ambientales por bioma: nieve, arena en desierto/costa, motas en
  pantano/agua/río, hojas en bosque y cristal en mazmorra.
- Transiciones: fade de mazmorra, banner de draft/carta, reliquia, subida de
  nivel, aviso/inicio de oleada, llegada/fases de jefe y emboscada.
- Sacudida de cámara breve en emboscada, golpe de jefe, destrucción y derrota,
  respetando ajuste y calidad.

### Presupuesto de rendimiento

- Partículas totales: baja 0; media hasta 90; alta hasta 220.
- Partículas ambientales: baja 0; media hasta 20; alta hasta 48.
- Textos flotantes: máximo 36.
- Calidad baja desactiva partículas, fantasmas de muerte, daño flotante,
  ambiente y sacudida; permanecen sprites, proyectiles e impactos básicos por
  legibilidad.
- Calidad media reduce bursts a la mitad aproximadamente y limita ambiente.
- El redibujo solo por ambiente se limita a unas 20 veces por segundo; los
  efectos activos sí piden redibujo inmediato.
- Coste estimado: en alta, el trabajo extra es dibujo 2D acotado por los caps
  anteriores, sin nodos por partícula. El FPS real en PC/Android modesto solo
  puede medirse en Godot/hardware real y queda para la primera apertura y la
  optimización de Fase 7.

## Audio

`src/audio/audio_manager.gd` se registra como autoload `AudioManager` después
de `GameState`. Crea buses `Music`, `SFX`, `Ambience` y `UI`, precarga los OGG
existentes y, si faltara una pieza, deja silencio en esa ranura sin cascada de
errores.

- Música por estado con crossfade de 1,6 s: menú, exploración/construcción,
  combate/oleada, mazmorra, jefe, victoria y derrota.
- Ambiente por estado/bioma descubierto bajo cámara: bosque, agua, viento
  oscuro y pantano para mazmorra.
- Ducking breve de música en emboscada y pausa.
- Pool de 24 reproductores SFX, cooldown por clave y variación de pitch.
- Hover/click de botones presentes y futuros conectados sin duplicar.
- Efectos conectados a revelar, bandera, construir/completar/destruir,
  recolectar/producir, criatura/caza, muerte, oleada, jefe, emboscada,
  ataques por tipo desde impactos nuevos de la sim, impacto de golpe de área,
  carta/draft, reliquia, nivel, cofre, trampa, orden y error.
- Recolección/producción suena de forma discreta al aumentar recursos, con
  freno de 1,4 s para no saturar la economía.

Método, temas, duraciones, niveles y limitaciones están en
`docs/17-arte-audio-fase6.md` y `assets/audio/MANIFIESTO_AUDIO_FASE6.md`.

## Auditoría de presentación y entrada

Revisión estática realizada sobre código y referencias:

- Estados de pantalla `menu`, `playing`, `paused` y `end`: fuera de
  `playing`, la sim no avanza por órdenes del jugador y `_orders_blocked()`
  bloquea órdenes.
- Paneles de pantalla con `MOUSE_FILTER_STOP` y scroll interno cuando el
  contenido supera la altura útil; ancho responsive limitado por viewport.
- HUD/minimapa/paneles consumen clics; emulación ratón↔táctil desactivada en
  `project.godot` para evitar doble disparo.
- Botones con foco desactivado salvo LineEdit de semilla; reasignación de
  teclas consume el input de captura y permite cancelar.
- Reinicio/nueva partida limpia pausa, selección, modos, temporizadores,
  efectos, memoria de HP, estadísticas y firma de impactos.
- Cámara, zoom, arrastre y redimensionado conservan la auditoría de fases
  anteriores; no se tocaron reglas de cámara salvo shake por offset.
- Objetivos táctiles principales de pantallas son grandes; algunos botones
  densos del HUD heredado siguen alrededor de 40 px y deben probarse en móvil
  real. La proporción objetivo sigue landscape 1280×720 con stretch
  `canvas_items` y aspecto expandido.

No se pudo verificar layout real en ventana pequeña/grande ni en Android sin
Godot/dispositivo. La auditoría es estática y debe confirmarse en motor.

## Pruebas ejecutadas

- Suite espejo Python sin regresión: **246 pruebas OK** con
  `python3 -m unittest discover -s tests/reference`.
- Validador de Fase 6: `python3 tools/validate_fase6.py` → **1127 comprobaciones, 0 fallos**, con estructura,
  documentos, clases, constantes/catálogos espejados, auditoría de pantallas,
  ajustes, efectos, arte UI, fuentes/licencia, audio OGG/duraciones,
  referencias `res://` existentes y suite por subprocess.
- Sintaxis GDScript: parser externo gdtoolkit/gdparse sobre los **50 `.gd`**
  del proyecto, sin errores de sintaxis. Esto no sustituye a Godot.
- Audio: decodificación y medición de los 36 OGG ya registradas en el
  manifiesto; el validador repite cabecera/duración con ffprobe.
- Arte UI: dimensiones exactas comprobadas por validador y revisión visual de
  producción registrada en el manifiesto UI.


## Errores encontrados y corregidos

- Nombres de audio producidos diferían de los esperados por el código
  (`musica_exploracion_construccion`, `musica_combate_oleada`, prefijo
  `sfx_`); se adaptó `AudioManager` a los archivos reales y se reutilizó
  ambiente de pantano para mazmorra.
- Faltaba registrar `AudioManager` como autoload; se añadió en
  `project.godot` después de `GameState`.
- Un `match` multilínea de biomas en partículas ambientales no parseaba con
  gdparse; se sustituyó por `if/elif` equivalente.
- Referencias fallback a fondos/emblemas inexistentes en `screens.gd` se
  eliminaron para que toda referencia `res://` exista en disco.
- El redibujo por ambiente podía pedir redraw cada frame; se limitó a ~20 fps
  cuando solo hay ambiente.
- El sonido de recolección solo sonaba al cazar; se conectó también a aumentos
  reales de recursos con freno temporal.
- `DarkTheme` buscaba fuentes por coincidencia difusa y el validador no podía
  verificar Noto Serif Display/Noto Sans; se cambiaron a rutas explícitas OFL.
- Alfa inicial del emblema y panel demasiado negro fueron rechazados y
  rehechos durante la producción de arte.

## Limitaciones reales

- **No hay Godot instalado en esta máquina.** No se ejecutó importación,
  escena, controles, mezcla de audio, layout ni exportación en motor. Solo el
  motor puede probar parseo semántico completo, autoloads, buses, loop OGG,
  nine-patch, tweens, foco/input, rendimiento y Android.
- Animación de entidades procedural, no por frames. La consistencia de frames
  generados para 107 sprites no se intentó en esta fase.
- Audio sintetizado original, no orquesta grabada; una variante por SFX y sin
  stems adaptativos.
- Fondos PNG pesados; posible optimización WebP/JPG tras prueba en motor.
- Continuar es solo memoria de sesión. Guardado completo, autosave y carga
  idéntica son Fase 7.
- Balance, campaña, tutorial final, dragón y contenido cerrado no son Fase 6.

## Cómo abrir y probar

1. Instala Godot 4.x estable desde godotengine.org.
2. Importa `project.godot` desde el gestor de proyectos.
3. Ejecuta con F5. Debe abrir en menú principal con música de menú.
4. Prueba Nueva partida con dificultad/semilla, Opciones, Créditos, pausa,
   velocidad, volumen, calidad, reasignación de teclas, oleada, mazmorra,
   carta/reliquia/nivel y victoria/derrota si llegas.
5. Si Godot marca un error, copia el mensaje exacto y la línea; sin ese texto
   no se debe adivinar la causa.

## Siguiente compuerta

Fase 7 sería guardado completo versionado, autosave, optimización de
rendimiento y compatibilidad. No se implementó en esta entrega y requiere
aprobación de Fase 6 antes de empezar.
