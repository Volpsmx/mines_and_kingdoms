# src/cards — Cartas de mejora

**Estado:** Fase 5 implementada (lógica pura + espejo Python
probado; presentación pendiente de integración).

## Responsabilidad
12 cartas originales dark (6 comunes/4 raras/2 épicas; economía,
militar, defensa, exploración, trabajadores, habilidad) con coste
real en recursos y efecto exacto en la sim: recursos, curación,
reparación, revelado seguro con objetivo (nunca peligros ni
marcadas), modificadores temporales con apilado y topes
(`ProgressionCatalog.MODIFIER_CAPS`) y expiración por tick, y daño a
enemigos descubiertos. Mazo determinista de 28 (común ×3, rara ×2,
épica ×1), mano inicial 2, límite 5, descarte y robo con rebarajado
del descarte. Draft 1 de 3 tras oleada limpiada, campamento,
mazmorra y jefe (y objetivos con draft), con cola si ya hay draft
activo; las no elegidas van al descarte.

## Contrato
Expone: `CardCatalog` (ORDER, CATALOG con rareza/categoría/coste/
descripción exacta/efecto estructurado, `build_deck(rng)`).
Vía `SettlementSim`: `deck`, `hand`, `discard_pile`, `active_draft`
(`{source, options}` o `{}`), `draft_queue`, `active_modifiers`,
`choose_card(id, discard_id = &"")`, `discard_card(id)`,
`draw_card()`, `play_card(id, target_cell = -1)`. Motivos:
`no_draft`, `not_in_draft`, `discard_not_in_hand`, `hand_full`,
`not_in_hand`, `deck_empty`, y en `play_card` en orden
`unknown_card`, `not_in_hand`, `game_over`, `invalid_target`,
`out_of_bounds`, `no_safe_cells`/`no_valid_target`,
`cannot_afford`. Jugar o descartar roba reemplazo.
Emite (vía `SettlementSim`): `draft_started`, `card_chosen`,
`card_discarded`, `card_drawn`, `card_played`.

## Qué NO debe hacer
Cada carta tiene lógica funcional verificable; ninguna es solo
texto. El revelado de cartas nunca revela peligros.
