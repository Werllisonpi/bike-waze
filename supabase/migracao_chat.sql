create table public.mensagens (
  id uuid primary key default gen_random_uuid(),
  bairro_id bigint not null,
  usuario_id uuid not null default auth.uid(),
  texto text not null check (char_length(trim(texto)) between 1 and 300),
  criado_em timestamptz not null default now(),
  oculta boolean not null default false,
  constraint mensagens_usuario_id_fkey foreign key (usuario_id)
    references public.usuarios (id) on delete cascade
);
create index mensagens_bairro_idx on public.mensagens (bairro_id, criado_em desc);
create index mensagens_usuario_idx on public.mensagens (usuario_id, criado_em desc);

create table public.denuncias (
  mensagem_id uuid not null references public.mensagens (id) on delete cascade,
  usuario_id uuid not null default auth.uid() references public.usuarios (id) on delete cascade,
  primary key (mensagem_id, usuario_id)
);

-- no máximo uma mensagem a cada 2 segundos por pessoa
create function public.limitar_mensagens() returns trigger
language plpgsql set search_path = '' as $$
begin
  new.criado_em := now();
  if exists (select 1 from public.mensagens m where m.usuario_id = new.usuario_id
             and m.criado_em > now() - interval '2 seconds') then
    raise exception 'aguarde um instante';
  end if;
  return new;
end $$;
create trigger antes_da_mensagem before insert on public.mensagens
  for each row execute function public.limitar_mensagens();

-- três denúncias escondem a mensagem
create function public.aplicar_denuncia() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform 1 from public.mensagens m where m.id = new.mensagem_id for update;
  update public.mensagens set oculta = true where id = new.mensagem_id
    and (select count(*) from public.denuncias d where d.mensagem_id = new.mensagem_id) >= 3;
  return new;
end $$;
create trigger depois_da_denuncia after insert on public.denuncias
  for each row execute function public.aplicar_denuncia();
revoke execute on function public.aplicar_denuncia() from public, anon, authenticated;

revoke all on public.mensagens, public.denuncias from anon, authenticated;
grant select, delete on public.mensagens to authenticated;
grant insert (bairro_id, usuario_id, texto) on public.mensagens to authenticated;
grant select, insert on public.denuncias to authenticated;

alter table public.mensagens enable row level security;
alter table public.denuncias enable row level security;
create policy ler_mensagens on public.mensagens for select to authenticated
  using (not oculta or usuario_id = auth.uid());
create policy enviar_mensagem on public.mensagens for insert to authenticated
  with check (usuario_id = auth.uid());
create policy apagar_mensagem on public.mensagens for delete to authenticated
  using (usuario_id = auth.uid());
create policy ler_minhas_denuncias on public.denuncias for select to authenticated
  using (usuario_id = auth.uid());
create policy denunciar on public.denuncias for insert to authenticated
  with check (usuario_id = auth.uid() and exists (
    select 1 from public.mensagens m where m.id = mensagem_id and m.usuario_id <> auth.uid()));

alter publication supabase_realtime add table public.mensagens;
