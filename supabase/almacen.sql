-- Almacén por lotes y trazabilidad: pergamino → trilla (café verde) → tueste → empaque.
-- Córrelo en Supabase → SQL Editor DESPUÉS de tostiones.sql. Se puede volver a correr sin dañar nada.
--
-- Los lotes se encadenan por código:
--   lotes_pergamino.codigo  P-2612-01   (compra de café pergamino seco)
--   trillas.codigo          V-2612-01   (café verde; origen = lotes P que se trillaron)
--   tostiones.lote_verde    V-2612-01   (cada tanda dice de qué lote verde salió)
--   empaques.codigo         E-2612-01   (va impreso en la bolsa; tandas = de qué tuestes salió)
-- Las existencias se calculan en la app (almacen/): lo que entró menos lo que usó la etapa siguiente.

-- ---------- compras de café pergamino ----------
create table if not exists public.lotes_pergamino (
  id                uuid primary key default gen_random_uuid(),
  codigo            text not null unique,
  fecha             date not null default current_date,
  proveedor         text not null default '',      -- finca o productor
  municipio         text not null default '',      -- municipio / vereda
  altitud           integer,                       -- msnm
  variedad          text not null default '',
  proceso           text not null default '',      -- Lavado, Honey, Natural…
  kg                numeric not null default 0,    -- kilos de pergamino comprados
  precio            numeric,                       -- valor total pagado (COP)
  humedad           numeric,                       -- % al recibirlo
  factor            numeric,                       -- factor de rendimiento de la muestra, si lo midieron
  notas             text not null default '',
  creado            timestamptz not null default now(),
  ultimo_cambio_por text
);

-- ---------- trillas: pergamino → café verde (excelso) ----------
create table if not exists public.trillas (
  id                uuid primary key default gen_random_uuid(),
  codigo            text not null unique,
  fecha             date not null default current_date,
  origen            jsonb not null default '[]',   -- [{"codigo":"P-2612-01","kg":20}, …]
  excelso_kg        numeric not null default 0,    -- café verde que salió
  pasilla_kg        numeric,
  humedad           numeric,                       -- % del verde
  densidad          numeric,                       -- g/L del verde
  malla             text not null default '',
  trilladora        text not null default '',
  notas             text not null default '',
  creado            timestamptz not null default now(),
  ultimo_cambio_por text
);

-- ---------- empaque: tostado → bolsas ----------
create table if not exists public.empaques (
  id                uuid primary key default gen_random_uuid(),
  codigo            text not null unique,
  fecha             date not null default current_date,
  tandas            jsonb not null default '[]',   -- [{"id":"<uuid de tostiones>","g":1500}, …]
  presentacion      text not null default '',      -- "Libra (500 g)", "1 kg"… (las mismas de los pedidos)
  molienda          text not null default '',
  unidades          integer not null default 0,
  vence             date,
  notas             text not null default '',
  creado            timestamptz not null default now(),
  ultimo_cambio_por text
);

-- ---------- tostiones: lo que agrega el módulo Tostar ----------
-- lote_verde: código V-… del café verde que entró a la tanda (también se asigna en el Almacén a las tandas de Artisan)
-- fuente: 'artisan' (las sube el sincronizador) o 'app' (tostadas con tostar/)
-- controles: cambios de fuego y aire durante el tueste: [{"t":95,"k":"gas","v":60}, {"t":300,"k":"aire","v":50}, …]
-- perfil_ref: tanda que se usó como referencia de fondo
alter table public.tostiones add column if not exists lote_verde text;
alter table public.tostiones add column if not exists fuente     text not null default 'artisan';
alter table public.tostiones add column if not exists nivel      text;
alter table public.tostiones add column if not exists puntaje    numeric;
alter table public.tostiones add column if not exists controles  jsonb;
alter table public.tostiones add column if not exists perfil_ref uuid;
create index if not exists tostiones_lote_verde on public.tostiones (lote_verde);

-- ---------- permisos: solo el equipo con sesión iniciada ----------
alter table public.lotes_pergamino enable row level security;
alter table public.trillas         enable row level security;
alter table public.empaques        enable row level security;

drop policy if exists "equipo lee y escribe pergamino" on public.lotes_pergamino;
create policy "equipo lee y escribe pergamino" on public.lotes_pergamino
  for all to authenticated using (true) with check (true);
drop policy if exists "equipo lee y escribe trillas" on public.trillas;
create policy "equipo lee y escribe trillas" on public.trillas
  for all to authenticated using (true) with check (true);
drop policy if exists "equipo lee y escribe empaques" on public.empaques;
create policy "equipo lee y escribe empaques" on public.empaques
  for all to authenticated using (true) with check (true);

-- ---------- en vivo en todos los dispositivos ----------
do $$
declare t text;
begin
  foreach t in array array['lotes_pergamino','trillas','empaques'] loop
    if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and tablename = t) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;

-- ---------- maquila: café de un cliente que procesamos (no es compra propia) ----------
-- tipo: 'compra' (café nuestro) o 'maquila' (café de un cliente); cliente: a quién pertenece
alter table public.lotes_pergamino add column if not exists tipo    text not null default 'compra';
alter table public.lotes_pergamino add column if not exists cliente text not null default '';

-- ---------- empaque ligado a pedidos ----------
-- pedidos: a quién van las bolsas [{"id":"<uuid de pedidos>","n":2}]; las que no estén aquí quedan libres
alter table public.empaques add column if not exists pedidos jsonb not null default '[]';
