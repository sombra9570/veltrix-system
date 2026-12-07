do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.save_product(uuid,uuid,text,numeric,product_type,boolean,text,text,boolean)'::regprocedure);
  n := replace(d, $x$if p_type not in ('good', 'service') then$x$, $x$if p_type not in ('good', 'service', 'ingredient') then$x$);
  n := replace(n, $x$product_type, track_stock, unit, is_active, created_by)$x$, $x$product_type, track_stock, unit, is_active, created_by, is_sellable)$x$);
  n := replace(n, $x$p_type, p_type = 'good' and p_track, coalesce(nullif(trim(p_unit), ''), 'unid'), p_active, auth.uid())$x$,
                  $x$p_type, p_type = 'ingredient' or (p_type = 'good' and p_track), coalesce(nullif(trim(p_unit), ''), 'unid'), p_active, auth.uid(), p_type <> 'ingredient')$x$);
  n := replace(n, $x$track_stock = p_type = 'good' and p_track,$x$, $x$track_stock = p_type = 'ingredient' or (p_type = 'good' and p_track), is_sellable = p_type <> 'ingredient',$x$);
  assert n <> d, 'save_product';
  assert position('is_sellable = p_type' in n) > 0 and position('p_type <> ''ingredient'')' in n) > 0, 'save_product partes';
  execute n;
end $mig$;
