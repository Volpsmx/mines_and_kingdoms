# 11 — Integración de sprites en la presentación (Fase 3)

**Fecha:** 2026-12-24 · **Base:** Fase 3 validada (`docs/09-validacion-fase3.md`) + set dark de `docs/10-sprites.md`. El usuario ordenó entregar la Fase 3 **con los sprites integrados**, no por separado. Esta pasada toca solo presentación (`src/world/board_view.gd`, `src/ui/hud.gd`, `project.godot`); ninguna regla de juego ni lógica pura cambió, y la huella lógica sigue siendo 1×1 por edificio.

## Cómo quedó integrado

- **Precarga única:** `BoardView._ready()` carga todo el set desde el registro `SPRITE_PATHS` (rutas literales `res://assets/sprites/*.png`, comprobadas por el validador). Nunca se carga por frame. Lo que falte en disco no entra y su pieza usa el respaldo por código sin errores.
- **Y-sort unificado:** una sola pasada de entidades ordenada por la Y de la base (pivote 0.97 del manifiesto): decoración alta, recursos, campamento, edificios, criaturas y trabajadores. Un edificio alto tapa a quien camina detrás; un trabajador al sur tapa la base del edificio; los árboles se ordenan contra ambos. Recorte a lo visible con margen de 3 casillas por los sprites altos.
- **Filtrado lineal:** `textures/canvas_textures/default_texture_filter=1` en `project.godot` y `TEXTURE_FILTER_LINEAR` en la vista, acorde al acabado pictórico del set (no nearest).

### Mapa tipo → sprite

| Tipo del juego | Sprite | Tamaño de dibujo |
|---|---|---|
| Centro de mando | `edificio_centro_mando` | 92 px |
| Casa / almacén / taller / herrería | `edificio_casa` / `_almacen` / `_taller` / `_herreria` | 62–64 px |
| Granja / cuartel | `edificio_granja` / `_cuartel` | 68 px |
| Mina | `edificio_mina` | 66 px |
| Torre defensiva / de vigilancia | `edificio_torre_defensa` / `_torre_vigilancia` | 54 / 48 px |
| Muralla | `edificio_muralla_recta` (rota 90° si corre norte-sur) | 42 px |
| Campamento inicial | `edificio_campamento` | 58 px |
| Pradera / bosque / montaña (base) | `terreno_pradera` (bosque y montaña con tinte oscuro) | tile 32 px |
| Nieve / desierto / pantano / costa | `terreno_nieve` / `_desierto` / `_pantano` / `_costa_arena` | tile 32 px |
| Agua / río | `terreno_agua` (río aclarado + corriente por código) | tile 32 px |
| Camino desgastado (desgaste ≥ 0.55) | `terreno_camino_piedra` | tile 32 px |
| Bosque | `decoracion_arbol_frondoso_1/2/3` + `decoracion_arbustos` | 44 / 34 / 22 px |
| Montaña | `decoracion_montana_nevada` (cumbre) o `decoracion_roca_grande` | 52 / 40 px |
| Nieve (1 de 3 casillas) | `decoracion_pino_1/2` | 40 px |
| Depósitos (6) | `recurso_madera/piedra/hierro/oro/alimentos/cristal_magico` | 28 px, esquina SE |
| Trabajador por rol | ver abajo | 34 px (niño 27) |
| Brumol / Barrocolmillos / Sombraúlla / Cristaluna | `criatura_ciervo_sombrio` / `_jabali_acorazado` / `_lobo_niebla` / `_luminiscente` | 46 / 52 / 48 / 42 px |

Personajes por rol/tarea/carga: cazar → cazador aldeano (`personaje_cazador` desde la integración de Fase 4; en Fase 3 se llamaba `unidad_explorador`, nombre que hoy es el explorador militar — ver `docs/10-sprites.md`); construir/reparar → constructor; cargando madera → trabajador con troncos; alimentos → granjero; piedra/hierro/oro/cristales → minero; trabajando en productor → herrero; recolectando → trabajador con pico (leñador si su carga es madera); esperando → capataz; en reposo, variedad de aldeanos por id (trabajador, aldeana, anciano, mercader y niño ocasional) para que el asentamiento se vea vivo. El guardia quedó sin uso hasta la Fase 4, donde es el respaldo del guerrero si faltara su sprite.

### Legibilidad del buscaminas sobre terreno dark

- Números en placa clara con tonos joya oscuros, como antes; con depósito en la casilla, la placa se corre al noroeste y el sprite del recurso ocupa la esquina sureste, sin taparse.
- Lo revelado seguro se aclara (tinte cálido sobre el tile); lo bloqueado se oscurece. Bandera rojo sangre con calavera, niebla casi negra con borde orgánico de festones, mezcla suave entre biomas solo desde vecinos descubiertos (no filtra niebla), espuma de orilla y brillo de agua por código sobre el tile.
- Fantasma de construcción: sprite real teñido verde/rojo translúcido con ✓/✗ y marco. Selección: marco dorado pulsante sobre el sprite. Barras de vida sobre el sprite; progreso de obra y pips de nivel en la base.
- Obra: el set no trae estado de obra, así que el sprite entra translúcido (alpha 0.35 → 0.90 con el progreso) con cimientos, esqueleto de vigas, andamio de dos niveles y materiales por código encima. Mejora en curso: andamio y materiales sobre el sprite opaco. Daño: grietas y humo por código.
- Tiles repetidos: 4 variantes volteadas precargadas por tile (volteo de imagen al cargar) + variación de tono determinista por casilla, para que la repetición no se lea como patrón. Solape de 0.6 px entre casillas para evitar costuras al escalar.
- Panel de construcción del HUD: cada botón lleva el icono del sprite real del edificio (`expand_icon`), con caché y respaldo a solo texto si el PNG falta.

### Respaldos por código que quedan (y por qué)

Todo el dibujo por código de la Fase 3 se conserva como respaldo pieza por pieza si un PNG falta en disco: dibujantes de edificio por tipo, trabajador animado, criaturas por tipo, terreno de color con textura, árboles/pinos/pico, iconos de recurso y tienda del campamento. Además quedan como overlay permanente (no respaldo): niebla y su borde, mezcla de biomas, agua animada y espuma, desgaste leve de caminos, matas de pradera, juncos de pantano, cactus ocasional, andamios/cimientos/materiales de obra, grietas/humo de daño, barras, pips, selección, fantasma ✓/✗, bandera, peligro, números y resplandor de cristal/Cristaluna.

Piezas del set sin uso en esta fase, documentadas: `edificio_muralla_esquina` y `edificio_muralla_puerta` (la muralla lógica es 1×1 sin autotile de esquinas/puertas; el segmento recto rota según vecinos), `unidad_guardia` (Fase 4) y las criaturas sin tipo en la sim (`arana_pantano`, `cuervo_carronero`, `sapo_pantano`, `cabra_montana`, `zorro_dos_colas`, `tortuga_roca`, `gusano_desierto`): la fauna de la Fase 3 tiene 4 tipos y ampliarla es decisión de diseño de fases posteriores, no de presentación. Las hojas de contacto y la escena de prueba quedan en `assets/sprites/` como material de revisión, no se cargan en el juego.

## Auditoría de presentación/entrada tras integrar

- Cámara en límites: la vista sigue recortando a lo visible (ahora con margen de 3 casillas para sprites altos); sin cambios en cámara ni en su clamp.
- Paneles/minimapa consumen clics (`MOUSE_FILTER_STOP`), controles `FOCUS_NONE` (Espacio no reactiva botones), emulación ratón/táctil desactivada: sin cambios, verificado por el validador.
- HUD: los iconos van dentro de los botones existentes (mismo tamaño mínimo 150×56); ningún control nuevo que pueda expulsarse.
- Reinicio limpio: `clear_settlement()` intacto; los sprites precargados persisten entre partidas (son recursos, no estado).
- Redibujo: mismo esquema (cada frame con movimiento, ~8 fps con animación visible, si no tras cambios). Coste nuevo honesto: cada redibujo pinta tiles texturizados y sprites grandes en vez de primitivas; con zoom alejado en 64×48 es el coste a vigilar en la primera prueba en motor. No se midió en motor.

## Validación ejecutada

- Suite espejo completa y `tools/validate_fase3.py` ampliado con la sección de sprites (61 PNG con firma y dimensiones, precarga/Y-sort/respaldo en la vista, iconos en HUD, filtrado lineal). Resultados reales al final de `docs/09-validacion-fase3.md`.

## Limitaciones honestas

- **Sin Godot en esta máquina:** la integración no se ejecutó en motor. Escala, pivotes, volteos de tile, rotación de muralla, iconos del HUD y rendimiento quedan a verificar en la primera apertura en Godot 4; si algo se ve mal (sprite flotando, tapando de más, icono deformado), se ajusta desde la captura o el mensaje exacto.
- Sin animación por frames (poses únicas del set): el movimiento se lee con balanceo, volteo por dirección y carga visible. Sin autotiles de costa/río/camino ni estados de obra/daño en sprite: overlays por código documentados arriba.
- La huella visual (edificios de ~2 casillas) puede tapar números o depósitos vecinos al norte; el Y-sort lo ordena, pero a zoom mínimo puede estorbar. Es el compromiso densidad/legibilidad de la referencia visual; ajustable por tamaño en `BUILDING_SPRITE_SIZE`.
