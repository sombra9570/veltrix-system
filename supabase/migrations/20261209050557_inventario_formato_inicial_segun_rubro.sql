-- Rubros con mercadería que vence: parten con lotes y vencimiento (primero en vencer / primero en entrar).
-- Los demás rubros con inventario siguen con costo promedio y sin lotes; los rubros sin inventario no se tocan.
create or replace function public.inv_perishable(p_cat text)
 returns boolean
 language sql
 immutable
 set search_path to 'public'
as $function$
  select p_cat in ('grocery','pharmacy','bakery','restaurant','fast_food') and 'inventory' = any(category_modules(p_cat));
$function$;

create or replace function public.companies_inv_format()
 returns trigger
 language plpgsql
 set search_path to 'public'
as $function$
begin
  if tg_op = 'UPDATE' and new.business_categories is not distinct from old.business_categories then return new; end if;
  -- Solo si la empresa aún no eligió formato y no tiene movimientos de inventario
  if new.inv_costing = 'avg' and not new.inv_lots
     and exists (select 1 from unnest(coalesce(new.business_categories, '{}')) c where inv_perishable(c))
     and (tg_op = 'INSERT' or not exists (select 1 from stock_movements s where s.company_id = new.id)) then
    new.inv_costing := 'fifo';
    new.inv_lots := true;
  end if;
  return new;
end $function$;

create trigger companies_inv_format_trg
  before insert or update of business_categories on public.companies
  for each row execute function public.companies_inv_format();
