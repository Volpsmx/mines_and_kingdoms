# src/relics — Reliquias

**Estado:** Fase 5 implementada (lógica pura + espejo Python
probado; presentación pendiente de integración).

## Responsabilidad
8 reliquias únicas permanentes, sin duplicados, de guardianes de
mazmorra y de Vorath (orden de concesión determinista por semilla;
agotadas, sustituto exacto de 60 de oro y 5 cristales). Efectos
pasivos reales en los puntos documentados en cada descripción:
`corazon_de_piedra` (capacidad +100), `filo_de_ceniza` (daño +3,
tope conjunto con cartas +10), `escudo_del_umbral` (armadura +2,
tope +6), `moneda_del_cuervo` (oro de botín +mitad redondeada
arriba), `ojo_del_explorador` (botín de mazmorra +mitad y trampas a
la mitad), `campana_de_vigia` (aviso de oleada +300 ticks, alcance
de torre +1000, radio de vigilancia +2), `manto_de_niebla`
(explorador radio 2, protección de emboscada +2) y
`frasco_antiveneno` (veneno sin daño, ralentización de araña a la
mitad).

## Contrato
Expone: `RelicCatalog` (ORDER, CATALOG, `EXHAUSTED_REWARD`).
Vía `SettlementSim`: `relics_owned`, `relic_order`, `has_relic(id)`,
`grant_relic(id)` como API de prueba documentada (motivos
`unknown_relic`, `duplicate_relic`); en juego normal concede
`_grant_next_relic` desde guardián/Vorath.
Emite (vía `SettlementSim`): `relic_acquired`,
`relic_exhausted_reward`.

## Qué NO debe hacer
Los modificadores se aplican por contratos explícitos, nunca
editando reglas numéricas del buscaminas.
