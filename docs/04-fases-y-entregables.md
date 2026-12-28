# 04 — Fases y entregables

Cada fase produce una versión ejecutable sobre la misma base. No se avanza con errores críticos abiertos de la fase anterior. Al cerrar cada fase se entrega: resumen, arquitectura/archivos, funcionalidades operativas, pruebas ejecutadas con resultados, errores encontrados y corregidos, limitaciones pendientes e instrucciones de ejecución.

## Fase 0 — Especificación y arquitectura
Entregables: documentos de visión, diseño, arquitectura, pruebas, fases y dirección artística; estructura de módulos con contratos; `project.godot` y presets de exportación base; validación estructural ejecutada y registrada.
Salida: criterios de `03-plan-de-pruebas.md` §Fase 0 cumplidos.

## Fase 1 — Núcleo jugable
Rejilla, reglas de buscaminas completas (revelado, flood fill, marcado, primera casilla segura, victoria/derrota), generación inicial simple, cámara y controles PC/Android básicos.
Salida: partida de buscaminas jugable de principio a fin; pruebas de invariante numérico y de semillas en verde.

## Fase 2 — Mundo y exploración
Terrenos y biomas, niebla de guerra, recursos en el mapa, generación procedural completa con validaciones.
Salida: mapas por semilla reproducibles y alcanzables; perfil de rendimiento inicial en Android.

## Fase 3 — Trabajadores y construcción
Ampliación del usuario dentro de la fase: fauna cazable conectada a la economía (criaturas extrañas, orden de caza, botín, riesgo), sin combate militar de Fase 4. Estándar visual dark/grimdark como criterio de aceptación.
Trabajadores con órdenes y tareas, edificios con obra progresiva, economía completa con almacenamiento.
Salida: ciclo recolectar → construir → producir funcionando y probado en integración.

## Fase 4 — Ejército y combate (aprobada)
Unidades, reclutamiento, enemigos con IA, oleadas, defensas y primer jefe.
Entrega y validación en `docs/12-validacion-fase4.md`: 6 unidades, 6 enemigos, Vorath, emboscada de peligro, oleadas/campamentos, 194 pruebas espejo.
Salida: batalla completa con consecuencias reales; IA sin atascos en escenarios de prueba.

## Fase 5 — Contenido y progresión (aprobada)
Mazmorras (4 tipos, interior jugable, guardianes), cartas (12, mazo/mano/draft), reliquias (8), renombre/objetivos, XP de unidades y puerta de muralla, con presentación integrada y 33 sprites nuevos.
Entrega y validación en `docs/14-validacion-fase5.md` (sprites en `docs/15-sprites-fase5.md`): 246 pruebas espejo y `tools/validate_fase5.py`. **Sin campaña completa ni dragón**: la campaña por regiones y el tutorial progresivo no forman parte de esta entrega y quedan para fases posteriores de contenido.
Salida: expedición completa (entrar, trampas/cofres, guardián, recompensa/reliquia/draft, salir) y progresión conectada a oleadas/campamentos/objetivos, probado en espejo Python; verificación en motor pendiente de Godot.

## Fase 6 — Interfaz y presentación (aprobada)
HUD y pantallas completas, animaciones procedurales, efectos con presupuesto por calidad y audio original completo por estados.
Entrega y validación en `docs/16-validacion-fase6.md` (arte/audio en `docs/17-arte-audio-fase6.md`): menú/nueva partida/opciones/créditos/pausa/victoria-derrota, ajustes persistentes de preferencias, controles reasignables, 36 OGG originales y suite espejo sin regresión. Continuar era solo memoria de sesión; el guardado completo llegó en Fase 7.
Salida: ningún botón sin función según auditoría estática; verificación real en PC/Android pendiente de Godot/dispositivo.

## Fase 7 — Guardado, optimización y compatibilidad (aprobada)

Entrega y validación en `docs/18-validacion-fase7.md`: guardado completo versionado (3 ranuras + autoguardado, checksum, migración v1→v2, ida y vuelta exacta probada), optimización medida sin cambiar reglas, fondos WebP, accesibilidad y presets de exportación revisados con requisitos exactos (sin exportaciones ejecutadas).
Persistencia completa versionada, guardado automático, optimización de rendimiento y compatibilidad.
Salida: guardar/cargar idéntico en pruebas; FPS objetivo en hardware modesto y Android gama media.

## Fase 8 — Campaña, tutorial y clímax (aprobada)
Entrega y validación en `docs/19-validacion-fase8.md`: campaña de 6 regiones desbloqueables con objetivos/modificadores reales y sesgo de bioma, tutorial progresivo por acciones con ayudas contextuales, dragón Vharok con vuelo/aliento/llamadas/furia y debilidades tácticas, guardado v3 con migración probada y perfil de campaña.
Salida: campaña completable de principio a fin en la sim probada; balance fino y verificación en motor quedan para Fase 9.

## Fase 9 — Control de calidad y entrega ← actual (entregada)
Entrega y validación en `docs/20-validacion-fase9-entrega-final.md`: campaña y partida libre simuladas hasta la victoria, fuzzing con invariantes, auditorías de GDScript/arte/audio/interfaz, balance corregido con antes/después, versión 1.0.0 y paquete final verificado por hashes.
Salida: criterios de "terminado" de `00-vision-y-alcance.md` verificados en todo lo verificable sin motor; la verificación en builds exportadas queda en `docs/21-primera-apertura-godot.md` (sin Godot en la máquina de desarrollo, ninguna exportación se afirma).
