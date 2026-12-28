# src/economy — Economía y recursos

**Estado:** Fase 3 implementada: `resource_bank.gd` (`ResourceBank`), lógica pura con espejo Python probado.

## Responsabilidad
Recursos (madera, piedra, hierro, oro, alimentos, cristales), almacenamiento, capacidad, producción y consumo. La producción/consumo por tick los orquesta `SettlementSim`; el banco solo mueve recursos con validación.

## Contrato
Expone: `ResourceBank` (`amount`, `can_afford`, `spend` atómico, `spend_resource`, `add` con clamp a capacidad, `set_capacity`). Si la capacidad baja bajo lo almacenado, lo almacenado se conserva y `add` no añade hasta bajar de la capacidad.
Emite: `resources_changed`.

## Qué NO debe hacer
Ningún recurso decorativo: todo recurso tiene fuente, sumidero y uso en construcción/entrenamiento/mejoras/caza (ver `docs/09-validacion-fase3.md`). Nadie más mueve recursos: construir/entrenar pide gasto y aborta si no alcanza.
