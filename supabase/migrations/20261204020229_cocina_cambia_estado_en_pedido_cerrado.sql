-- La cocina debe poder avanzar el estado de un plato aunque el pedido ya esté cerrado (mostrador, mesa enviada a caja).
-- La comparación excluía solo kitchen_status; line_total es calculado y en el disparador "antes" llega vacío.
do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.guard_draft_children()'::regprocedure);
  n := replace(d, $x$(to_jsonb(new) - 'kitchen_status') = (to_jsonb(old) - 'kitchen_status')$x$,
                  $x$(to_jsonb(new) - array['kitchen_status', 'line_total']) = (to_jsonb(old) - array['kitchen_status', 'line_total'])$x$);
  assert n <> d, 'guard_draft_children';
  execute n;
end $mig$;
