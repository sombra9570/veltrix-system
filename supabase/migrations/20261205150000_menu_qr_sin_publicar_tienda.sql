-- Menú QR de la mesa: ya no exige publicar la tienda en línea.
-- Los platos que salen en el menú QR siguen siendo los que se aprueban en Tienda.
do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.public_table_menu(text)'::regprocedure);
  n := replace(d, $x$  select * into s from stores where branch_id = t.branch_id and is_published limit 1;
  if not found then return null; end if;$x$, $x$  select * into s from stores where branch_id = t.branch_id order by is_published desc limit 1;$x$);
  assert n <> d, 'menú';
  d := n;
  n := replace(d, $x$'name', s.name,$x$, $x$'name', coalesce(s.name, (select legal_name from companies where id = t.company_id)),$x$);
  assert n <> d, 'nombre';
  execute n;

  d := pg_get_functiondef('public.public_table_order(text,jsonb,text,text,text)'::regprocedure);
  n := replace(d, $x$  if not exists (select 1 from stores where branch_id = t.branch_id and is_published) then raise exception 'TABLE_INVALID'; end if;
$x$, '');
  assert n <> d, 'pedido';
  execute n;
end $mig$;
