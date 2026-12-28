# src/generation — Generación procedural

**Estado:** Fase 2 implementada: `value_noise.gd` (ruido de valor fractal con semilla), `world_data.gd` (biomas, recursos, zona inicial), `world_generator.gd` (terreno, ríos, conectividad, depósitos, garantías), `match_generator.gd` (mundo + peligros resolubles desde el campamento) y `board_generator.gd` (peligros con máscara prohibida). Asentamientos, mazmorras y caminos llegan en fases posteriores.

## Responsabilidad
Generación de mapas reproducibles por semilla: biomas, ríos/lagos, montañas, bosques, recursos y puntos de interés, con objetivos alcanzables garantizados. Misma semilla + misma configuración = mismo mundo y mismos peligros.

## Contrato
Expone: `WorldGenerator.generate_world(ancho, alto, semilla, bias={}) -> WorldData`, `MatchGenerator.generate_match(ancho, alto, semilla, densidad, bias={}) -> MatchData` (mundo + tablero con peligros y números), `WorldGenerator.danger_forbidden_mask(world)`. Fase 8: `bias` es el sesgo de bioma de campaña en miliunidades `{elevation, moisture, temperature}` aplicado antes de clasificar; `{}` reproduce el mundo libre de siempre (probado: el sesgo aumenta mediblemente el bioma objetivo y las 6 regiones generan partida resoluble).
Reglas de convivencia: agua profunda y cumbres bloqueadas sin peligro; río/costa, depósitos y radio inicial sin peligro; densidad sobre casillas jugables.
Sin dependencias de presentación.

## Qué NO debe hacer
No dibuja el mapa (eso es `world`) ni resuelve reglas de revelado (eso es `minesweeper`). No usa aleatoriedad global: todo sale de `SeededRng`/`ValueNoise` con semilla.
