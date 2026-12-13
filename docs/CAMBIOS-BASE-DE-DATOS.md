# Cómo se cambia la base de datos

Reglas para que cualquier persona que lea el código entienda qué hace la base y pueda corregirla sin romper el resto.

## Dónde leer

| Carpeta | Qué es | Se edita |
|---|---|---|
| `supabase/schema/` | La versión **actual** de cada tabla, función, trigger y política, separada por tema (`INDICE.md` dice dónde está cada cosa). | No. La genera sola la acción "Esquema legible". |
| `supabase/migrations/` | El **historial**: cada cambio, en el orden en que se aplicó, con el nombre y la versión que le dio Supabase. | Solo se agregan archivos nuevos. Nunca se modifica uno ya aplicado. |
| `supabase/inicio/` | Los 5 archivos que crearon la base antes de que Supabase llevara registro. | No. |
| `supabase/historial/` | Copias antiguas de migraciones que ya están en `supabase/migrations/`. Solo como referencia. | No. |
| `supabase/tests/` | Pruebas SQL que se ejecutan y se deshacen (no dejan datos). | Sí. |

Para saber qué hace hoy una función, se lee `supabase/schema/`, no las migraciones.

## Cómo se hace un cambio

1. **Un cambio por migración**, con un nombre que diga qué hace (`eliminar_productos_sin_existencia`, no `fix2`).
2. **Las funciones se escriben completas** con `create or replace function`, copiando la versión actual de `supabase/schema/` y cambiando solo lo necesario.
   No se usan migraciones que reemplazan un pedazo de texto dentro de una función (`pg_get_functiondef` + `replace`): funcionan,
   pero dejan la función repartida en muchos archivos y nadie la puede leer entera.
3. **Las tablas se cambian con `alter table`** y nunca se borra una columna con datos sin una migración que primero los mueva.
4. **Los permisos nuevos** se agregan en `perm_catalog`, `role_offered_keys_base` y, si corresponde, `role_default_keys`; y en la pantalla
   de Permisos (`ROLE_KEYS`). El administrador siempre los tiene; los trabajadores solo si su rol los tiene activos.
5. **Cada función pública** termina con `revoke all … from public, anon` y `grant execute … to authenticated` (o lo que corresponda).
6. **Se prueba antes de publicar** dentro de `begin; … rollback;`, como en `supabase/tests/`: el bloque `do` guarda su resultado con
   `set_config('prueba.resultado', …, true)`, se muestra con `select current_setting('prueba.resultado')` y el `rollback` deshace todo.
   El resultado no se lanza como error, para que los registros de Supabase no muestren fallas que no lo son.
7. Se aplica en Supabase y el archivo se guarda en `supabase/migrations/` con **la misma versión y nombre** que registró Supabase.
   La acción "Esquema legible" vuelve a escribir esos archivos desde el registro y actualiza `supabase/schema/`.
8. **Cuenta vencida (solo lectura)**: la revisa una sola regla, el trigger `cuenta_solo_lectura` (función `org_solo_lectura`, que usa
   `org_writable`) en cada tabla con datos de la empresa. Las funciones y políticas no repiten esa revisión. Una tabla nueva con `org_id`
   lleva ese trigger. Las tablas que quedan fuera a propósito están listadas en la migración `cuenta_vencida_solo_lectura`.

## Núcleo y rubros

Las tablas y funciones del núcleo (organizaciones, usuarios, permisos, productos, inventario, ventas, caja, clientes) son comunes a todos los
rubros. Lo propio de un rubro va en sus propias tablas o funciones (prefijo o tema `rubro_…`) y no cambia el comportamiento de los demás.
Si un cambio del núcleo es necesario, se revisa su efecto en cada rubro antes de aplicarlo.
