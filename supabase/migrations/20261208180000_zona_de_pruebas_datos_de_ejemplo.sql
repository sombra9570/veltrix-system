-- Datos de ejemplo de un negocio demo (productos o servicios del rubro, existencias, clientes, rutas, mesas y proveedores).
-- Los teléfonos son ficticios: ninguna prueba envía nada real. Solo el superadmin, solo sobre negocios marcados como demo.
create or replace function public.admin_demo_seed(p_org uuid) returns void
language plpgsql security definer set search_path to 'public' as $$
declare o organizations%rowtype; v_company uuid; v_branch uuid; v_wh uuid; v_cat uuid; r record; v_pid uuid; v_route uuid; v_n int := 0; blob text;
begin
  if not is_platform_admin() then raise exception 'Solo el superadmin'; end if;
  select * into o from organizations where id = p_org and is_demo;
  if not found then raise exception 'Solo los negocios de demostración'; end if;
  select id into v_company from companies where org_id = p_org and deleted_at is null order by created_at limit 1;
  select id into v_branch from branches where org_id = p_org and deleted_at is null order by created_at limit 1;
  select id into v_wh from warehouses where branch_id = v_branch and deleted_at is null order by is_default desc limit 1;
  blob := $b$grocery|Arroz 1 kg|9|7|g
grocery|Aceite 1 L|16|13|g
grocery|Azúcar 1 kg|8|6.5|g
grocery|Leche 1 L|7.5|6|g
grocery|Fideo 400 g|5|3.8|g
grocery|Gaseosa 2 L|13|10|g
hardware|Cemento 50 kg|62|55|g
hardware|Clavos 1 kg|14|10|g
hardware|Martillo|35|25|g
hardware|Pintura látex 4 L|140|110|g
hardware|Cinta métrica|12|8|g
hardware|Foco LED 9 W|10|6|g
pharmacy|Paracetamol 500 mg x10|6|4|g
pharmacy|Alcohol 70° 500 ml|12|8|g
pharmacy|Barbijo caja x50|25|16|g
pharmacy|Vitamina C x30|28|19|g
pharmacy|Gasa estéril|4|2.5|g
pharmacy|Termómetro digital|30|20|g
clothing|Polera algodón|60|35|g
clothing|Jean clásico|160|95|g
clothing|Zapatilla deportiva|280|180|g
clothing|Gorra|40|22|g
clothing|Chompa|140|85|g
clothing|Medias x3|25|12|g
tech|Funda de celular|30|15|g
tech|Cargador rápido|60|35|g
tech|Audífonos|80|45|g
tech|Protector de pantalla|20|8|g
tech|Cable USB-C|25|12|g
tech|Power bank 10000 mAh|150|95|g
auto_parts|Filtro de aire|45|30|g
auto_parts|Pastillas de freno|120|80|g
auto_parts|Bujía|25|15|g
auto_parts|Aceite 20W50 1 L|55|40|g
auto_parts|Batería 12 V|520|400|g
auto_parts|Escobilla limpiaparabrisas|35|20|g
bakery|Pan francés|0.8|0.4|g
bakery|Torta mediana|90|55|g
bakery|Empanada|7|4|g
bakery|Pastel individual|12|6|g
bakery|Pan integral|1.2|0.7|g
bakery|Galletas bolsa|10|6|g
stationery|Cuaderno universitario|12|7|g
stationery|Bolígrafos x12|18|10|g
stationery|Resma papel carta|55|42|g
stationery|Mochila escolar|120|75|g
stationery|Caja de regalo|45|25|g
stationery|Pegamento|6|3|g
agro|Alimento balanceado 25 kg|190|150|g
agro|Vacuna 12 dosis|85|60|g
agro|Semilla de maíz 1 kg|30|20|g
agro|Fertilizante 10 kg|110|80|g
agro|Antiparasitario|45|30|g
agro|Collar para perro|35|20|g
wholesale|Caja de gaseosa x12|85|70|g
wholesale|Bolsa de arroz 50 kg|380|330|g
wholesale|Caja de aceite x12|190|160|g
wholesale|Bolsa de azúcar 50 kg|340|300|g
wholesale|Pack de fideo x20|60|48|g
wholesale|Caja de galletas x24|70|55|g
credit_sales|Refrigerador|2800|2200|g
credit_sales|Cocina 4 hornallas|1800|1400|g
credit_sales|Lavadora|2400|1900|g
credit_sales|Televisor 43 pulgadas|2600|2000|g
credit_sales|Colchón 2 plazas|1500|1100|g
credit_sales|Ventilador|220|150|g
restaurant|Silpancho|38|0|k
restaurant|Pique macho|55|0|k
restaurant|Sopa de maní|28|0|k
restaurant|Milanesa|40|0|k
restaurant|Jugo natural|15|0|b
restaurant|Café|10|0|b
fast_food|Hamburguesa clásica|25|0|k
fast_food|Hamburguesa doble|35|0|k
fast_food|Salchipapa|22|0|k
fast_food|Pollo broaster|30|0|k
fast_food|Gaseosa|10|0|b
fast_food|Papas fritas|12|0|k
mechanic|Cambio de aceite|120|0|s
mechanic|Alineación y balanceo|150|0|s
mechanic|Revisión de frenos|100|0|s
mechanic|Diagnóstico con scanner|80|0|s
mechanic|Filtro de aceite|35|22|g
mechanic|Aceite 20W50 1 L|55|40|g
tech_repair|Diagnóstico|30|0|s
tech_repair|Cambio de pantalla|250|0|s
tech_repair|Cambio de batería|120|0|s
tech_repair|Formateo de PC|80|0|s
tech_repair|Limpieza interna|60|0|s
tech_repair|Instalación de software|50|0|s
beauty|Corte de cabello|40|0|s
beauty|Tinte|120|0|s
beauty|Manicure|50|0|s
beauty|Corte de barba|30|0|s
beauty|Peinado|70|0|s
beauty|Tratamiento capilar|90|0|s
health|Consulta general|100|0|s
health|Sesión de fisioterapia|120|0|s
health|Control de seguimiento|60|0|s
health|Limpieza dental|150|0|s
health|Certificado médico|50|0|s
health|Curación|40|0|s
gym|Mensualidad|200|0|s
gym|Pase diario|25|0|s
gym|Clase grupal|30|0|s
gym|Plan trimestral|540|0|s
gym|Inscripción|50|0|s
gym|Entrenador personal|80|0|s
education|Matrícula|100|0|s
education|Curso de inglés mensual|250|0|s
education|Taller de computación|180|0|s
education|Reforzamiento escolar|120|0|s
education|Certificado|40|0|s
education|Material de estudio|60|0|s
laundry|Lavado por kilo|12|0|s
laundry|Planchado por prenda|5|0|s
laundry|Tintorería por saco|60|0|s
laundry|Lavado de edredón|80|0|s
laundry|Teñido|40|0|s
laundry|Remiendo|15|0|s
lodging|Habitación simple|180|0|s
lodging|Habitación doble|280|0|s
lodging|Suite|450|0|s
lodging|Desayuno|35|0|s
lodging|Servicio de lavandería|30|0|s
lodging|Salida tardía|50|0|s
transport|Envío local|25|0|s
transport|Envío interdepartamental|60|0|s
transport|Flete en camioneta|150|0|s
transport|Mensajería express|40|0|s
transport|Embalaje|15|0|s
transport|Seguro de carga|30|0|s$b$;

  if module_enabled(p_org, 'retail') or module_enabled(p_org, 'inventory') or module_enabled(p_org, 'restaurant') or module_enabled(p_org, 'workshop') then
    insert into product_categories (org_id, company_id, name, position) values (p_org, v_company, 'General', 0) returning id into v_cat;
    for r in select split_part(l, '|', 1) niche, split_part(l, '|', 2) pname, split_part(l, '|', 3)::numeric price, split_part(l, '|', 4)::numeric cost, split_part(l, '|', 5) kind
               from regexp_split_to_table(blob, E'\n') l where split_part(l, '|', 1) = o.demo_niche loop
      v_n := v_n + 1;
      insert into products (org_id, company_id, sku, name, unit_price, currency, category_id, product_type, track_stock, unit, cost, kitchen_station, is_sellable, min_stock)
      values (p_org, v_company, 'DEMO-' || lpad(v_n::text, 3, '0'), r.pname, r.price, 'BOB', v_cat,
              case when r.kind = 's' then 'service' else 'good' end::product_type,
              r.kind = 'g' and v_wh is not null, case when r.kind = 's' then 'servicio' else 'unidad' end, r.cost,
              case r.kind when 'k' then 'kitchen' when 'b' then 'bar' end, true, case when r.kind = 'g' then 5 else 0 end)
      returning id into v_pid;
      if r.kind = 'g' and v_wh is not null then
        insert into stock_movements (org_id, company_id, branch_id, warehouse_id, product_id, movement_type, qty, unit_cost, note)
        values (p_org, v_company, v_branch, v_wh, v_pid, 'initial', 40, nullif(r.cost, 0), 'Existencia inicial de demostración');
      end if;
    end loop;
  end if;

  if module_enabled(p_org, 'restaurant') then
    for r in select g from generate_series(1, 6) g loop
      insert into dining_tables (org_id, company_id, branch_id, name, seats) values (p_org, v_company, v_branch, 'Mesa ' || r.g, 4);
    end loop;
  end if;

  if module_enabled(p_org, 'purchasing') then
    insert into suppliers (org_id, company_id, name, phone, payment_terms_days) values
      (p_org, v_company, 'Proveedor Demo 1', '000 00001', 0), (p_org, v_company, 'Proveedor Demo 2', '000 00002', 15);
  end if;

  -- Clientes de ejemplo (en cobranza se reparten en dos rutas)
  if module_enabled(p_org, 'field_collection') then
    insert into collection_routes (org_id, company_id, branch_id, name, zone_code) values
      (p_org, v_company, v_branch, 'Ruta Centro', 'C'), (p_org, v_company, v_branch, 'Ruta Norte', 'N');
  end if;
  for r in select * from (values (1, 'Juan Pérez', 'Av. Principal 120'), (2, 'María Gómez', 'Calle 6 de Agosto 45'), (3, 'Carlos Rojas', 'Zona Norte, Calle 3'),
                                 (4, 'Ana Quispe', 'Barrio Central 88'), (5, 'Luis Mamani', 'Av. Circunvalación 300'), (6, 'Rosa Flores', 'Calle Comercio 17')) c(n, nm, ad) loop
    v_route := null;
    if module_enabled(p_org, 'field_collection') then
      select id into v_route from collection_routes where org_id = p_org and name = case when r.n <= 3 then 'Ruta Centro' else 'Ruta Norte' end and deleted_at is null limit 1;
    end if;
    insert into customers (org_id, company_id, branch_id, route_id, name, phone, address, credit_status)
    values (p_org, v_company, v_branch, v_route, r.nm, '000 0000' || r.n, r.ad, 'approved');
  end loop;
end $$;
revoke all on function public.admin_demo_seed(uuid) from public, anon;
grant execute on function public.admin_demo_seed(uuid) to authenticated, service_role;
