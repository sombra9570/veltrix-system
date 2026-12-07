do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.get_kitchen_queue(uuid,text)'::regprocedure);
  n := replace(d, $x$   order by coalesce(oi.fired_at, oi.created_at);$x$, $x$   order by coalesce(oi.fired_at, oi.created_at), o.id, oi.course nulls first, oi.description, oi.id;$x$);
  assert n <> d, 'orden'; execute n;
end $mig$;
