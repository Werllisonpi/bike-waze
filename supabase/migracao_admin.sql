-- Administradores, áreas de risco e moderação
create table public.admins (
  usuario_id uuid primary key references public.usuarios (id) on delete cascade
);
alter table public.admins enable row level security;
revoke all on public.admins from anon, authenticated;
grant select on public.admins to authenticated;
-- cada pessoa só descobre se ela mesma é administradora; ninguém se promove pelo app
create policy ler_proprio_admin on public.admins for select to authenticated
  using (usuario_id = auth.uid());

create function public.sou_admin() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.admins a where a.usuario_id = auth.uid())
$$;
revoke execute on function public.sou_admin() from public, anon;
grant execute on function public.sou_admin() to authenticated;

create table public.areas_risco (
  id uuid primary key default gen_random_uuid(),
  nome text not null check (char_length(trim(nome)) between 1 and 60),
  tipo text not null check (tipo in ('risco','roubo')),
  -- contorno: [[latitude, longitude], ...]
  pontos jsonb not null check (jsonb_typeof(pontos) = 'array'
    and jsonb_array_length(pontos) between 3 and 500),
  criado_em timestamptz not null default now()
);
alter table public.areas_risco enable row level security;
revoke all on public.areas_risco from anon, authenticated;
grant select, insert, delete on public.areas_risco to authenticated;
create policy ler_areas on public.areas_risco for select to authenticated using (true);
create policy admin_cria_area on public.areas_risco for insert to authenticated
  with check (public.sou_admin());
create policy admin_apaga_area on public.areas_risco for delete to authenticated
  using (public.sou_admin());

create policy admin_apaga_aviso on public.avisos for delete to authenticated
  using (public.sou_admin());
create policy admin_le_mensagens on public.mensagens for select to authenticated
  using (public.sou_admin());
create policy admin_apaga_mensagem on public.mensagens for delete to authenticated
  using (public.sou_admin());
