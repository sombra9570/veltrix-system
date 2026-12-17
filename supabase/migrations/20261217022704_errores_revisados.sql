-- Errores de la app: quién lo revisó, cuándo y con qué nota.
-- Si el error vuelve a pasar después de revisado, vuelve a quedar por revisar (la última nota se conserva).
alter table public.app_errors
  add column reviewed_at timestamptz,
  add column reviewed_by uuid references auth.users(id) on delete set null,
  add column review_note text;

do $$
declare d text; n text;
begin
  d := pg_get_functiondef('public.report_app_error(text,text,text,text,text)'::regprocedure);
  n := replace(d, E'        release = coalesce(excluded.release, app_errors.release)\n  returning * into r;',
    E'        release = coalesce(excluded.release, app_errors.release),\n        reviewed_at = null\n  returning * into r;');
  assert n <> d, 'report_app_error sin cambios';
  execute n;
end $$;
