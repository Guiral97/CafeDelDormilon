-- Consulta pública del lote: la que abre el QR de la bolsa (lote/).
-- Córrelo en Supabase → SQL Editor DESPUÉS de almacen.sql. Se puede volver a correr sin dañar nada.
--
-- Las tablas siguen cerradas (solo el equipo con sesión). Quien no ha entrado solo puede llamar esta
-- función con un código E-… y recibe lo que se muestra en la página: origen, tueste y empaque.
-- Nunca salen clientes, pedidos, precios, kilos ni notas.

create or replace function public.lote_publico(p_codigo text)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with e as (
    select * from public.empaques where codigo = upper(btrim(p_codigo))
  ),
  t as (
    select t.fecha, t.nivel, t.lote_verde
    from e
    cross join lateral jsonb_array_elements(e.tandas) o
    join public.tostiones t on t.id::text = o->>'id'
  ),
  p as (
    select p.proveedor, p.municipio, p.altitud, p.variedad, p.proceso
    from public.lotes_pergamino p
    where p.codigo in (
      select x->>'codigo'
      from public.trillas v
      cross join lateral jsonb_array_elements(v.origen) x
      where v.codigo in (select lote_verde from t)
    )
  )
  select jsonb_build_object(
    'codigo',       e.codigo,
    'presentacion', e.presentacion,
    'molienda',     e.molienda,
    'empacado',     e.fecha,
    'vence',        e.vence,
    'tostado',      (select min(fecha) from t),   -- si mezcla tandas, manda la más antigua
    'niveles',      coalesce((select jsonb_agg(distinct nivel) from t where nivel <> ''), '[]'::jsonb),
    'origenes',     coalesce((select jsonb_agg(distinct jsonb_build_object(
                      'finca', proveedor, 'municipio', municipio, 'altitud', altitud,
                      'variedad', variedad, 'proceso', proceso)) from p), '[]'::jsonb)
  )
  from e
$$;

revoke all on function public.lote_publico(text) from public;
grant execute on function public.lote_publico(text) to anon, authenticated;

-- que la API de Supabase vea la función de inmediato
notify pgrst, 'reload schema';
