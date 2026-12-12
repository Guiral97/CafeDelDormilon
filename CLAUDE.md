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

## Estado (12 de diciembre de 2026)

Ya hecho, sin commit todavía en `main`:
- `tostar/`, `almacen/`, `comun/`, `supabase/almacen.sql`, `tostar/LEEME.md`.
- En `index.html`: la pestaña «Almacén» en la barra de abajo, los botones «Tostar en vivo» y «Lotes» en Café → Tuestes, y textos que ya no dicen solo «de Artisan».
- Todo se probó con el simulador y el Supabase falso: un tueste completo, guardar la tanda, trilla, empaque y rastreo, sin errores de consola.

Pendiente:
1. Crear la rama `tostar-almacen`, hacer commit, subir a GitHub y publicar.
2. Correr `supabase/almacen.sql` en Supabase → SQL Editor.
3. **Probar con el TMP1101 real**. Hay que confirmar:
   - qué canal es BT y cuál es ET;
   - que `setThermocoupleType` y `setDataInterval` funcionan;
   - que Artisan (en modo Remote, `localhost:5661`) y la app pueden leer al mismo tiempo por el Network Server;
   - si conviene más WebUSB.
4. Volver a registrar en Almacén los datos de prueba de la bitácora vieja: P-2612-01, MEDINA, San Luis, 20 kg, 14 % de humedad. La trilla V-2612-01 dio 16 kg de excelso con 12,1 % de humedad.
5. Ideas siguientes:
   - QR en la etiqueta que abra una ficha pública del lote;
   - catación con varias fechas por tanda;
   - costo real por bolsa;
   - etapa de fermentación (biorreactor);
   - unificar la numeración de tandas con la de Artisan (hoy la app usa el último `lote` + 1).
