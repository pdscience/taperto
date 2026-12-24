-- ============================================================
-- Tá Perto — Bucket de fotos (acompanhantes e idosos)
-- Rode no SQL Editor do Supabase. Idempotente.
-- ============================================================

insert into storage.buckets (id, name, public)
values ('fotos', 'fotos', true)
on conflict (id) do update set public = excluded.public;

-- remove policies antigas com os mesmos nomes (se existirem)
drop policy if exists "fotos public read" on storage.objects;
drop policy if exists "fotos authenticated write" on storage.objects;
drop policy if exists "fotos admin write" on storage.objects;
drop policy if exists "fotos admin write" on storage.objects;

-- Leitura pública (URL exibida no app)
create policy "fotos public read"
on storage.objects for select
to anon, authenticated
using (bucket_id = 'fotos');

-- Escrita apenas para admin (upload pelo app)
create policy "fotos admin write"
on storage.objects for all
to authenticated
using (
  bucket_id = 'fotos'
  and exists (
    select 1 from public.profiles p
    where p.user_id = auth.uid() and p.role = 'admin'
  )
)
with check (
  bucket_id = 'fotos'
  and exists (
    select 1 from public.profiles p
    where p.user_id = auth.uid() and p.role = 'admin'
  )
);
