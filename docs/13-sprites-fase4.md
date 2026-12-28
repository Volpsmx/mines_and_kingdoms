# 13 — Sprites de la Fase 4 (ejército y combate)

**Estado:** 13 piezas nuevas generadas, revisadas visualmente pieza por pieza,
procesadas a PNG con alfa y verificadas por código. Mismo estilo dark/grimdark,
vista cenital 2.5D, paleta sombría y acabado pictórico del set de
`docs/10-sprites.md`. **Integración final cerrada (2026-12-24):** manifiesto
principal actualizado en `docs/10-sprites.md`, tamaños de dibujo de la tabla
aplicados en `src/world/board_view.gd`, choque del explorador resuelto
(abajo) y `tools/validate_fase4.py` exige las 13 piezas en disco (firma,
lienzo exacto, RGBA y alfa real). Sin verificar en motor: no hay Godot en
esta máquina.

## Manifiesto de piezas nuevas (`assets/sprites/`)

Todas 256×256 con alfa, salvo el jefe (512×512). Contenido normalizado con
margen uniforme (máx. 90 % de ancho / 86 % de alto del lienzo), base alineada
al 92 % del alto y sombra suave integrada bajo la base, como el set existente.
Pivote recomendado para Y-sort: (0.5, 0.95) aprox. (base con sombra).

| Archivo | Lienzo | Rol | Tamaño de dibujo sugerido* |
|---|---|---|---|
| `unidad_guerrero.png` | 256 | Guerrero humano: espada, escudo oscuro con emblema rojo sangre, armadura gastada, estandarte rojo rasgado a la espalda | 36 px |
| `unidad_arquero.png` | 256 | Arquero con arco largo en mano, flecha montada, capucha y capa verde musgo oscuro, carcaj | 36 px |
| `unidad_explorador.png` | 256 | Explorador militar: capa oscura rasgada, ballesta ligera en mano, daga y cuerda (distinto del cazador aldeano `personaje_cazador`, ver abajo) | 36 px |
| `unidad_lancero.png` | 256 | Lancero con lanza larga vertical y escudo alto de torre con franja rojo sangre | 38 px |
| `unidad_caballeria.png` | 256 | Jinete oscuro en caballo de guerra negro con bardas de hierro, gualdrapa rojo sangre rasgada y lanza con banderín | 54 px |
| `unidad_mago.png` | 256 | Mago de guerra: bastón con cristal morado brillante, túnica oscura rasgada, libro encadenado | 38 px |
| `enemigo_trasgo.png` | 256 | Trasgo pequeño y rápido en pose de acecho/salto, daga oxidada, ojos ámbar brillantes | 27 px |
| `enemigo_orco.png` | 256 | Orco corpulento con hacha grande, placas oscuras con pinchos, pintura de guerra rojo sangre | 46 px |
| `enemigo_esqueleto.png` | 256 | Esqueleto arquero: huesos amarillentos, harapos, cota oxidada, arco y carcaj, ojos verdes brillantes | 36 px |
| `enemigo_troll.png` | 256 | Troll tanque enorme, piel pétrea gris verdosa con musgo, garrote de tronco con raíces | 58 px |
| `enemigo_arana.png` | 256 | Araña gigante enemiga en pose de ataque, colmillos con goteo, ojos rojos, marca rojo sangre en el abdomen | 54 px |
| `enemigo_bestia.png` | 256 | Bestia de carga cuadrúpeda: cuernos grandes, lomo acorazado de placas pétreas, armazón de carga y cadenas | 58 px |
| `jefe_vorath.png` | 512 | Vorath, el Troll de Guerra: jefe menor, armadura de guerra de hierro negro con pinchos y cadenas, martillo enorme, dos estandartes rojo sangre a la espalda, cicatrices, corona de pinchos | 100–115 px |

\* Referencia: los trabajadores de la Fase 3 se dibujan a 34 px. La escala
relativa entre piezas está normalizada por lienzo, no por metro real: el
trasgo llena su lienzo igual que el troll, así que la diferencia de tamaño
real debe darla el tamaño de dibujo en la integración (columna derecha).

## Reutilizaciones evaluadas (ninguna: las 13 son nuevas)

- **Guerrero vs. `unidad_guardia` existente:** el guardia lleva lanza y escudo,
  así que reutilizarlo como guerrero habría duplicado la silueta del lancero y
  dejado al guerrero sin espada ni estandarte. Se generó guerrero nuevo; el
  guardia queda libre para guarnición/milicia si el diseño lo pide.
- **Explorador militar vs. explorador aldeano existente:** el aldeano lleva el
  arco a la espalda y capucha, silueta casi idéntica a la del arquero nuevo.
  Se generó un explorador militar con capa y ballesta ligera. El contrato de
  nombres pedía `unidad_explorador.png`, el mismo archivo que usaba el
  explorador aldeano (cazador en la Fase 3). **Resuelto en la integración
  final:** el aldeano se restauró desde `originales/unidad_explorador.webp`
  como `personaje_cazador.png` (256×256 RGBA, normalización de personajes de
  Fase 3: contenido 230 px, base en y=248, sombra integrada) y la caza lo
  usa (`unit_hunter` en `board_view.gd`); `unidad_explorador.png` queda solo
  para la unidad militar y su icono HUD. Ningún rol comparte sprite y las
  siluetas se distinguen a tamaño de juego (capucha verde con arco a la
  espalda frente a bufanda rojo sangre con ballesta en mano).
- **Araña enemiga vs. `criatura_arana_pantano`:** la de pantano es una araña
  cenital pasiva, sin colmillos ni ojos visibles; no se lee como enemiga. Se
  generó variante agresiva nueva (pose de ataque, colmillos, ojos rojos). La
  de pantano sigue disponible como fauna.

## Proceso

1. Generación pieza por pieza (1600×1600) con el mismo bloque de estilo
   grimdark del set: paleta desaturada (piedra gris oscura, madera envejecida,
   pizarra, rojo sangre, dorado viejo), luz cálida desde arriba-izquierda,
   silueta legible a tamaño de juego, fondo plano magenta para recorte
   (verde para el mago, para no contaminar el cristal morado). Originales
   aceptados en `assets/sprites/originales/*.webp`
   (`unidad_explorador_militar.webp` para no pisar el original aldeano).
2. Revisión visual de cada pieza antes de aceptarla, comparada contra el
   guardia, el explorador aldeano, la araña de pantano y el jabalí acorazado
   del set existente: sin deformidades, sin texto, sin piezas cortadas.
3. Procesado con Python/PIL/numpy/scipy: muestreo del color de fondo por
   esquinas (el generador da un magenta rosado ~[253,0,190], no `#FF00FF`
   exacto), chroma key con alfa suave, despill de bordes (exceso R/B sobre G
   en magenta; exceso G en verde), eliminación de islas pequeñas, recorte al
   contenido, normalización a 256×256 (jefe 512×512) con base alineada y
   sombra suave integrada.
4. Verificación por código de las 13 piezas: tamaño exacto, modo RGBA,
   esquinas con alfa 0, y halo del color de fondo residual de 0–5 px
   semitransparentes por sprite (máximo en el jefe, sobre 512×512; en la
   práctica, sin halo visible).
5. Hojas de contacto revisadas visualmente sobre pradera oscura y sobre fondo
   oscuro, más tira de control a 56 px: conjunto cohesivo con el set y
   siluetas distinguibles a tamaño de juego (espada/escudo, arco, ballesta,
   lanza/escudo alto, caballo, cristal morado; trasgo, orco, esqueleto, troll,
   araña, bestia y jefe inconfundibles entre sí).

## Hojas de contacto

- `assets/sprites/hoja_contacto_fase4_pradera.png` — las 13 piezas sobre
  pradera oscura, con etiqueta.
- `assets/sprites/hoja_contacto_fase4_oscuro.png` — las 13 piezas sobre fondo
  oscuro, con etiqueta.

## Intentos y rechazos

- `enemigo_esqueleto` intento 1: **rechazado** — las piernas quedaban cortadas
  bajo la rodilla, sin pies. Regenerado con la figura ocupando el 75 % central
  del encuadre; el intento 2 es el aceptado. El rechazo se conserva en
  `originales/enemigo_esqueleto_intento1.webp`.
- Las otras 12 piezas pasaron a la primera.
- Defectos menores aceptados y documentados: el explorador militar tiene la
  bufanda rojo sangre algo más viva que el resto de la paleta; el trasgo está
  en pose de salto/acecho con los pies sin apoyar (la sombra integrada lo
  asienta); el bastón del mago se pierde tras la túnica en su tramo bajo; la
  bestia tiene aire bovino aunque el lomo acorazado y el armazón la separan de
  un buey normal; el martillo de Vorath lleva marcas tipo runa grabadas (no es
  texto legible).

## Limitaciones honestas

- Poses únicas sin frames: sin animación de caminar, atacar, disparar o morir,
  ni direcciones, igual que el set de la Fase 3. El movimiento tendrá que
  leerse con balanceo/volteo por código o con frames futuros.
- Acabado pictórico de alta resolución, no pixel art: filtrado lineal en
  Godot, como ya está configurado.
- Escala por lienzo, no por metro: sin los tamaños de dibujo sugeridos, el
  trasgo se vería tan grande como el troll y la caballería como un humano.
  Los tamaños de la tabla están aplicados como constantes en la presentación
  (Vorath a 108 px, dentro del rango 100–115) y exigidos por el validador;
  su legibilidad sobre el mapa real sigue sin verificar en motor.
- Una sola variante por tipo de unidad/enemigo: sin variantes de facción,
  nivel, herido o cadáver.
- No verificado en motor (sin Godot en esta máquina): escala, pivote y
  legibilidad sobre el mapa real quedan para la primera prueba de la Fase 4
  en Godot 4.x.
