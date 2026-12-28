# src/exploration — Exploración y niebla

**Estado:** Fase 2 implementada: `discovery_registry.gd` registra casillas descubiertas (reveladas + bloqueadas adyacentes vistas), biomas y tipos de recurso vistos, con señales de descubrimiento.

## Responsabilidad
Descubrimiento de áreas, niebla de guerra (qué se muestra y qué no) y registro de lo descubierto para minimapa, objetivos y fases futuras.

## Contrato
Expone: `DiscoveryRegistry` (`register_revealed(casillas)`, `is_discovered(idx)`, conjuntos de biomas/recursos vistos).
Emite: `biome_discovered`, `resource_discovered` (la escena los reenvía a `EventBus`).
Escucha: casillas reveladas que le pasa la escena desde `MinesweeperGame.tile_revealed`.

## Qué NO debe hacer
No genera el mapa ni decide peligros; solo visibilidad y registro. Lo no descubierto no debe filtrar terreno ni contenido en la presentación.
