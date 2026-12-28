# 21 — Lista de verificación de primera apertura en Godot

El juego se desarrolló y probó sin Godot en la máquina (lógica en
espejo Python ejecutado, auditorías estáticas, parser GDScript
externo). Esta lista es lo que solo el motor y un dispositivo
pueden verificar. Hazla en orden y anota cualquier error **con el
mensaje exacto** (texto completo y archivo/línea si lo da).

## 1. Importación

- [ ] Godot 4.x estable → Importar → `project.godot`. Sin errores
      en el panel de salida al importar (fuentes, WebP, OGG y PNG
      deben importar sin avisos graves).
- [ ] El editor no marca scripts con errores de parseo (54 `.gd`).
- [ ] F5: arranca el menú principal con fondo, emblema, título y
      música de menú. Botones: Continuar (deshabilitado sin
      autoguardado), Campaña, Partida libre, Cargar partida,
      Opciones, Créditos, Salir — todos responden.

## 2. Primera partida (campaña, región I)

- [ ] Mapa de campaña: 6 regiones, solo la I desbloqueada, detalle
      con objetivos y modificadores legible.
- [ ] Al fundar: campamento descubierto, centro de mando y 3
      trabajadores recolectando; tutorial visible y avanza solo al
      hacer cada acción; botón de saltar tutorial funciona.
- [ ] Sprites a tamaño de juego: edificios, trabajadores, recursos
      y números legibles; Y-sort correcto (lo alto tapa lo de
      atrás); niebla con borde orgánico; minimapa solo con lo
      descubierto.
- [ ] Cámara: WASD/flechas, arrastre, rueda zoom hasta los límites
      sin franjas vacías; redimensionar la ventana no rompe el HUD.
- [ ] Construir casa y cuartel (fantasma verde/rojo con motivo),
      reclutar una unidad, cazar una criatura, jugar una carta.
- [ ] Pausa con Espacio (no reactiva el botón con foco), Esc
      cancela antes que pausar, velocidad 0,5×/1×/2×/3× funciona.

## 3. Sistemas en motor

- [ ] Guardar en ranura, salir al menú, cargar: la partida vuelve
      idéntica (posición, recursos, unidades, niebla). Continuar
      carga el autoguardado. Sobrescribir/borrar piden confirmación.
- [ ] Oleada: aviso a tiempo, enemigos llegan y atacan, torre
      dispara, muralla bloquea y la puerta deja pasar a los tuyos.
- [ ] Emboscada: revelar un peligro con ejército cerca no derrota;
      sin ejército, derrota y pantalla de fin con estadísticas.
- [ ] Mazmorra: entrar con unidades a radio 2, interior con
      trampas numeradas, cofre, guardián con barra y telegrafía,
      salir con botín; el exterior sigue vivo mientras tanto.
- [ ] Audio: música cambia menú → exploración → oleada → mazmorra →
      jefe con crossfade sin cortes feos; efectos sin clipping;
      volúmenes independientes y mute funcionan; ambiente por bioma.
- [ ] Ajustes: escala UI 85–130 %, contraste alto de números,
      calidad baja/media/alta, controles reasignables persisten al
      reabrir.

## 4. Rendimiento y plataformas

- [ ] Mapa Grande 64×48 con oleada: FPS estables en tu PC
      (objetivo 60; anota el mínimo y la calidad usada).
- [ ] Exportar Windows/Linux/macOS/Android con plantillas de la
      misma versión (requisitos en `README-TECNICO.md`); comprobar
      que el paquete no incluye `assets/sprites/originales/`.
- [ ] Android real: instalación, táctil (toque, toque largo,
      arrastre, pinch), objetivos táctiles cómodos, layout en
      landscape, guardar/cargar y rendimiento en gama media.
- [ ] macOS: firma/notarización si se distribuye; Android:
      keystore guardado a buen recaudo.

## 5. Errores probables y cómo reportarlos

- Error de parseo o de API GDScript al importar/arrancar: copia el
  mensaje exacto con archivo y línea.
- Sprite desalineado, enorme o tapando números: captura con el
  zoom al mínimo y di qué edificio/unidad es.
- Panel que tapa controles en ventana baja o móvil: captura con la
  resolución.
- Audio que no suena o se corta: di en qué pantalla/estado y si
  los volúmenes de Opciones están subidos.
- Guardado que no carga: conserva el archivo de `user://saves/` y
  el mensaje de rechazo que muestre el juego.

## Criterio de «terminado» tras esta verificación

El juego se declara terminado cuando, en una build exportada:
campaña completa y partida libre se juegan de principio a fin sin
errores críticos, guardar/cargar restaura la partida, no hay
botones sin función ni recursos rotos, y las pruebas pasan en PC y
en al menos un Android real (`docs/00-vision-y-alcance.md`). Todo lo
demás ya está verificado en `docs/20-validacion-fase9-entrega-final.md`.
