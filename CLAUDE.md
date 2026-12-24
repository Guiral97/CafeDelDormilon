# CafÃ© del DormilÃ³n Â· guÃ­a del proyecto

App web de CafÃ© del DormilÃ³n, una marca de cafÃ© que se compra en pergamino y se trilla, tuesta y empaca aquÃ­ mismo.
Son pÃ¡ginas HTML estÃ¡ticas publicadas desde este repositorio, **sin build ni npm**. Usan Supabase como base de datos y para iniciar sesiÃ³n.
Todo se escribe en **espaÃ±ol de Colombia**: textos de la interfaz, comentarios y mensajes de commit.

## PÃ¡ginas

| Ruta | QuÃ© es |
|---|---|
| `index.html` | App principal (PWA): pedidos de cafÃ©, accesorios, cobros, mÃ©tricas y la pestaÃ±a CafÃ© â†’ Tuestes. Es un solo archivo grande con CSS y JS adentro. |
| `tostar/index.html` | **Tostar en vivo**: nuestro propio "Artisan". Lee las termocuplas por Phidget22 (TMP1101 en un VINT Hub) y dibuja BT, ET, RoR, eventos, fuego y aire, con perfil de referencia. Guarda en `tostiones`. |
| `almacen/index.html` | **AlmacÃ©n y trazabilidad**: pergamino (P-) â†’ trilla/verde (V-) â†’ tuestes â†’ empaque (E-), con existencias, alertas, rastreo y ficha para el cliente. |
| `catalogo/` | CatÃ¡logo pÃºblico de mÃ©todos y accesorios. |
| `lote/` | **Consulta pÃºblica del lote** (la abre el QR de la bolsa, `?c=E-â€¦`): frescura segÃºn los dÃ­as de tueste, receta por mÃ©todo y origen. Sin sesiÃ³n: solo usa la funciÃ³n `lote_publico` de `supabase/publico.sql`. No devuelvas ahÃ­ clientes, precios ni notas. Recibe opiniones anÃ³nimas con `opinar` (`supabase/opiniones.sql`), que se leen en AlmacÃ©n â†’ Opiniones. |
| `comun/comun.js`, `comun/comun.css` | Lo que comparten `tostar/` y `almacen/`: cliente de Supabase, inicio de sesiÃ³n y utilidades (`esc`, `num`, `nextCode`, `uuid`â€¦). `index.html` **no** los usa: tiene su propia copia. |
| `herramientas/artisan-sync.ps1` | Sincronizador de Windows: sube cada `.alog` de Artisan a `tostiones`, con la curva, la humedad y la densidad. |
| `supabase/*.sql` | Esquema. Cada archivo se puede volver a correr sin daÃ±ar nada (`create â€¦ if not exists`, `add column if not exists`). |

## Base de datos (Supabase)

- `pedidos`, `accesorios`, `combos`: lo de la app principal.
- `tostiones`: una fila por tanda, venga de Artisan (`fuente='artisan'`) o de Tostar (`fuente='app'`).
  - `curva` es jsonb: `{u:"C", t:[sâ€¦], bt:[â€¦], et:[â€¦], ev:{tp,dry,fcs,fce,scs,drop}}`, con tiempos en segundos desde la carga.
  - `controles` es jsonb: `[{t, k:"gas"|"aire"|"nota", v}]`.
  - `lote_verde` es el cÃ³digo V-â€¦ del cafÃ© verde que entrÃ³.
  - `pedidos` es `uuid[]`: los pedidos que cubre la tanda.
- `lotes_pergamino`, `trillas`, `empaques`: los crea `supabase/almacen.sql`. Los lotes se encadenan por **cÃ³digo**:
  `trillas.origen = [{codigo:"P-â€¦", kg}]` y `empaques.tandas = [{id:<uuid de tostiones>, g}]`.
  Las existencias **no se guardan**: se calculan en el navegador como lo que entrÃ³ menos lo que usÃ³ la etapa siguiente.
- **Flujo de un pedido**: por tostar → tostado (al asignarle una tanda en Tuestes) → «Empacar» desde el pedido en `index.html` (crea el E- desde una tanda o usa bolsas libres) → entregado. El vínculo es `empaques.pedidos = [{id, n}]`; las bolsas sin pedido se registran en Almacén. Si esa columna no existe, «Empacar» solo cambia el estado.
- La seguridad (RLS) permite leer y escribir solo a usuarios con sesiÃ³n iniciada. El tiempo real va por `supabase_realtime`.
- La clave de `comun.js` y de `index.html` es la publicable. Nunca pongas aquÃ­ una clave de servicio.

## Convenciones

- El cÃ³digo va sin frameworks: JS sencillo en un bloque `{ â€¦ }` al final del body, HTML armado con plantillas y siempre pasado por `esc()` cuando trae datos.
- Fechas en hora local con `ymd()`, nunca con `toISOString()` para el dÃ­a.
- Los colores y letras de la marca (Young Serif y Figtree) estÃ¡n en las variables de `comun/comun.css`. Respeta el modo oscuro.
- Al escribir en `tostiones` desde la app, **nunca pises** lo que trae Artisan. El sincronizador solo inserta tandas nuevas y llena campos vacÃ­os.
- Si una columna nueva todavÃ­a no existe en Supabase, la app debe seguir funcionando: hay que reintentar sin esa columna, como ya hacen `loadTost()` y el guardado de Tostar.

## CÃ³mo probar

- **Sin tostadora**: en Tostar â†’ Sensores â†’ Â«SimuladorÂ» (1Ã—, 4Ã— o 10Ã—). El simulador responde al fuego y al aire.
- **Sin Supabase**: `herramientas/prueba/mock-supabase.js` es un Supabase falso en memoria. Sirve las pÃ¡ginas con un servidor local (`npx serve .` o `python -m http.server`) y reemplaza el script de supabase-js por ese archivo, por ejemplo con una ruta de Playwright. Guarda los datos en `localStorage.mockdb`.
- **Con la Phidget real**: Chrome o Edge. Hay dos formas: Phidget Network Server con el Web Server activo en `localhost:8989`, o USB directo (WebUSB). Los detalles estÃ¡n en `tostar/LEEME.md`.

## CÃ³mo se trabaja

Los cambios se hacen **directo en `main`** (sin ramas ni PR), por decisiÃ³n del dueÃ±o. Se publica solo con GitHub Pages. Antes de subir, prueba con el simulador y el Supabase falso.

## Estado (13 de diciembre de 2026)

Ya publicado en `main`:
- **Tostar**: lectura por Phidget (USB directo o Network Server), simulador, graficado desde el precalentamiento, carga automÃ¡tica (caÃ­da del BT â‰¥ 12 Â°C en < 10 s), proyecciÃ³n de secado, 1er crack y descarga (en la grÃ¡fica y en la tarjeta Â«PrÃ³ximo eventoÂ»), Ã¡rea bajo la curva (AUC), alarmas por evento, diseño de cabina (en pantallas anchas todo cabe sin bajar; las alarmas van en un diálogo) y control de fuego y aire con sliders, acoplado junto a los eventos o flotante, guardado automÃ¡tico al descargar con cola sin conexiÃ³n y panel Â«Por completarÂ», peso esperado segÃºn tu merma, referencia sugerida por lote y Â«Repetir la anteriorÂ».
- **AlmacÃ©n**: existencias, pergamino/trilla/tuestes/empaque, rastreo y ficha, **maquila** (`lotes_pergamino.tipo` = `compra` o `maquila` y `.cliente`; la maquila no cuenta en las existencias propias), pestaÃ±a **QuÃ© tostar hoy** (pedidos por tostar â†’ tandas y lotes verdes, faltantes, bolsas y stickers; abre Tostar con el lote y los gramos puestos), pestaÃ±a **Merma** y pestaÃ±a **Maquila** (recibo por cliente con tarifas de trilla y tueste, copiar e imprimir).
- `supabase/almacen.sql` ya corrido en Supabase, incluidas las columnas de maquila.

Pendiente:
1. **Probar con el TMP1101 real** (nada de Tostar se ha validado con la tostadora):
   - quÃ© canal es BT y cuÃ¡l es ET;
   - cerrar el Phidget Control Panel y Artisan antes de conectar por USB (el panel toma el hub);
   - que `setThermocoupleType` y `setDataInterval` funcionan;
   - que Artisan (modo Remote, `localhost:5661`) y la app lean a la vez por el Network Server;
   - ajustar los umbrales de la carga automÃ¡tica y la proyecciÃ³n con tuestes reales.
2. Registrar en AlmacÃ©n el lote Don Pablo Honey y corregir P-2612-01 como maquila de Medina (ver SQL en la conversaciÃ³n).
3. Ideas siguientes: costo real por bolsa, cataciÃ³n por tanda, QR con ficha pÃºblica del lote, unificar la numeraciÃ³n de tandas con la de Artisan (hoy la app usa el Ãºltimo `lote` + 1), etapa de fermentaciÃ³n.


