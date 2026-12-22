\set ON_ERROR_STOP on
\set QUIET on

create function public.esperar(ok boolean, nome text) returns void language plpgsql as $$
begin
  if ok is not true then raise exception 'FALHOU: %', nome; end if;
  raise notice 'ok - %', nome;
end $$;

create function public.deve_falhar(comando text, nome text) returns void language plpgsql as $$
begin
  begin
    execute comando;
  exception when others then
    raise notice 'ok - %', nome;
    return;
  end;
  raise exception 'FALHOU (deveria ser bloqueado): %', nome;
end $$;

insert into auth.users values
  ('00000000-0000-0000-0000-00000000000a', '{"nome":"Ana"}'),
  ('00000000-0000-0000-0000-00000000000b', '{"nome":"Bruno"}'),
  ('00000000-0000-0000-0000-00000000000c', '{}');
select esperar((select count(*) from usuarios) = 3, 'perfil criado no cadastro');

set role authenticated;

-- Ana
set app.uid = '00000000-0000-0000-0000-00000000000a';
insert into avisos (id, usuario_id, categoria, latitude, longitude, comentario, criado_em) values
  ('10000000-0000-0000-0000-000000000001', auth.uid(), 'buraco', -23.56, -46.65, 'fundo', now()),
  ('10000000-0000-0000-0000-000000000002', auth.uid(), 'outro', -23.56, -46.65, null, now() + interval '1 day');
select esperar((select criado_em <= now() from avisos where id = '10000000-0000-0000-0000-000000000002'), 'data futura é corrigida');
insert into localizacoes (usuario_id, latitude, longitude, compartilhando) values (auth.uid(), -23.56, -46.65, true);
select deve_falhar($q$insert into confirmacoes values ('10000000-0000-0000-0000-000000000001', auth.uid(), 'confirmado')$q$, 'autor não confirma o próprio aviso');

-- Bruno
set app.uid = '00000000-0000-0000-0000-00000000000b';
select esperar((select count(*) from avisos) = 2, 'B vê os avisos de A');
select esperar((select count(*) from localizacoes) = 1, 'B vê a posição compartilhada de A');
select deve_falhar($q$insert into avisos (id, usuario_id, categoria, latitude, longitude) values (gen_random_uuid(), '00000000-0000-0000-0000-00000000000a', 'outro', 0, 0)$q$, 'B não publica em nome de A');
select deve_falhar($q$update avisos set status = 'resolvido'$q$, 'status não pode ser alterado direto');
delete from avisos;
select esperar((select count(*) from avisos) = 2, 'B não apaga avisos de A');
update localizacoes set latitude = 0 where usuario_id = '00000000-0000-0000-0000-00000000000a';
select esperar((select latitude from localizacoes) = -23.56, 'B não altera a posição de A');
update usuarios set nome = 'invadido' where id = '00000000-0000-0000-0000-00000000000a';
select esperar(not exists (select 1 from usuarios where nome = 'invadido'), 'B não altera o perfil de A');
insert into confirmacoes values ('10000000-0000-0000-0000-000000000001', auth.uid(), 'confirmado')
  on conflict (aviso_id, usuario_id) do update set tipo = excluded.tipo;
insert into confirmacoes values ('10000000-0000-0000-0000-000000000001', auth.uid(), 'resolvido')
  on conflict (aviso_id, usuario_id) do update set tipo = excluded.tipo;
select esperar((select status from avisos where id = '10000000-0000-0000-0000-000000000001') = 'ativo', 'um voto de outra pessoa não encerra o aviso');
insert into avisos (id, usuario_id, categoria, latitude, longitude) values
  ('10000000-0000-0000-0000-000000000003', auth.uid(), 'alagamento', -23.57, -46.64);

-- Carla
set app.uid = '00000000-0000-0000-0000-00000000000c';
insert into confirmacoes values ('10000000-0000-0000-0000-000000000001', auth.uid(), 'resolvido');
select esperar((select status from avisos where id = '10000000-0000-0000-0000-000000000001') = 'resolvido', 'dois votos encerram o aviso');
select deve_falhar($q$insert into confirmacoes values ('10000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000000a', 'confirmado')$q$, 'C não vota em nome de A');

-- Ana de novo
set app.uid = '00000000-0000-0000-0000-00000000000a';
select esperar(exists (select 1 from avisos where id = '10000000-0000-0000-0000-000000000003'), 'A vê o aviso de B');
insert into confirmacoes values ('10000000-0000-0000-0000-000000000002', auth.uid(), 'resolvido');
select esperar((select status from avisos where id = '10000000-0000-0000-0000-000000000002') = 'resolvido', 'autor encerra o próprio aviso');
update localizacoes set compartilhando = false where usuario_id = auth.uid();
select esperar((select latitude is null from localizacoes), 'desligar apaga a posição');

set app.uid = '00000000-0000-0000-0000-00000000000b';
select esperar((select count(*) from localizacoes) = 0, 'B deixa de ver A');

-- alerta falso
reset role;
insert into auth.users values
  ('00000000-0000-0000-0000-00000000000d', '{}'),
  ('00000000-0000-0000-0000-00000000000e', '{}');
set role authenticated;
set app.uid = '00000000-0000-0000-0000-00000000000a';
insert into avisos (id, usuario_id, categoria, latitude, longitude) values
  ('10000000-0000-0000-0000-000000000009', auth.uid(), 'acidente', 0, 0);
select deve_falhar($q$insert into confirmacoes values ('10000000-0000-0000-0000-000000000009', auth.uid(), 'falso')$q$, 'autor não vota falso no próprio alerta');
set app.uid = '00000000-0000-0000-0000-00000000000b';
insert into confirmacoes values ('10000000-0000-0000-0000-000000000009', auth.uid(), 'falso');
set app.uid = '00000000-0000-0000-0000-00000000000c';
insert into confirmacoes values ('10000000-0000-0000-0000-000000000009', auth.uid(), 'falso');
select esperar((select status from avisos where id = '10000000-0000-0000-0000-000000000009') = 'ativo', 'dois votos de falso ainda não removem');
set app.uid = '00000000-0000-0000-0000-00000000000d';
insert into confirmacoes values ('10000000-0000-0000-0000-000000000009', auth.uid(), 'falso');
select esperar((select status from avisos where id = '10000000-0000-0000-0000-000000000009') = 'falso', 'três votos de falso removem');
set app.uid = '00000000-0000-0000-0000-00000000000e';
select deve_falhar($q$insert into confirmacoes values ('10000000-0000-0000-0000-000000000009', auth.uid(), 'confirmado')$q$, 'alerta removido não recebe votos');

-- chat de bairro
reset role;
set role authenticated;
set app.uid = '00000000-0000-0000-0000-00000000000a';
insert into mensagens (bairro_id, texto) values (1, 'oi');
select deve_falhar($q$insert into mensagens (bairro_id, texto) values (1, 'de novo')$q$, 'limite de envio');
select deve_falhar($q$insert into mensagens (bairro_id, usuario_id, texto) values (1, '00000000-0000-0000-0000-00000000000b', 'x')$q$, 'não escreve em nome de outro');
set app.uid = '00000000-0000-0000-0000-00000000000b';
select esperar((select count(*) from mensagens) = 1, 'B lê a mensagem de A');
delete from mensagens;
select esperar((select count(*) from mensagens) = 1, 'B não apaga mensagem de A');
select deve_falhar('update mensagens set oculta = true', 'não esconde direto');
insert into denuncias (mensagem_id) select id from mensagens;
set app.uid = '00000000-0000-0000-0000-00000000000c';
insert into denuncias (mensagem_id) select id from mensagens;
select esperar((select count(*) from mensagens) = 1, 'duas denúncias não escondem');
set app.uid = '00000000-0000-0000-0000-00000000000d';
insert into denuncias (mensagem_id) select id from mensagens;
select esperar((select count(*) from mensagens) = 0, 'três denúncias escondem');

-- posição antiga fica invisível
reset role;
update localizacoes set compartilhando = true, latitude = 1, longitude = 1;
alter table localizacoes disable trigger antes_da_localizacao;
update localizacoes set atualizado_em = now() - interval '3 minutes';
set role authenticated;
select esperar((select count(*) from localizacoes) = 0, 'posição com mais de 2 min não aparece');

reset role;
set role anon;
select deve_falhar('select * from avisos', 'sem login não lê avisos');
select deve_falhar('select * from localizacoes', 'sem login não lê posições');
