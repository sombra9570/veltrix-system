-- La marca de la empresa (logos y qué se muestra arriba) ya no cambia el nombre registrado al crearla.
drop function if exists public.set_org_branding(uuid, text, text, boolean, boolean);

create or replace function public.set_org_branding(p_org uuid, p_logo text DEFAULT NULL::text, p_clear boolean DEFAULT false,
                                                   p_dark boolean DEFAULT false, p_display text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.can_brand(p_org) then raise exception 'forbidden'; end if;
  if p_display is not null then
    if p_display not in ('logo_name', 'logo', 'name') then raise exception 'BRAND_DISPLAY_INVALID'; end if;
    update organizations set brand_display = p_display where id = p_org;
  end if;
  if p_dark then
    if p_clear then update organizations set logo_dark_path = null where id = p_org;
    elsif p_logo is not null then update organizations set logo_dark_path = p_logo where id = p_org; end if;
  else
    if p_clear then update organizations set logo_path = null where id = p_org;
    elsif p_logo is not null then update organizations set logo_path = p_logo where id = p_org; end if;
  end if;
end $function$;

revoke all on function public.set_org_branding(uuid, text, boolean, boolean, text) from public, anon;
grant execute on function public.set_org_branding(uuid, text, boolean, boolean, text) to authenticated;
