-- Bandeja de avisos de Veltrix del usuario en su organización actual (solo el dueño recibe avisos).
create or replace function public.my_platform_notices() RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select jsonb_build_object(
    'eligible', is_org_owner(p.org_id),
    'unread', (select count(*) from platform_notices n where n.user_id = auth.uid() and n.org_id = p.org_id and n.read_at is null),
    'items', coalesce((select jsonb_agg(jsonb_build_object('id', x.id, 'kind', x.kind, 'title', x.title, 'body', x.body,
                                                           'at', x.created_at, 'read', x.read_at is not null) order by x.created_at desc)
                         from (select * from platform_notices n where n.user_id = auth.uid() and n.org_id = p.org_id
                                order by n.created_at desc limit 30) x), '[]'::jsonb))
    from profiles p where p.id = auth.uid();
$$;

revoke all on function public.my_platform_notices() from public, anon;
grant execute on function public.my_platform_notices() to authenticated;

-- Marca como leídos los avisos de Veltrix del usuario en su organización actual (al abrir la campana)
create or replace function public.my_platform_notices_read() RETURNS void
    LANGUAGE sql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  update platform_notices set read_at = now()
   where user_id = auth.uid() and read_at is null
     and org_id = (select org_id from profiles where id = auth.uid());
$$;

revoke all on function public.my_platform_notices_read() from public, anon;
grant execute on function public.my_platform_notices_read() to authenticated;
