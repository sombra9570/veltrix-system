-- Cobranza en calle: cada ruta es independiente; un cliente que ya tiene ruta no se cambia a otra
do $$
declare src text; src2 text;
begin
  select pg_get_functiondef(p.oid) into src from pg_proc p where p.pronamespace='public'::regnamespace and p.proname='set_customer_route';
  src2 := replace(src, '  update customers set route_id = p_route where id = c.id;',
    '  if c.route_id is not null and p_route is distinct from c.route_id and street_org(c.org_id) then raise exception ''ROUTE_LOCKED''; end if;
  update customers set route_id = p_route where id = c.id;');
  if src2 = src then raise exception 'set_customer_route'; end if; execute src2;
end $$;
