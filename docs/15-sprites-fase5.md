# 15 — Sprites de la Fase 5 (mazmorras, guardianes, cartas y reliquias)

**Estado:** 33 piezas nuevas generadas, revisadas visualmente pieza por pieza,
procesadas a PNG con alfa (tiles opacos) y verificadas por código. Mismo estilo
dark/grimdark de `docs/10-sprites.md` y `docs/13-sprites-fase4.md`: vista
cenital 2.5D, piedra oscura / madera envejecida / pizarra / rojo sangre /
dorado viejo / cristal morado, luz cálida desde arriba-izquierda, siluetas
legibles a tamaño de juego, sin texto. **Integradas en la presentación de
la Fase 5** (mapa id→sprite/icono y tamaños de dibujo en
`docs/14-validacion-fase5.md`; exigidas por `tools/validate_fase5.py`) y
sin verificar en Godot (no hay Godot en esta máquina).

## Manifiesto de piezas nuevas (`assets/sprites/`)

### Entradas de mazmorra (384×384, alfa)
| Archivo | Pieza | Dibujo sugerido |
|---|---|---|
| `mazmorra_cripta_bosque.png` | Cripta gótica musgosa entre raíces y pinos, verja entreabierta, antorchas, cuervo | 2×2 casillas, pivote base (0.5, 0.97) |
| `mazmorra_mina_abandonada.png` | Boca de mina con apeos de madera, raíles, vagoneta, cristales morados, farol | 2×2, pivote base |
| `mazmorra_templo_pantano.png` | Templo hundido con pilares de serpiente, musgo, hongos y agua oscura a los pies | 2×2, pivote base |
| `mazmorra_tumba_desierto.png` | Puerta funeraria de arenisca con obeliscos, relieve de escarabajo y arena (oscurecida en procesado, ver abajo) | 2×2, pivote base |

### Interior de mazmorra (256×256)
| Archivo | Pieza | Dibujo sugerido |
|---|---|---|
| `mazmorra_suelo.png` | Losas de pizarra agrietadas, **opaco, repetible en ambos ejes** | 1×1 repetible, sin Y-sort |
| `mazmorra_muro.png` | Muro de sillería oscura con coronación y bandas de hierro, **opaco, repetible en horizontal** (en vertical no: lleva la coronación arriba, es cara de muro) | 1×1 en fila, sin Y-sort |
| `mazmorra_cofre.png` | Cofre de madera y hierro con cristal morado y monedas | 40–56 px, pivote base |
| `mazmorra_trampa.png` | Losa con pinchos oxidados, sangre, huesos y cadena (vista cenital isométrica) | 1×1 casilla |
| `mazmorra_salida.png` | Arco apuntado de piedra con luz cálida, calavera y estandartes rojo sangre | 56–72 px, pivote base |

### Guardianes (512×512, alfa) — inconfundibles entre sí y de Vorath
| Archivo | Pieza | Dibujo sugerido |
|---|---|---|
| `guardian_cripta.png` | Rey sepultado no-muerto: esqueleto con corona de oro viejo, capa rojo sangre rasgada, mandoble clavado | 100–115 px, pivote base |
| `guardian_mina.png` | Gólem angular de piedra oscura con núcleo y puños de cristal morado | 100–115 px, pivote base |
| `guardian_pantano.png` | Bestia anfibia tipo sapo enorme con colonia de hongos en el lomo y fauces dentadas | 100–115 px, pivote base |
| `guardian_tumba.png` | Escarabajo funerario negro/oro viejo con alas espectrales turquesa y humo de espectro | 100–115 px, pivote base |

### Iconos de cartas (256×256, alfa, sin marco ni texto)
`carta_raciones_ceniza` (saco con panes grises), `carta_tala_urgente` (hachas
cruzadas en tocón), `carta_cantera_viva` (roca con cristal morado y pico),
`carta_marcha_vigilia` (estandarte rojo y antorcha), `carta_ojos_cuervo`
(cabeza de cuervo, ojo ámbar), `carta_remiendos_guerra` (escudo remendado con
martillo e hilo rojo), `carta_juramento_hierro` (guantelete aferrando espada
sobre anillo de hierro), `carta_flechas_tejo` (haz de flechas de pluma roja),
`carta_cosecha_negra` (gavilla oscura y hoz), `carta_muro_espinas` (empalizada
con zarzas), `carta_corazon_mina` (racimo de cristal morado en roca),
`carta_amanecer_sangriento` (sol rojo tras fortaleza y lanzas).
Dibujo sugerido: 64–128 px en carta/UI, centrado (pivote 0.5, 0.5).

### Iconos de reliquias (256×256, alfa, sin marco ni texto)
`reliquia_ojo_vorath` (ojo ámbar/rojo en garra de hierro con cadenas),
`reliquia_corona_raices` (corona de raíces y espinas), `reliquia_corazon_piedra`
(corazón de piedra agrietado con venas de cristal morado),
`reliquia_colmillo_sombraulla` (colmillo negro con humo morado),
`reliquia_moneda_rey_muerto` (moneda de oro viejo con calavera coronada de
espinas, sin letras), `reliquia_campana_niebla` (campana de bronce con niebla),
`reliquia_llave_profundidades` (llave de hierro negro con cristal morado),
`reliquia_velo_ceniza` (velo gris rasgado con broche dorado).
Dibujo sugerido: 48–96 px en UI, centrado.

### Puerta de muralla: reutilizada, sin pieza nueva
`edificio_muralla_puerta.png` existente se revisó visualmente: dos torres de
pizarra, arco central con portón de madera, estandartes rojo sangre y luz
cálida; se lee como puerta funcional y está al nivel del set. **No se produjo
`edificio_muralla_puerta_fase5.png`** ni se sustituyó la existente.

## Hojas de contacto y composición
- `assets/sprites/hoja_contacto_fase5_oscuro.png` — las 33 piezas sobre fondo oscuro, con etiqueta.
- `assets/sprites/hoja_contacto_fase5_pradera.png` — las 33 sobre pradera oscura (`terreno_pradera`), con etiqueta.
- `assets/sprites/composicion_interior_mazmorra_fase5.png` — interior compuesto
  con suelo repetido, fila de muro, salida, cofre, trampa y los 4 guardianes.

## Proceso
1. Generación con herramienta de imágenes en láminas con fondo magenta plano y
   celdas separadas (recorte limpio verificado): entradas 2×2 y guardianes 2×2
   (1600×1600), cartas 4×3 (1600×1200), reliquias 4×2 (1600×800), interior
   cofre/trampa/salida 3×1 (1600×544); suelo y muro como texturas completas
   1024×1024. Originales en `assets/sprites/originales/lamina_fase5_*.webp` y
   `mazmorra_suelo_original.webp` / `mazmorra_muro_original.webp`.
2. Revisión visual de cada lámina y de cada pieza ya recortada en las hojas de
   contacto (oscuro y pradera) y en la composición de interior.
3. Procesado Python/PIL/numpy/scipy: recorte por celda, chroma key por distancia
   al magenta muestreado en esquinas, erosión de máscara, eliminación por
   flood-fill desde el borde de la sombra/niebla teñida de magenta (distinguiendo
   magenta R≥B del cristal morado B>R, para no comerse los cristales), despill
   de bordes, eliminación de islas pequeñas, recorte al contenido,
   normalización (máx. 92 % de ancho; base al 96,5 % del alto en piezas con
   suelo, iconos centrados) y sombra suave integrada solo en entradas,
   guardianes y props de interior (no en iconos de carta/reliquia).
   `mazmorra_tumba_desierto` se oscureció y desaturó un punto en procesado
   (brillo ×0,86, color ×0,82) porque la arenisca salía demasiado clara para
   la paleta del set.
4. Tiles: pase de seamless por offset + mezcla en cruz (suelo en ambos ejes;
   muro solo horizontal, por la coronación), redimensionados a 256×256 opacos.

## Verificación por código (33/33 OK)
- Tamaño exacto: entradas 384, guardianes 512, resto 256; modo RGBA en todas.
- Esquinas con alfa 0 en las 31 piezas con transparencia; contenido opaco
  amplio en todas (sin piezas vacías ni recortes a tiras).
- Tiles opacos verificados: alfa mínimo 255 en suelo y muro.
- Halo magenta residual: 0–4 px semitransparentes por sprite tras el segundo
  pase de procesado (ver rechazos).
- Discontinuidad de borde de tiles (media por canal sobre 255): suelo
  H=13,8 / V=14,3; muro H=10,1 / V=45,4 (vertical no repetible a propósito).

## Rechazos y regeneraciones
- **Sin regeneraciones de generación**: las 7 láminas/texturas pasaron la
  revisión visual a la primera (sin deformidades, sin texto legible, sin
  piezas cortadas ni cruzando celdas).
- **Rechazo de procesado (corregido sin regenerar)**: el primer pase de chroma
  dejaba halo y sombra magenta visibles en las hojas de contacto; se rechazó
  ese resultado y se reprocesó con umbral más duro, erosión de máscara,
  flood-fill de sombra magenta y despill selectivo. Las hojas finales no
  muestran halo apreciable.
- Defectos menores aceptados y documentados: el gólem lleva marcas tipo runa
  grabadas (no es texto legible, como el martillo de Vorath); la tumba del
  desierto lleva relieves pseudo-jeroglíficos decorativos (no legibles) y sigue
  siendo la pieza más clara del set pese al oscurecido; el guardián de pantano
  tiene un punto de pose «sapo» aunque las fauces y los hongos lo separan de la
  criatura sapo de Fase 3; `carta_corazon_mina` y `carta_cantera_viva` comparten
  motivo de cristal morado (se distinguen por el pico y la forma de racimo);
  la niebla de `reliquia_campana_niebla` conserva un leve tinte lavanda y el
  velo un leve tinte rosado en el borde; en `carta_cantera_viva` el cristal
  perdió algunas facetas claras en el chroma (se lee como cristal oscuro).

## Limitaciones honestas
- Acabado pictórico de alta resolución, no pixel art: filtrado lineal en Godot,
  como el resto del set.
- Poses únicas sin frames: guardianes sin animación de ataque/muerte; entradas
  sin estado abierto/cerrado ni de daño; cofre sin estado abierto; trampa sin
  estado desactivada.
- Un solo tile de suelo y uno de muro, sin variantes ni autotile: en la
  composición se nota la repetición del suelo en superficies grandes (mancha
  de luz por tile). El muro solo repite en horizontal y no tiene esquinas ni
  piezas de borde.
- Escala normalizada por lienzo, no por metro real: usar los tamaños de dibujo
  sugeridos al integrar.
- Sin verificar en motor: escala, pivote y legibilidad sobre el mapa real
  quedan para la integración de la Fase 5 en Godot 4.x.
