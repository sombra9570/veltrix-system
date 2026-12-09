create or replace function public.inv_receive(p_branch uuid, p_supplier uuid, p_items jsonb, p_doc_ref text default null, p_due_days integer default null)
returns numeric language plpgsql security definer set search_path = public as $function$
declare b branches%rowtype; v_wh uuid; v_cur char(3); it jsonb; v_pid uuid; v_qty numeric; v_cost numeric;
        v_total numeric := 0; v_purchase uuid; v_onhand numeric; v_old numeric; v_ref uuid := gen_random_uuid();
begin
  select * into b from branches where id = p_branch and deleted_at is null;
  if not found or not can_stock(b.id) then raise exception 'Sin permiso'; end if; if not has_perm(case when p_supplier is null then 'inv.receive' else 'inv.purchase' end, b.id) then raise exception 'PERM_DENIED'; end if;
  if not org_writable(b.org_id) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then
    raise exception 'Agregue productos';
  end if;
  if jsonb_array_length(p_items) > 200 then raise exception 'Demasiados ítems'; end if;
  select base_currency into v_cur from companies where id = b.company_id;
  v_wh := ensure_default_warehouse(b.id);

  for it in select * from jsonb_array_elements(p_items) loop
    v_pid := (it->>'product_id')::uuid; v_qty := (it->>'qty')::numeric; v_cost := coalesce((it->>'cost')::numeric, 0);
    if v_qty is null or v_qty <= 0 or v_cost < 0 then raise exception 'Cantidad o costo inválido'; end if;
    if not exists (select 1 from products where id = v_pid and company_id = b.company_id and deleted_at is null
                     and product_type in ('good', 'ingredient')) then
      raise exception 'Producto inválido';
    end if;
  end loop;

  if p_supplier is not null then
    if not org_has_module(b.org_id, 'purchasing') then raise exception 'MODULE_PURCHASING'; end if;
    if not exists (select 1 from suppliers where id = p_supplier and company_id = b.company_id and deleted_at is null) then
      raise exception 'Proveedor inválido';
    end if;
    insert into purchases (org_id, company_id, branch_id, supplier_id, warehouse_id, currency, supplier_doc_ref,
                           due_date, created_by)
    values (b.org_id, b.company_id, b.id, p_supplier, v_wh, v_cur, nullif(trim(coalesce(p_doc_ref, '')), ''),
            case when p_due_days is not null then current_date + greatest(p_due_days, 0) end, auth.uid())
    returning id into v_purchase;
    insert into purchase_items (org_id, purchase_id, product_id, qty, unit_cost)
    select b.org_id, v_purchase, (x->>'product_id')::uuid, (x->>'qty')::numeric, coalesce((x->>'cost')::numeric, 0)
      from jsonb_array_elements(p_items) x;
    -- El vencimiento de cada producto viaja a los lotes que crea la recepción
    perform set_config('veltrix.lot_expiries',
      coalesce((select jsonb_object_agg(x->>'product_id', x->>'expires')::text
                  from jsonb_array_elements(p_items) x
                 where nullif(trim(coalesce(x->>'expires', '')), '') is not null), ''), true);
    perform receive_purchase(v_purchase);
    perform set_config('veltrix.lot_expiries', '', true);
    select total_amount into v_total from purchases where id = v_purchase;
    return v_total;
  end if;

  for it in select * from jsonb_array_elements(p_items) loop
    v_pid := (it->>'product_id')::uuid; v_qty := (it->>'qty')::numeric; v_cost := coalesce((it->>'cost')::numeric, 0);
    select coalesce(sum(sl.qty), 0) into v_onhand
      from stock_levels sl join warehouses w on w.id = sl.warehouse_id
     where sl.product_id = v_pid and w.company_id = b.company_id and sl.qty > 0;
    select cost into v_old from products where id = v_pid;
    update products
       set cost = case when v_cost > 0 then round((v_onhand * v_old + v_qty * v_cost) / (v_onhand + v_qty), 4) else cost end,
           track_stock = true, updated_at = now()
     where id = v_pid;
    perform set_config('veltrix.lot_expiry', coalesce(nullif(trim(it->>'expires'), ''), ''), true);
    perform post_stock(b.id, v_wh, v_pid, v_qty, 'purchase', v_cost, 'manual_entry', v_ref,
                       nullif(left(trim(coalesce(p_doc_ref, '')), 120), ''));
    perform set_config('veltrix.lot_expiry', '', true);
    v_total := v_total + round(v_qty * v_cost, 2);
  end loop;
  return v_total;
end $function$;
