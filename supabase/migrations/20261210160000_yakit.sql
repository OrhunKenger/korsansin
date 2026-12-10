-- Yakıt: oyuncunun arabasındaki yakıt (litre). Yeni oyuncu dolu depoyla başlar (sunucu yazar).
alter table public.oyuncular add column if not exists yakit_l double precision not null default 45;
