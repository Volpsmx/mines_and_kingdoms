# src/combat — Combate

**Estado:** Fase 4 implementada: `combat_system.gd` (constantes y
fórmula exacta de daño/mitigación, armadura de edificios,
distancias y raíz entera) y `projectile.gd` (proyectil simulado
en lógica). El tick de combate (unidades, torres, enemigos,
proyectiles, separación, estados de araña, oleadas, campamentos,
jefe, emboscada) lo orquesta `SettlementSim` en orden exacto
documentado, con espejo Python probado. Detalle en
`docs/12-validacion-fase4.md`.

## Responsabilidad
Reglas puras de combate determinista entero: daño con
mitigación, enfriamientos, alcances, proyectiles con impacto y
AoE, daño a edificios/murallas, muerte y botín.

## Contrato
Expone: `CombatSystem` (constantes, `mitigated_damage`,
`building_damage`, `chebyshev_cells`, `dist2_milli`, `isqrt`),
`Projectile`.
Emite (vía `SettlementSim`): `structure_under_attack`,
`wave_warning`, `wave_started`, `wave_cleared`, `wave_delayed`,
`ambush`.

## Qué NO debe hacer
No crea unidades ni enemigos; opera sobre los que registran
`military` y `enemies`. Sin floats en la lógica.
