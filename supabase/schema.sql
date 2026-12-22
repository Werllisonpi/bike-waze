-- Bike Waze: execute este arquivo uma vez no SQL Editor de um projeto Supabase novo.

create table public.usuarios (
  id uuid primary key references auth.users (id) on delete cascade,
  nome text not null check (char_length(nome) between 1 and 40),
  criado_em timestamptz not null default now()
);

create table public.avisos (
  id uuid primary key,
  usuario_id uuid not null,
  categoria text not null check (categoria in
    ('buraco','ladeira','risco','alagamento','obstaculo','interditada','outro',
     'acidente','obra','pavimento','assalto','transito')),
  latitude double precision not null check (latitude between -90 and 90),
  longitude double precision not null check (longitude between -180 and 180),
  comentario text check (char_length(comentario) <= 140),
  criado_em timestamptz not null default now(),
  status text not null default 'ativo' check (status in ('ativo','resolvido','falso')),
  constraint avisos_usuario_id_fkey foreign key (usuario_id)
    references public.usuarios (id) on delete cascade
);
create index avisos_criado_em_idx on public.avisos (criado_em desc);

create table public.confirmacoes (
  aviso_id uuid not null references public.avisos (id) on delete cascade,
  usuario_id uuid not null references public.usuarios (id) on delete cascade,
  tipo text not null check (tipo in ('confirmado','resolvido','falso')),
  criado_em timestamptz not null default now(),
  primary key (aviso_id, usuario_id)
);

create table public.localizacoes (
  usuario_id uuid primary key,
  latitude double precision check (latitude between -90 and 90),
  longitude double precision check (longitude between -180 and 180),
  atualizado_em timestamptz not null default now(),
  compartilhando boolean not null default false,
  constraint localizacoes_usuario_id_fkey foreign key (usuario_id)
    references public.usuarios (id) on delete cascade
);

-- Perfil criado automaticamente no cadastro
create function public.criar_perfil() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.usuarios (id, nome) values (
    new.id,
    coalesce(nullif(left(trim(new.raw_user_meta_data ->> 'nome'), 40), ''), 'Ciclista'));
  return new;
end $$;
create trigger ao_cadastrar after insert on auth.users
  for each row execute function public.criar_perfil();

-- Aceita o horário do celular (avisos feitos sem internet), com limites
create function public.ajustar_data_aviso() returns trigger
language plpgsql set search_path = '' as $$
begin
  new.criado_em := greatest(least(new.criado_em, now()), now() - interval '7 days');
  return new;
end $$;
create trigger antes_do_aviso before insert on public.avisos
  for each row execute function public.ajustar_data_aviso();

-- Resolvido: o autor, ou 2 outras pessoas. Falso: 3 votos, em maioria
create function public.aplicar_voto() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  autor boolean; resolvidos int; falsos int; positivos int;
begin
  -- trava o aviso para que votos simultâneos sejam contados em ordem
  perform 1 from public.avisos a where a.id = new.aviso_id for update;
  select coalesce(bool_or(c.tipo = 'resolvido' and c.usuario_id = a.usuario_id), false),
         count(*) filter (where c.tipo = 'resolvido'),
         count(*) filter (where c.tipo = 'falso'),
         count(*) filter (where c.tipo = 'confirmado')
    into autor, resolvidos, falsos, positivos
  from public.confirmacoes c join public.avisos a on a.id = c.aviso_id
  where c.aviso_id = new.aviso_id;

  update public.avisos set status = case
      when autor or resolvidos >= 2 then 'resolvido'
      when falsos >= 3 and falsos > positivos then 'falso'
      else status end
  where id = new.aviso_id and status = 'ativo';
  return new;
end $$;
create trigger depois_do_voto after insert or update on public.confirmacoes
  for each row execute function public.aplicar_voto();

-- Hora do servidor e apagamento da posição ao desligar o compartilhamento
create function public.ajustar_localizacao() returns trigger
language plpgsql set search_path = '' as $$
begin
  new.atualizado_em := now();
  if not new.compartilhando then
    new.latitude := null;
    new.longitude := null;
  end if;
  return new;
end $$;
create trigger antes_da_localizacao before insert or update on public.localizacoes
  for each row execute function public.ajustar_localizacao();

-- Permissões
revoke execute on function public.criar_perfil(), public.aplicar_voto() from public, anon, authenticated;
revoke all on public.usuarios, public.avisos, public.confirmacoes, public.localizacoes
  from anon, authenticated;
grant select on public.usuarios, public.avisos, public.confirmacoes, public.localizacoes
  to authenticated;
grant update (nome) on public.usuarios to authenticated;
grant insert (id, usuario_id, categoria, latitude, longitude, comentario, criado_em)
  on public.avisos to authenticated;
grant delete on public.avisos to authenticated;
grant insert, update on public.confirmacoes, public.localizacoes to authenticated;

alter table public.usuarios enable row level security;
alter table public.avisos enable row level security;
alter table public.confirmacoes enable row level security;
alter table public.localizacoes enable row level security;

create policy ler_usuarios on public.usuarios for select to authenticated using (true);
create policy editar_proprio_perfil on public.usuarios for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());

create policy ler_avisos on public.avisos for select to authenticated using (true);
create policy criar_proprio_aviso on public.avisos for insert to authenticated
  with check (usuario_id = auth.uid());
create policy apagar_proprio_aviso on public.avisos for delete to authenticated
  using (usuario_id = auth.uid());

create policy ler_confirmacoes on public.confirmacoes for select to authenticated using (true);
create policy votar on public.confirmacoes for insert to authenticated
  with check (usuario_id = auth.uid() and exists (
    select 1 from public.avisos a where a.id = aviso_id and a.status = 'ativo'
      and (tipo = 'resolvido' or a.usuario_id <> auth.uid())));
create policy mudar_voto on public.confirmacoes for update to authenticated
  using (usuario_id = auth.uid())
  with check (usuario_id = auth.uid() and exists (
    select 1 from public.avisos a where a.id = aviso_id and a.status = 'ativo'
      and (tipo = 'resolvido' or a.usuario_id <> auth.uid())));

-- Posição dos outros só aparece se estiver ligada e atualizada há menos de 2 minutos
create policy ler_localizacoes on public.localizacoes for select to authenticated
  using (usuario_id = auth.uid()
         or (compartilhando and atualizado_em > now() - interval '2 minutes'));
create policy criar_propria_localizacao on public.localizacoes for insert to authenticated
  with check (usuario_id = auth.uid());
create policy atualizar_propria_localizacao on public.localizacoes for update to authenticated
  using (usuario_id = auth.uid()) with check (usuario_id = auth.uid());

-- Tempo real para avisos e confirmações
alter publication supabase_realtime add table public.avisos, public.confirmacoes;
