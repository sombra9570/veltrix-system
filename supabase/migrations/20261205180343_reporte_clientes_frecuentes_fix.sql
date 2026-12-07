do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.report_summary(uuid,uuid,date,date)'::regprocedure);
  n := replace(d, $x$'customers', (select coalesce(jsonb_agg(jsonb_build_object('name', c.name, 'phone', c.phone, 'visits', x.n, 'total', x.s) order by x.n desc, x.s desc), '[]'::jsonb)
                        from (select customer_id, count(*) as n, sum(total_amount) as s from ord where customer_id is not null group by customer_id
                               order by count(*) desc, sum(total_amount) desc limit 10) x
                        join customers c on c.id = x.customer_id and not c.is_walk_in),$x$,
                  $x$'customers', (select coalesce(jsonb_agg(jsonb_build_object('name', cu.name, 'phone', cu.phone, 'visits', x.n, 'total', x.s) order by x.n desc, x.s desc), '[]'::jsonb)
                        from (select customer_id, count(*) as n, sum(total_amount) as s from ord where customer_id is not null group by customer_id
                               order by count(*) desc, sum(total_amount) desc limit 10) x
                        join customers cu on cu.id = x.customer_id and not cu.is_walk_in),$x$);
  assert n <> d, 'reporte';
  execute n;
end $mig$;
