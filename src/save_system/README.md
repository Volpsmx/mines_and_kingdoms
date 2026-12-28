# src/save_system — Guardado

**Estado:** Fase 8 implementada sobre Fase 7: formato v3 con
campaña/tutorial/dragón, migración v1→v2→v3 y perfil de campaña,
con ida y vuelta exacta probada en el espejo Python; ejecución en
motor pendiente de primera apertura en Godot.

## Responsabilidad
Serializar/restaurar el estado completo de partida (mundo,
tablero, economía, edificios, trabajadores/tareas, ejército con
XP, enemigos/oleadas, fauna, mazmorras/expedición, cartas,
reliquias, progresión, tick y RNG) sin inventar ni perder datos.

## Contrato
- `SaveCodec` (puro, sin archivos): formato v3
  `mines-and-kingdoms-save`, códec de grafo con lista blanca de
  clases (incluye `CampaignState`) e identidad compartida, JSON
  canónico + checksum SHA-256, migración v1→v2→v3 (defectos de
  modo libre para campos de campaña/dragón), rechazo con motivo,
  política de autosave (600 ticks o eventos clave, incluidos
  fin de nivel y llegada del dragón), metadatos de ranura con
  región de campaña, y documento de perfil de campaña
  (`campaign_to_document`/`campaign_from_document`).
- `SaveManager` (capa de archivos): `save_slot(slot, sim,
  difficulty_index, seed_value, stats) -> Dictionary`,
  `load_slot(slot) -> Dictionary`, `delete_slot(slot) -> bool`,
  `slot_info(slot)`, `list_slots()`, `has_autosave()`,
  `save_campaign_profile(state)`, `load_campaign_profile()`;
  ranura 0 = autoguardado, 1–3 manuales, perfil en
  `user://saves/campaign.json`, escritura atómica `.tmp` +
  rotación `.bak` con recuperación.
- Emite por EventBus: `game_saved(slot)`, `game_loaded(slot)`,
  `save_corrupted(slot)`.

## Qué NO debe hacer
No depende de estado solo en memoria: todo lo necesario para
reconstruir la partida idéntica va al archivo. No deserializa
clases fuera de la lista blanca. No repara datos inventando
valores: corrupto sin copia válida se rechaza con motivo.
