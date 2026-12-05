-- Pedidos del cliente (menú QR y tienda/delivery): si el plato está agotado o se acabó su cupo del día u horario,
-- se avisa al momento de pedir (PRODUCT_UNAVAILABLE) y no recién cuando el personal intenta aceptarlo.
do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.public_table_order(text,jsonb,text,text,text)'::regprocedure);
  n := replace(d, $x$    if not found or pr.sold_out then raise exception 'PRODUCT_UNAVAILABLE'; end if;$x$,
                  $x$    if not found or pr.sold_out or coalesce(portions_left(pr.id, t.branch_id), v_qty::int) < v_qty then raise exception 'PRODUCT_UNAVAILABLE'; end if;$x$);
  assert n <> d, 'mesa';
  execute n;

  d := pg_get_functiondef('public.public_store_pickup(text,jsonb,text,text,text,text,text,numeric,numeric,text,text)'::regprocedure);
  n := replace(d, $x$    if not found then raise exception 'PRODUCT_UNAVAILABLE'; end if;
    if pr.track_stock then$x$,
                  $x$    if not found or pr.sold_out or coalesce(portions_left(pr.id, s.branch_id), v_qty::int) < v_qty then raise exception 'PRODUCT_UNAVAILABLE'; end if;
    if pr.track_stock then$x$);
  assert n <> d, 'tienda';
  execute n;
end $mig$;
