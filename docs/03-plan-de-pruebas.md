# 03 — Plan de pruebas

**Regla:** ninguna funcionalidad se declara terminada porque compila. Se declara terminada cuando su prueba pasa y el resultado queda registrado.

## Tipos de prueba
- **Automatizadas** (lógica pura, sin abrir el juego): reglas de buscaminas, generación, economía, guardado, contratos entre módulos. Corren en CI/local con el motor en modo headless cuando Godot esté instalado; en Fase 0, validación estructural con Python (`tools/validate_fase0.py`).
- **De integración:** sistemas conectados en una escena de prueba reproducible (p. ej. trabajador que recolecta → almacén → construir).
- **Manuales:** controles PC/Android, legibilidad visual, audio, rendimiento en dispositivo real. Con guion escrito y resultado anotado.

## Pruebas por sistema
| Sistema | Pruebas clave |
|---|---|
| Buscaminas | Invariante numérico tras revelar/marcar/construir; flood fill correcto en bordes; primera casilla segura en 1 000 semillas; victoria/derrota exactas |
| Generación | Misma semilla = mismo mapa; objetivos alcanzables en 1 000 semillas; recursos mínimos; sin peligros en radio inicial |
| Trabajadores | Orden completa sin atascos; reasignación al destruirse el destino; ruta recalculada al bloquearse el paso |
| Construcción | Colocación inválida rechazada (solape, terreno, sin recursos); obra progresiva; destrucción libera la casilla |
| Economía | Gasto atómico (nunca saldo negativo); capacidad de almacén; producción/consumo por minuto según diseño |
| Combate/IA | Daño y mitigación según fórmula; objetivo válido; retirada; oleada completa sin unidades atascadas |
| Jefes | Fases en orden; recompensa única; derrota del jugador posible y registrada |
| Mazmorras | Entrada/salida conserva estado; botín entra a la economía; jefe de mazmorra único por instancia |
| Cartas/reliquias | Cada efecto medible antes/después; sin efectos duplicados al recargar partida |
| Guardado | Guardar→cargar = estado idéntico (comparación serializada); migración de versión anterior; archivo corrupto rechazado sin crash |
| Controles | PC y Android: revelar/marcar/cámara/zoom sin conflictos de gesto |
| Rendimiento | FPS y memoria en mapa grande, PC modesta y Android gama media; presupuesto de pathfinding |

## Criterios de aceptación de Fase 0
1. Documentos `docs/00` a `docs/05` presentes, completos y coherentes entre sí.
2. Estructura de módulos completa, cada uno con README de contrato.
3. `project.godot` y `export_presets.cfg` presentes y parseables, sin referencias a archivos inexistentes.
4. `tools/validate_fase0.py` ejecutado con resultado registrado en `docs/06-validacion-fase0.md`.
5. Limitaciones reales documentadas (sin Godot en la máquina: importación, parseo GDScript en motor y exports quedan por validar al instalarlo).

## Criterios de salida por fase siguiente
Ver `04-fases-y-entregables.md`. En todas: pruebas de la fase en verde, versión ejecutable, errores conocidos documentados, sin avanzar con errores críticos abiertos.
