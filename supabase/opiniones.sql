-- Opiniones de los clientes desde la página del lote (lote/).
-- Córrelo en Supabase → SQL Editor DESPUÉS de almacen.sql. Se puede volver a correr sin dañar nada.
--
-- Sin sesión solo se puede llamar opinar(): no se puede leer ninguna opinión.
-- El equipo (con sesión) las lee y las borra en Almacén → Opiniones.

create table if not exists public.opiniones (
  id          uuid primary key default gen_random_uuid(),
  codigo      text not null,                                        -- E-… de la bolsa
  estrellas   integer not null check (estrellas between 1 and 5),
  metodo      text not null default '',                             -- cómo lo preparó
  comentario  text not null default '',
  creado      timestamptz not null default now()
);
create index if not exists opiniones_codigo on public.opiniones (codigo, creado desc);

alter table public.opiniones enable row level security;
drop policy if exists "equipo lee opiniones" on public.opiniones;
create policy "equipo lee opiniones" on public.opiniones for select to authenticated using (true);
drop policy if exists "equipo borra opiniones" on public.opiniones;
create policy "equipo borra opiniones" on public.opiniones for delete to authenticated using (true);

create or replace function public.opinar(p_codigo text, p_estrellas integer, p_metodo text default '', p_comentario text default '')
returns boolean
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare c text := upper(btrim(p_codigo));
begin
  if p_estrellas is null or p_estrellas not between 1 and 5 then return false; end if;
  if not exists (select 1 from public.empaques where codigo = c) then return false; end if;
  -- freno contra abusos: máximo 20 opiniones por bolsa al día
  if (select count(*) from public.opiniones where codigo = c and creado > now() - interval '1 day') >= 20 then return false; end if;
  insert into public.opiniones (codigo, estrellas, metodo, comentario)
  values (c, p_estrellas, left(coalesce(p_metodo,''), 40), left(btrim(coalesce(p_comentario,'')), 500));
  return true;
end $$;

revoke all on function public.opinar(text, integer, text, text) from public;
grant execute on function public.opinar(text, integer, text, text) to anon, authenticated;

do $$ begin
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and tablename = 'opiniones') then
    alter publication supabase_realtime add table public.opiniones;
  end if;
end $$;

notify pgrst, 'reload schema';
