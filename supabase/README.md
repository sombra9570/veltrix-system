# Base de datos (Supabase)

| Carpeta | Qué es |
|---|---|
| `schema/` | Versión **actual** de la base, separada por tema. Empieza por `schema/INDICE.md`. Se genera sola desde la base real (acción "Esquema legible"); no se edita a mano. |
| `migrations/` | Historial de cambios, con la versión y el nombre que registró Supabase. Solo se agregan archivos. |
| `inicio/` | Los 5 archivos que crearon la base antes de que Supabase llevara registro (`core`, `modules`, `app_bridge`, `trials_metrics`, `business_categories`). |
| `historial/` | Copias antiguas de migraciones que ya están en `migrations/`, solo como referencia. `historial/no_aplicadas/` guarda borradores que nunca se ejecutaron en la base. |
| `tests/` | Pruebas SQL que se deshacen al terminar. |

Reconstruir la base = aplicar `inicio/` y luego `migrations/` en orden de nombre.

Cómo se hace un cambio: `docs/CAMBIOS-BASE-DE-DATOS.md`.
