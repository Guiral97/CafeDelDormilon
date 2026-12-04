-- Pedidos de accesorios, métodos de preparación e insumos (bajo pedido a proveedores).
-- Córrelo en Supabase → SQL Editor. Se puede volver a correr sin dañar nada.
-- Cada elemento de "items" guarda: prod, cat, prov, cant, costo, margen, precio.

-- (Si la tabla ya existía, descuentos.sql le agrega la columna de descuento.)
create table if not exists public.accesorios (
  id                uuid primary key,
  cliente           text not null default '',
  tel               text not null default '',
  fecha             date,
  notas             text not null default '',
  pagado            boolean not null default false,
  estado            text not null default 'por_pedir'
                    check (estado in ('por_pedir','pedido','recibido','entregado','anulado')),
  items             jsonb not null default '[]'::jsonb,
  abonos            jsonb not null default '[]'::jsonb,   -- pagos parciales [{fecha, valor}]
  descuento         jsonb,                                -- {"tipo":"pct"|"valor","valor":n} o null
  creado            timestamptz not null default now(),
  ultimo_cambio_por text
);

-- Solo quien inicia sesión en la app puede leer y escribir.
alter table public.accesorios enable row level security;

drop policy if exists "equipo lee y escribe accesorios" on public.accesorios;
create policy "equipo lee y escribe accesorios" on public.accesorios
  for all to authenticated using (true) with check (true);

-- Para que los cambios aparezcan en vivo en todos los celulares.
do $$ begin
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and tablename = 'accesorios') then
    alter publication supabase_realtime add table public.accesorios;
  end if;
end $$;
