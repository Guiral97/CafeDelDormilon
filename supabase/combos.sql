-- Combos del catálogo público (catalogo/index.html). Se crean y editan en la app: Accesorios → Combos.
-- Córrelo en Supabase → SQL Editor. Se puede volver a correr sin dañar nada.
--
-- items: lista de productos del catálogo (catalogo/productos.js) con su cantidad, p. ej.
--   [{"n": "Prensa Francesa Madera 600 ml", "cant": 1}, {"n": "Cuchara Medidora con Clip", "cant": 1}]
-- La bolsa de café no va en items: el cliente elige el tamaño en el catálogo.

create table if not exists public.combos (
  id                uuid primary key default gen_random_uuid(),
  nombre            text not null default '',      -- opcional: sin nombre se muestra con la etiqueta
  etiqueta          text not null default '',      -- "Para regalar", "Para empezar"…
  texto             text not null default '',      -- descripción corta
  molienda          text not null default 'Media'
                    check (molienda in ('Grano','Fina','Media','Gruesa')),
  items             jsonb not null default '[]',
  activo            boolean not null default true, -- false = no se muestra en el catálogo
  orden             integer not null default 0,
  creado            timestamptz not null default now(),
  ultimo_cambio_por text
);

alter table public.combos enable row level security;

-- El catálogo es público: cualquiera puede ver los combos activos, nada más.
drop policy if exists "catálogo lee combos activos" on public.combos;
create policy "catálogo lee combos activos" on public.combos
  for select to anon using (activo);

-- El equipo (con sesión iniciada en la app) los crea, edita y borra.
drop policy if exists "equipo lee y escribe combos" on public.combos;
create policy "equipo lee y escribe combos" on public.combos
  for all to authenticated using (true) with check (true);

-- Los tres combos que ya estaban en el catálogo (solo si la tabla está vacía).
insert into public.combos (etiqueta, texto, molienda, items, orden)
select * from (values
  ('Para empezar', 'La moka de siempre y dos pocillos para compartir el primer tinto del día.', 'Fina',
   '[{"n":"Cafetera Moka Clásica 6 tazas","cant":1},{"n":"Pocillo Doble Pared 280 ml","cant":2}]'::jsonb, 1),
  ('Para el detallista', 'Muele justo antes, pesa el agua y vierte despacio. Así se sienten la panela y los frutos rojos.', 'Grano',
   '[{"n":"Set Pour-Over Cerámica (V60 + jarra)","cant":1},{"n":"Filtros de Papel V60 x200","cant":1},{"n":"Molino Manual Cerámico","cant":1}]'::jsonb, 2),
  ('Para regalar', 'Prensa francesa, taza de gato dormilón y cuchara medidora. Fácil de preparar, rico de recibir.', 'Gruesa',
   '[{"n":"Prensa Francesa Madera 600 ml","cant":1},{"n":"Taza Gato Dormilón Negra","cant":1},{"n":"Cuchara Medidora con Clip","cant":1}]'::jsonb, 3)
) as v(etiqueta, texto, molienda, items, orden)
where not exists (select 1 from public.combos);

-- Para que un combo nuevo o editado aparezca en vivo en la app de todo el equipo.
do $$ begin
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and tablename = 'combos') then
    alter publication supabase_realtime add table public.combos;
  end if;
end $$;
