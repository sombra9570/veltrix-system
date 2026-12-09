-- Veltrix IA
-- Generado desde la base de datos real por scripts/schema/dividir.py. No editar a mano:
-- los cambios se hacen con una migración nueva en supabase/migrations/.

-- ======================================================================
-- Tablas
-- ======================================================================

-- TABLE: ai_knowledge
CREATE TABLE public.ai_knowledge (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    kind text NOT NULL,
    country_code text,
    topic text NOT NULL,
    title text NOT NULL,
    summary text NOT NULL,
    source_name text,
    source_url text,
    license text,
    lang text DEFAULT 'es'::text NOT NULL,
    status text DEFAULT 'draft'::text NOT NULL,
    verified_by text,
    verified_at date,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    search tsvector GENERATED ALWAYS AS (to_tsvector('spanish'::regconfig, ((((COALESCE(topic, ''::text) || ' '::text) || COALESCE(title, ''::text)) || ' '::text) || COALESCE(summary, ''::text)))) STORED,
    area text NOT NULL,
    CONSTRAINT ai_knowledge_area_check CHECK ((area = ANY (ARRAY['impuestos'::text, 'contabilidad'::text, 'finanzas'::text, 'credito_cobranza'::text, 'operacion'::text, 'legal'::text, 'veltrix'::text]))),
    CONSTRAINT ai_knowledge_kind_check CHECK ((kind = ANY (ARRAY['management'::text, 'tax_rule'::text, 'veltrix_help'::text]))),
    CONSTRAINT ai_knowledge_status_check CHECK ((status = ANY (ARRAY['draft'::text, 'verified'::text, 'retired'::text]))),
    CONSTRAINT ai_knowledge_summary_check CHECK ((char_length(summary) <= 2000)),
    CONSTRAINT ai_knowledge_tax_needs_country CHECK (((kind <> 'tax_rule'::text) OR (country_code IS NOT NULL))),
    CONSTRAINT ai_knowledge_verified_needs_proof CHECK (((status <> 'verified'::text) OR ((verified_by IS NOT NULL) AND (verified_at IS NOT NULL) AND ((kind = 'veltrix_help'::text) OR ((source_url IS NOT NULL) AND (license IS NOT NULL))))))
);

-- TABLE: ai_knowledge_gaps
CREATE TABLE public.ai_knowledge_gaps (
    topic text NOT NULL,
    country_code text DEFAULT ''::text NOT NULL,
    times integer DEFAULT 1 NOT NULL,
    first_asked_at timestamp with time zone DEFAULT now() NOT NULL,
    last_asked_at timestamp with time zone DEFAULT now() NOT NULL
);

-- TABLE: ai_knowledge_log
CREATE TABLE public.ai_knowledge_log (
    id bigint NOT NULL,
    knowledge_id uuid NOT NULL,
    action text NOT NULL,
    by_user uuid DEFAULT auth.uid(),
    by_name text,
    at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT ai_knowledge_log_action_check CHECK ((action = ANY (ARRAY['created'::text, 'edited'::text, 'verified'::text, 'retired'::text, 'reopened'::text])))
);

-- SEQUENCE: ai_knowledge_log_id_seq
CREATE SEQUENCE public.ai_knowledge_log_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

-- SEQUENCE OWNED BY: ai_knowledge_log_id_seq
ALTER SEQUENCE public.ai_knowledge_log_id_seq OWNED BY public.ai_knowledge_log.id;

-- TABLE: ai_usage
CREATE TABLE public.ai_usage (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    org_id uuid NOT NULL,
    user_id uuid NOT NULL,
    tokens_in integer DEFAULT 0 NOT NULL,
    tokens_out integer DEFAULT 0 NOT NULL,
    status text DEFAULT 'started'::text NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    tool_calls integer DEFAULT 0 NOT NULL,
    CONSTRAINT ai_usage_status_check CHECK ((status = ANY (ARRAY['started'::text, 'done'::text, 'failed'::text])))
);

-- TABLE: ai_user_addon
CREATE TABLE public.ai_user_addon (
    user_id uuid NOT NULL,
    org_id uuid NOT NULL,
    active_until timestamp with time zone NOT NULL,
    activated_by uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);

-- TABLE: platform_ai_offer
CREATE TABLE public.platform_ai_offer (
    id boolean DEFAULT true NOT NULL,
    price_usd numeric(10,2),
    monthly_quota integer,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT platform_ai_offer_id_check CHECK (id),
    CONSTRAINT platform_ai_offer_monthly_quota_check CHECK (((monthly_quota IS NULL) OR (monthly_quota > 0))),
    CONSTRAINT platform_ai_offer_price_usd_check CHECK (((price_usd IS NULL) OR (price_usd >= (0)::numeric)))
);

-- DEFAULT: ai_knowledge_log id
ALTER TABLE ONLY public.ai_knowledge_log ALTER COLUMN id SET DEFAULT nextval('public.ai_knowledge_log_id_seq'::regclass);

-- ======================================================================
-- Restricciones e índices
-- ======================================================================

-- CONSTRAINT: ai_knowledge_gaps ai_knowledge_gaps_pkey
ALTER TABLE ONLY public.ai_knowledge_gaps
    ADD CONSTRAINT ai_knowledge_gaps_pkey PRIMARY KEY (topic, country_code);

-- CONSTRAINT: ai_knowledge_log ai_knowledge_log_pkey
ALTER TABLE ONLY public.ai_knowledge_log
    ADD CONSTRAINT ai_knowledge_log_pkey PRIMARY KEY (id);

-- CONSTRAINT: ai_knowledge ai_knowledge_pkey
ALTER TABLE ONLY public.ai_knowledge
    ADD CONSTRAINT ai_knowledge_pkey PRIMARY KEY (id);

-- CONSTRAINT: ai_usage ai_usage_pkey
ALTER TABLE ONLY public.ai_usage
    ADD CONSTRAINT ai_usage_pkey PRIMARY KEY (id);

-- CONSTRAINT: ai_user_addon ai_user_addon_pkey
ALTER TABLE ONLY public.ai_user_addon
    ADD CONSTRAINT ai_user_addon_pkey PRIMARY KEY (user_id, org_id);

-- CONSTRAINT: platform_ai_offer platform_ai_offer_pkey
ALTER TABLE ONLY public.platform_ai_offer
    ADD CONSTRAINT platform_ai_offer_pkey PRIMARY KEY (id);

-- INDEX: ai_knowledge_area_idx
CREATE INDEX ai_knowledge_area_idx ON public.ai_knowledge USING btree (area, status);

-- INDEX: ai_knowledge_created_by_idx
CREATE INDEX ai_knowledge_created_by_idx ON public.ai_knowledge USING btree (created_by);

-- INDEX: ai_knowledge_log_k_idx
CREATE INDEX ai_knowledge_log_k_idx ON public.ai_knowledge_log USING btree (knowledge_id, at DESC);

-- INDEX: ai_knowledge_lookup_idx
CREATE INDEX ai_knowledge_lookup_idx ON public.ai_knowledge USING btree (status, kind, country_code);

-- INDEX: ai_knowledge_search_idx
CREATE INDEX ai_knowledge_search_idx ON public.ai_knowledge USING gin (search);

-- INDEX: ai_usage_org_month
CREATE INDEX ai_usage_org_month ON public.ai_usage USING btree (org_id, created_at);

-- INDEX: ai_usage_user_created_idx
CREATE INDEX ai_usage_user_created_idx ON public.ai_usage USING btree (user_id, created_at DESC);

-- INDEX: ai_user_addon_activated_by_idx
CREATE INDEX ai_user_addon_activated_by_idx ON public.ai_user_addon USING btree (activated_by);

-- INDEX: ai_user_addon_org_idx
CREATE INDEX ai_user_addon_org_idx ON public.ai_user_addon USING btree (org_id);

-- INDEX: fk_ai_usage_user_id
CREATE INDEX fk_ai_usage_user_id ON public.ai_usage USING btree (user_id);

-- FK CONSTRAINT: ai_knowledge ai_knowledge_created_by_fkey
ALTER TABLE ONLY public.ai_knowledge
    ADD CONSTRAINT ai_knowledge_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id);

-- FK CONSTRAINT: ai_knowledge_log ai_knowledge_log_knowledge_id_fkey
ALTER TABLE ONLY public.ai_knowledge_log
    ADD CONSTRAINT ai_knowledge_log_knowledge_id_fkey FOREIGN KEY (knowledge_id) REFERENCES public.ai_knowledge(id) ON DELETE CASCADE;

-- FK CONSTRAINT: ai_usage ai_usage_org_id_fkey
ALTER TABLE ONLY public.ai_usage
    ADD CONSTRAINT ai_usage_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id);

-- FK CONSTRAINT: ai_usage ai_usage_user_id_fkey
ALTER TABLE ONLY public.ai_usage
    ADD CONSTRAINT ai_usage_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id);

-- FK CONSTRAINT: ai_user_addon ai_user_addon_activated_by_fkey
ALTER TABLE ONLY public.ai_user_addon
    ADD CONSTRAINT ai_user_addon_activated_by_fkey FOREIGN KEY (activated_by) REFERENCES auth.users(id);

-- FK CONSTRAINT: ai_user_addon ai_user_addon_org_id_fkey
ALTER TABLE ONLY public.ai_user_addon
    ADD CONSTRAINT ai_user_addon_org_id_fkey FOREIGN KEY (org_id) REFERENCES public.organizations(id) ON DELETE CASCADE;

-- FK CONSTRAINT: ai_user_addon ai_user_addon_user_id_fkey
ALTER TABLE ONLY public.ai_user_addon
    ADD CONSTRAINT ai_user_addon_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

-- ======================================================================
-- Funciones
-- ======================================================================

-- FUNCTION: admin_list_ai_knowledge()
CREATE FUNCTION public.admin_list_ai_knowledge() RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not (staff_can('kb_edit') or staff_can('kb_verify')) then raise exception 'PERM_DENIED'; end if;
  return coalesce((select jsonb_agg(to_jsonb(k) - 'created_by' - 'search' order by k.updated_at desc) from ai_knowledge k), '[]'::jsonb);
end $$;

-- FUNCTION: admin_list_ai_knowledge_gaps()
CREATE FUNCTION public.admin_list_ai_knowledge_gaps() RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not (staff_can('kb_edit') or staff_can('kb_verify')) then raise exception 'PERM_DENIED'; end if;
  return coalesce((select jsonb_agg(to_jsonb(g) order by g.times desc, g.last_asked_at desc) from (select * from ai_knowledge_gaps order by times desc, last_asked_at desc limit 200) g), '[]'::jsonb);
end $$;

-- FUNCTION: admin_save_ai_knowledge(uuid, text, text, text, text, text, text, text, text, text, text, text, text)
CREATE FUNCTION public.admin_save_ai_knowledge(p_id uuid, p_kind text, p_country text, p_topic text, p_title text, p_summary text, p_source_name text, p_source_url text, p_license text, p_lang text, p_status text, p_verified_by text, p_area text DEFAULT NULL::text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare
  v_id uuid; v_old text; v_status text := coalesce(p_status, 'draft');
  v_area text := coalesce(nullif(trim(p_area), ''), case p_kind when 'tax_rule' then 'impuestos' when 'veltrix_help' then 'veltrix' else 'operacion' end);
  v_name text; v_by text; v_verify boolean := staff_can('kb_verify'); v_action text;
begin
  if not (staff_can('kb_edit') or v_verify) then raise exception 'PERM_DENIED'; end if;
  v_name := coalesce((select nullif(trim(full_name), '') from profiles where id = auth.uid()), 'Veltrix');
  v_by := case when v_status = 'verified' then coalesce(v_name, nullif(trim(p_verified_by), '')) end;
  if p_id is not null then select status into v_old from ai_knowledge where id = p_id; end if;
  if not v_verify then
    if v_status in ('verified', 'retired') then raise exception 'PERM_DENIED'; end if;
    if v_old in ('verified', 'retired') then raise exception 'Una entrada verificada o retirada solo la modifica quien puede verificar'; end if;
  end if;
  if p_id is null then
    insert into ai_knowledge (kind, area, country_code, topic, title, summary, source_name, source_url, license, lang, status, verified_by, verified_at, created_by)
    values (p_kind, v_area, upper(nullif(trim(p_country), '')), trim(p_topic), trim(p_title), trim(p_summary), nullif(trim(p_source_name), ''), nullif(trim(p_source_url), ''),
            nullif(trim(p_license), ''), coalesce(nullif(trim(p_lang), ''), 'es'), v_status, v_by,
            case when v_status = 'verified' then current_date end, auth.uid())
    returning id into v_id;
    v_action := case v_status when 'verified' then 'verified' when 'retired' then 'retired' else 'created' end;
  else
    update ai_knowledge set kind = p_kind, area = v_area, country_code = upper(nullif(trim(p_country), '')), topic = trim(p_topic), title = trim(p_title), summary = trim(p_summary),
           source_name = nullif(trim(p_source_name), ''), source_url = nullif(trim(p_source_url), ''), license = nullif(trim(p_license), ''),
           lang = coalesce(nullif(trim(p_lang), ''), 'es'), status = v_status, verified_by = v_by,
           verified_at = case when v_status = 'verified' then current_date else null end, updated_at = now()
     where id = p_id returning id into v_id;
    if v_id is null then raise exception 'Entrada inexistente'; end if;
    v_action := case when v_status = 'verified' then 'verified' when v_status = 'retired' then 'retired'
                     when v_old in ('verified', 'retired') then 'reopened' else 'edited' end;
  end if;
  insert into ai_knowledge_log (knowledge_id, action, by_name) values (v_id, v_action, v_name);
  return v_id;
end $$;

-- FUNCTION: admin_set_ai_user_addon(uuid, uuid, timestamp with time zone)
CREATE FUNCTION public.admin_set_ai_user_addon(p_user uuid, p_org uuid, p_until timestamp with time zone) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not is_platform_admin() then raise exception 'Sin permiso'; end if;
  if not exists (select 1 from memberships where user_id = p_user and org_id = p_org and deleted_at is null) then raise exception 'El usuario no pertenece a la empresa'; end if;
  insert into ai_user_addon (user_id, org_id, active_until, activated_by) values (p_user, p_org, p_until, auth.uid())
  on conflict (user_id, org_id) do update set active_until = excluded.active_until, activated_by = auth.uid();
end $$;

-- FUNCTION: ai_admin_overview()
CREATE FUNCTION public.ai_admin_overview() RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not is_platform_admin() then raise exception 'Sin permiso'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object(
            'org_id', o.id, 'name', o.name, 'quota', o.ai_monthly_quota, 'used', ai_used_this_month(o.id),
            'tokens_in', (select coalesce(sum(tokens_in), 0) from ai_usage where org_id = o.id and created_at >= date_trunc('month', now())),
            'tokens_out', (select coalesce(sum(tokens_out), 0) from ai_usage where org_id = o.id and created_at >= date_trunc('month', now())))
          order by o.name), '[]'::jsonb) from organizations o);
end $$;

-- FUNCTION: ai_begin()
CREATE FUNCTION public.ai_begin() RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_org uuid := (select org_id from profiles where id = auth.uid()); v_q int; v_id uuid; l jsonb;
        dm int; dt bigint; mm int; mt bigint;
begin
  if v_org is null or not ai_can_use(v_org) then raise exception 'AI_NOT_ALLOWED'; end if;
  if not org_writable(v_org) then raise exception 'Cuenta suspendida: solo lectura'; end if;
  select ai_monthly_quota into v_q from organizations where id = v_org for update;
  if coalesce(v_q, 0) = 0 then raise exception 'AI_NOT_ENABLED'; end if;
  if ai_used_this_month(v_org) >= v_q then raise exception 'AI_ORG_QUOTA_EXCEEDED'; end if;
  l := ai_user_limits(v_org);
  select count(*) filter (where created_at >= (l->>'day_start')::timestamptz),
         coalesce(sum(tokens_in + tokens_out) filter (where created_at >= (l->>'day_start')::timestamptz), 0),
         count(*), coalesce(sum(tokens_in + tokens_out), 0)
    into dm, dt, mm, mt
    from ai_usage where user_id = auth.uid() and org_id = v_org and status <> 'failed' and created_at >= (l->>'month_start')::timestamptz;
  if dm >= (l->>'day_msgs')::int or dt >= (l->>'day_tokens')::bigint then raise exception 'AI_QUOTA_DAY'; end if;
  if mm >= (l->>'month_msgs')::int or mt >= (l->>'month_tokens')::bigint then raise exception 'AI_QUOTA_EXCEEDED'; end if;
  insert into ai_usage (org_id, user_id) values (v_org, auth.uid()) returning id into v_id;
  return jsonb_build_object('usage_id', v_id);
end $$;

-- FUNCTION: ai_business_snapshot(uuid)
CREATE FUNCTION public.ai_business_snapshot(p_org uuid) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select jsonb_build_object(
    'empresa', (select name from organizations where id = p_org),
    'fecha_hoy', (now() at time zone coalesce((select timezone from branches where org_id = p_org and deleted_at is null order by created_at limit 1), 'UTC'))::date,
    'sucursales', (select coalesce(jsonb_agg(jsonb_build_object('nombre', b.name, 'empresa', c.legal_name, 'moneda', c.base_currency)), '[]')
                     from branches b join companies c on c.id = b.company_id
                    where b.org_id = p_org and b.deleted_at is null and b.is_active),
    'cobros', (select coalesce(jsonb_agg(jsonb_build_object('moneda', x.currency, 'hoy', x.d1, 'ultimos_7_dias', x.d7, 'ultimos_30_dias', x.d30)), '[]')
                 from (select currency,
                              sum(amount) filter (where collected_at >= date_trunc('day', now())) d1,
                              sum(amount) filter (where collected_at >= now() - interval '7 days') d7,
                              sum(amount) d30
                         from payments where org_id = p_org and collected_at >= now() - interval '30 days'
                        group by currency) x),
    'ventas_por_dia_14d', (select coalesce(jsonb_agg(jsonb_build_object('dia', d, 'moneda', currency, 'total', t, 'pedidos', n) order by d), '[]')
                             from (select (confirmed_at)::date d, currency, sum(total_amount) t, count(*) n
                                     from orders where org_id = p_org and status = 'confirmed' and confirmed_at >= now() - interval '14 days'
                                    group by 1, 2) v),
    'productos_mas_vendidos_30d', (select coalesce(jsonb_agg(jsonb_build_object('producto', description, 'cantidad', q, 'importe', t) order by t desc), '[]')
                                     from (select oi.description, sum(oi.qty) q, sum(oi.line_total) t
                                             from order_items oi join orders o on o.id = oi.order_id
                                            where o.org_id = p_org and o.status = 'confirmed' and o.confirmed_at >= now() - interval '30 days'
                                            group by oi.description order by t desc limit 10) p),
    'clientes_con_deuda_vencida', (select coalesce(jsonb_agg(jsonb_build_object('cliente', name, 'telefono', phone, 'vencido', overdue, 'saldo', balance) order by overdue desc), '[]')
                                     from (select c.name, c.phone, customer_overdue(c.id) overdue, customer_open_balance(c.id) balance
                                             from customers c where c.org_id = p_org and not c.is_walk_in and c.deleted_at is null) d
                                    where overdue > 0 limit 15),
    'deuda_total_clientes', (select coalesce(sum(customer_open_balance(c.id)), 0) from customers c where c.org_id = p_org and not c.is_walk_in and c.deleted_at is null),
    'stock_bajo', (select coalesce(jsonb_agg(jsonb_build_object('producto', p.name, 'cantidad', s.qty, 'sucursal', b.name)), '[]')
                     from stock_levels s join products p on p.id = s.product_id join branches b on b.id = s.branch_id
                    where s.org_id = p_org and p.track_stock and p.is_active and s.qty <= 3 limit 20),
    'pendientes', jsonb_build_object(
        'creditos_por_aprobar', (select count(*) from orders where org_id = p_org and status = 'confirmed' and approval_status = 'pending_supervisor'),
        'rendiciones_por_recibir', (select count(*) from route_settlements where org_id = p_org and status = 'pending_delivery'),
        'cajas_abiertas', (select count(*) from register_shifts where org_id = p_org and status = 'open'),
        'cierres_con_diferencia_7d', (select count(*) from register_shifts where org_id = p_org and status = 'discrepancy' and closed_at >= now() - interval '7 days')),
    'equipo', (select coalesce(jsonb_agg(jsonb_build_object('rol', role, 'cantidad', n)), '[]')
                 from (select role::text, count(distinct user_id) n from memberships
                        where org_id = p_org and is_active and deleted_at is null group by role) e)
  );
$$;

-- FUNCTION: ai_can_use(uuid)
CREATE FUNCTION public.ai_can_use(p_org uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select is_org_owner(p_org) or exists (
    select 1 from memberships m
     where m.user_id = auth.uid() and m.org_id = p_org and m.is_active and m.deleted_at is null and m.branch_id is not null
       and has_perm('ai.use', m.branch_id)
       and (m.role in ('supervisor', 'manager')
            or exists (select 1 from ai_user_addon a where a.user_id = auth.uid() and a.org_id = p_org and a.active_until > now())));
$$;

-- FUNCTION: ai_ctx(date, date)
CREATE FUNCTION public.ai_ctx(p_from date DEFAULT NULL::date, p_to date DEFAULT NULL::date) RETURNS TABLE(uid uuid, org uuid, level text, wide uuid[], own uuid[], d1 date, d2 date)
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_uid uuid := auth.uid(); v_org uuid; v_wide uuid[]; v_own uuid[]; v_lv text; v_to date; v_from date;
begin
  if v_uid is null then raise exception 'AI_NOT_ALLOWED'; end if;
  select org_id into v_org from profiles where id = v_uid and is_active;
  if v_org is null or not ai_can_use(v_org) then raise exception 'AI_NOT_ALLOWED'; end if;
  select coalesce(array_agg(b.id), '{}') into v_wide from branches b
   where b.org_id = v_org and b.deleted_at is null and b.is_active and (is_branch_manager(b.id) or branch_reader(b.id));
  select coalesce(array_agg(distinct m.branch_id), '{}') into v_own from memberships m
    join branches b on b.id = m.branch_id and b.deleted_at is null and b.is_active
   where m.user_id = v_uid and m.org_id = v_org and m.is_active and m.deleted_at is null and not (m.branch_id = any(v_wide));
  if cardinality(v_wide) = 0 and cardinality(v_own) = 0 then raise exception 'AI_NOT_ALLOWED'; end if;
  v_lv := case when is_org_owner(v_org) then 'org' when cardinality(v_wide) > 0 then 'branch' else 'self' end;
  v_to := coalesce(p_to, current_date); v_from := coalesce(p_from, v_to - 29);
  if v_to < v_from or v_to - v_from > 366 then raise exception 'AI_RANGE_INVALID'; end if;
  return query select v_uid, v_org, v_lv, v_wide, v_own, v_from, v_to;
end $$;

-- FUNCTION: ai_finish(uuid, integer, integer, boolean, integer)
CREATE FUNCTION public.ai_finish(p_usage uuid, p_tokens_in integer, p_tokens_out integer, p_ok boolean, p_tools integer DEFAULT 0) RETURNS void
    LANGUAGE sql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  update ai_usage set tokens_in = greatest(coalesce(p_tokens_in, 0), 0), tokens_out = greatest(coalesce(p_tokens_out, 0), 0),
         tool_calls = greatest(coalesce(p_tools, 0), 0), status = case when p_ok then 'done' else 'failed' end
   where id = p_usage and user_id = auth.uid() and status = 'started' and created_at > now() - interval '10 minutes';
$$;

-- FUNCTION: ai_log_knowledge_gap(text, text[])
CREATE FUNCTION public.ai_log_knowledge_gap(p_topic text, p_countries text[] DEFAULT '{}'::text[]) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_t text := left(lower(trim(coalesce(p_topic, ''))), 80); c text;
begin
  if auth.uid() is null or char_length(v_t) < 3 then return; end if;
  for c in select distinct upper(left(x, 2)) from unnest(case when cardinality(coalesce(p_countries, '{}')) = 0 then array[''] else p_countries end) x loop
    insert into ai_knowledge_gaps (topic, country_code) values (v_t, c)
    on conflict (topic, country_code) do update set times = ai_knowledge_gaps.times + 1, last_asked_at = now();
  end loop;
end $$;

-- FUNCTION: ai_offer()
CREATE FUNCTION public.ai_offer() RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_org uuid := (select org_id from profiles where id = auth.uid());
begin
  return (select jsonb_build_object('price_usd', o.price_usd, 'monthly_quota', o.monthly_quota,
            'requested', v_org is not null and exists (select 1 from platform_events e where e.kind = 'ai_request' and e.ref_id = v_org and e.read_at is null))
          from platform_ai_offer o);
end $$;

-- FUNCTION: ai_quota_status()
CREATE FUNCTION public.ai_quota_status() RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_org uuid := (select org_id from profiles where id = auth.uid()); v_q int; l jsonb; dm int; mm int; v_reason text;
begin
  if v_org is null then return jsonb_build_object('allowed', false); end if;
  if not ai_can_use(v_org) then
    v_reason := case when exists (select 1 from memberships m where m.user_id = auth.uid() and m.org_id = v_org and m.is_active
                   and m.deleted_at is null and m.branch_id is not null and has_perm('ai.use', m.branch_id)) then 'AI_ADDON_REQUIRED' else 'AI_NOT_ALLOWED' end;
    return jsonb_build_object('allowed', false, 'reason', v_reason);
  end if;
  select ai_monthly_quota into v_q from organizations where id = v_org;
  l := ai_user_limits(v_org);
  select count(*) filter (where created_at >= (l->>'day_start')::timestamptz), count(*) into dm, mm
    from ai_usage where user_id = auth.uid() and org_id = v_org and status <> 'failed' and created_at >= (l->>'month_start')::timestamptz;
  return jsonb_build_object('allowed', true, 'quota', case when coalesce(v_q, 0) = 0 then 0 else (l->>'month_msgs')::int end,
    'used', mm, 'day_quota', (l->>'day_msgs')::int, 'day_used', dm,
    'resets', ((l->>'month_start')::timestamptz at time zone (l->>'tz') + interval '1 month')::date);
end $$;

-- FUNCTION: ai_set_quota(uuid, integer)
CREATE FUNCTION public.ai_set_quota(p_org uuid, p_quota integer) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not is_platform_admin() then raise exception 'Sin permiso'; end if;
  if p_quota is null or p_quota < 0 or p_quota > 100000 then raise exception 'Cupo inválido'; end if;
  update organizations set ai_monthly_quota = p_quota where id = p_org;
end $$;

-- FUNCTION: ai_t_cash(date, date)
CREATE FUNCTION public.ai_t_cash(p_from date DEFAULT NULL::date, p_to date DEFAULT NULL::date) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare c record; v_sh jsonb; v_mov jsonb; v_exp jsonb; v_big jsonb;
begin
  select * into c from ai_ctx(p_from, p_to);
  select coalesce(jsonb_agg(t), '[]') into v_sh from (
    select count(*) as turnos, count(*) filter (where rs.status = 'discrepancy') as con_diferencia,
           round(coalesce(sum(rs.difference), 0), 2) as diferencia_neta, round(coalesce(sum(abs(rs.difference)), 0), 2) as diferencia_absoluta
      from register_shifts rs
     where rs.org_id = c.org and rs.closed_at::date between c.d1 and c.d2
       and (rs.branch_id = any(c.wide) or (rs.branch_id = any(c.own) and rs.cashier_id = c.uid))) t;
  select coalesce(jsonb_agg(t), '[]') into v_mov from (
    select cm.type::text as tipo, cm.currency as moneda, count(*) as movimientos, round(sum(cm.amount), 2) as total
      from cash_movements cm
     where cm.org_id = c.org and cm.created_at::date between c.d1 and c.d2
       and (cm.branch_id = any(c.wide) or (cm.branch_id = any(c.own) and cm.created_by = c.uid))
     group by 1, 2) t;
  select coalesce(jsonb_agg(t), '[]') into v_exp from (
    select e.currency as moneda, count(*) as gastos, round(sum(e.amount), 2) as total
      from expenses e
     where e.org_id = c.org and e.expense_date between c.d1 and c.d2
       and (e.branch_id = any(c.wide) or (e.branch_id = any(c.own) and e.created_by = c.uid))
     group by 1) t;
  select coalesce(jsonb_agg(t), '[]') into v_big from (
    select e.expense_date as fecha, e.description as detalle, e.currency as moneda, round(e.amount, 2) as importe
      from expenses e
     where e.org_id = c.org and e.expense_date between c.d1 and c.d2
       and (e.branch_id = any(c.wide) or (e.branch_id = any(c.own) and e.created_by = c.uid))
     order by e.amount desc limit 8) t;
  return jsonb_build_object('desde', c.d1, 'hasta', c.d2, 'turnos_de_caja', v_sh, 'movimientos_de_caja', v_mov, 'gastos', v_exp, 'gastos_mayores', v_big);
end $$;

-- FUNCTION: ai_t_collections(date, date)
CREATE FUNCTION public.ai_t_collections(p_from date DEFAULT NULL::date, p_to date DEFAULT NULL::date) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare c record; v_pay jsonb; v_by jsonb; v_loans jsonb;
begin
  select * into c from ai_ctx(p_from, p_to);
  select coalesce(jsonb_agg(t), '[]') into v_pay from (
    select p.currency as moneda, p.method::text as metodo, count(*) as cobros, round(sum(p.amount), 2) as total
      from payments p
     where p.org_id = c.org and p.collected_at::date between c.d1 and c.d2
       and (p.branch_id = any(c.wide) or (p.branch_id = any(c.own) and p.collected_by = c.uid))
     group by 1, 2) t;
  select coalesce(jsonb_agg(t), '[]') into v_by from (
    select coalesce(pr.full_name, 'sin nombre') as cobrador, p.currency as moneda, count(*) as cobros, round(sum(p.amount), 2) as total
      from payments p left join profiles pr on pr.id = p.collected_by
     where p.org_id = c.org and p.collected_at::date between c.d1 and c.d2 and p.branch_id = any(c.wide)
     group by 1, 2 order by 4 desc limit 20) t;
  select coalesce(jsonb_agg(t), '[]') into v_loans from (
    select co.base_currency as moneda, count(*) as prestamos, round(sum(l.principal), 2) as capital_prestado
      from loans l join branches b on b.id = l.branch_id join companies co on co.id = b.company_id
     where l.org_id = c.org and l.cancelled_at is null and l.disbursed_at::date between c.d1 and c.d2
       and (l.branch_id = any(c.wide) or (l.branch_id = any(c.own) and l.collector_id = c.uid))
     group by 1) t;
  return jsonb_build_object('desde', c.d1, 'hasta', c.d2, 'cobros_por_metodo', v_pay, 'cobros_por_cobrador', v_by, 'prestamos_entregados', v_loans);
end $$;

-- FUNCTION: ai_t_knowledge(text, text)
CREATE FUNCTION public.ai_t_knowledge(p_topic text DEFAULT NULL::text, p_kind text DEFAULT NULL::text) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare c record; v_countries text[]; v_q text := nullif(lower(trim(coalesce(p_topic, ''))), ''); v_rows jsonb; v_words text[]; v_tsq tsquery;
begin
  select * into c from ai_ctx();
  select coalesce(array_agg(distinct upper(co.country_code)), '{}') into v_countries
    from companies co where co.id in (select b.company_id from branches b where b.id = any(c.wide || c.own));
  if v_q is not null then
    select coalesce(array_agg(distinct w), '{}') into v_words
      from regexp_split_to_table(regexp_replace(v_q, '[^a-z0-9áéíóúüñ]+', ' ', 'g'), ' ') as w where char_length(w) >= 3;
    if cardinality(v_words) > 0 then v_tsq := to_tsquery('spanish', array_to_string(v_words, ' | ')); end if;
  end if;
  -- Primero las verificadas por un contador; los borradores completan el cupo y salen marcados
  select coalesce(jsonb_agg(t order by (t.estado = 'verificado') desc, t.relevancia desc), '[]') into v_rows from (
    select k.kind as tipo, k.country_code as pais, k.title as titulo, left(k.summary, 1200) as resumen, k.source_name as fuente,
           k.source_url as enlace, k.license as licencia, k.verified_by as verificado_por, k.verified_at as verificado_el,
           case when v_tsq is null or numnode(v_tsq) = 0 then 0 else ts_rank(k.search, v_tsq) end as relevancia,
           case when k.status = 'verified' then 'verificado' else 'borrador' end as estado
      from ai_knowledge k
     where k.status in ('verified', 'draft') and (k.country_code is null or upper(k.country_code) = any(v_countries))
       and (p_kind is null or k.kind = p_kind)
       and (v_q is null or v_tsq is null or numnode(v_tsq) = 0
            or k.search @@ v_tsq
            or position(v_q in lower(k.topic || ' ' || k.title || ' ' || k.summary)) > 0)
     order by (k.status = 'verified') desc, 10 desc, (k.country_code is not null) desc, k.verified_at desc nulls last limit 3) t;
  return jsonb_build_object('paises_de_sus_empresas', v_countries, 'entradas', v_rows,
    'nota', case
      when jsonb_array_length(v_rows) = 0 then 'No hay información cargada sobre este tema.'
      when not exists (select 1 from jsonb_array_elements(v_rows) e where e->>'estado' = 'verificado') then 'Solo hay entradas en borrador, aún no verificadas por un contador.'
    end);
end $$;

-- FUNCTION: ai_t_liquidation(integer, numeric)
CREATE FUNCTION public.ai_t_liquidation(p_days integer DEFAULT 60, p_discount_pct numeric DEFAULT 20) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare c record; v_days int := least(greatest(coalesce(p_days, 60), 7), 365); v_d numeric := least(greatest(coalesce(p_discount_pct, 20), 0), 90) / 100;
        v_cost uuid[]; v_stock uuid[]; v_rows jsonb; v_loss jsonb;
begin
  select * into c from ai_ctx();
  select coalesce(array_agg(b.id), '{}') into v_stock from branches b
   where b.id = any(c.wide || c.own) and (b.id = any(c.wide) or has_branch_role(b.id, '{storekeeper}'));
  if cardinality(v_stock) = 0 then return jsonb_build_object('sin_alcance', true, 'nota', 'Su rol no gestiona inventario.'); end if;
  select coalesce(array_agg(x), '{}') into v_cost from unnest(v_stock) x where has_perm('inv.see_cost', x);
  if cardinality(v_cost) = 0 then return jsonb_build_object('sin_permiso', true, 'nota', 'Su usuario no tiene permiso para ver costos.'); end if;
  with st as (
    select p.id, p.name, p.currency, p.cost, p.unit_price, s.branch_id, sum(s.qty) as existencias,
           (select max(o.confirmed_at) from order_items oi join orders o on o.id = oi.order_id
             where oi.product_id = p.id and o.branch_id = s.branch_id and o.status = 'confirmed') as ultima_venta
      from stock_levels s join products p on p.id = s.product_id and p.track_stock and p.is_active and p.deleted_at is null
     where s.org_id = c.org and s.branch_id = any(v_cost) and s.qty > 0 and coalesce(p.cost, 0) > 0
     group by p.id, p.name, p.currency, p.cost, p.unit_price, s.branch_id),
  stale as (select *, existencias * cost as capital, existencias * unit_price * (1 - v_d) as caja
              from st where ultima_venta is null or ultima_venta < now() - make_interval(days => v_days))
  select (select coalesce(jsonb_agg(t), '[]') from (
            select currency as moneda, count(*) as productos, round(sum(capital), 2) as capital_a_costo, round(sum(caja), 2) as caja_si_se_vende_todo,
                   round(sum(caja) - sum(capital), 2) as resultado_vs_costo
              from stale group by currency) t),
         (select coalesce(jsonb_agg(t), '[]') from (
            select name as producto, currency as moneda, round(existencias, 2) as existencias, round(cost, 2) as costo_unitario,
                   round(unit_price * (1 - v_d), 2) as precio_con_descuento
              from stale where unit_price * (1 - v_d) < cost order by existencias * (cost - unit_price * (1 - v_d)) desc limit 10) t)
    into v_rows, v_loss;
  return jsonb_build_object('dias_sin_vender_minimo', v_days, 'descuento_pct', v_d * 100, 'resumen', v_rows, 'se_venderian_bajo_el_costo', v_loss,
    'nota', 'Supone que se vende todo el stock estancado al precio actual con descuento; no estima la demanda. No incluye productos sin costo registrado.');
end $$;

-- FUNCTION: ai_t_product_margin(date, date)
CREATE FUNCTION public.ai_t_product_margin(p_from date DEFAULT NULL::date, p_to date DEFAULT NULL::date) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare c record; v_cost uuid[]; v_best jsonb; v_worst jsonb; v_loss int; v_nocost int;
begin
  select * into c from ai_ctx(p_from, p_to);
  select coalesce(array_agg(x), '{}') into v_cost from unnest(c.wide || c.own) x where has_perm('inv.see_cost', x);
  if cardinality(v_cost) = 0 then
    return jsonb_build_object('sin_permiso', true, 'nota', 'Su usuario no tiene permiso para ver costos y márgenes.');
  end if;
  with base as (
    select oi.product_id, max(oi.description) as producto, o.currency as moneda, sum(oi.qty) as cantidad, sum(oi.line_total) as ingresos,
           sum(oi.qty * coalesce(p.cost, 0)) as costo, bool_or(coalesce(p.cost, 0) = 0) as sin_costo
      from order_items oi join orders o on o.id = oi.order_id join branches b on b.id = o.branch_id
      left join products p on p.id = oi.product_id
     where o.status = 'confirmed' and o.deleted_at is null and o.org_id = c.org and oi.item_kind <> 'labor'
       and (o.confirmed_at at time zone b.timezone)::date between c.d1 and c.d2
       and o.branch_id = any(v_cost) and (o.branch_id = any(c.wide) or o.vendor_id = c.uid)
     group by oi.product_id, o.currency)
  select (select count(*) from base where not sin_costo and ingresos - costo < 0),
         (select count(*) from base where sin_costo),
         (select coalesce(jsonb_agg(t), '[]') from (
            select producto, moneda, round(cantidad, 2) cantidad, round(ingresos, 2) ingresos, round(costo, 2) costo, round(ingresos - costo, 2) ganancia,
                   case when ingresos > 0 then round((ingresos - costo) / ingresos * 100, 1) end as margen_pct
              from base where not sin_costo order by ingresos - costo desc limit 10) t),
         (select coalesce(jsonb_agg(t), '[]') from (
            select producto, moneda, round(cantidad, 2) cantidad, round(ingresos, 2) ingresos, round(costo, 2) costo, round(ingresos - costo, 2) ganancia,
                   case when ingresos > 0 then round((ingresos - costo) / ingresos * 100, 1) end as margen_pct
              from base where not sin_costo order by ingresos - costo asc limit 10) t)
    into v_loss, v_nocost, v_best, v_worst;
  return jsonb_build_object('desde', c.d1, 'hasta', c.d2, 'productos_con_perdida', v_loss, 'productos_sin_costo_registrado', v_nocost,
    'mayor_ganancia', v_best, 'menor_ganancia_o_perdida', v_worst);
end $$;

-- FUNCTION: ai_t_receivables(integer)
CREATE FUNCTION public.ai_t_receivables(p_limit integer DEFAULT 15) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare c record; v_lim int := least(greatest(coalesce(p_limit, 15), 1), 30); v_rows jsonb; v_tot jsonb;
begin
  select * into c from ai_ctx();
  with cu as (
    select cu.id, cu.name, co.base_currency as moneda, customer_overdue(cu.id) as vencido, customer_open_balance(cu.id) as saldo,
           (select min(i.due_date) from installments i where i.customer_id = cu.id and installment_paid(i.id) < i.amount) as cuota_mas_antigua
      from customers cu join companies co on co.id = cu.company_id
     where cu.org_id = c.org and not cu.is_walk_in and cu.deleted_at is null
       and (cu.branch_id = any(c.wide)
            or (cu.branch_id = any(c.own) and cu.route_id in (select r.id from collection_routes r where r.collector_id = c.uid and r.deleted_at is null)))),
  mora as (select * from cu where vencido > 0)
  select (select coalesce(jsonb_agg(t), '[]') from (
            select moneda, count(*) as clientes_en_mora, round(sum(vencido), 2) as total_vencido,
                   (select round(sum(saldo), 2) from cu cu2 where cu2.moneda = m.moneda) as saldo_total_pendiente
              from mora m group by moneda) t),
         (select coalesce(jsonb_agg(t), '[]') from (
            select name as cliente, moneda, round(vencido, 2) as vencido, round(saldo, 2) as saldo,
                   case when cuota_mas_antigua is null then null else greatest(current_date - cuota_mas_antigua, 0) end as dias_de_atraso
              from mora order by vencido desc limit v_lim) t)
    into v_tot, v_rows;
  return jsonb_build_object('resumen', v_tot, 'clientes_con_mayor_mora', v_rows);
end $$;

-- FUNCTION: ai_t_sales(date, date, text)
CREATE FUNCTION public.ai_t_sales(p_from date DEFAULT NULL::date, p_to date DEFAULT NULL::date, p_by text DEFAULT 'day'::text) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare c record; v_rows jsonb; v_tot jsonb; v_by text := case when p_by in ('day','product','branch','seller') then p_by else 'day' end;
begin
  select * into c from ai_ctx(p_from, p_to);
  if v_by = 'seller' and cardinality(c.wide) = 0 then v_by := 'day'; end if;
  select coalesce(jsonb_agg(t), '[]') into v_tot from (
    select o.currency as moneda, round(sum(o.total_amount), 2) as total, count(*) as pedidos
      from orders o join branches b on b.id = o.branch_id
     where o.status = 'confirmed' and o.deleted_at is null and o.org_id = c.org
       and (o.confirmed_at at time zone b.timezone)::date between c.d1 and c.d2
       and (o.branch_id = any(c.wide) or (o.branch_id = any(c.own) and o.vendor_id = c.uid))
     group by o.currency) t;
  if v_by = 'day' then
    select coalesce(jsonb_agg(t order by t.dia), '[]') into v_rows from (
      select (o.confirmed_at at time zone b.timezone)::date as dia, o.currency as moneda, round(sum(o.total_amount), 2) as total, count(*) as pedidos
        from orders o join branches b on b.id = o.branch_id
       where o.status = 'confirmed' and o.deleted_at is null and o.org_id = c.org
         and (o.confirmed_at at time zone b.timezone)::date between c.d1 and c.d2
         and (o.branch_id = any(c.wide) or (o.branch_id = any(c.own) and o.vendor_id = c.uid))
       group by 1, 2 limit 400) t;
  elsif v_by = 'product' then
    select coalesce(jsonb_agg(t order by t.importe desc), '[]') into v_rows from (
      select oi.description as producto, o.currency as moneda, round(sum(oi.qty), 2) as cantidad, round(sum(oi.line_total), 2) as importe
        from order_items oi join orders o on o.id = oi.order_id join branches b on b.id = o.branch_id
       where o.status = 'confirmed' and o.deleted_at is null and o.org_id = c.org
         and (o.confirmed_at at time zone b.timezone)::date between c.d1 and c.d2
         and (o.branch_id = any(c.wide) or (o.branch_id = any(c.own) and o.vendor_id = c.uid))
       group by 1, 2 order by 4 desc limit 40) t;
  elsif v_by = 'branch' then
    select coalesce(jsonb_agg(t order by t.total desc), '[]') into v_rows from (
      select b.name as sucursal, o.currency as moneda, round(sum(o.total_amount), 2) as total, count(*) as pedidos
        from orders o join branches b on b.id = o.branch_id
       where o.status = 'confirmed' and o.deleted_at is null and o.org_id = c.org
         and (o.confirmed_at at time zone b.timezone)::date between c.d1 and c.d2
         and (o.branch_id = any(c.wide) or (o.branch_id = any(c.own) and o.vendor_id = c.uid))
       group by 1, 2 order by 3 desc limit 40) t;
  else
    select coalesce(jsonb_agg(t order by t.total desc), '[]') into v_rows from (
      select coalesce(p.full_name, 'sin nombre') as vendedor, o.currency as moneda, round(sum(o.total_amount), 2) as total, count(*) as pedidos
        from orders o join branches b on b.id = o.branch_id left join profiles p on p.id = o.vendor_id
       where o.status = 'confirmed' and o.deleted_at is null and o.org_id = c.org
         and (o.confirmed_at at time zone b.timezone)::date between c.d1 and c.d2
         and o.branch_id = any(c.wide)
       group by 1, 2 order by 3 desc limit 40) t;
  end if;
  return jsonb_build_object('desde', c.d1, 'hasta', c.d2, 'agrupado_por', v_by, 'totales', v_tot, 'filas', v_rows);
end $$;

-- FUNCTION: ai_t_scope_info()
CREATE FUNCTION public.ai_t_scope_info() RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare c record;
begin
  select * into c from ai_ctx();
  return jsonb_build_object(
    'nivel', c.level,
    've_todo_de_sus_sucursales', cardinality(c.wide) > 0,
    'roles', (select coalesce(jsonb_agg(distinct m.role::text), '[]') from memberships m
               where m.user_id = c.uid and m.org_id = c.org and m.is_active and m.deleted_at is null),
    'fecha_hoy', current_date,
    'empresas', (select coalesce(jsonb_agg(jsonb_build_object('nombre', co.legal_name, 'moneda', co.base_currency,
                   'rubros', co.business_categories, 'pais', co.country_code)), '[]')
                  from companies co where co.id in (select b.company_id from branches b where b.id = any(c.wide || c.own))),
    'sucursales', (select coalesce(jsonb_agg(b.name order by b.name), '[]') from branches b where b.id = any(c.wide || c.own)));
end $$;

-- FUNCTION: ai_t_stagnant_stock(integer, integer)
CREATE FUNCTION public.ai_t_stagnant_stock(p_days integer DEFAULT 60, p_limit integer DEFAULT 30) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare c record; v_days int := least(greatest(coalesce(p_days, 60), 7), 365); v_lim int := least(greatest(coalesce(p_limit, 30), 1), 50);
        v_cost uuid[]; v_stock uuid[]; v_rows jsonb; v_tot jsonb;
begin
  select * into c from ai_ctx();
  select coalesce(array_agg(b.id), '{}') into v_stock from branches b
   where b.id = any(c.wide || c.own) and (b.id = any(c.wide) or has_branch_role(b.id, '{storekeeper}'));
  if cardinality(v_stock) = 0 then return jsonb_build_object('sin_alcance', true, 'nota', 'Su rol no gestiona inventario.'); end if;
  select coalesce(array_agg(x), '{}') into v_cost from unnest(v_stock) x where has_perm('inv.see_cost', x);
  with st as (
    select p.id, p.name, p.currency, p.cost, br.name as sucursal, s.branch_id, sum(s.qty) as existencias,
           (select max(o.confirmed_at) from order_items oi join orders o on o.id = oi.order_id
             where oi.product_id = p.id and o.branch_id = s.branch_id and o.status = 'confirmed') as ultima_venta
      from stock_levels s join products p on p.id = s.product_id and p.track_stock and p.is_active and p.deleted_at is null
      join branches br on br.id = s.branch_id
     where s.org_id = c.org and s.branch_id = any(v_stock) and s.qty > 0
     group by p.id, p.name, p.currency, p.cost, br.name, s.branch_id),
  stale as (select * from st where ultima_venta is null or ultima_venta < now() - make_interval(days => v_days))
  select (select coalesce(jsonb_agg(t), '[]') from (
            select name as producto, sucursal, round(existencias, 2) as existencias,
                   case when ultima_venta is null then null else (current_date - ultima_venta::date) end as dias_sin_vender,
                   case when branch_id = any(v_cost) and coalesce(cost, 0) > 0 then round(existencias * cost, 2) end as capital_inmovilizado,
                   currency as moneda
              from stale order by (case when branch_id = any(v_cost) then existencias * coalesce(cost, 0) else 0 end) desc, existencias desc limit v_lim) t),
         (select coalesce(jsonb_agg(t), '[]') from (
            select currency as moneda, count(*) as productos, round(sum(case when branch_id = any(v_cost) then existencias * coalesce(cost, 0) else 0 end), 2) as capital_inmovilizado
              from stale group by currency) t)
    into v_rows, v_tot;
  return jsonb_build_object('dias_sin_vender_minimo', v_days, 'resumen', v_tot, 'productos', v_rows,
    'nota_costos', case when cardinality(v_cost) = 0 then 'Sin permiso para ver costos: no se muestra el capital inmovilizado.' end);
end $$;

-- FUNCTION: ai_t_team(date, date)
CREATE FUNCTION public.ai_t_team(p_from date DEFAULT NULL::date, p_to date DEFAULT NULL::date) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare c record; v_rows jsonb;
begin
  select * into c from ai_ctx(p_from, p_to);
  if cardinality(c.wide) = 0 then return jsonb_build_object('sin_alcance', true, 'nota', 'El rendimiento del equipo es solo para quien administra.'); end if;
  with v as (
    select o.vendor_id as uid, o.currency as moneda, sum(o.total_amount) as ventas, count(*) as pedidos, 0::numeric as cobros
      from orders o join branches b on b.id = o.branch_id
     where o.status = 'confirmed' and o.deleted_at is null and o.org_id = c.org and o.branch_id = any(c.wide)
       and (o.confirmed_at at time zone b.timezone)::date between c.d1 and c.d2
     group by 1, 2
    union all
    select p.collected_by, p.currency, 0, 0, sum(p.amount)
      from payments p where p.org_id = c.org and p.branch_id = any(c.wide) and p.collected_at::date between c.d1 and c.d2
     group by 1, 2)
  select coalesce(jsonb_agg(t), '[]') into v_rows from (
    select coalesce(pr.full_name, 'sin nombre') as persona, v.moneda, round(sum(v.ventas), 2) as ventas, sum(v.pedidos) as pedidos, round(sum(v.cobros), 2) as cobros
      from v left join profiles pr on pr.id = v.uid
     group by 1, 2 order by sum(v.ventas) + sum(v.cobros) desc limit 25) t;
  return jsonb_build_object('desde', c.d1, 'hasta', c.d2, 'personas', v_rows);
end $$;

-- FUNCTION: ai_t_trend(date, date)
CREATE FUNCTION public.ai_t_trend(p_from date DEFAULT NULL::date, p_to date DEFAULT NULL::date) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare c record; v_len int; v_pf date; v_pt date; v_rows jsonb;
begin
  select * into c from ai_ctx(p_from, p_to);
  v_len := c.d2 - c.d1 + 1; v_pt := c.d1 - 1; v_pf := c.d1 - v_len;
  with s as (
    select 'ventas'::text as medida, o.currency as moneda,
           sum(o.total_amount) filter (where (o.confirmed_at at time zone b.timezone)::date between c.d1 and c.d2) as actual,
           sum(o.total_amount) filter (where (o.confirmed_at at time zone b.timezone)::date between v_pf and v_pt) as anterior
      from orders o join branches b on b.id = o.branch_id
     where o.status = 'confirmed' and o.deleted_at is null and o.org_id = c.org
       and (o.confirmed_at at time zone b.timezone)::date between v_pf and c.d2
       and (o.branch_id = any(c.wide) or (o.branch_id = any(c.own) and o.vendor_id = c.uid))
     group by o.currency
    union all
    select 'cobros', p.currency,
           sum(p.amount) filter (where p.collected_at::date between c.d1 and c.d2),
           sum(p.amount) filter (where p.collected_at::date between v_pf and v_pt)
      from payments p
     where p.org_id = c.org and p.collected_at::date between v_pf and c.d2
       and (p.branch_id = any(c.wide) or (p.branch_id = any(c.own) and p.collected_by = c.uid))
     group by p.currency
    union all
    select 'gastos', e.currency,
           sum(e.amount) filter (where e.expense_date between c.d1 and c.d2),
           sum(e.amount) filter (where e.expense_date between v_pf and v_pt)
      from expenses e
     where e.org_id = c.org and e.expense_date between v_pf and c.d2
       and (e.branch_id = any(c.wide) or (e.branch_id = any(c.own) and e.created_by = c.uid))
     group by e.currency)
  select coalesce(jsonb_agg(jsonb_build_object('medida', medida, 'moneda', moneda, 'periodo_actual', round(coalesce(actual, 0), 2),
           'periodo_anterior', round(coalesce(anterior, 0), 2),
           'variacion_pct', case when coalesce(anterior, 0) > 0 then round((coalesce(actual, 0) - anterior) / anterior * 100, 1) end)), '[]')
    into v_rows from s;
  return jsonb_build_object('periodo_actual', jsonb_build_array(c.d1, c.d2), 'periodo_anterior', jsonb_build_array(v_pf, v_pt), 'medidas', v_rows);
end $$;

-- FUNCTION: ai_t_whatif(date, date, numeric, numeric, numeric, text)
CREATE FUNCTION public.ai_t_whatif(p_from date DEFAULT NULL::date, p_to date DEFAULT NULL::date, p_price_pct numeric DEFAULT 0, p_cost_pct numeric DEFAULT 0, p_volume_pct numeric DEFAULT 0, p_product text DEFAULT NULL::text) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare c record; v_cost uuid[]; v_pp numeric := least(greatest(coalesce(p_price_pct, 0), -90), 200) / 100;
        v_cp numeric := least(greatest(coalesce(p_cost_pct, 0), -50), 200) / 100; v_vp numeric := least(greatest(coalesce(p_volume_pct, 0), -90), 300) / 100;
        v_q text := nullif(lower(trim(coalesce(p_product, ''))), ''); v_rows jsonb; v_excl jsonb;
begin
  select * into c from ai_ctx(p_from, p_to);
  select coalesce(array_agg(x), '{}') into v_cost from unnest(c.wide || c.own) x where has_perm('inv.see_cost', x);
  if cardinality(v_cost) = 0 then
    return jsonb_build_object('sin_permiso', true, 'nota', 'Su usuario no tiene permiso para ver costos y márgenes.');
  end if;
  with base as (
    select o.currency as moneda, oi.line_total as ingresos, oi.qty * coalesce(p.cost, 0) as costo, coalesce(p.cost, 0) > 0 as con_costo
      from order_items oi join orders o on o.id = oi.order_id join branches b on b.id = o.branch_id
      left join products p on p.id = oi.product_id
     where o.status = 'confirmed' and o.deleted_at is null and o.org_id = c.org and oi.item_kind <> 'labor'
       and (o.confirmed_at at time zone b.timezone)::date between c.d1 and c.d2
       and o.branch_id = any(v_cost) and (o.branch_id = any(c.wide) or o.vendor_id = c.uid)
       and (v_q is null or position(v_q in lower(coalesce(oi.description, ''))) > 0)),
  agg as (select moneda, sum(ingresos) filter (where con_costo) as ing, sum(costo) filter (where con_costo) as cst,
                 sum(ingresos) filter (where not con_costo) as ing_sin_costo
            from base group by moneda)
  select coalesce(jsonb_agg(jsonb_build_object('moneda', moneda,
           'actual', jsonb_build_object('ingresos', round(coalesce(ing, 0), 2), 'costo', round(coalesce(cst, 0), 2), 'ganancia', round(coalesce(ing, 0) - coalesce(cst, 0), 2)),
           'escenario', jsonb_build_object('ingresos', round(coalesce(ing, 0) * (1 + v_pp) * (1 + v_vp), 2),
                         'costo', round(coalesce(cst, 0) * (1 + v_cp) * (1 + v_vp), 2),
                         'ganancia', round(coalesce(ing, 0) * (1 + v_pp) * (1 + v_vp) - coalesce(cst, 0) * (1 + v_cp) * (1 + v_vp), 2)),
           'diferencia_ganancia', round((coalesce(ing, 0) * (1 + v_pp) - coalesce(cst, 0) * (1 + v_cp)) * (1 + v_vp) - (coalesce(ing, 0) - coalesce(cst, 0)), 2),
           'variacion_volumen_para_igualar_ganancia_actual_pct',
             case when coalesce(ing, 0) * (1 + v_pp) - coalesce(cst, 0) * (1 + v_cp) > 0 and coalesce(ing, 0) - coalesce(cst, 0) > 0
                  then round(((coalesce(ing, 0) - coalesce(cst, 0)) / (coalesce(ing, 0) * (1 + v_pp) - coalesce(cst, 0) * (1 + v_cp)) - 1) * 100, 1) end)), '[]'),
         coalesce(jsonb_agg(jsonb_build_object('moneda', moneda, 'ventas_excluidas_por_no_tener_costo', round(coalesce(ing_sin_costo, 0), 2)))
                  filter (where coalesce(ing_sin_costo, 0) > 0), '[]')
    into v_rows, v_excl from agg;
  return jsonb_build_object('desde', c.d1, 'hasta', c.d2, 'producto_filtrado', v_q,
    'supuestos', jsonb_build_object('precio_pct', v_pp * 100, 'costo_pct', v_cp * 100, 'volumen_pct', v_vp * 100),
    'resultado', v_rows, 'excluido', v_excl,
    'nota', 'Simulación sobre las ventas reales del periodo, sin efecto de la demanda: el volumen es un supuesto que indica quien consulta.');
end $$;

-- FUNCTION: ai_used_this_month(uuid)
CREATE FUNCTION public.ai_used_this_month(p_org uuid) RETURNS integer
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select count(*)::int from ai_usage
   where org_id = p_org and status <> 'failed' and created_at >= date_trunc('month', now());
$$;

-- FUNCTION: ai_user_limits(uuid)
CREATE FUNCTION public.ai_user_limits(p_org uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_adm boolean; v_tz text;
begin
  v_adm := is_org_owner(p_org) or exists (select 1 from memberships m where m.user_id = auth.uid() and m.org_id = p_org
             and m.role in ('supervisor', 'manager') and m.is_active and m.deleted_at is null);
  select b.timezone into v_tz from memberships m join branches b on b.id = m.branch_id
   where m.user_id = auth.uid() and m.org_id = p_org and m.is_active and m.deleted_at is null order by m.created_at limit 1;
  v_tz := coalesce(v_tz, 'UTC');
  if not exists (select 1 from pg_timezone_names where name = v_tz) then v_tz := 'UTC'; end if;
  return jsonb_build_object('admin', v_adm, 'tz', v_tz,
    'day_msgs', case when v_adm then 20 else 12 end, 'day_tokens', case when v_adm then 130000 else 80000 end,
    'month_msgs', case when v_adm then 400 else 200 end, 'month_tokens', case when v_adm then 2400000 else 1200000 end,
    'day_start', date_trunc('day', now() at time zone v_tz) at time zone v_tz,
    'month_start', date_trunc('month', now() at time zone v_tz) at time zone v_tz);
end $$;

-- FUNCTION: knowledge_my_access()
CREATE FUNCTION public.knowledge_my_access() RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select jsonb_build_object('edit', staff_can('kb_edit'), 'verify', staff_can('kb_verify'),
    'func', (select s.func from platform_staff s where s.user_id = auth.uid() and s.is_active),
    'admin', is_platform_admin());
$$;

-- FUNCTION: request_veltrix_ai()
CREATE FUNCTION public.request_veltrix_ai() RETURNS text
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_org uuid := (select org_id from profiles where id = auth.uid()); v_name text; v_who text;
begin
  if v_org is null or not (is_org_owner(v_org) or is_org_manager(v_org)) then raise exception 'PERM_DENIED'; end if;
  if exists (select 1 from platform_events e where e.kind = 'ai_request' and e.ref_id = v_org and e.read_at is null) then return 'already'; end if;
  select name into v_name from organizations where id = v_org;
  select coalesce(full_name, '') into v_who from profiles where id = auth.uid();
  insert into platform_events(kind, ref_id, title, detail) values ('ai_request', v_org, coalesce(v_name, ''), nullif(btrim('Solicita activar Veltrix IA · ' || v_who), ''));
  perform realtime.send('{}'::jsonb, 'ping', 'plat:inbox', false);
  return 'sent';
end $$;

-- FUNCTION: set_ai_offer(numeric, integer)
CREATE FUNCTION public.set_ai_offer(p_price numeric, p_quota integer) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if not is_platform_admin() then raise exception 'PERM_DENIED'; end if;
  update platform_ai_offer set price_usd = p_price, monthly_quota = p_quota, updated_at = now() where id;
end $$;

-- ======================================================================
-- Seguridad por fila (RLS)
-- ======================================================================

-- ROW SECURITY: ai_knowledge
ALTER TABLE public.ai_knowledge ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: ai_knowledge_gaps
ALTER TABLE public.ai_knowledge_gaps ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: ai_knowledge_log
ALTER TABLE public.ai_knowledge_log ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: ai_usage
ALTER TABLE public.ai_usage ENABLE ROW LEVEL SECURITY;

-- ROW SECURITY: ai_user_addon
ALTER TABLE public.ai_user_addon ENABLE ROW LEVEL SECURITY;

-- POLICY: ai_user_addon ai_user_addon_own_read
CREATE POLICY ai_user_addon_own_read ON public.ai_user_addon FOR SELECT USING (((user_id = ( SELECT auth.uid() AS uid)) OR public.is_platform_admin()));

-- ROW SECURITY: platform_ai_offer
ALTER TABLE public.platform_ai_offer ENABLE ROW LEVEL SECURITY;

-- ======================================================================
-- Permisos (GRANT/REVOKE)
-- ======================================================================

-- ACL: FUNCTION admin_list_ai_knowledge()
REVOKE ALL ON FUNCTION public.admin_list_ai_knowledge() FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_list_ai_knowledge() TO authenticated;
GRANT ALL ON FUNCTION public.admin_list_ai_knowledge() TO service_role;

-- ACL: FUNCTION admin_list_ai_knowledge_gaps()
REVOKE ALL ON FUNCTION public.admin_list_ai_knowledge_gaps() FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_list_ai_knowledge_gaps() TO authenticated;
GRANT ALL ON FUNCTION public.admin_list_ai_knowledge_gaps() TO service_role;

-- ACL: FUNCTION admin_save_ai_knowledge(p_id uuid, p_kind text, p_country text, p_topic text, p_title text, p_summary text, p_source_name text, p_source_url text, p_license text, p_lang text, p_status text, p_verified_by text, p_area text)
REVOKE ALL ON FUNCTION public.admin_save_ai_knowledge(p_id uuid, p_kind text, p_country text, p_topic text, p_title text, p_summary text, p_source_name text, p_source_url text, p_license text, p_lang text, p_status text, p_verified_by text, p_area text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_save_ai_knowledge(p_id uuid, p_kind text, p_country text, p_topic text, p_title text, p_summary text, p_source_name text, p_source_url text, p_license text, p_lang text, p_status text, p_verified_by text, p_area text) TO authenticated;
GRANT ALL ON FUNCTION public.admin_save_ai_knowledge(p_id uuid, p_kind text, p_country text, p_topic text, p_title text, p_summary text, p_source_name text, p_source_url text, p_license text, p_lang text, p_status text, p_verified_by text, p_area text) TO service_role;

-- ACL: FUNCTION admin_set_ai_user_addon(p_user uuid, p_org uuid, p_until timestamp with time zone)
REVOKE ALL ON FUNCTION public.admin_set_ai_user_addon(p_user uuid, p_org uuid, p_until timestamp with time zone) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_set_ai_user_addon(p_user uuid, p_org uuid, p_until timestamp with time zone) TO service_role;

-- ACL: FUNCTION ai_admin_overview()
REVOKE ALL ON FUNCTION public.ai_admin_overview() FROM PUBLIC;
GRANT ALL ON FUNCTION public.ai_admin_overview() TO authenticated;
GRANT ALL ON FUNCTION public.ai_admin_overview() TO service_role;

-- ACL: FUNCTION ai_begin()
REVOKE ALL ON FUNCTION public.ai_begin() FROM PUBLIC;
GRANT ALL ON FUNCTION public.ai_begin() TO authenticated;
GRANT ALL ON FUNCTION public.ai_begin() TO service_role;

-- ACL: FUNCTION ai_business_snapshot(p_org uuid)
REVOKE ALL ON FUNCTION public.ai_business_snapshot(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.ai_business_snapshot(p_org uuid) TO service_role;

-- ACL: FUNCTION ai_can_use(p_org uuid)
REVOKE ALL ON FUNCTION public.ai_can_use(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.ai_can_use(p_org uuid) TO service_role;

-- ACL: FUNCTION ai_ctx(p_from date, p_to date)
REVOKE ALL ON FUNCTION public.ai_ctx(p_from date, p_to date) FROM PUBLIC;
GRANT ALL ON FUNCTION public.ai_ctx(p_from date, p_to date) TO service_role;

-- ACL: FUNCTION ai_finish(p_usage uuid, p_tokens_in integer, p_tokens_out integer, p_ok boolean, p_tools integer)
REVOKE ALL ON FUNCTION public.ai_finish(p_usage uuid, p_tokens_in integer, p_tokens_out integer, p_ok boolean, p_tools integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.ai_finish(p_usage uuid, p_tokens_in integer, p_tokens_out integer, p_ok boolean, p_tools integer) TO authenticated;
GRANT ALL ON FUNCTION public.ai_finish(p_usage uuid, p_tokens_in integer, p_tokens_out integer, p_ok boolean, p_tools integer) TO service_role;

-- ACL: FUNCTION ai_log_knowledge_gap(p_topic text, p_countries text[])
REVOKE ALL ON FUNCTION public.ai_log_knowledge_gap(p_topic text, p_countries text[]) FROM PUBLIC;
GRANT ALL ON FUNCTION public.ai_log_knowledge_gap(p_topic text, p_countries text[]) TO authenticated;
GRANT ALL ON FUNCTION public.ai_log_knowledge_gap(p_topic text, p_countries text[]) TO service_role;

-- ACL: FUNCTION ai_offer()
REVOKE ALL ON FUNCTION public.ai_offer() FROM PUBLIC;
GRANT ALL ON FUNCTION public.ai_offer() TO authenticated;
GRANT ALL ON FUNCTION public.ai_offer() TO service_role;

-- ACL: FUNCTION ai_quota_status()
REVOKE ALL ON FUNCTION public.ai_quota_status() FROM PUBLIC;
GRANT ALL ON FUNCTION public.ai_quota_status() TO authenticated;
GRANT ALL ON FUNCTION public.ai_quota_status() TO service_role;

-- ACL: FUNCTION ai_set_quota(p_org uuid, p_quota integer)
REVOKE ALL ON FUNCTION public.ai_set_quota(p_org uuid, p_quota integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.ai_set_quota(p_org uuid, p_quota integer) TO authenticated;
GRANT ALL ON FUNCTION public.ai_set_quota(p_org uuid, p_quota integer) TO service_role;

-- ACL: FUNCTION ai_t_cash(p_from date, p_to date)
REVOKE ALL ON FUNCTION public.ai_t_cash(p_from date, p_to date) FROM PUBLIC;
GRANT ALL ON FUNCTION public.ai_t_cash(p_from date, p_to date) TO authenticated;
GRANT ALL ON FUNCTION public.ai_t_cash(p_from date, p_to date) TO service_role;

-- ACL: FUNCTION ai_t_collections(p_from date, p_to date)
REVOKE ALL ON FUNCTION public.ai_t_collections(p_from date, p_to date) FROM PUBLIC;
GRANT ALL ON FUNCTION public.ai_t_collections(p_from date, p_to date) TO authenticated;
GRANT ALL ON FUNCTION public.ai_t_collections(p_from date, p_to date) TO service_role;

-- ACL: FUNCTION ai_t_knowledge(p_topic text, p_kind text)
REVOKE ALL ON FUNCTION public.ai_t_knowledge(p_topic text, p_kind text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.ai_t_knowledge(p_topic text, p_kind text) TO authenticated;
GRANT ALL ON FUNCTION public.ai_t_knowledge(p_topic text, p_kind text) TO service_role;

-- ACL: FUNCTION ai_t_liquidation(p_days integer, p_discount_pct numeric)
REVOKE ALL ON FUNCTION public.ai_t_liquidation(p_days integer, p_discount_pct numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.ai_t_liquidation(p_days integer, p_discount_pct numeric) TO authenticated;
GRANT ALL ON FUNCTION public.ai_t_liquidation(p_days integer, p_discount_pct numeric) TO service_role;

-- ACL: FUNCTION ai_t_product_margin(p_from date, p_to date)
REVOKE ALL ON FUNCTION public.ai_t_product_margin(p_from date, p_to date) FROM PUBLIC;
GRANT ALL ON FUNCTION public.ai_t_product_margin(p_from date, p_to date) TO authenticated;
GRANT ALL ON FUNCTION public.ai_t_product_margin(p_from date, p_to date) TO service_role;

-- ACL: FUNCTION ai_t_receivables(p_limit integer)
REVOKE ALL ON FUNCTION public.ai_t_receivables(p_limit integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.ai_t_receivables(p_limit integer) TO authenticated;
GRANT ALL ON FUNCTION public.ai_t_receivables(p_limit integer) TO service_role;

-- ACL: FUNCTION ai_t_sales(p_from date, p_to date, p_by text)
REVOKE ALL ON FUNCTION public.ai_t_sales(p_from date, p_to date, p_by text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.ai_t_sales(p_from date, p_to date, p_by text) TO authenticated;
GRANT ALL ON FUNCTION public.ai_t_sales(p_from date, p_to date, p_by text) TO service_role;

-- ACL: FUNCTION ai_t_scope_info()
REVOKE ALL ON FUNCTION public.ai_t_scope_info() FROM PUBLIC;
GRANT ALL ON FUNCTION public.ai_t_scope_info() TO authenticated;
GRANT ALL ON FUNCTION public.ai_t_scope_info() TO service_role;

-- ACL: FUNCTION ai_t_stagnant_stock(p_days integer, p_limit integer)
REVOKE ALL ON FUNCTION public.ai_t_stagnant_stock(p_days integer, p_limit integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.ai_t_stagnant_stock(p_days integer, p_limit integer) TO authenticated;
GRANT ALL ON FUNCTION public.ai_t_stagnant_stock(p_days integer, p_limit integer) TO service_role;

-- ACL: FUNCTION ai_t_team(p_from date, p_to date)
REVOKE ALL ON FUNCTION public.ai_t_team(p_from date, p_to date) FROM PUBLIC;
GRANT ALL ON FUNCTION public.ai_t_team(p_from date, p_to date) TO authenticated;
GRANT ALL ON FUNCTION public.ai_t_team(p_from date, p_to date) TO service_role;

-- ACL: FUNCTION ai_t_trend(p_from date, p_to date)
REVOKE ALL ON FUNCTION public.ai_t_trend(p_from date, p_to date) FROM PUBLIC;
GRANT ALL ON FUNCTION public.ai_t_trend(p_from date, p_to date) TO authenticated;
GRANT ALL ON FUNCTION public.ai_t_trend(p_from date, p_to date) TO service_role;

-- ACL: FUNCTION ai_t_whatif(p_from date, p_to date, p_price_pct numeric, p_cost_pct numeric, p_volume_pct numeric, p_product text)
REVOKE ALL ON FUNCTION public.ai_t_whatif(p_from date, p_to date, p_price_pct numeric, p_cost_pct numeric, p_volume_pct numeric, p_product text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.ai_t_whatif(p_from date, p_to date, p_price_pct numeric, p_cost_pct numeric, p_volume_pct numeric, p_product text) TO authenticated;
GRANT ALL ON FUNCTION public.ai_t_whatif(p_from date, p_to date, p_price_pct numeric, p_cost_pct numeric, p_volume_pct numeric, p_product text) TO service_role;

-- ACL: FUNCTION ai_used_this_month(p_org uuid)
REVOKE ALL ON FUNCTION public.ai_used_this_month(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.ai_used_this_month(p_org uuid) TO service_role;

-- ACL: FUNCTION ai_user_limits(p_org uuid)
REVOKE ALL ON FUNCTION public.ai_user_limits(p_org uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.ai_user_limits(p_org uuid) TO service_role;

-- ACL: FUNCTION knowledge_my_access()
REVOKE ALL ON FUNCTION public.knowledge_my_access() FROM PUBLIC;
GRANT ALL ON FUNCTION public.knowledge_my_access() TO authenticated;
GRANT ALL ON FUNCTION public.knowledge_my_access() TO service_role;

-- ACL: FUNCTION request_veltrix_ai()
REVOKE ALL ON FUNCTION public.request_veltrix_ai() FROM PUBLIC;
GRANT ALL ON FUNCTION public.request_veltrix_ai() TO authenticated;
GRANT ALL ON FUNCTION public.request_veltrix_ai() TO service_role;

-- ACL: FUNCTION set_ai_offer(p_price numeric, p_quota integer)
REVOKE ALL ON FUNCTION public.set_ai_offer(p_price numeric, p_quota integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.set_ai_offer(p_price numeric, p_quota integer) TO authenticated;
GRANT ALL ON FUNCTION public.set_ai_offer(p_price numeric, p_quota integer) TO service_role;

-- ACL: TABLE ai_knowledge
GRANT ALL ON TABLE public.ai_knowledge TO service_role;

-- ACL: TABLE ai_knowledge_gaps
GRANT ALL ON TABLE public.ai_knowledge_gaps TO authenticated;
GRANT ALL ON TABLE public.ai_knowledge_gaps TO service_role;

-- ACL: TABLE ai_knowledge_log
GRANT ALL ON TABLE public.ai_knowledge_log TO service_role;

-- ACL: SEQUENCE ai_knowledge_log_id_seq
GRANT ALL ON SEQUENCE public.ai_knowledge_log_id_seq TO authenticated;
GRANT ALL ON SEQUENCE public.ai_knowledge_log_id_seq TO service_role;

-- ACL: TABLE ai_usage
GRANT ALL ON TABLE public.ai_usage TO service_role;

-- ACL: TABLE ai_user_addon
GRANT ALL ON TABLE public.ai_user_addon TO service_role;
GRANT SELECT ON TABLE public.ai_user_addon TO authenticated;

-- ACL: TABLE platform_ai_offer
GRANT ALL ON TABLE public.platform_ai_offer TO service_role;
