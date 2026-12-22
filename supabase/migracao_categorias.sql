alter table public.avisos drop constraint avisos_categoria_check;
alter table public.avisos add constraint avisos_categoria_check check (categoria in
  ('buraco','ladeira','risco','alagamento','obstaculo','interditada','outro',
   'acidente','obra','pavimento','assalto','transito'));
