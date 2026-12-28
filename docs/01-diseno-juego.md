# 01 — Documento de diseño

**Estado:** Fase 0, especificación. Los números marcados *(provisional)* se balancean en las fases indicadas; ninguno está implementado todavía.

## 1. Núcleo: buscaminas estratégico

### Tablero y casillas
- Cuadrícula rectangular. Tamaños de partida *(provisional)*: pequeña 24×18, estándar 40×30, grande 64×48. La campaña usa tamaños crecientes por región.
- Estados de casilla: **oculta**, **descubierta**, **marcada** (bandera del jugador), **bloqueada** (terreno intransitable: agua profunda, montaña), **ocupada** (edificio o unidad encima; la casilla sigue contando para las reglas).
- Contenido posible de una casilla oculta: terreno vacío, recurso recolectable, enemigo emboscado, trampa, estructura neutral, entrada de mazmorra, tesoro, evento, objetivo especial.
- **Peligro** = casilla cuyo revelado sin preparación daña al reino: enemigo emboscado o trampa. Solo los peligros cuentan para los números.

### Reglas numéricas (exactas, innegociables)
- El número de una casilla descubierta es **exactamente** la cantidad de peligros en sus 8 casillas adyacentes (o menos en bordes/esquinas). Sin excepciones por edificios, unidades, cartas o reliquias.
- Si una casilla descubierta tiene 0 peligros adyacentes, no muestra número y dispara **flood fill**: se revelan en cascada todas las casillas conectadas con 0 y su borde numerado, igual que en Buscaminas clásico.
- **Primera casilla segura:** el primer revelado de cada partida garantiza 0 peligros adyacentes (la generación coloca peligros después de conocer ese clic, o regenera con la misma semilla hasta cumplirlo de forma determinista).
- **Anti-imposibles:** la generación valida que el tablero sea resoluble por deducción lógica sin adivinar en la zona de expansión inicial; fuera de ella puede exigir herramientas (exploradores, torres de vigilancia, cartas) antes que azar.
- **Marcado:** clic secundario (PC) o modo bandera (Android) marca/desmarca. Marcar no cambia ningún número.
- **Revelar un peligro:** no es derrota instantánea. La trampa se activa (daño a trabajadores cercanos / edificio) o el enemigo emboscado despierta y ataca. La derrota llega por destrucción del centro de mando o del ejército sin capacidad de recuperación (ver §6).

### Victoria y derrota de escenario
- Victoria: cumplir el objetivo del escenario (derrotar al jefe, asegurar la región revelando el porcentaje exigido, completar la mazmorra, etc.).
- Derrota: centro de mando destruido, o sin trabajadores ni ejército y sin recursos para reclutar.
- Revelar todo el tablero no es obligatorio salvo objetivo explícito.

## 2. Trabajadores
- Órdenes: explorar (revelar adyacente con riesgo reducido), excavar, recolectar, construir, reparar, transportar, desactivar trampas conocidas, trabajar en edificio.
- Comportamiento: máquina de estados (ocioso, yendo, trabajando, huyendo, esperando), cola de tareas con prioridad, autonomía al completar una orden (busca la siguiente tarea válida cercana si el jugador activó auto-asignación).
- Parámetros *(provisional)*: velocidad 2.2 casillas/s, capacidad de carga 10 unidades, vida 30. Fatiga: fuera del alcance inicial; se evalúa en Fase 5 si aporta.
- Un trabajador sobre una casilla marcada no la revela solo: el jugador decide.

## 3. Construcción
Edificios: centro de mando, casas (población), cuarteles, torre defensiva, muralla, almacén, mina, taller, granja, herrería, torre de vigilancia (revela radio sin riesgo, no altera números), edificios especiales por región.
Cada edificio: coste en recursos, tiempo de obra con trabajadores asignados, requisitos (edificio previo / carta), vida, función, mejora (niveles I–III *(provisional)*), animación de obra y de destrucción.
Colocación solo sobre casillas descubiertas y libres; validación de terreno y recursos antes de confirmar; sin solapes.

## 4. Economía
Recursos: **madera, piedra, hierro, oro, alimentos, cristales mágicos**.
- Fuentes: bosques (madera), canteras/minas (piedra/hierro), vetas y tesoros (oro), granjas y caza (alimentos), vetas arcanas y mazmorras (cristales).
- Almacén central + almacenes que suben la capacidad; consumo de alimentos por población y ejército; upkeep de unidades avanzadas en oro *(provisional)*.
- Todo coste de construcción, reclutamiento y mejora sale de esta economía; ningún recurso es decorativo.

## 5. Militar y combate
Unidades: guerrero, arquero, explorador (revela con menos riesgo), lancero (anti-caballería y anti-bestias), caballería, mago, unidades especiales por región, criaturas legendarias reclutables vía evento.
Cada unidad: vida, ataque, defensa, velocidad, alcance, coste, tiempo de reclutamiento, habilidad, animaciones.
Combate en tiempo real pausable: detección por radio, selección de objetivo (más cercano / menor vida / orden del jugador), daño con mitigación por defensa, muerte, retirada ordenada, defensa de estructuras, oleadas enemigas anunciadas con antelación.
IA por máquinas de estados verificables (patrulla, persecución, ataque, huida, asedio).

## 6. Enemigos y jefes
Familias: orcos hostiles, goblins, esqueletos, trolls, arañas gigantes, bestias, criaturas mágicas. Cada familia con rol táctico distinto (enjambre, tanque, a distancia, sigilo).
Jefes: barra de vida, fases, ataques diferenciados, recompensas, condiciones de aparición. **El dragón** es el clímax de campaña: exige preparación (defensas, ejército, reliquias), ataca el asentamiento y su derrota cierra la campaña principal.

## 7. Generación procedural
- Semilla textual/numérica reproducible: misma semilla + misma configuración = mismo mapa.
- Parámetros: tamaño, dificultad, densidad de peligros *(provisional: 12–18 % de casillas ocultas según dificultad)*, densidad de recursos, bioma dominante.
- Biomas: pradera, bosque, montaña, nieve, desierto, pantano, costa, río/lago, cueva, volcánico.
- Garantías: objetivos alcanzables (validación de conectividad), recursos mínimos viables cerca del inicio, primera casilla segura, sin peligros en el radio inicial del campamento.

## 8. Mazmorras
Entradas en el tablero principal; interior con salas y pasillos, trampas, enemigos, cofres, recursos, jefe y recompensa especial. Comparten unidades y reglas con el mapa principal: lo que muere dentro, muere; lo que se saquea, entra a la economía.

## 9. Cartas y reliquias
- Cartas tras objetivos/oleadas: elección 1 de 3. Categorías: economía, militar, defensa, exploración, trabajadores, habilidades. Rareza común/rara/épica, efecto funcional y descripción exacta.
- Reliquias: objetos raros de mazmorras y jefes, bonificación permanente o modificador de partida. Ninguna reliquia miente sobre los números; pueden revelar, proteger o abaratar.

## 10. Progresión y campaña
Regiones en orden de dificultad con biomas y enemigos nuevos, tutorial progresivo integrado a los primeros escenarios, objetivos claros en HUD. Desbloqueos de edificios/unidades por región y por cartas.

## 11. Controles
- PC: clic izquierdo revelar/seleccionar, clic derecho marcar, arrastre o WASD/flechas para cámara, rueda para zoom, espacio pausa, atajos configurables, selección de escuadrones con arrastre.
- Android: toque revelar/seleccionar, modo bandera con botón, arrastre con un dedo para cámara (con umbral anti-conflicto), pinch para zoom, botones grandes, UI escalable.
- Regla anti-conflicto: un gesto nunca revela y mueve la cámara a la vez; el modo activo siempre es visible.

## 12. Audio
Música ambiental por bioma, música de combate al entrar en pelea, efectos de revelado, construcción, recolección, ataques, impactos, criaturas e interfaz. Volúmenes independientes (música/efectos/interfaz) y mezcla que no tape las alertas de oleada.

## 13. Guardado
Manual y automático, varios espacios, versionado de formato, validación al cargar y recuperación ante archivo dañado cuando sea posible. Se guarda el estado completo: mapa, casillas, peligros, recursos, edificios, unidades, enemigos, progreso, cartas, reliquias y configuración de partida.
