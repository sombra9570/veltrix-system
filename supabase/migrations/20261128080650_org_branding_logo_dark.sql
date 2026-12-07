alter table organizations add column if not exists logo_dark_path text;

drop function if exists public.set_org_branding(uuid, text, text, boolean);
create or replace function public.set_org_branding(p_org uuid, p_name text, p_logo text, p_clear boolean default false, p_dark boolean default false)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_org_owner(p_org) then raise exception 'forbidden'; end if;
  if p_name is not null and length(btrim(p_name)) between 1 and 80 then
    update organizations set name = btrim(p_name) where id = p_org;
  end if;
  if p_dark then
    if p_clear then update organizations set logo_dark_path = null where id = p_org;
    elsif p_logo is not null then update organizations set logo_dark_path = p_logo where id = p_org; end if;
  else
    if p_clear then update organizations set logo_path = null where id = p_org;
    elsif p_logo is not null then update organizations set logo_path = p_logo where id = p_org; end if;
  end if;
end $$;

create or replace function public.org_branding(p_org uuid)
returns jsonb language sql stable security definer set search_path = public as $$
  select case when public.is_org_member(p_org) then
    (select jsonb_build_object('name', o.name, 'logo', o.logo_path, 'logo_dark', o.logo_dark_path) from organizations o where o.id = p_org) end;
$$;
grant execute on function public.set_org_branding(uuid, text, text, boolean, boolean), public.org_branding(uuid) to authenticated;
