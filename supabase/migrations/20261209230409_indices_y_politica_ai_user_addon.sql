-- Rendimiento (avisos de Supabase): índices duplicados, claves foráneas sin índice
-- y la política de ai_user_addon que calculaba auth.uid() por cada fila.
drop index if exists public.modifier_options_group_idx;          -- igual a fk_modifier_options_group_id
drop index if exists public.product_modifier_groups_uq;          -- igual a la clave primaria (product_id, group_id)

create index if not exists ai_knowledge_created_by_idx   on public.ai_knowledge (created_by);
create index if not exists ai_user_addon_activated_by_idx on public.ai_user_addon (activated_by);
create index if not exists ai_user_addon_org_idx          on public.ai_user_addon (org_id);
create index if not exists collector_ratings_org_idx      on public.collector_ratings (org_id);
create index if not exists orders_service_table_idx       on public.orders (service_table_id);
create index if not exists stock_lots_product_idx         on public.stock_lots (product_id);

drop policy if exists ai_user_addon_own_read on public.ai_user_addon;
create policy ai_user_addon_own_read on public.ai_user_addon
  for select using (user_id = (select auth.uid()) or is_platform_admin());
