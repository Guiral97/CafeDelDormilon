-- Abonos (pagos parciales) de los pedidos de café y de accesorios.
-- Córrelo en Supabase → SQL Editor. Se puede volver a correr sin dañar nada.
--
-- Cada abono es {"fecha":"2026-12-04","valor":20000}. "pagado" sigue diciendo si el pedido ya quedó
-- pago del todo: la app lo marca sola cuando los abonos completan el total.
-- Lo que no sabe de abonos (por ejemplo el bot de WhatsApp) sigue funcionando igual: la columna arranca vacía.

alter table public.pedidos    add column if not exists abonos jsonb not null default '[]'::jsonb;
alter table public.accesorios add column if not exists abonos jsonb not null default '[]'::jsonb;
