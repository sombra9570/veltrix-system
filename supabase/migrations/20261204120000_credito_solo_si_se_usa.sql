-- Ventas a crédito: solo aparecen si el negocio las usa.
-- Se decide por lo que respondió en el registro; el dueño lo cambia desde Permisos.
-- Cobranza en calle / venta a crédito (módulo de cobro en ruta): siempre con crédito, no se toca.

alter table organizations add column if not exists uses_credit boolean;
comment on column organizations.uses_credit is 'Ventas a crédito encendidas (null = según la respuesta del registro)';

create or replace function public.org_uses_credit(p_org uuid)
 returns boolean language sql stable security definer set search_path to 'public'
as $$
  select coalesce(o.uses_credit,
    case
      when exists (select 1 from org_modules m where m.org_id = o.id and m.enabled and m.module = 'field_collection') then true
      when o.onboarding->>'credit' = 'no' then false
      when o.onboarding->>'credit' = 'yes' then true
      when exists (select 1 from org_modules m where m.org_id = o.id and m.enabled and m.module = 'restaurant')
       and not exists (select 1 from org_modules m where m.org_id = o.id and m.enabled and m.module in ('retail', 'distribution')) then false
      else true
    end)
  from organizations o where o.id = p_org;
$$;

-- Para las pantallas: la organización de quien mira
create or replace function public.my_org_uses_credit()
 returns boolean language sql stable security definer set search_path to 'public'
as $$
  select coalesce(org_uses_credit((select org_id from profiles where id = auth.uid())), true);
$$;

create or replace function public.set_org_credit(p_org uuid, p_on boolean)
 returns boolean language plpgsql security definer set search_path to 'public'
as $$
begin
  if not is_org_owner(p_org) then raise exception 'PERM_DENIED'; end if;
  if exists (select 1 from org_modules m where m.org_id = p_org and m.enabled and m.module = 'field_collection') then
    raise exception 'PERM_DENIED'; -- cobranza: el crédito es su base, no se apaga
  end if;
  update organizations set uses_credit = p_on, updated_at = now() where id = p_org;
  return p_on;
end $$;

revoke all on function public.org_uses_credit(uuid) from public, anon;
revoke all on function public.my_org_uses_credit() from public, anon;
revoke all on function public.set_org_credit(uuid, boolean) from public, anon;
grant execute on function public.org_uses_credit(uuid) to authenticated;
grant execute on function public.my_org_uses_credit() to authenticated;
grant execute on function public.set_org_credit(uuid, boolean) to authenticated;

-- La venta a crédito se rechaza si el negocio no la usa
do $mig$
declare d text; n text;
begin
  d := pg_get_functiondef('public.create_credit_sale(uuid,uuid,jsonb,integer,integer,date,text)'::regprocedure);
  n := replace(d, $x$  if not has_perm('sales.credit', b.id) then raise exception 'Tu usuario no tiene permiso para vender a crédito'; end if;$x$,
                  $x$  if not has_perm('sales.credit', b.id) then raise exception 'Tu usuario no tiene permiso para vender a crédito'; end if;
  if not org_uses_credit(b.org_id) then raise exception 'CREDIT_OFF'; end if;$x$);
  assert n <> d, 'create_credit_sale';
  execute n;
end $mig$;
