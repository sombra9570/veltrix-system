-- Funciones de texto sin search_path fijo (aviso de seguridad de Supabase)
alter function public.money_txt(numeric) set search_path = public;
alter function public.sup_rating_label(text) set search_path = public;
