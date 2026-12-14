-- Sucursales donde la persona trabaja en el taller (incluye almacén y técnico, que no venden)
create or replace function public.workshop_branches() returns jsonb
  language sql stable security definer set search_path to 'public' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'name', b.name, 'company', c.legal_name, 'currency', c.base_currency)
           order by c.legal_name, b.code), '[]'::jsonb)
    from branches b join companies c on c.id = b.company_id
   where b.deleted_at is null and b.is_active and c.deleted_at is null and can_work_shop(b.id);
$$;
revoke all on function public.workshop_branches() from public, anon;
grant execute on function public.workshop_branches() to authenticated;
