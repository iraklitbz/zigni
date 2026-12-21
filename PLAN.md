# Zigni · Estado del proyecto al 21 de diciembre de 2026

## Para retomar mañana

Rama de trabajo `feature/pages`, creada desde `main` en `6227b63`. Ese merge incorporó `feature/bugs`, incluido el commit `c0a9087`. El hojeo ya está en esa base. Abrir `zigni.xcodeproj` desde la carpeta que contiene este documento y elegir el esquema `zigni`.

**Primera tarea recomendada: comprobar el final del giro de página en el iPhone.** Se veía la cita nueva, reaparecía un instante la anterior y volvía la nueva. Ya se cambió la implementación. Queda confirmar visualmente el resultado antes de ajustar tiempos o sombras.

1. Preparar un libro con tres citas de longitudes distintas. Destacar la segunda. Cerrar el editor y comprobar que la segunda aparece primero, seguida de la primera y la tercera al hojear.
2. Avanzar despacio, rápido y con un gesto corto que se cancele. Volver desde arriba a la izquierda. Vigilar el texto justo al soltar. Si parpadea, grabar pantalla y revisar fotograma a fotograma.
3. En la última página desaparece el pliegue. Con una sola cita nunca aparece. Desde el centro deben seguir funcionando el desplazamiento vertical, el giro hacia Open Library y el toque para editar.
4. Cambiar de libro, editar el orden y volver a abrir la app. La posición de lectura es temporal. La cita destacada sí se guarda. Tener en cuenta el reencuentro ocasional descrito abajo.
5. Repetir con «Reducir movimiento». Comprobar que se entiende el cambio de página y que un gesto cancelado no produce vibración de confirmación.

## Qué queremos conservar

Una tarjeta por libro. La cita elegida ocupa el primer plano. El editor permite consultar todas las citas juntas. Buscamos la sensación de una página impresa, con una interfaz mínima y gestos precisos inspirados en Things. Usamos SwiftUI y UIKit, sin GSAP.

- Fondo cálido `#120F0D`, tarjeta `#1C1815`, texto crema `#EAE3D8`, dorado apagado y acentos cobre. Esquinas de 28 pt.
- En la tarjeta, EB Garamond Regular a 28 pt para la cita y DM Sans Medium a 12 pt para el título en mayúsculas, con espaciado de 2,4 pt. La cita admite hasta diez líneas y puede reducirse al 85 %. El texto íntegro está en el editor.
- La tarjeta ocupa el 84 % de la altura. Asoman las adyacentes, con degradados y cambios progresivos de escala y opacidad. El pliegue sustituye al contador de frases.

## Comportamiento actual

### Biblioteca y tarjetas

| Acción | Resultado |
| --- | --- |
| Abrir la app | Normalmente abre el editor de captura. Cada tercer arranque, si hay citas de al menos siete días, muestra una al azar sin modificar la destacada. |
| Desplazar verticalmente | Centra una tarjeta del carrusel, ordenado por título. Al guardar se vuelve al libro editado. |
| Tocar o arrastrar por el índice derecho | Salta al primer libro de la inicial disponible más próxima. Incluye Ñ y #. Agrupa tildes y atenúa letras vacías. Aparece si hay varias iniciales. |
| Tocar una tarjeta | Abre la lista de citas del libro. |
| Mantener pulsada la tarjeta | Muestra la papelera. Borrar elimina el libro completo. «Deshacer» recupera la última tarjeta eliminada durante ocho segundos. |
| Arrastrar la esquina inferior derecha hacia arriba e izquierda | Avanza una cita. La primera es la destacada o, por defecto, la última del listado. Siguen las demás en orden, sin repetir la primera. |
| Arrastrar desde arriba a la izquierda hacia abajo y derecha | Recupera la página anterior. |
| Deslizar a la izquierda desde el cuerpo de la tarjeta | Gira al dorso. La consulta comienza al confirmar el gesto. La ficha se cierra con la cruz, deslizando a la derecha o sobrepasando el final del texto. |

### Editor

- El botón + crea un pasaje. El editor espera a conocer su posición, le da foco y lo desplaza a la vista. También responde al teclado y al crecimiento del texto. Las listas cortas conservan la altura natural de cada fila.
- En una cita vacía enfocada, el icono de escaneo abre Texto en vivo de iOS. Se puede congelar la imagen, ajustar la selección y pulsar «Insertar». También existe una sugerencia de pegado al crear.
- Deslizar una cita horizontalmente en cualquier dirección permite seleccionarla. Con una selección aparecen marcador, compartir y papelera. Con varias, solo papelera. Borrar citas pide confirmación.
- El marcador elige la portada y responde con háptica. Al quitarlo vuelve a mostrarse la última cita. Al cerrar el editor, la frase de la tarjeta cambia con una transición suave.
- Compartir toma la cita seleccionada y el título actual. Ofrece texto o imagen vertical de 1080 × 1350. Si el texto no cabe, se ofrece completo como texto. La tarjeta exterior solo ofrece borrar.
- Mantener pulsada una cita 0,4 s activa la ordenación. Arrastrar por las dos líneas para mover otra cita sin esperar. Los vecinos dejan hueco, los extremos desplazan la lista y el orden cambia al soltar. «Hecho» o tocar el fondo vuelve a edición.
- «Listo» o cerrar la hoja deslizando guarda el borrador. Si falla la escritura se puede reintentar o volver al borrador. Cerrar la app a la fuerza durante la edición puede perder cambios pendientes.

## Dónde tocar el código

Rutas relativas a `zigni/`. El proyecto de Xcode sincroniza esta carpeta. El mínimo de iOS es 26.2. El proyecto configura Swift en modo de lenguaje 5 con aislamiento predeterminado MainActor.

| Archivo | Responsabilidad |
| --- | --- |
| `zigniApp.swift`, `ContentView.swift` | Arranque, carrusel, presentación del editor, selección de tarjeta, reencuentro, eliminación y recuperación. |
| `CardView.swift`, `PageFold.swift` | Composición, orden de lectura, gestos de esquina y geometría del pliegue. |
| `SwipeableCard.swift` | Giro 3D del libro, exclusión de esquinas, espera, errores y ficha expandida. |
| `CardTypeface.swift` | Busca la fuente registrada, incluida o guardada en Application Support. Si falta, la descarga de Google Fonts en GitHub. Hay fuentes del sistema de reserva. |
| `BookIndex.swift`, `BookIndexView.swift` | Orden alfabético español, iniciales, navegación táctil y accesibilidad. |
| `EditView.swift` | Editor único, foco, teclado, captura, selección y acciones. Se retiró el editor alternativo EditableCardView. |
| `PassageDragGesture.swift`, `PassageReorder.swift` | Reconocedores de gestos, cálculo de destino, desplazamientos y velocidad en los bordes. |
| `QuoteShareView.swift` | Vista previa, composición de imagen y menú nativo para compartir. |
| `Quote.swift`, `QuotesStore.swift` | Modelo, migración, persistencia, agrupación por título e índice. |
| `BookService.swift` | Búsqueda en Open Library, consulta de obra, caché en memoria y control de peticiones simultáneas. |

### Detalles delicados del hojeo

En `CardView`, revisar `pages`, `corner`, `fraction` y `finish`. Cada esquina activa mide 68 × 68 pt. Se confirma al superar el 32 % del recorrido calculado o el 48 % proyectado. La animación de cierre dura 0,32 s, o 0,16 s con movimiento reducido. La vibración suave se produce al confirmar.

El arreglo del parpadeo conserva la identidad de la página revelada mediante un ForEach por índice. Al terminar la animación se actualizan página, dirección y progreso en una transacción sin animaciones. La transición de texto responde a cambios de portada. Si se retocan las esquinas, revisar también las zonas que excluye `SwipeableCard` del giro al dorso.

### Datos e integraciones

- `Quote` representa un libro y contiene varios `Passage` con UUID y fecha. `featuredPassageID` guarda la selección de portada. Se admite el formato antiguo con un campo `text`.
- El archivo local es `Documents/zigni_quotes.json`. La escritura es atómica. Un archivo ausente carga ejemplos, una lista vacía se respeta y un archivo ilegible bloquea la escritura. Evitar reinstalar la app para depurar si contiene citas reales.
- Al crear, los títulos iguales tras recortar espacios y comparar sin distinguir mayúsculas se agrupan. Las citas sin título quedan separadas. Renombrar una tarjeta existente no fusiona libros. Los homónimos siguen siendo un caso pendiente.
- Open Library busca por título con preferencia por español. Usa la obra para obtener la descripción y una portada alternativa. Distingue ausencia de resultados, error de red y falta de sinopsis. La selección automática puede equivocarse con títulos ambiguos.

## Verificación

Desde la carpeta de este documento, en macOS con Xcode instalado, ejecutar las dos líneas en orden.

```sh
swiftc zigni/{Quote,QuotesStore,BookService,PassageReorder,BookIndex}.swift Tests/CoreChecks.swift -o /tmp/zigniChecks
/tmp/zigniChecks
```

Resultado esperado: `Core checks passed`. Las pruebas usan un archivo temporal y respuestas simuladas. Cubren guardado, agrupación, borrado y recuperación, protección ante datos dañados, reencuentro, índice, reordenación y lectura de una respuesta de Open Library.

La compilación completa desde el entorno de Codex quedó bloqueada por el servidor de macros de SwiftUI y el acceso a CoreSimulator. Se comprobó el tipado con una copia temporal que sustituía la macro State por el envoltorio de propiedad y omitía las previews. Esa comprobación no valida el comportamiento visual. En Xcode seleccionar un iPhone o simulador concreto y ejecutar con ⌘R.

### Pendiente de validar en dispositivo

- [ ] Hojeo, cancelación, vibración y ausencia del parpadeo final.
- [ ] Edición con una, dos y más de cinco citas. Teclado, párrafos largos, separadores y arrastre entre alturas diferentes.
- [ ] Escaneo con selección parcial, cancelación y Texto en vivo desactivado.
- [ ] Compartir imagen y texto, incluida una cita demasiado larga para la imagen.
- [ ] Descarga inicial de ambas fuentes y reapertura sin red. Valorar incluir los archivos y sus licencias en la app.
- [ ] Open Library con títulos españoles, homónimos, conexión lenta, sin cobertura y reintento.

## Ideas sin priorizar

Autocompletar títulos, buscar dentro de las citas, limpiar saltos de línea del escáner, añadir número de página, vista compacta mediante pellizco, widget, sincronización con iCloud y exportación de la biblioteca. Ninguna de estas ideas forma parte de la tarea actual de hojeo.
