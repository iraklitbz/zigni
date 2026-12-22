# Zigni · Estado del proyecto al 22 de diciembre de 2026

## Para retomar

**Próxima sesión en `feature/fetchdata`.** Empezar por [Grabados generativos bajo petición](#grabados-generativos-bajo-petición). Probar primero tres diseños manuales en tarjetas reales, sin IA ni servidor.

La sesión del 22 de diciembre parte de `main` tras integrar `feature/pages` en `8d38527`.

**Decisión de diseño validada en iPhone.** Mantener la apertura adaptativa. Una cita corta se despliega en su sitio y una larga sube para que se vea el principio. La tarjeta exterior conserva el hojeo horizontal con puntos dorados. Se descartaron el pliegue y el borde dentado.

**Primera prueba pendiente.** Verificar las tres acciones del pie añadidas al final de la sesión. Usar un libro con cinco citas, una de ellas de varios párrafos.

1. Abrir la segunda cita. Comprobar que estrella, copiar y compartir aparecen abajo a la derecha sin mover el texto ni cambiar la altura de la caja.
2. Destacarla, cerrar el libro y comprobar la portada. Volver a entrar, quitar la estrella y confirmar que vuelve la última cita por defecto.
3. Copiar dos veces seguidas, pegar en Notas y comprobar que conserva los párrafos sin añadir el título. Verificar el toque háptico y que la marca de confirmación vuelve al icono de copiar.
4. Compartir la cita larga y cancelar. Comprobar que la caja sigue abierta. Tocar el texto, verificar que desaparecen las acciones al editar y que vuelven al ocultar el teclado.
5. Cerrar la caja tocando fuera. Deslizar una cita y luego varias. Verificar que solo aparece la papelera, que la confirmación indica la cantidad y que cancelar conserva las citas.

Comprobar el + al abrir el listado, arrastrar la hoja a medio cerrar, cancelar y volver a la biblioteca. Debe permanecer fijo. Verificar que se oculta en lectura expandida, edición, selección, arrastre y dorso, y que reaparece al terminar.

### Regresión de la biblioteca

1. Preparar un libro con tres citas de longitudes distintas. Destacar la segunda. Cerrar el editor y comprobar que la segunda aparece primero, seguida de la primera y la tercera al hojear.
2. Deslizar la frase a izquierda y derecha. Probar también un gesto corto que se cancele.
3. Alternar una cita de una línea con otra de diez. Comprobar que solo cambia de cita al deslizar en la franja de texto o puntos. Deslizar el espacio vacío y el título a la izquierda para consultar Open Library. Probar el cambio vertical de libro y el toque para editar.
4. Cambiar de libro, editar el orden y volver a abrir la app. La posición de lectura es temporal. La cita destacada sí se guarda. Tener en cuenta el reencuentro ocasional descrito abajo.
5. Repetir con «Reducir movimiento». Comprobar que se entiende el cambio de página y que un gesto cancelado no produce vibración de confirmación.

## Qué queremos conservar

Una tarjeta por libro. La cita elegida ocupa el primer plano. El editor permite consultar todas las citas juntas. Buscamos la sensación de una página impresa, con una interfaz mínima y gestos precisos inspirados en Things. Usamos SwiftUI y UIKit, sin GSAP.

- Fondo cálido `#120F0D`, tarjeta `#1C1815`, texto crema `#EAE3D8`, dorado apagado y acentos cobre. Esquinas de 28 pt.
- En la tarjeta, EB Garamond Regular a 28 pt para la cita y DM Sans Medium a 12 pt para el título en mayúsculas, con espaciado de 2,4 pt. La cita admite hasta diez líneas y puede reducirse al 85 %. El texto íntegro está en el editor.
- La tarjeta ocupa el 84 % de la altura. Asoman las adyacentes, sin degradados en los bordes y con cambios progresivos de escala y opacidad. La cabecera conserva una línea fina.

## Comportamiento actual

### Apariencia

El pie «Ajustes», con engranaje y texto atenuado, forma parte del carrusel. Forma parte de la última tarjeta y queda visible al llegar a ella sin otro gesto. Con la biblioteca vacía se centra en pantalla. Abre una hoja con cierre mediante X o arrastre. Noche es el tema inicial. Día usa fondo hueso, papel marfil, tinta oscura y bronce. La clave local `daytimeReading` conserva la elección. Comprobar ambos temas tras reiniciar y revisar el teclado, el + flotante, los iconos y la imagen exportada.

### Biblioteca y tarjetas

| Acción | Resultado |
| --- | --- |
| Abrir la app | Abre la biblioteca sin teclado. El botón + inicia la creación. Cada tercer arranque, si hay citas de al menos siete días, muestra una al azar sin modificar la destacada. |
| Desplazar verticalmente | Scroll libre con centrado suave si la inercia se dirige hacia un centro cercano (20 % de la altura de la tarjeta). Nunca corrige en sentido contrario. El índice y el guardado usan el identificador del libro para centrarlo. |
| Tocar o arrastrar por el índice derecho | Salta al primer libro de la inicial disponible más próxima. Incluye Ñ y #. Agrupa tildes y atenúa letras vacías. Aparece si hay varias iniciales. |
| Tocar una tarjeta | Abre la lista desde el principio, con todas las citas cerradas y sin teclado. |
| Mantener pulsada la tarjeta | Muestra la papelera. Borrar elimina el libro completo. «Deshacer» recupera la última tarjeta eliminada durante ocho segundos. |
| Deslizar la frase hacia la izquierda | Avanza una cita. La primera es la destacada o, por defecto, la última del listado. Siguen las demás en orden, sin repetir la primera. |
| Deslizar la frase hacia la derecha | Vuelve a la cita anterior. |
| Deslizar a la izquierda sobre el título o el espacio vacío superior | Gira al dorso. La consulta comienza al confirmar el gesto. La ficha se cierra con la cruz, deslizando a la derecha o sobrepasando el final del texto. |

### Editor

Al entrar desde la tarjeta, la lista empieza arriba, sin resaltar ninguna cita y sin abrir el teclado. La vista previa de cada cita ocupa como máximo dos líneas. El primer toque despliega el texto completo, conserva su posición si cabe y desplaza solo lo necesario para dejar 24 pt debajo. Si supera la altura disponible, alinea su comienzo bajo el título. Las demás citas se atenúan durante la lectura. El desplazamiento inicial solo se solicita al abrir la caja. El segundo toque sobre el texto inicia la edición en la posición elegida. Ocultar el teclado mantiene la caja abierta. Tocar fuera devuelve al listado. Al crear una cita nueva se solicita el teclado directamente. Mientras haya una caja abierta se bloquean la selección de filas y la ordenación.

La lista es la única superficie con desplazamiento vertical. El UITextView crece con el contenido. No forzar el desplazamiento al final de la cita cuando varíe su altura. El ajuste al cursor debe respetar el desplazamiento manual.

Las citas comparten un fondo uniforme. Las líneas doradas de 0,5 pt entre filas se atenúan hasta desaparecer junto a la cita expandida y durante el arrastre.

- El botón + crea un pasaje. El editor espera a conocer su posición, le da foco y lo desplaza a la vista. También responde al teclado y al crecimiento del texto. Las listas cortas conservan la altura natural de cada fila.
- En una cita vacía enfocada, el icono de escaneo abre Texto en vivo de iOS. Se puede congelar la imagen, ajustar la selección y pulsar «Insertar». También existe una sugerencia de pegado al crear.
- Deslizar una cita horizontalmente en cualquier dirección permite seleccionarla. Con una o varias citas seleccionadas solo aparece la papelera. Borrar citas pide confirmación.
- Al abrir una cita con texto aparecen estrella, copiar y compartir en el margen inferior. Se ocultan al editar. Copiar guarda solo el texto y muestra una marca temporal.
- La estrella indica una elección explícita de portada y responde con háptica. Al quitarla vuelve a mostrarse la última cita. Al cerrar el editor, la frase de la tarjeta cambia con una transición suave.
- Compartir toma la cita abierta y el título actual. Ofrece texto o imagen vertical de 1080 × 1350. Si el texto no cabe, se ofrece completo como texto. La tarjeta exterior solo ofrece borrar.
- Mantener pulsada una cita 0,35 s para levantarla. Arrastrar y soltar en un solo gesto. La fila se ilumina, los vecinos se apartan y el desplazamiento automático funciona en los extremos. Hay respuesta háptica al levantar, cruzar posiciones y soltar en un destino nuevo. Al soltar o cancelar se vuelve a lectura. VoiceOver dispone de «Subir cita» y «Bajar cita».
- La flecha hacia abajo o cerrar la hoja deslizando guarda el borrador. Si falla la escritura se puede reintentar o volver al borrador. Cerrar la app a la fuerza durante la edición puede perder cambios pendientes.

## Dónde tocar el código

Rutas relativas a `zigni/`. El proyecto de Xcode sincroniza esta carpeta. El mínimo de iOS es 26.2. El proyecto configura Swift en modo de lenguaje 5 con aislamiento predeterminado MainActor.

| Archivo | Responsabilidad |
| --- | --- |
| `zigniApp.swift`, `ContentView.swift` | Arranque, carrusel, presentación del editor, selección de tarjeta, reencuentro, eliminación y recuperación. |
| `ReadingTheme.swift` | Paleta compartida de SwiftUI y UIKit y hoja de ajustes. |
| `LibraryCarousel.swift`, `LibraryLayout.swift` | Scroll vertical libre con el pie integrado en la última tarjeta. Solo los libros forman parte del índice. |
| `CardView.swift` | Composición, orden de lectura y paginación horizontal. |
| `SwipeableCard.swift` | Giro 3D del libro, detección de la zona de giro, espera, errores y ficha expandida. |
| `CardTypeface.swift` | Busca la fuente registrada, incluida o guardada en Application Support. Si falta, la descarga de Google Fonts en GitHub. Hay fuentes del sistema de reserva. |
| `BookIndex.swift`, `BookIndexView.swift` | Orden alfabético español, iniciales, navegación táctil y accesibilidad. |
| `PassageRow.swift` | Fila, expansión, selección horizontal y acciones de lectura en `PassageReadingActions`. |
| `PassageReadingLayout.swift` | Cálculo del desplazamiento de apertura, independiente de UIKit. |
| `PassageTextView.swift` | UITextView nativo sin desplazamiento interno. Mide el texto y comunica foco y cambios al editor. |
| `ZigniIconButton.swift` | Botones de cabecera y cierre del dorso. Una ventana sin foco por escena mantiene un solo `ZigniAddButton` sobre la biblioteca y la hoja de citas. Solo recibe toques en los 54 pt del botón. La biblioteca abre un borrador y el listado consume una solicitud de nueva cita. |
| `EditView.swift` | Editor único, foco, teclado, captura, selección y acciones. Se retiró el editor alternativo EditableCardView. |
| `PassageDragGesture.swift`, `PassageReorder.swift` | Reconocedores de gestos, cálculo de destino, desplazamientos y velocidad en los bordes. |
| `QuoteShareView.swift` | Vista previa, composición de imagen y menú nativo para compartir. |
| `Quote.swift`, `QuotesStore.swift` | Modelo, migración, persistencia, agrupación por título e índice. |
| `BookService.swift` | Búsqueda en Open Library, consulta de obra, limpieza de sinopsis y agrupación de peticiones simultáneas. |
| `BookCache.swift` | Caché local de fichas y portadas en disco, aislada de las citas. |

### Detalles del editor que conviene conservar

- **Apertura.** `PassageTouchSurface` captura la posición en el `UIScrollView` antes de sustituir la vista previa. `EditView` mide la altura desplegada una sola vez. `PassageReadingLayout.offset` corrige el recorte superior, respeta 4 pt arriba y procura dejar 24 pt debajo. Si el contenido aún está creciendo, espera hasta 40 ciclos de 16 ms. El arrastre manual o la edición interrumpen la espera. Evitar forzar todas las filas al borde superior.
- **Acciones.** El pie se superpone al margen existente. Cada botón tiene un área táctil de 44 × 44 pt. Aparece tras 110 ms con un fundido de 180 ms, inmediato con «Reducir movimiento». La estrella refleja `featuredPassageID`, de modo que la portada automática puede aparecer sin estrella. Copiar escribe el texto en `UIPasteboard` y muestra un check durante 1,3 s. Las citas vacías carecen de acciones.
- **Gestos.** El toque espera a que falle la pulsación larga. El gesto horizontal se activa cuando la velocidad horizontal supera 1,5 veces la vertical. Al soltar, el umbral de selección es el 20 % del ancho. Mantener el reconocimiento de estos gestos fuera del texto abierto.
- **Ordenación.** `PassageReorder.settle` calcula la posición final con los bordes de las filas para admitir alturas distintas. La cita encaja durante 180 ms, o 100 ms con «Reducir movimiento». Al terminar, se actualiza el orden y se eliminan los desplazamientos en una transacción sin animación. Así se evita el segundo salto observado al soltar. Cancelar devuelve la cita al origen.
- **Diagnóstico.** El panel de gestos de `EditView` requiere las condiciones de compilación `DEBUG` y `GESTURE_DIAGNOSTICS`.

### Desplazamiento entre citas

CardView usa ScrollView horizontal con paginación nativa. El título queda fijo. CardView mide cada cita antes de extenderla al alto de la tarjeta. Solo la franja de la cita visible, con sus márgenes y puntos, recibe la paginación. El espacio vacío superior permite girar la tarjeta hacia Open Library. SwipeableCard decide según el punto inicial del gesto. Con una sola cita se puede girar desde cualquier zona. Con varias citas aparecen hasta cinco puntos dorados bajo la frase. En `CardView.swift`, `PassageIndicator` usa puntos de 4 pt y una píldora de 16 pt que se estira al deslizar. Cuando hay una única cita se oculta el indicador. Los extremos pequeños indican más citas y el conjunto se atenúa a los tres segundos.

### Giro y carga de la ficha

Al confirmar el giro, se ocultan el índice y el botón +. La consulta comienza de inmediato. La ficha se expande a los 330 ms sin depender del final de la animación 3D. Con «Reducir movimiento» se omite la espera. El reverso del giro es liso para evitar que reaparezca el indicador al volver. Solo la ficha en carga muestra el título y los cuatro lomos animados. La portada sustituye una silueta de libro con un fundido de 360 ms sin desplazar el texto. Comprobar con red lenta que la cruz aparece tras un solo giro y permite cerrar durante la carga. Verificar también caché, reintento y giro cancelado.

### Datos e integraciones

- `Quote` representa un libro y contiene varios `Passage` con UUID y fecha. `featuredPassageID` guarda la selección de portada. Se admite el formato antiguo con un campo `text`.
- El archivo local es `Documents/zigni_quotes.json`. La escritura es atómica. Un archivo ausente carga ejemplos, una lista vacía se respeta y un archivo ilegible bloquea la escritura. Evitar reinstalar la app para depurar si contiene citas reales.
- Al crear, los títulos iguales tras recortar espacios y comparar sin distinguir mayúsculas se agrupan. Las citas sin título quedan separadas. Renombrar una tarjeta existente no fusiona libros. Los homónimos siguen siendo un caso pendiente.
- El dorso usa el título local, autoría, sinopsis y portada mediana. Se conserva el primer bloque no vacío entre líneas de guiones y se interpreta el Markdown en línea. El primer bloque puede estar en otro idioma.
- La primera consulta requiere búsqueda y ficha de obra, más la imagen si existe. La búsqueda compara también títulos de ediciones y usa el número de ediciones para distinguir duplicados del mismo autor. Si falta texto se consulta como máximo otro registro del mismo autor y título o una edición de la obra. «Volver a buscar sinopsis» omite la caché. Las fichas antiguas sin texto se revisan al abrirlas. Si sigue faltando, se reintenta tras 24 horas. La caché de `Library/Caches/ZigniBooks-v1` guarda la ficha por título normalizado y la portada por URL. Se reutilizan 30 días. Si la actualización falla, se intenta recuperar la copia anterior. Una búsqueda sin coincidencias o una portada con HTTP 404 sin copia previa se recuerdan 24 horas. Los fallos de red no se guardan como resultados negativos.
- Límite local de 50 MiB de datos. Se descartan los archivos más antiguos. iOS puede liberar la caché. Los dispositivos no la comparten. Antes de contratar infraestructura, medir volumen y revisar las [pautas de Open Library](https://openlibrary.org/developers/api).
- Open Library busca por título con preferencia por español. Usa la obra para obtener la descripción y una portada alternativa. Distingue ausencia de resultados, error de red y falta de sinopsis. La selección automática puede equivocarse con títulos ambiguos.

## Verificación

Desde la carpeta de este documento, en macOS con Xcode instalado, ejecutar las dos líneas en orden.

```sh
swiftc zigni/{Quote,QuotesStore,BookService,BookCache,PassageReorder,PassageReadingLayout,LibraryLayout,BookIndex}.swift Tests/CoreChecks.swift -o /tmp/zigniChecks
/tmp/zigniChecks
```

La salida esperada es `Core checks passed`. Las pruebas usan un archivo temporal y respuestas simuladas. Cubren guardado, agrupación, borrado y recuperación, protección ante datos dañados, reencuentro, índice, reordenación con alturas distintas y cancelación, cinco casos de apertura adaptativa y lectura de una respuesta de Open Library.

La compilación completa desde el entorno de Codex quedó bloqueada por el servidor de macros de SwiftUI y el acceso a CoreSimulator. Se comprobó el tipado con una copia temporal que sustituía la macro State por el envoltorio de propiedad y omitía las previews. Esa comprobación no valida el comportamiento visual. En Xcode seleccionar un iPhone o simulador concreto y ejecutar con ⌘R.

### Prueba de regresión de la edición en iPhone

En la grabación original de Zigni, desde el segundo 6, la cita salta al final y queda inmóvil. En Things, entre los segundos 5 y 11, se recorre el texto expandido sin teclado. Para comparar, usar una cita de tres pantallas. Abrirla, bajar y volver arriba sin teclado. Tocar una palabra del párrafo central, editarla y subir al primer párrafo con el teclado abierto. Probar selección nativa, ocultar el teclado, comprobar que la caja sigue abierta y tocar fuera. Repetir con una cita nueva vacía y verificar el escáner.

### Pendiente de validar en dispositivo

- [ ] Deslizamiento horizontal con una, dos y siete citas. Comprobar los extremos, la vibración, la atenuación y «Reducir movimiento».
- [ ] Edición con una, dos y más de cinco citas. Teclado, párrafos largos, separadores y arrastre entre alturas diferentes.
- [ ] Escaneo con selección parcial, cancelación y Texto en vivo desactivado.
- [ ] Compartir imagen y texto, incluida una cita demasiado larga para la imagen.
- [ ] Descarga inicial de ambas fuentes y reapertura sin red. Valorar incluir los archivos y sus licencias en la app.
- [ ] Open Library con títulos españoles, homónimos, conexión lenta, sin cobertura y reintento.

## Grabados generativos bajo petición

**Estado** — Propuesta acordada, pendiente de prototipo. Las tarjetas siguen limpias por defecto. El objetivo es que cada libro tenga una identidad visual propia dentro de la misma colección editorial, con la cita como protagonista.

### Primera sesión de diseño

1. Preparar tres ejemplos manuales en las vistas previas de `CardView.swift`. Usar *El principito* para órbitas y estrellas, *Siddhartha* para ondas de río y *1984* para geometría lineal. Como cuarto ejemplo opcional, formas botánicas entrelazadas para *Cien años de soledad*.
2. Dibujar con `Canvas` y `Path` de SwiftUI. Probar trazos finos al 4–7 % de opacidad, dorados en Noche y sepia en Día. Usar la paleta de `ReadingTheme.swift`. Comparar con y sin una textura de papel muy tenue.
3. Situar el grabado entre el título y la cita. Desvanecerlo antes del texto. Si queda poco espacio, reducirlo u ocultarlo. Mantener el dibujo estable al hojear las citas del mismo libro. La capa decorativa debe ignorar los toques y VoiceOver.
4. Comparar en el iPhone con la tarjeta actual, con citas de una y diez líneas y en ambos temas. Verificar legibilidad, fluidez, giro al dorso y deslizamiento entre citas. Elegir los diseños antes de ampliar la colección, con unas doce familias como posibilidad futura.

### Interacción prevista

Mantener pulsada la tarjeta y elegir «Ilustrar libro» junto al icono de destellos. Revelar el grabado trazando sus líneas una vez. En reposo queda quieto. Probar un movimiento mínimo al desplazar la biblioteca y respetar «Reducir movimiento». Ofrecer «Quitar ilustración» en el mismo menú. La preferencia pertenece al usuario y al libro. Ninguna consulta de IA se dispara al arrancar, hacer scroll o pasar de cita.

### Cómo elegir y conservar el dibujo

La app dibuja el grabado. El clasificador solo elige parámetros entre motivos disponibles. Ejemplo orientativo para *El principito*:

```json
{
  "version": 1,
  "pattern": "celestial",
  "elements": ["planet", "stars", "rose"],
  "composition": "orbital",
  "density": 0.35,
  "rotation": 12,
  "seed": 1943
}
```

- Generar la semilla de forma estable en la app y guardar la receta versionada para reproducir el mismo dibujo sin conexión. Validar los motivos, la densidad y el giro antes de dibujar.
- Tras validar los diseños, probar [Apple Foundation Models](https://developer.apple.com/documentation/foundationmodels) en dispositivos compatibles. Usar título, autor y sinopsis disponible. Si falta información o el modelo local no está disponible, ofrecer un patrón abstracto determinista o elección manual.
- Si hace falta ampliar la compatibilidad, valorar una API externa detrás de un servidor que proteja la clave y limite peticiones. Consultar primero la caché compartida por identificador de obra y versión del diseño. Si falta el identificador, usar título y autor normalizados para reducir confusiones entre homónimos. Reutilizar la receta entre usuarios sin compartir sus citas ni sus preferencias.
- Más adelante, probar el mismo grabado en las imágenes de `QuoteShareView.swift`.

### Presupuesto orientativo

El prototipo manual y la clasificación en el dispositivo no requieren contratar una API. Para la alternativa remota se estimaron 1.000 tokens de entrada y 200 de salida por clasificación, a 0,10 USD y 0,50 USD por millón respectivamente. Esto equivale a 0,0002 USD por consulta, 0,20 USD por 1.000 libros únicos o 2 USD por 10.000 si cada libro se clasifica una sola vez. No incluye infraestructura, reintentos ni impuestos. Revisar [modelo y tarifas](https://developers.openai.com/api/docs/models/gpt-6-luna) antes de contratar.

## Ideas sin priorizar

Autocompletar títulos, buscar dentro de las citas, limpiar saltos de línea del escáner, añadir número de página, vista compacta mediante pellizco, widget, sincronización con iCloud y exportación de la biblioteca. Estas ideas quedan abiertas para futuras sesiones.
