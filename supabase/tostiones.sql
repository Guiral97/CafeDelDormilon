-- Tandas de tueste que llegan de Artisan (archivos .alog) y se completan en la app.
-- Córrelo una sola vez en Supabase → SQL Editor.
--
-- El sincronizador (herramientas/artisan-sync.ps1) inserta cada tanda nueva con lo que trae Artisan.
-- Lo que se anota en la app (peso tostado, café verde, pedidos que cubre, notas, estado) nunca lo
-- pisa el sincronizador: solo inserta tandas que todavía no existen.

create table if not exists public.tostiones (
  id                uuid primary key,              -- roastUUID de Artisan
  archivo           text not null default '',      -- nombre del .alog
  tostado_en        timestamptz,                   -- inicio del tueste según Artisan
  fecha             date,
  lote              integer,                       -- número de tanda de Artisan (#29)
  titulo            text not null default '',      -- título del tueste en Artisan (p. ej. el café)
  verde_g           numeric not null default 0,    -- café verde que entró
  tostado_g         numeric,                       -- café tostado que salió (null = falta pesar)
  duracion_s        numeric,                       -- del cargue a la descarga (DROP)
  origen            text not null default '',      -- café verde usado (finca, lote…)
  notas             text not null default '',
  pedidos           uuid[] not null default '{}',  -- pedidos de café que cubre esta tanda
  estado            text not null default 'nueva'
                    check (estado in ('nueva','completa','descartada')),
  creado            timestamptz not null default now(),
  ultimo_cambio_por text
);

create index if not exists tostiones_tostado_en on public.tostiones (tostado_en desc);

-- Solo quien inicia sesión (la app o el usuario del sincronizador) puede leer y escribir.
alter table public.tostiones enable row level security;

drop policy if exists "equipo lee y escribe tostiones" on public.tostiones;
create policy "equipo lee y escribe tostiones" on public.tostiones
  for all to authenticated using (true) with check (true);

-- Para que una tanda nueva aparezca en vivo en todos los celulares.
alter publication supabase_realtime add table public.tostiones;
