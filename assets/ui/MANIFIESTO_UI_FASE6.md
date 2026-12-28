# Manifiesto UI — Fase 6 (arte/fuente)

Producido sin tocar código, audio ni docs. Dirección: dark/grimdark de los sprites
existentes (piedra negra, antorcha cálida contra niebla fría, azul acero/dorado,
cristal violeta). Cada pieza se revisó visualmente.

## Piezas (`assets/ui/`)

| Archivo | Tamaño | Alfa | Método | Uso sugerido |
|---|---|---|---|---|
| `fondo_menu_principal.png` | 1920×1080 | — | Generación de imagen original, sin texto | Menú principal; fortaleza a la derecha, tercio izquierdo oscuro para botones |
| `fondo_victoria.png` | 1920×1080 | — | Generación original, sin texto | Pantalla de victoria (amanecer, estandartes alzados) |
| `fondo_derrota.png` | 1920×1080 | — | Generación original, sin texto | Pantalla de derrota (puerta rota, estandarte caído, cielo rojo) |
| `emblema_mines_and_kingdoms.png` | 1024×1024 | Sí (0–255) | Generación original sin texto + alfa PIL con máscara geométrica | Logo/emblema sobre fondos oscuros; el título se compone con la fuente |
| `panel_ui_oscuro.png` | 1024×640 | Opaco | Composición PIL (textura de piedra + marco hierro/latón, remaches, cristal) | Panel nine-patch, márgenes sugeridos 56 px por lado |
| `textura_piedra_oscura_tileable.png` | 512×512 | — | PIL desde `sprites/terreno_camino_piedra.png`, oscurecida y con wrap sin costura | Fondo repetible de paneles/HUD |
| `icono_pausa.png` | 256×256 | Sí | PIL, disco hierro/latón + glifo dorado | Botón pausa |
| `icono_ajustes.png` | 256×256 | Sí | PIL, misma base | Ajustes (engranaje) |
| `icono_sonido.png` | 256×256 | Sí | PIL, misma base | Sonido |
| `icono_velocidad.png` | 256×256 | Sí | PIL, misma base | Velocidad (doble chevrón) |
| `icono_cerrar.png` | 256×256 | Sí | PIL, misma base | Cerrar |

## Fuente (`assets/fonts/`)

Cinzel **no** está instalada en el sistema. Se copió Noto (licencia libre
verificable en el sistema, SIL OFL 1.1; texto en
`LICENCIA_OFL-1.1_Noto_copyright.txt`, copia del copyright del paquete):

- `NotoSerifDisplay-ExtraBold.ttf` / `NotoSerifDisplay-Bold.ttf` — títulos con
  carácter (serif display de alto contraste; verificado `MINES & KINGDOMS` y
  acentos/ñ/¡¿ en español).
- `NotoSans-Regular.ttf` / `NotoSans-Bold.ttf` — HUD y texto legible.

## Rechazos / correcciones durante la producción

- Fondos y emblema generados: aceptados a la primera, sin texto ni deformidades.
- Alfa del emblema v1 (flood-fill de negro): **rechazada** — se comía el hierro
  oscuro del anillo. Sustituida por máscara geométrica (disco + estandartes).
- Panel v1: **rechazado** por demasiado negro (piedra invisible); regenerado con
  piedra visible y alfa opaco forzado.

## Limitaciones honestas

- El emblema no lleva texto a propósito: el título debe componerse con
  Noto Serif Display para que salga perfecto. Su borde alfa conserva un filo
  oscuro leve en puntas de estandarte/almenas: pensado para fondos oscuros,
  no para fondos claros.
- Los fondos son PNG de 2.4–2.8 MB; si el peso importa, convertir a JPG/WebP
  en integración (no se hizo para no perder calidad sin pedirlo).
- Iconos y panel son composición PIL (vectorial suave), no pintura generada:
  consistentes y legibles a tamaño pequeño, menos "pintados" que los fondos.
- Noto Serif Display no es una fuente medieval; es la opción con más carácter
  entre las instaladas con licencia verificable. Si se quiere Cinzel u otra
  display, hay que descargarla con su licencia OFL y añadirla.
