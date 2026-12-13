# Café del Dormilón · guía del proyecto

App web de Café del Dormilón, una marca de café que se compra en pergamino y se trilla, tuesta y empaca aquí mismo.
Son páginas HTML estáticas publicadas desde este repositorio, **sin build ni npm**. Usan Supabase como base de datos y para iniciar sesión.
Todo se escribe en **español de Colombia**: textos de la interfaz, comentarios y mensajes de commit.

## Páginas

| Ruta | Qué es |
|---|---|
| `index.html` | App principal (PWA): pedidos de café, accesorios, cobros, métricas y la pestaña Café → Tuestes. Es un solo archivo grande con CSS y JS adentro. |
| `tostar/index.html` | **Tostar en vivo**: nuestro propio "Artisan". Lee las termocuplas por Phidget22 (TMP1101 en un VINT Hub) y dibuja BT, ET, RoR, eventos, fuego y aire, con perfil de referencia. Guarda en `tostiones`. |
| `almacen/index.html` | **Almacén y trazabilidad**: pergamino (P-) → trilla/verde (V-) → tuestes → empaque (E-), con existencias, alertas, rastreo y ficha para el cliente. |
| `catalogo/` | Catálogo público de métodos y accesorios. |
| `comun/comun.js`, `comun/comun.css` | Lo que comparten `tostar/` y `almacen/`: cliente de Supabase, inicio de sesión y utilidades (`esc`, `num`, `nextCode`, `uuid`…). `index.html` **no** los usa: tiene su propia copia. |
| `herramientas/artisan-sync.ps1` | Sincronizador de Windows: sube cada `.alog` de Artisan a `tostiones`, con la curva, la humedad y la densidad. |
| `supabase/*.sql` | Esquema. Cada archivo se puede volver a correr sin dañar nada (`create … if not exists`, `add column if not exists`). |

## Base de datos (Supabase)

- `pedidos`, `accesorios`, `combos`: lo de la app principal.
- `tostiones`: una fila por tanda, venga de Artisan (`fuente='artisan'`) o de Tostar (`fuente='app'`).
  - `curva` es jsonb: `{u:"C", t:[s…], bt:[…], et:[…], ev:{tp,dry,fcs,fce,scs,drop}}`, con tiempos en segundos desde la carga.
  - `controles` es jsonb: `[{t, k:"gas"|"aire"|"nota", v}]`.
  - `lote_verde` es el código V-… del café verde que entró.
  - `pedidos` es `uuid[]`: los pedidos que cubre la tanda.
- `lotes_pergamino`, `trillas`, `empaques`: los crea `supabase/almacen.sql`. Los lotes se encadenan por **código**:
  `trillas.origen = [{codigo:"P-…", kg}]` y `empaques.tandas = [{id:<uuid de tostiones>, g}]`.
  Las existencias **no se guardan**: se calculan en el navegador como lo que entró menos lo que usó la etapa siguiente.
- La seguridad (RLS) permite leer y escribir solo a usuarios con sesión iniciada. El tiempo real va por `supabase_realtime`.
- La clave de `comun.js` y de `index.html` es la publicable. Nunca pongas aquí una clave de servicio.

## Convenciones

- El código va sin frameworks: JS sencillo en un bloque `{ … }` al final del body, HTML armado con plantillas y siempre pasado por `esc()` cuando trae datos.
- Fechas en hora local con `ymd()`, nunca con `toISOString()` para el día.
- Los colores y letras de la marca (Young Serif y Figtree) están en las variables de `comun/comun.css`. Respeta el modo oscuro.
- Al escribir en `tostiones` desde la app, **nunca pises** lo que trae Artisan. El sincronizador solo inserta tandas nuevas y llena campos vacíos.
- Si una columna nueva todavía no existe en Supabase, la app debe seguir funcionando: hay que reintentar sin esa columna, como ya hacen `loadTost()` y el guardado de Tostar.

## Cómo probar

- **Sin tostadora**: en Tostar → Sensores → «Simulador» (1×, 4× o 10×). El simulador responde al fuego y al aire.
- **Sin Supabase**: `herramientas/prueba/mock-supabase.js` es un Supabase falso en memoria. Sirve las páginas con un servidor local (`npx serve .` o `python -m http.server`) y reemplaza el script de supabase-js por ese archivo, por ejemplo con una ruta de Playwright. Guarda los datos en `localStorage.mockdb`.
- **Con la Phidget real**: Chrome o Edge. Hay dos formas: Phidget Network Server con el Web Server activo en `localhost:8989`, o USB directo (WebUSB). Los detalles están en `tostar/LEEME.md`.

## Cómo se trabaja

Los cambios se hacen **directo en `main`** (sin ramas ni PR), por decisión del dueño. Se publica solo con GitHub Pages. Antes de subir, prueba con el simulador y el Supabase falso.

## Estado (13 de diciembre de 2026)

Ya publicado en `main`:
- **Tostar**: lectura por Phidget (USB directo o Network Server), simulador, graficado desde el precalentamiento, carga automática (caída del BT ≥ 12 °C en < 10 s), proyección de secado, 1er crack y descarga (en la gráfica y en la tarjeta «Próximo evento»), área bajo la curva (AUC), alarmas por evento, control flotante de fuego y aire con sliders, guardado automático al descargar con cola sin conexión y panel «Por completar», peso esperado según tu merma, referencia sugerida por lote y «Repetir la anterior».
- **Almacén**: existencias, pergamino/trilla/tuestes/empaque, rastreo y ficha, **maquila** (`lotes_pergamino.tipo` = `compra` o `maquila` y `.cliente`; la maquila no cuenta en las existencias propias), pestaña **Qué tostar hoy** (pedidos por tostar → tandas y lotes verdes, faltantes, bolsas y stickers; abre Tostar con el lote y los gramos puestos), pestaña **Merma** y pestaña **Maquila** (recibo por cliente con tarifas de trilla y tueste, copiar e imprimir).
- `supabase/almacen.sql` ya corrido en Supabase, incluidas las columnas de maquila.

Pendiente:
1. **Probar con el TMP1101 real** (nada de Tostar se ha validado con la tostadora):
   - qué canal es BT y cuál es ET;
   - cerrar el Phidget Control Panel y Artisan antes de conectar por USB (el panel toma el hub);
   - que `setThermocoupleType` y `setDataInterval` funcionan;
   - que Artisan (modo Remote, `localhost:5661`) y la app lean a la vez por el Network Server;
   - ajustar los umbrales de la carga automática y la proyección con tuestes reales.
2. Registrar en Almacén el lote Don Pablo Honey y corregir P-2612-01 como maquila de Medina (ver SQL en la conversación).
3. Ideas siguientes: costo real por bolsa, catación por tanda, QR con ficha pública del lote, unificar la numeración de tandas con la de Artisan (hoy la app usa el último `lote` + 1), etapa de fermentación.
