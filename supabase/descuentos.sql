-- Descuento por pedido, en los pedidos de café y de accesorios.
-- Córrelo en Supabase → SQL Editor. Se puede volver a correr sin dañar nada.
--
-- {"tipo":"pct","valor":10}   → 10 % del valor de los productos
-- {"tipo":"valor","valor":5000} → $5.000 menos
-- null = sin descuento. El total, lo que te deben y las ventas se calculan ya con el descuento.

alter table if exists public.pedidos    add column if not exists descuento jsonb;
alter table if exists public.accesorios add column if not exists descuento jsonb;
