-- Şirketim uygulaması (10.12): her arabanın kalıcı plakası, oyuncunun kendi yolculuğunun hangi arabayla yapıldığı.
-- Tekrar çalıştırılabilir.

-- İstanbul plakası: 34 + 1-3 harf + 2-4 rakam (Türk plakasında Q, W, X yok).
create or replace function public.rastgele_plaka() returns text
language plpgsql volatile as $$
declare
  harfler constant text := 'ABCDEFGHIJKLMNOPRSTUVYZ';
  n int := 1 + floor(random() * 3)::int;
  rakam int;
  h text := '';
begin
  for i in 1..n loop
    h := h || substr(harfler, 1 + floor(random() * length(harfler))::int, 1);
  end loop;
  rakam := case n when 1 then 4 when 2 then 3 + floor(random() * 2)::int else 2 + floor(random() * 2)::int end;
  return '34 ' || h || ' ' || lpad((floor(random() * power(10, rakam)))::bigint::text, rakam, '0');
end $$;

-- Var olan arabalara da satır satır ayrı plaka düşer (volatile varsayılan).
alter table public.kiralamalar add column if not exists plaka text not null default public.rastgele_plaka();

-- Oyuncunun kendi yolculuğu hangi arabayla (eski yolculuklarda boş).
alter table public.yolculuklar add column if not exists kiralama_id uuid references public.kiralamalar (id) on delete set null;
create index if not exists yolculuklar_kiralama on public.yolculuklar (kiralama_id);
