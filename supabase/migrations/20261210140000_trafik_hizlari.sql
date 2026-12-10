-- Rotadaki karelerin trafik hızlarını tek JSON nesnesi olarak döner ("geohash|gün|saat" -> km/s).
-- Tek nesne döndüğü için API'nin satır sınırına (1000) takılmaz.
create or replace function public.trafik_hizlari(kareler text[], mevsim_ text, gunler smallint[])
returns jsonb
language sql stable
set search_path = public
as $$
  select coalesce(jsonb_object_agg(geohash || '|' || gun || '|' || saat, hiz), '{}'::jsonb)
  from public.trafik
  where geohash = any(kareler) and mevsim = mevsim_ and gun = any(gunler);
$$;
revoke execute on function public.trafik_hizlari(text[], text, smallint[]) from public, anon, authenticated;
