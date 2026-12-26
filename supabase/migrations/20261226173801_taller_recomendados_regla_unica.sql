-- Recomendados de visitas anteriores en la orden: misma regla que el seguimiento (_wo_reco_pending),
-- así lo descartado o ya hecho en otra visita deja de aparecer (se edita la definición viva de wo_detail).
do $m$
declare d text; old text := 'where x.asset_id = w.asset_id and x.id <> w.id and x.status = ''delivered''
                 and i.status in (''yellow'', ''red'') and coalesce(i.decision, ''declined'') = ''declined'')';
begin
  select pg_get_functiondef('public.wo_detail(uuid)'::regprocedure) into d;
  if position('_wo_reco_pending' in d) = 0 then
    if position(old in d) = 0 then raise exception 'wo_detail cambió: revisar'; end if;
    execute replace(d, old, 'where x.asset_id = w.asset_id and x.id <> w.id and _wo_reco_pending(i))');
  end if;
end $m$;
