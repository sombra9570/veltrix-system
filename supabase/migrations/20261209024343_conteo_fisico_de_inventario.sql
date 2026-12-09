-- Conteo físico: se envía lo contado de varios productos y se ajusta solo lo que difiere, con un único motivo.
create or replace function public.inv_count(p_branch uuid, p_items jsonb, p_note text)
returns integer language plpgsql security definer set search_path = public as $f$
declare b branches%rowtype; it jsonb; v_wh uuid; v_have numeric; v_new numeric; v_pid uuid; n int := 0;
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_stock(b.id) then raise exception 'Sin permiso'; end if;
  if not has_perm('inv.adjust', b.id) then raise exception 'PERM_DENIED'; end if;
  if not org_writable(b.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  if coalesce(trim(p_note), '') = '' then raise exception 'Indique el motivo del ajuste'; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then raise exception 'Agregue productos'; end if;
  if jsonb_array_length(p_items) > 500 then raise exception 'Demasiados ítems'; end if;
  v_wh := ensure_default_warehouse(b.id);
  for it in select * from jsonb_array_elements(p_items) loop
    v_pid := (it->>'product_id')::uuid; v_new := (it->>'counted')::numeric;
    if v_new is null or v_new < 0 then raise exception 'Cantidad inválida'; end if;
    if not exists (select 1 from products where id = v_pid and company_id = b.company_id and track_stock and deleted_at is null) then
      raise exception 'Este producto no controla stock';
    end if;
    select coalesce((select qty from stock_levels where warehouse_id = v_wh and product_id = v_pid), 0) into v_have;
    if v_new <> v_have then
      perform adjust_stock(v_wh, v_pid, v_new, left(trim(p_note), 200));
      n := n + 1;
    end if;
  end loop;
  return n;
end $f$;
