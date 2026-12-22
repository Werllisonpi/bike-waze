alter table public.avisos drop constraint avisos_status_check;
alter table public.avisos add constraint avisos_status_check check (status in ('ativo','resolvido','falso'));
alter table public.confirmacoes drop constraint confirmacoes_tipo_check;
alter table public.confirmacoes add constraint confirmacoes_tipo_check check (tipo in ('confirmado','resolvido','falso'));
create or replace function public.aplicar_voto() returns trigger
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
