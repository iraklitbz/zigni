# Zigni · Estado del proyecto al 22 de diciembre de 2026

## Para retomar mañana

La sesión del 22 de diciembre parte de `main` tras integrar `feature/pages` en `8d38527`.

**Decisión de diseño validada en iPhone.** Mantener la apertura adaptativa. Una cita corta se despliega en su sitio y una larga sube para que se vea el principio. La tarjeta exterior conserva el hojeo horizontal con puntos dorados. Se descartaron el pliegue y el borde dentado.

**Primera prueba pendiente.** Verificar las tres acciones del pie añadidas al final de la sesión. Usar un libro con cinco citas, una de ellas de varios párrafos.

1. Abrir la segunda cita. Comprobar que estrella, copiar y compartir aparecen abajo a la derecha sin mover el texto ni cambiar la altura de la caja.
2. Destacarla, cerrar el libro y comprobar la portada. Volver a entrar, quitar la estrella y confirmar que vuelve la última cita por defecto.
3. Copiar dos veces seguidas, pegar en Notas y comprobar que conserva los párrafos sin añadir el título. Verificar el toque háptico y que la marca de confirmación vuelve al icono de copiar.
4. Compartir la cita larga y cancelar. Comprobar que la caja sigue abierta. Tocar el texto, verificar que desaparecen las acciones al editar y que vuelven al ocultar el teclado.
5. Cerrar la caja tocando fuera. Deslizar una cita y luego varias. Verificar que solo aparece la papelera, que la confirmación indica la cantidad y que cancelar conserva las citas.

### Regresión de la biblioteca

1. Preparar un libro con tres citas de longitudes distintas. Destacar la segunda. Cerrar el editor y comprobar que la segunda aparece primero, seguida de la primera y la tercera al hojear.
2. Deslizar la frase a izquierda y derecha. Probar también un gesto corto que se cancele.
3. Deslizar el título a la izquierda para consultar Open Library. Probar el cambio vertical de libro y el toque para editar.
4. Cambiar de libro, editar el orden y volver a abrir la app. La posición de lectura es temporal. La cita destacada sí se guarda. Tener en cuenta el reencuentro ocasional descrito abajo.
5. Repetir con «Reducir movimiento». Comprobar que se entiende el cambio de página y que un gesto cancelado no produce vibración de confirmación.

## Qué queremos conservar

Una tarjeta por libro. La cita elegida ocupa el primer plano. El editor permite consultar todas las citas juntas. Buscamos la sensación de una página impresa, con una interfaz mínima y gestos precisos inspirados en Things. Usamos SwiftUI y UIKit, sin GSAP.

- Fondo cálido `#120F0D`, tarjeta `#1C1815`, texto crema `#EAE3D8`, dorado apagado y acentos cobre. Esquinas de 28 pt.
- En la tarjeta, EB Garamond Regular a 28 pt para la cita y DM Sans Medium a 12 pt para el título en mayúsculas, con espaciado de 2,4 pt. La cita admite hasta diez líneas y puede reducirse al 85 %. El texto íntegro está en el editor.
- La tarjeta ocupa el 84 % de la altura. Asoman las adyacentes, con degradados y cambios progresivos de escala y opacidad. La cabecera conserva una línea fina.

## Comportamiento actual

### Biblioteca y tarjetas

| Acción | Resultado |
| --- | --- |
| Abrir la app | Normalmente abre el editor de captura. Cada tercer arranque, si hay citas de al menos siete días, muestra una al azar sin modificar la destacada. |
| Desplazar verticalmente | Centra una tarjeta del carrusel, ordenado por título. Al guardar se vuelve al libro editado. |
| Tocar o arrastrar por el índice derecho | Salta al primer libro de la inicial disponible más próxima. Incluye Ñ y #. Agrupa tildes y atenúa letras vacías. Aparece si hay varias iniciales. |
| Tocar una tarjeta | Abre la lista desde el principio, con todas las citas cerradas y sin teclado. |
| Mantener pulsada la tarjeta | Muestra la papelera. Borrar elimina el libro completo. «Deshacer» recupera la última tarjeta eliminada durante ocho segundos. |
| Deslizar la frase hacia la izquierda | Avanza una cita. La primera es la destacada o, por defecto, la última del listado. Siguen las demás en orden, sin repetir la primera. |
| Deslizar la frase hacia la derecha | Vuelve a la cita anterior. |
| Deslizar a la izquierda sobre el título | Gira al dorso. La consulta comienza al confirmar el gesto. La ficha se cierra con la cruz, deslizando a la derecha o sobrepasando el final del texto. |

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
| `CardView.swift` | Composición, orden de lectura y paginación horizontal. |
| `SwipeableCard.swift` | Giro 3D del libro, detección de cabecera, espera, errores y ficha expandida. |
| `CardTypeface.swift` | Busca la fuente registrada, incluida o guardada en Application Support. Si falta, la descarga de Google Fonts en GitHub. Hay fuentes del sistema de reserva. |
| `BookIndex.swift`, `BookIndexView.swift` | Orden alfabético español, iniciales, navegación táctil y accesibilidad. |
| `PassageRow.swift` | Fila, expansión, selección horizontal y acciones de lectura en `PassageReadingActions`. |
| `PassageReadingLayout.swift` | Cálculo del desplazamiento de apertura, independiente de UIKit. |
| `PassageTextView.swift` | UITextView nativo sin desplazamiento interno. Mide el texto y comunica foco y cambios al editor. |
| `ZigniIconButton.swift` | Botones de cabecera y cierre del dorso. |
| `EditView.swift` | Editor único, foco, teclado, captura, selección y acciones. Se retiró el editor alternativo EditableCardView. |
| `PassageDragGesture.swift`, `PassageReorder.swift` | Reconocedores de gestos, cálculo de destino, desplazamientos y velocidad en los bordes. |
| `QuoteShareView.swift` | Vista previa, composición de imagen y menú nativo para compartir. |
| `Quote.swift`, `QuotesStore.swift` | Modelo, migración, persistencia, agrupación por título e índice. |
| `BookService.swift` | Búsqueda en Open Library, consulta de obra, caché en memoria y control de peticiones simultáneas. |

### Detalles del editor que conviene conservar

- **Apertura.** `PassageTouchSurface` captura la posición en el `UIScrollView` antes de sustituir la vista previa. `EditView` mide la altura desplegada una sola vez. `PassageReadingLayout.offset` corrige el recorte superior, respeta 4 pt arriba y procura dejar 24 pt debajo. Si el contenido aún está creciendo, espera hasta 40 ciclos de 16 ms. El arrastre manual o la edición interrumpen la espera. Evitar forzar todas las filas al borde superior.
- **Acciones.** El pie se superpone al margen existente. Cada botón tiene un área táctil de 44 × 44 pt. Aparece tras 110 ms con un fundido de 180 ms, inmediato con «Reducir movimiento». La estrella refleja `featuredPassageID`, de modo que la portada automática puede aparecer sin estrella. Copiar escribe el texto en `UIPasteboard` y muestra un check durante 1,3 s. Las citas vacías carecen de acciones.
- **Gestos.** El toque espera a que falle la pulsación larga. El gesto horizontal se activa cuando la velocidad horizontal supera 1,5 veces la vertical. Al soltar, el umbral de selección es el 20 % del ancho. Mantener el reconocimiento de estos gestos fuera del texto abierto.
- **Ordenación.** `PassageReorder.settle` calcula la posición final con los bordes de las filas para admitir alturas distintas. La cita encaja durante 180 ms, o 100 ms con «Reducir movimiento». Al terminar, se actualiza el orden y se eliminan los desplazamientos en una transacción sin animación. Así se evita el segundo salto observado al soltar. Cancelar devuelve la cita al origen.
- **Diagnóstico.** El panel de gestos de `EditView` requiere las condiciones de compilación `DEBUG` y `GESTURE_DIAGNOSTICS`.

### Desplazamiento entre citas

CardView usa ScrollView horizontal con paginación nativa. El título queda fijo. SwipeableCard mide la altura de la cabecera para separar el gesto de Open Library del desplazamiento de citas. Con una sola cita se puede girar desde cualquier zona. Con varias citas aparecen hasta cinco puntos dorados bajo la frase. En `CardView.swift`, `PassageIndicator` usa puntos de 4 pt y una píldora de 16 pt que se estira al deslizar. Cuando hay una única cita se oculta el indicador. Los extremos pequeños indican más citas y el conjunto se atenúa a los tres segundos.

### Datos e integraciones

- `Quote` representa un libro y contiene varios `Passage` con UUID y fecha. `featuredPassageID` guarda la selección de portada. Se admite el formato antiguo con un campo `text`.
- El archivo local es `Documents/zigni_quotes.json`. La escritura es atómica. Un archivo ausente carga ejemplos, una lista vacía se respeta y un archivo ilegible bloquea la escritura. Evitar reinstalar la app para depurar si contiene citas reales.
- Al crear, los títulos iguales tras recortar espacios y comparar sin distinguir mayúsculas se agrupan. Las citas sin título quedan separadas. Renombrar una tarjeta existente no fusiona libros. Los homónimos siguen siendo un caso pendiente.
- Open Library busca por título con preferencia por español. Usa la obra para obtener la descripción y una portada alternativa. Distingue ausencia de resultados, error de red y falta de sinopsis. La selección automática puede equivocarse con títulos ambiguos.

## Verificación

Desde la carpeta de este documento, en macOS con Xcode instalado, ejecutar las dos líneas en orden.

```sh
swiftc zigni/{Quote,QuotesStore,BookService,PassageReorder,PassageReadingLayout,BookIndex}.swift Tests/CoreChecks.swift -o /tmp/zigniChecks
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

## Ideas sin priorizar

Autocompletar títulos, buscar dentro de las citas, limpiar saltos de línea del escáner, añadir número de página, vista compacta mediante pellizco, widget, sincronización con iCloud y exportación de la biblioteca. Estas ideas quedan abiertas para futuras sesiones.
