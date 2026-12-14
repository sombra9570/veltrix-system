-- Taller mecánico: tipos de automotor (decisión del usuario, 14 dic). 'vehicle' queda como Auto.
alter type public.asset_kind add value if not exists 'pickup';
alter type public.asset_kind add value if not exists 'suv';
alter type public.asset_kind add value if not exists 'truck';
alter type public.asset_kind add value if not exists 'dump_truck';
alter type public.asset_kind add value if not exists 'bus';
alter type public.asset_kind add value if not exists 'minibus';
