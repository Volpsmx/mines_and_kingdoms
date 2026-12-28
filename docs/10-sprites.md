# 10 — Sprites profesionales (set dark / grimdark)

**Estado:** set generado, revisado pieza por pieza y procesado a PNG con alfa.
**Integrado en la presentación de la Fase 3** sobre este manifiesto: ver
`docs/11-integracion-sprites.md` (mapa tipo→sprite, Y-sort, respaldos).
**Ampliado e integrado en la Fase 4** (2026-12-24): 13 piezas nuevas de
ejército/enemigos/jefe detalladas en `docs/13-sprites-fase4.md` y resumidas
abajo. La integración final resolvió el choque de nombre del explorador
(ver «Personajes» y «Fase 4»).
**Ampliado e integrado en la Fase 5**: 33 piezas nuevas de mazmorras,
guardianes e iconos de cartas/reliquias detalladas en
`docs/15-sprites-fase5.md` e integradas en la presentación (ver
`docs/14-validacion-fase5.md`, incluido el mapeo semántico id→icono);
total del set: **107 piezas** (61 de Fase 3 + 13 de Fase 4 + 33 de
Fase 5), más las hojas de contacto y las escenas de prueba.

## Dirección visual aplicada

Corrección del usuario: *«Un estilo oscuro, dark… y no me refiero a la iluminación,
si no el estilo»*. Identidad de fantasía oscura / grimdark:

- Paleta sombría y desaturada: piedra gris oscura desgastada, madera envejecida,
  techos de pizarra oscura y teja rojo sangre apagada, verdes profundos musgosos,
  agua oscura azul verdosa; acentos de rojo sangre, dorado viejo y luz cálida de
  antorchas/ventanas contra la oscuridad.
- Arquitectura gótica y militar: pináculos, almenas, arcos apuntados, estandartes
  oscuros con emblemas, herrajes y pinchos de hierro negro, cadenas, gárgolas.
- Ambiente: niebla baja, árboles retorcidos, pinos oscuros, rocas afiladas, cuervos.
- Vista cenital 2.5D de estrategia (techo/lomo completo, poca fachada), luz cálida
  desde arriba-izquierda en todo el set, siluetas legibles a tamaño de juego:
  oscuro no significa ilegible.
- La imagen de referencia del usuario se usó solo como dirección de cámara y nivel
  de detalle, nunca como fuente de assets; todo el arte es original generado.

## Cómo se generó y procesó

1. Generación con herramienta de imágenes, pieza por pieza (1024×1024), en lotes,
   con el mismo bloque de estilo grimdark. Cada pieza se revisó visualmente antes
   de aceptarla; las rechazadas se regeneraron (ver «Intentos y rechazos»).
2. Un primer set completo en clave cálida/alegre quedó **descartado** tras la
   corrección de estilo del usuario; se conserva en
   `assets/sprites/originales/clave_clara_descartada/` y no forma parte del set.
3. Originales dark aceptados: `assets/sprites/originales/*.webp` (fondo magenta
   para recorte, verde para el cristal). Los intentos rechazados se conservan con
   sufijo `_intentoN` / `_dark_intentoN`.
4. Procesado con Python/PIL/numpy/scipy: muestreo del color de fondo por esquinas,
   chroma key con alfa suave y tolerancia (el generador no da `#FF00FF` exacto),
   contracción de máscara de 1 px, despill de bordes y neutralización de la niebla
   teñida de magenta, eliminación de islas pequeñas, recorte al contenido,
   normalización de tamaño y sombra suave integrada bajo la base.
5. Tiles de terreno: pase de seamless por offset + mezcla en cruz antes de
   redimensionar; quedan opacos (sin alfa) a propósito.
6. Verificación por código: 61 PNG finales con tamaño exacto, esquinas
   transparentes en todos los sprites con alfa, halo magenta residual máximo de
   281 px semitransparentes por sprite (<0,5 % del lienzo, en follaje), y
   discontinuidad de borde en tiles entre 1,4 y 7,4 (media por canal, sobre 255).
7. Fase 4: las 13 piezas nuevas se generaron y procesaron igual (detalle y
   rechazos en `docs/13-sprites-fase4.md`) y `tools/validate_fase4.py` las
   exige en disco: firma PNG, lienzo exacto (256, jefe 512), RGBA y alfa real
   decodificada (esquinas transparentes, contenido opaco). El cazador aldeano
   restaurado (abajo) pasa la misma exigencia.

## Tamaños, huellas y pivotes

| Grupo | Lienzo | Huella sugerida | Pivote recomendado (Y-sort) |
|---|---|---|---|
| Centro de mando | 512×512 | 3×3 casillas | (0.5, 0.97) base |
| Edificios normales | 384×384 | 2×2 casillas | (0.5, 0.97) base |
| Muralla recta / esquina | 384×384 | 1×1 casilla | (0.5, 0.97) base |
| Muralla puerta | 384×384 | 2×1 casillas | (0.5, 0.97) base |
| Decoración y recursos | 256×256 | 1×1 (montaña 2×2) | decoración (0.5, 0.97); recursos (0.5, 0.5) |
| Personajes | 256×256 | 1×1 casilla | (0.5, 0.97) pies |
| Ejército y enemigos (Fase 4) | 256×256 | 1×1 casilla | (0.5, 0.97) base |
| Jefe Vorath (Fase 4) | 512×512 | ~3×3 visual, huella lógica 1×1 | (0.5, 0.97) base |
| Criaturas | 256×256 | 1×1; grandes 2×2* | (0.5, 0.97) base |
| Tiles de terreno | 256×256 opaco | 1×1 repetible | (0, 0), sin Y-sort |

\* Grandes: jabalí acorazado, araña de pantano, tortuga roca y gusano de desierto.
El niño ocupa ~62 % del alto de su lienzo a propósito (escala menor documentada);
el resto de personajes llena ~90 %.

## Manifiesto de archivos (`assets/sprites/`)

### Edificios (14)
`edificio_centro_mando` 512 · `edificio_casa`, `edificio_almacen`,
`edificio_granja`, `edificio_herreria`, `edificio_taller`, `edificio_mina`,
`edificio_torre_vigilancia`, `edificio_torre_defensa`, `edificio_muralla_recta`,
`edificio_muralla_esquina`, `edificio_muralla_puerta`, `edificio_cuartel`,
`edificio_campamento` — todos 384.

### Terreno y decoración (15)
Tiles 256 opacos: `terreno_pradera`, `terreno_camino_piedra`, `terreno_agua`,
`terreno_costa_arena`, `terreno_desierto`, `terreno_nieve`, `terreno_pantano`.
Decoración 256 con alfa: `decoracion_arbol_frondoso_1/2/3`,
`decoracion_pino_1/2`, `decoracion_roca_grande`, `decoracion_montana_nevada`,
`decoracion_arbustos`.

### Recursos (6, 256)
`recurso_madera`, `recurso_piedra`, `recurso_hierro`, `recurso_oro`,
`recurso_alimentos`, `recurso_cristal_magico`.

### Personajes (15, 256)
`unidad_trabajador`, `unidad_trabajador_troncos`, `unidad_trabajador_pico`,
`unidad_lenador`, `unidad_minero`, `unidad_granjero`, `unidad_herrero`,
`unidad_constructor`, `unidad_capataz`, `personaje_cazador`, `unidad_guardia`
(respaldo del guerrero si faltara su sprite), `unidad_anciano`,
`unidad_mercader`, `unidad_aldeana`, `unidad_nino` (escala menor).

**Choque de nombre resuelto (integración Fase 4):** en Fase 3 el cazador
aldeano (capucha verde, arco a la espalda) se llamaba `unidad_explorador`,
pero en Fase 4 ese nombre es el explorador **militar** (capa rasgada,
ballesta en mano, bufanda rojo sangre). Para que ningún rol comparta sprite
con otro, el aldeano se restauró desde su original
`originales/unidad_explorador.webp` como **`personaje_cazador.png`**
(procesado como el set de personajes: chroma key magenta muestreado por
esquinas, despill, sin islas, normalizado a 256×256 RGBA con contenido de
230 px de alto y base opaca en y=248 — pivote 0.97 — y sombra suave
integrada; esquinas con alfa 0). La presentación usa `personaje_cazador`
para la tarea de caza (`unit_hunter`) y `unidad_explorador` solo para la
unidad militar y su icono de reclutamiento. Siluetas distinguibles también
a tamaño de juego (capucha/arco a la espalda frente a bufanda roja/ballesta
en mano), verificado sobre fondo oscuro a 34/36 px.

### Criaturas extrañas cazables (11, 256)

| Archivo | Bioma sugerido | Peligro | Rol de caza |
|---|---|---|---|
| `criatura_ciervo_sombrio` | Bosque | Bajo | Presa de bosque |
| `criatura_jabali_acorazado` | Bosque / pradera | Alto | Presa dura y peligrosa |
| `criatura_lobo_niebla` | Bosque / nieve | Alto | Depredador |
| `criatura_arana_pantano` | Pantano | Alto | Peligrosa |
| `criatura_cuervo_carronero` | Pradera / costa | Bajo | Carroñero, botín menor |
| `criatura_sapo_pantano` | Pantano | Medio | Presa con hongos |
| `criatura_cabra_montana` | Montaña / nieve | Medio | Presa de altura |
| `criatura_zorro_dos_colas` | Pradera | Bajo | Pequeña y rápida |
| `criatura_tortuga_roca` | Costa / montaña | Medio | Lenta, presa valiosa |
| `criatura_gusano_desierto` | Desierto | Alto | Emboscada de arena |
| `criatura_luminiscente` | Bosque oscuro | Medio | Presa especial de cristales |

### Ejército, enemigos y jefe — Fase 4 (13, detalle en `docs/13-sprites-fase4.md`)

Unidades (256): `unidad_guerrero` (espada, escudo con emblema rojo,
estandarte), `unidad_arquero` (arco largo, capucha y capa verde musgo),
`unidad_explorador` (militar: ballesta ligera, bufanda rojo sangre),
`unidad_lancero` (lanza larga, escudo alto de torre), `unidad_caballeria`
(jinete en caballo de guerra negro), `unidad_mago` (bastón con cristal
morado). Enemigos (256): `enemigo_trasgo`, `enemigo_orco`,
`enemigo_esqueleto`, `enemigo_troll`, `enemigo_arana`, `enemigo_bestia`.
Jefe (512): `jefe_vorath`, el Troll de Guerra.

Tamaños de dibujo aplicados en `src/world/board_view.gd`
(`UNIT_SPRITE_SIZE` / `ENEMY_SPRITE_SIZE`, exigidos por el validador):
guerrero/arquero/explorador 36 px, lancero/mago 38, caballería 54;
trasgo 27, esqueleto 36, orco 46, araña 54, troll/bestia 58 y Vorath 108
(rango sugerido 100–115 en `docs/13`). La diferencia de tamaño es real
porque la escala la da el tamaño de dibujo, no el lienzo: el trasgo llena
su lienzo igual que el troll. Y-sort por la base dibujada, barras de vida
escaladas sobre la cabeza y anillo de selección elíptico en la base a
escala de cada sprite. Sin verificar en motor (sin Godot en esta máquina).

### Mazmorras, guardianes e iconos — Fase 5 (33, detalle en `docs/15-sprites-fase5.md`)
4 entradas 384×384 (`mazmorra_cripta_bosque`, `mazmorra_mina_abandonada`,
`mazmorra_templo_pantano`, `mazmorra_tumba_desierto`), interior 256×256
(`mazmorra_suelo` y `mazmorra_muro` opacos repetibles, `mazmorra_cofre`,
`mazmorra_trampa`, `mazmorra_salida`), 4 guardianes 512×512
(`guardian_cripta`, `guardian_mina`, `guardian_pantano`, `guardian_tumba`),
12 iconos de carta y 8 de reliquia 256×256. La puerta de muralla reutiliza
`edificio_muralla_puerta.png` del set de Fase 3. `tools/validate_fase5.py`
exige las 33 en disco con lienzo exacto y alfa real (suelo/muro con alfa
mínimo 255) y sus rutas/mapeo en código.

### Hojas y escena de prueba
- `hoja_contacto_pradera.png` — set completo sobre pradera.
- `hoja_contacto_oscuro.png` — set completo sobre fondo oscuro.
- `hoja_contacto_fase4_pradera.png` / `hoja_contacto_fase4_oscuro.png` —
  las 13 piezas de Fase 4 sobre pradera oscura y fondo oscuro.
- `escena_prueba_pueblo.png` — pueblito compuesto con río, camino, edificios,
  personajes, recursos y criaturas para juzgar cohesión y escala.

## Intentos y rechazos (resumen honesto)

- Set en clave clara/alegre completo: descartado por corrección de estilo.
- En clave dark se regeneraron por rechazo visual: herrería y taller (humo/techo
  cortados por el borde), campamento (isla de suelo y calaveras), muralla recta
  ×2 (no repetible / cámara frontal), montaña nevada (fondo burdeos y disco de
  suelo), trabajador base (retrato frontal realista), recurso madera ×2 (cámara
  lateral, fotorrealista), recurso hierro (forma cónica cristalina), desierto
  (moteado denso de piedras), y criaturas ciervo, lobo, cabra, zorro y
  luminiscente (cámara lateral/frontal o fondo oscuro). Los rechazos se conservan
  en `originales/` con sufijo de intento.
- Aceptados con defectos menores documentados en la revisión: granja y cuartel
  grandes en el lienzo (normalizados al procesar), muralla recta con extremos no
  idénticos (costura visible si se repite en fila larga), capataz con sombrero
  tipo tricornio, minero con casco de aire moderno, sapo con pose algo cómica,
  desierto muy oscuro (puede leerse como tierra húmeda), costa y nieve de
  identidad dependiente del contexto, oro más brillante que «viejo apagado».

## Limitaciones honestas

- Consistencia de generación IA: acabado pictórico/render de alta resolución, no
  pixel art nítido de atlas 32×32 como marcaba la dirección de Fase 0; a tamaño
  de juego se lee bien, pero el filtrado en Godot debería ser lineal (no nearest)
  con estos sprites, o habrá que redibujar en pixel art para ese acabado.
- Sin animación: personajes y criaturas son poses únicas (sin frames de caminar,
  trabajar o atacar, ni direcciones). El trabajador tiene 3 poses sueltas, no un
  ciclo. La animación por frames queda pendiente y no se finge.
- Sin estados de obra ni de daño de edificios; sin variantes de nivel I–III.
- Tiles sin autotile: un tile base por bioma (sin variantes, sin transiciones de
  costa/río/camino por bordes). El seamless es por mezcla, no arte de bordes.
- Muralla recta no empalma perfecto en repetición larga; esquina y puerta son
  piezas únicas de composición, no un sistema de autotile de muralla.
- Bases con niebla integrada en varios edificios: al recortar queda niebla gris
  translúcida en la base; si estorba en el mapa, se puede enmascarar en procesado.
- Escala relativa entre piezas normalizada por lienzo, no por metro real: al
  integrar hay que ajustar escala por edificio/unidad en escena.

## Qué sigue para integrarlos

1. Hecho en Fase 3 y cerrado en Fases 4–5: la presentación dibuja estos PNG con
   Y-sort por base, pivotes de la tabla y escala por huella/tamaño de dibujo,
   con el dibujo por código como respaldo pieza por pieza.
2. Atlas/TileSet en Godot con los tiles de terreno y variantes de transición
   (autotiles de camino, río y costa) cuando el mapa lo pida.
3. Frames de animación de personajes/criaturas y estados de obra/daño si el
   diseño los exige en fases posteriores.
4. Revisión en motor a zoom mínimo de juego: legibilidad de números del
   buscaminas sobre el terreno dark y contraste edificio/terreno.
