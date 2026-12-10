-- Kiralık arabanın boya rengi (haritada ve listede o renkte görünür). Eski kayıtlar beyaz sayılır.
alter table public.kiralamalar add column if not exists renk text;
