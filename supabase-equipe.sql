-- ============================================================
-- Painel da equipe Brasplant - banco de dados (Supabase)
-- Cole tudo no SQL Editor do Supabase e toque em Run.
-- ============================================================

create table if not exists perfis (
  id uuid primary key references auth.users on delete cascade,
  email text not null,
  nome text,
  papel text not null check (papel in ('admin','colaborador')),
  criado_em timestamptz default now()
);

create table if not exists projetos (
  id uuid primary key default gen_random_uuid(),
  nome text not null,
  cliente text,
  ativo boolean default true,
  criado_em timestamptz default now()
);

create table if not exists membros (
  projeto_id uuid references projetos on delete cascade,
  user_id uuid references perfis on delete cascade,
  primary key (projeto_id, user_id)
);

create table if not exists convites (
  email text primary key,
  papel text not null default 'colaborador' check (papel in ('admin','colaborador')),
  projetos uuid[] default '{}',
  usado boolean default false,
  criado_em timestamptz default now()
);

create table if not exists lancamentos (
  id uuid primary key default gen_random_uuid(),
  projeto_id uuid not null references projetos on delete cascade,
  tipo text not null check (tipo in ('custo','receita')),
  data date not null default current_date,
  categoria text,
  descricao text not null,
  valor numeric(14,2) not null check (valor > 0),
  nota_numero text,
  nota_arquivo text,
  criado_por uuid references perfis default auth.uid(),
  criado_em timestamptz default now()
);

-- Funções de apoio
create or replace function public.eh_admin() returns boolean
language sql security definer stable set search_path = public as $$
  select exists (select 1 from perfis where id = auth.uid() and papel = 'admin')
$$;

create or replace function public.eh_membro(p uuid) returns boolean
language sql security definer stable set search_path = public as $$
  select exists (select 1 from membros where projeto_id = p and user_id = auth.uid())
$$;

-- Quando alguém cria conta: só entra quem tem convite.
-- A primeira pessoa a criar conta (sem nenhum admin ainda) vira administradora.
create or replace function public.novo_usuario() returns trigger
language plpgsql security definer set search_path = public as $$
declare c convites%rowtype;
begin
  select * into c from convites where email = lower(new.email) and not usado;
  if found then
    insert into perfis (id, email, nome, papel)
      values (new.id, lower(new.email), split_part(new.email, '@', 1), c.papel);
    insert into membros (projeto_id, user_id)
      select p, new.id from unnest(c.projetos) as p
      where exists (select 1 from projetos where id = p)
      on conflict do nothing;
    update convites set usado = true where email = c.email;
  elsif not exists (select 1 from perfis where papel = 'admin') then
    insert into perfis (id, email, nome, papel)
      values (new.id, lower(new.email), split_part(new.email, '@', 1), 'admin');
  end if;
  return new;
end $$;

drop trigger if exists ao_criar_usuario on auth.users;
create trigger ao_criar_usuario after insert on auth.users
  for each row execute function public.novo_usuario();

-- Segurança (RLS): cada pessoa só vê o que pode
alter table perfis enable row level security;
alter table projetos enable row level security;
alter table membros enable row level security;
alter table convites enable row level security;
alter table lancamentos enable row level security;

drop policy if exists perfis_ler on perfis;
create policy perfis_ler on perfis for select using (id = auth.uid() or eh_admin());
drop policy if exists perfis_admin on perfis;
create policy perfis_admin on perfis for all using (eh_admin()) with check (eh_admin());

drop policy if exists projetos_ler on projetos;
create policy projetos_ler on projetos for select using (eh_admin() or eh_membro(id));
drop policy if exists projetos_admin on projetos;
create policy projetos_admin on projetos for all using (eh_admin()) with check (eh_admin());

drop policy if exists membros_ler on membros;
create policy membros_ler on membros for select using (eh_admin() or user_id = auth.uid());
drop policy if exists membros_admin on membros;
create policy membros_admin on membros for all using (eh_admin()) with check (eh_admin());

drop policy if exists convites_admin on convites;
create policy convites_admin on convites for all using (eh_admin()) with check (eh_admin());

-- Colaborador: vê e lança só CUSTOS dos projetos dele. Receita é só do admin.
drop policy if exists lanc_ler on lancamentos;
create policy lanc_ler on lancamentos for select
  using (eh_admin() or (tipo = 'custo' and eh_membro(projeto_id)));
drop policy if exists lanc_inserir on lancamentos;
create policy lanc_inserir on lancamentos for insert
  with check (eh_admin() or (tipo = 'custo' and eh_membro(projeto_id) and criado_por = auth.uid()));
drop policy if exists lanc_apagar on lancamentos;
create policy lanc_apagar on lancamentos for delete
  using (eh_admin() or (criado_por = auth.uid() and tipo = 'custo' and criado_em > now() - interval '1 day'));
drop policy if exists lanc_editar on lancamentos;
create policy lanc_editar on lancamentos for update
  using (eh_admin()) with check (eh_admin());

-- Fotos das notas fiscais (pasta privada)
insert into storage.buckets (id, name, public) values ('notas', 'notas', false)
  on conflict (id) do nothing;

drop policy if exists notas_ler on storage.objects;
create policy notas_ler on storage.objects for select
  using (bucket_id = 'notas' and (eh_admin() or eh_membro(((storage.foldername(name))[1])::uuid)));
drop policy if exists notas_enviar on storage.objects;
create policy notas_enviar on storage.objects for insert
  with check (bucket_id = 'notas' and (eh_admin() or eh_membro(((storage.foldername(name))[1])::uuid)));
drop policy if exists notas_apagar on storage.objects;
create policy notas_apagar on storage.objects for delete
  using (bucket_id = 'notas' and eh_admin());

-- ============================================================
-- Plantio diário: cada colaborador lança os hectares do dia
-- (pode rodar de novo com segurança; não apaga dados)
-- ============================================================
create table if not exists plantios (
  id uuid primary key default gen_random_uuid(),
  projeto_id uuid not null references projetos on delete cascade,
  data date not null default current_date,
  status text not null default 'plantou' check (status in ('plantou','chuva','manutencao','outro')),
  fazenda text,
  talhao text,
  variedade text,
  hectares numeric(10,2) not null default 0 check (hectares >= 0 and hectares <= 500),
  equipe text,
  horimetro_inicial numeric(10,1),
  horimetro_final numeric(10,1),
  obs text,
  criado_por uuid references perfis default auth.uid(),
  criado_em timestamptz default now(),
  check (status <> 'plantou' or hectares > 0)
);
create index if not exists plantios_projeto_data on plantios (projeto_id, data desc);

alter table plantios enable row level security;

-- Vê: administrador, ou membro do projeto
drop policy if exists plantios_ler on plantios;
create policy plantios_ler on plantios for select
  using (eh_admin() or eh_membro(projeto_id));
-- Lança: administrador, ou membro do projeto, sempre em nome dele mesmo
drop policy if exists plantios_inserir on plantios;
create policy plantios_inserir on plantios for insert
  with check (eh_admin() or (eh_membro(projeto_id) and criado_por = auth.uid()));
-- Apaga: administrador, ou quem lançou, em até 24 horas
drop policy if exists plantios_apagar on plantios;
create policy plantios_apagar on plantios for delete
  using (eh_admin() or (criado_por = auth.uid() and criado_em > now() - interval '1 day'));
-- Corrigir: só administrador
drop policy if exists plantios_editar on plantios;
create policy plantios_editar on plantios for update
  using (eh_admin()) with check (eh_admin());

-- Colaborador precisa ver o nome de quem lançou (colegas do mesmo projeto)
create or replace function public.eh_colega(u uuid) returns boolean
language sql security definer stable set search_path = public as $$
  select exists (select 1 from membros a join membros b on a.projeto_id = b.projeto_id
                 where a.user_id = auth.uid() and b.user_id = u)
$$;
drop policy if exists perfis_mesmo_projeto on perfis;
create policy perfis_mesmo_projeto on perfis for select using (eh_colega(id));
