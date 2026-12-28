# src/audio — Audio

**Estado:** Fase 6 implementada: `audio_manager.gd` autoload con buses Music/SFX/Ambience/UI, música por estado con crossfade, ambiente por bioma/estado, pool SFX, cooldown, pitch y ducking. Audio original en `assets/audio/`; manifiesto en `docs/17-arte-audio-fase6.md`.

## Responsabilidad
Música ambiental y de combate, efectos de exploración, construcción, recolección, ataques, impactos, criaturas e interfaz; volúmenes independientes.

## Contrato
Expone: `AudioManager` autoload (buses Music/SFX/Ambience/UI, crossfade por contexto, `set_music_state`, `set_ambience`, `play_sfx`, `play_ui`, `duck_music`, `register_ui_tree`).
Escucha: eventos de dominio vía EventBus.

## Qué NO debe hacer
No contiene lógica de juego; solo reacciona a eventos.
