-- Rota için: karelerin hızı ve boş yol hızı ("geohash|gün|saat" -> [hız, serbest_hız]).
create or replace function public.trafik_hizlari(kareler text[], mevsim_ text, gunler smallint[])
returns jsonb
language sql stable
set search_path = public
as $$
  select coalesce(jsonb_object_agg(geohash || '|' || gun || '|' || saat, jsonb_build_array(hiz, serbest_hiz)), '{}'::jsonb)
  from public.trafik
  where geohash = any(kareler) and mevsim = mevsim_ and gun = any(gunler);
$$;
revoke execute on function public.trafik_hizlari(text[], text, smallint[]) from public, anon, authenticated;

-- Harita katmanı için: o mevsim, gün ve saatte bütün karelerin yoğunluğu
-- (geohash -> hız / boş yol hızı; 1 = akıcı, 0'a yaklaştıkça sıkışık).
create or replace function public.trafik_saat(mevsim_ text, gun_ smallint, saat_ smallint)
returns jsonb
language sql stable
set search_path = public
as $$
  select coalesce(jsonb_object_agg(geohash, round((least(1, hiz / nullif(serbest_hiz, 0)))::numeric, 2)), '{}'::jsonb)
  from public.trafik
  where mevsim = mevsim_ and gun = gun_ and saat = saat_;
$$;
revoke execute on function public.trafik_saat(text, smallint, smallint) from public, anon, authenticated;
