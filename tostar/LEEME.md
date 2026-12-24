# Tostar y Almacén

Dos páginas nuevas de la app, con la misma cuenta y la misma base de datos (Supabase):

- **tostar/**: pantalla para tostar en vivo. Lee las termocuplas del TMP1101 y muestra las curvas del grano (BT) y del aire (ET), la subida por minuto, las fases y un perfil de referencia. Además registra el fuego, el aire y las notas. Al terminar guarda la tanda en `tostiones`, igual que las de Artisan.
- **almacen/**: lotes de pergamino → trilla (café verde) → tuestes → empaque, con existencias, alertas y rastreo de cualquier bolsa hasta la finca y hasta los pedidos.

## 1. Preparar la base de datos (una vez)

En Supabase → SQL Editor, corre `supabase/almacen.sql`. Se puede correr otra vez sin dañar nada.
Crea las tablas `lotes_pergamino`, `trillas` y `empaques`, y le agrega a `tostiones` las columnas
`lote_verde`, `fuente`, `nivel`, `puntaje`, `controles` y `perfil_ref`.

## 2. Conectar las termocuplas (en el PC de la tostadora)

Abre `tostar/` en **Chrome o Edge** y toca **Sensores**. Hay dos formas:

**Phidget Network Server (recomendada mientras sigas usando Artisan)**
1. Abre el *Phidget Control Panel* (viene con los drivers Phidget22).
2. Pestaña **Network Server**: actívalo y deja encendido el **Web Server**. En Windows queda en el puerto **8989**.
3. En Sensores elige «Phidget Network Server», equipo `localhost` y puerto `8989`.
4. Para que Artisan siga leyendo al mismo tiempo, configúralo para leer por red: Config → Device → Phidgets → marca «Remote», con host `localhost` y puerto `5661`.
   Prueba primero que los dos lean a la vez. Si no, cierra Artisan mientras tuestas con la app.

**USB directo**
Chrome le pide permiso al VINT Hub y lo lee sin instalar nada más. Solo funciona si ningún otro programa
(Artisan, el Network Server) está usando el hub en ese momento.

Después indica el **puerto del hub** donde está el TMP1101 y qué **canal** es el grano y cuál es el aire.
El diálogo muestra en vivo lo que marca cada canal: si están al revés, cámbialos.
El modo **Simulador** sirve para probar todo sin prender la tostadora (puede ir a 4× o 10×).

## 3. Cómo se tuesta

1. Antes de cargar elige el lote de café verde, los gramos, un nombre y, si quieres, un perfil de referencia (una tanda anterior que se dibuja de fondo).
2. **Barra espaciadora** = siguiente evento: Carga → Secado → 1er crack → Descarga.
   Teclas: `C` carga, `S` secado, `1` primer crack, `F` fin del 1er crack, `2` segundo crack, `D` descarga. `↑`/`↓` sube o baja el fuego.
   El retorno (turning point) se detecta solo.
3. Marca el fuego y el aire cada vez que los cambies. Quedan dibujados abajo en la curva.
4. Al descargar se abre «Guardar tanda»: anota el peso tostado (o déjalo para después) y el nivel.
   La tanda aparece en la app (Café → Tuestes) para asignarle pedidos, y descuenta del lote verde en el Almacén.

Si se recarga o se cierra la página a mitad de un tueste, al volver a abrirla ofrece recuperar la curva.

## Artisan y el sincronizador

Siguen funcionando igual. Las tandas que suben de Artisan aparecen en Almacén → Tuestes con la etiqueta
«Artisan». Ahí se les asigna el lote verde. Ojo: si tuestas con Artisan y con la app el mismo día, los números de tanda
de los dos pueden repetirse, porque Artisan lleva su propio contador.

## Si no conecta por USB (versión publicada o local)

- Chrome da permiso **por dirección**: el de `file:///…` o `localhost` no sirve en `guiral97.github.io`. La primera vez en cada una, toca **Sensores → Conectar** y elige el VINT Hub en la lista.
- El hub solo lo puede abrir **un programa a la vez**: cierra las otras pestañas de Tostar (también la local), Artisan y el Phidget Control Panel.
- Tostar revisa qué ve del hub y avisa con claridad: sin hub, hub sin sensor, o sensor en otro puerto (en ese caso ajusta el puerto solo).

## Ver el tueste en el teléfono (modo espejo)

1. En el PC, con Tostar leyendo los sensores, toca **Ver en el teléfono** y copia el enlace (`…/tostar/?ver=1`).
2. Ábrelo en el teléfono, entra con la misma cuenta y deja el PC con su pestaña abierta.
3. El teléfono muestra, solo para mirar, las lecturas, la curva, las proyecciones, el área bajo la curva y las alarmas (suena y vibra). No cambia el tueste ni guarda nada.

Va por Supabase Realtime (broadcast), sin guardar datos. El PC solo emite mientras haya un teléfono mirando. Si se abre a mitad de un tueste, reconstruye la curva completa.

El visor del teléfono se adapta a la pantalla: en **vertical** muestra las lecturas arriba y el gráfico ocupa el resto, sin bajar; en **horizontal** el gráfico va a la izquierda y las lecturas a la derecha. Muestra también el fuego y el aire que marca el PC y mantiene la pantalla encendida mientras lo miras.
