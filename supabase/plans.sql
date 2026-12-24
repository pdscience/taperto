-- Planos editáveis (Admin) — corrigido (description)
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
