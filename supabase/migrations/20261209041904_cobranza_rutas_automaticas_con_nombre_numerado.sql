-- Renombra solo las rutas creadas en automático para el administrador ("Ruta <nombre>"); las que el usuario nombró no se tocan
with n as (
  select r.id, row_number() over (partition by r.org_id order by r.created_at) as num,
         r.name, coalesce(nullif(trim(p.full_name), ''), 'Administrador') as pname
    from collection_routes r
    join memberships m on m.org_id = r.org_id and m.role = 'owner' and m.user_id = r.collector_id
    left join profiles p on p.id = r.collector_id
   where r.deleted_at is null
)
update collection_routes c set name = 'Ruta ' || n.num
  from n where c.id = n.id and n.name = 'Ruta ' || n.pname;
