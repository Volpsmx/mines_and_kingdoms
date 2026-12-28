# 05 — Dirección artística

**Estado:** Fase 0, dirección a producir. Todo el arte será original; nada se toma de la referencia (WarSweeper) ni de bancos con licencia incompatible.

## Identidad
Fantasía medieval de frontera minera: reinos pequeños que excavan su suerte en tierra peligrosa. Pixel art cenital con lectura clara a pequeña escala: siluetas fuertes, contorno oscuro suave, colores saturados pero terrosos, luz cálida de antorcha contra sombras frías.

Diferenciadores frente a la referencia: paleta propia (ver abajo), proporciones de personaje más esbeltas, edificios con tejados de colores por función, números del buscaminas en placas de piedra tallada propias, iconografía original.

## Escala y técnica
- Casilla lógica: 32×32 px en el atlas; render con filtrado nearest, sin suavizado.
- Personajes: ~24×28 px en reposo, 4 direcciones, animaciones de caminar/trabajar/atacar de 4–6 frames.
- Edificios: 1×1 a 3×3 casillas, con estados de obra (cimientos, estructura, terminado) y daño.
- Números 1–8 con color propio por valor y placa de fondo semitransparente para legibilidad sobre cualquier bioma.

## Paleta base (a cerrar con muestras en Fase 2)
- Tierra y piedra: ocres y grises cálidos.
- Vegetación: verdes profundos con acentos lima.
- Agua: azules verdosos; lava/cristal: naranjas y cian mágico.
- Facciones: jugador azul acero y dorado; enemigos rojos óxido y morados.
- UI: madera oscura, pergamino y latón; texto claro sobre fondo oscuro, nunca al revés en HUD.

## Biomas
Pradera, bosque, montaña, nieve, desierto, pantano, costa, río/lago, cueva, volcánico. Cada bioma: tiles de suelo con variación (mínimo 4 variantes por tile base), decoración propia, niebla con tinte propio y música ambiental asociada.

## Legibilidad (regla dura)
- A zoom mínimo de juego, un trabajador, un guerrero y un goblin se distinguen por silueta y color sin acercar.
- Peligro marcado, casilla oculta y casilla descubierta se distinguen también en escala de grises (forma, no solo color) por accesibilidad.
- Ningún efecto de partículas tapa los números más de 0.5 s.

## Referencia visual analizada (aportada por el usuario, 2026-12-23)
Imagen de referencia de estilo — asentamiento cenital junto a un río — que se usa **solo como referencia de dirección**, nunca como fuente de assets, edificios ni composición. Lo que se toma como criterio de calidad:

- **Pixel art cenital denso:** el mapa se siente habitado; casi no hay suelo vacío sin textura, decoración o función.
- **Vegetación detallada en capas:** copas de árboles con volumen y variación de verdes, arbustos y claros que rompen la rejilla visual sin ocultar la lógica de casillas.
- **Geografía como elemento jugable:** río con cascada y orillas con relieve que ordena el asentamiento y crea fronteras naturales; en nuestro juego, ríos y montañas son también casillas bloqueadas y rutas de exploración.
- **Red de caminos de piedra** conectando edificios: el asentamiento se lee como un sistema, no como edificios sueltos. En Mines & Kingdoms los caminos serán además rutas preferentes de trabajadores.
- **Contraste tejados cálidos (naranja/teja) contra piedra gris** de torres y murallas: la función del edificio se intuye por color y material antes de leer su icono.
- **Sombras suaves y luz ambiental** que dan volumen sin oscurecer la información de juego.
- **Puntos de interés pequeños y legibles:** fogatas, carretas, molino, banderas. Detalle que premia acercar el zoom sin exigirlo.
- **Biomas que se mezclan sin bordes duros:** transiciones graduales entre pradera, bosque, roca y agua.

### Cómo se diferencia nuestra identidad
- De esta referencia: no se reproducen su composición, sus edificios ni su paleta exacta. Nuestra identidad es de **frontera minera**: andamios, vetas brillantes, placas de piedra con los números del buscaminas como elemento visual central, banderas de peligro propias y niebla de guerra con tinte por bioma. La rejilla de casillas ocultas tendrá una lectura visual propia (tierra removida / losas sin excavar) que la referencia no tiene, porque nuestro tablero ES el juego.
- De WarSweeper: personajes, edificios, iconos, interfaz y nombres 100 % originales; proporciones más esbeltas, tejados por función y paleta terrosa con acentos cian de cristal, frente a su estilo. La similitud permitida es solo de género: buscaminas + construcción + ejército.

## Producción
Sprites en `assets/sprites`, tiles en `assets/tiles`, UI en `assets/ui`, fuentes en `assets/fonts`, audio en `assets/audio`. Cada asset final entra con su referencia usada en escena/Resource; prohibidos assets huérfanos en la build. Los provisionales se marcan `placeholder_` en el nombre y se listan en el cierre de cada fase hasta sustituirlos.
