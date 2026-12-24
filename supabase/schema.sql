-- Ta Perto — schema inicial (rode no SQL Editor do Supabase)
--reflete o modelo atual do prototipo: services, companions, partners,
-- elder_profiles, family_members, visits (timeline/expenses/checklist/recurrence em jsonb).
-- RLS liberado para anon/authenticated apenas para a demo; endurecer antes de producao.

create table if not exists public.services (
  id text primary key,
  name text not null,
  duration text not null,
  price numeric not null
);

create table if not exists public.companions (
  id text primary key,
  name text not null,
  age int,
  bairro text,
  dist_km numeric,
  color text,
  bio text,
  rating numeric default 0,
  rating_count int default 0,
  status text default 'pendente',
  favorite boolean default false,
  checks jsonb default '{}'::jsonb
);

create table if not exists public.partners (
  id text primary key,
  name text not null,
  bairro text,
  icon text,
  coupon text unique not null,
  pct int not null,
  indications int default 0
);

create table if not exists public.elder_profiles (
  elder text primary key,
  age int,
  bairro text,
  mobilidade text,
  rotina text,
  preferencias text,
  cuidados text,
  casa text,
  contatos jsonb default '[]'::jsonb
);

create table if not exists public.family_members (
  id text primary key,
  name text not null,
  relation text,
  role text default 'secundario',
  status text default 'convite',
  color text,
  contact text,
  perms jsonb default '{}'::jsonb
);

create table if not exists public.visits (
  id text primary key,
  client text,
  elder text,
  elder_age int,
  bairro text,
  dist_km numeric,
  local text,
  obs text default '',
  coupon_code text default '',
  status text default 'aguardando',
  service_id text references public.services(id),
  pal_id text references public.companions(id),
  base numeric,
  discount_pct numeric default 0,
  total numeric,
  fee numeric,
  payout numeric,
  pin text,
  checkin_at text default '',
  concluded_at text default '',
  checkin_ts bigint,
  concluded_ts bigint,
  checkin_geo jsonb,
  checkout_geo jsonb,
  report text default '',
  rating int default 0,
  timeline jsonb default '[]'::jsonb,
  expenses jsonb default '[]'::jsonb,
  checklist jsonb default '{}'::jsonb,
  recurrence jsonb,
  visit_date date,
  visit_time text,
  created_at timestamptz default now()
);

alter table public.services enable row level security;
alter table public.companions enable row level security;
alter table public.partners enable row level security;
alter table public.elder_profiles enable row level security;
alter table public.family_members enable row level security;
alter table public.visits enable row level security;

do $$
declare t text;
begin
  foreach t in array array['services','companions','partners','elder_profiles','family_members','visits']
  loop
    execute format('drop policy if exists demo_all on public.%I', t);
    execute format('create policy demo_all on public.%I for all to anon, authenticated using (true) with check (true)', t);
  end loop;
end $$;

do $
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'visits'
  ) then
    alter publication supabase_realtime add table public.visits;
  end if;
end $;

insert into public.services (id, name, duration, price) values
  ('visita', 'Visita Avulsa', '2 horas', 100),
  ('consulta', 'Acomp. Consulta / Exame', '3 horas', 140),
  ('plano', 'Plano Mensal Essencial', '4 x 2 horas', 360)
on conflict (id) do nothing;

insert into public.companions (id, name, age, bairro, dist_km, color, bio, rating, rating_count, status, favorite, checks) values
  ('camila', 'Camila Souza', 24, 'Jardim América', 1.4, 'bg-teal-600', 'Estudante de Psicologia · ótima com tecnologia e celular', 4.9, 47, 'aprovado', true, '{"rg":true,"antecedentes":true,"entrevista":true}'::jsonb),
  ('julia', 'Júlia Mendes', 21, 'Vila Rosa', 2.6, 'bg-rose-500', 'Estudante de Serviço Social · paciente e organizada', 4.8, 31, 'aprovado', false, '{"rg":true,"antecedentes":true,"entrevista":true}'::jsonb),
  ('rafael', 'Rafael Lima', 32, 'Centro', 3.1, 'bg-indigo-600', 'Motorista e acompanhante experiente · pontual', 4.9, 58, 'aprovado', false, '{"rg":true,"antecedentes":true,"entrevista":true}'::jsonb),
  ('luana', 'Luana Ferreira', 26, 'Parque dos Ipês', 4.0, 'bg-sky-600', 'Atendimento ao público · boa com tecnologia', 5.0, 0, 'pendente', false, '{"rg":true,"antecedentes":true,"entrevista":false}'::jsonb)
on conflict (id) do nothing;

insert into public.partners (id, name, bairro, icon, coupon, pct, indications) values
  ('p1', 'Dourados Odontologia', 'Centro', '🦷', 'ODONTO20', 20, 18),
  ('p2', 'Clínica Visão Total', 'Jardim América', '👁️', 'VISAO15', 15, 11),
  ('p3', 'LabSaúde Dourados', 'Vila Progresso', '🧪', 'LAB10', 10, 9)
on conflict (id) do nothing;

-- ============================================================
-- Trigger: cria automaticamente a linha em profiles ao cadastrar
-- um usuário em auth.users (papel padrão 'familia').
-- Para outro papel na criação, envie nos metadados do cadastro:
--   options: { data: { role: 'admin' } }  (ou 'pal')
-- Rode este bloco no SQL Editor do Supabase.
-- ============================================================

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer set search_path = public
as $$
declare
  v_role text := coalesce(new.raw_user_meta_data ->> 'role', 'familia');
begin
  if v_role not in ('admin', 'pal', 'familia') then
    v_role := 'familia';
  end if;
  insert into public.profiles (user_id, role, display_name)
  values (
    new.id,
    v_role,
    coalesce(new.raw_user_meta_data ->> 'display_name', split_part(new.email, '@', 1))
  )
  on conflict (user_id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Backfill: garante a linha do usuario ja criado manualmente
insert into public.profiles (user_id, role, display_name)
select id, 'admin', 'Disney Juca'
from auth.users
where email = 'odisney.juca@gmail.com'
on conflict (user_id) do update
set role = excluded.role, display_name = excluded.display_name;

-- ============================================================
-- Planos editaveis (Admin) — rode no SQL Editor do Supabase.
-- ============================================================
create table if not exists public.plans (
  id text primary key,
  name text not null,
  description text default '',
  price_visita numeric not null default 0,
  price_consulta numeric not null default 0,
  visits int not null default 0,
  unit text default '',
  tag text default '',
  sort_order int default 0
);
alter table public.plans enable row level security;
drop policy if exists read_all on public.plans;
drop policy if exists write_admin on public.plans;
create policy read_all on public.plans for select to anon, authenticated using (true);
create policy write_admin on public.plans for all to authenticated
  using (exists (select 1 from public.profiles p where p.user_id = auth.uid() and p.role = 'admin'))
  with check (exists (select 1 from public.profiles p where p.user_id = auth.uid() and p.role = 'admin'));
insert into public.plans (id, name, description, price_visita, price_consulta, visits, unit, tag, sort_order) values
  ('avulso', 'Avulso', 'Para quando precisar, sem compromisso mensal.', 100, 140, 0, 'por visita', 'sem mensalidade', 1),
  ('essencial', 'Plano Mensal Essencial', '4 visitas de 2h no mês, mesmo Pal reservado no dia/horário fixo.', 90, 110, 4, '/ mês', 'mais escolhido', 2),
  ('familia', 'Família', '6 visitas/mês (consulte também por 3h) + até 3 familiares acompanhando relatórios.', 79, 99, 6, '/ mês', 'para irmãos acompanharem', 3)
on conflict (id) do nothing;

-- Foto do idoso (bucket fotos/idosos) — rode junto com supabase/storage.sql
alter table public.elder_profiles add column if not exists photo text;

-- Bucket de fotos: escrita só admin (ver supabase/storage.sql)
insert into storage.buckets (id, name, public) values ('fotos','fotos',true)
on conflict (id) do update set public = excluded.public;
drop policy if exists "fotos public read" on storage.objects;
drop policy if exists "fotos authenticated write" on storage.objects;
drop policy if exists "fotos admin write" on storage.objects;
create policy "fotos public read" on storage.objects for select to anon, authenticated using (bucket_id = 'fotos');
create policy "fotos admin write" on storage.objects for all to authenticated
  using (bucket_id = 'fotos' and exists (select 1 from public.profiles p where p.user_id = auth.uid() and p.role = 'admin'))
  with check (bucket_id = 'fotos' and exists (select 1 from public.profiles p where p.user_id = auth.uid() and p.role = 'admin'));
