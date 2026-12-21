# Zigni — Plan de desarrollo

## El concepto
App minimalista y artística para anotar citas de libros.
- **Cada nota**: título del libro + cita
- **Navegación**: carrusel vertical tipo archivador de tarjetas
- **Estética**: oscuro y cálido, tipografía cuidada, animaciones tipo "flubber"

---

## Estructura de archivos
```
zigni/
  zigniApp.swift        ← punto de entrada (no tocar)
  ContentView.swift     ← carrusel principal + orquestador
  Quote.swift           ← modelo de datos
  QuotesStore.swift     ← gestión de estado + persistencia JSON
  CardView.swift        ← tarjeta individual
  EditView.swift        ← editor a pantalla completa
```

---

## Fases

### Fase 1 — Estructura base ✅
- [x] Modelo `Quote` (id, título del libro, texto de la cita, fecha)
- [x] `QuotesStore` con persistencia JSON en Documents (sin CoreData)
- [x] Datos de ejemplo para desarrollo

### Fase 2 — Diseño de tarjeta ✅
- [x] `CardView`: título arriba (monospaced, mayúsculas, dorado apagado)
- [x] Cita en zona inferior (serif, crema cálida)
- [x] Esquinas redondeadas, padding generoso, fondo oscuro cálido

### Fase 3 — Carrusel con snap ✅
- [x] `ScrollView` vertical + `.scrollTargetBehavior(.viewAligned)`
- [x] Tarjeta central: ~84% de la altura de pantalla
- [x] Peek (asomo) de tarjetas adyacentes arriba y abajo (~8%)
- [x] Degradado en bordes superior/inferior para sensación de profundidad

### Fase 4 — Animación flubber ✅
- [x] `.scrollTransition(.animated(.spring(bounce: 0.4)))`
- [x] Al entrar al centro: escala 0.85 → 1.0 con rebote elástico
- [x] Opacidad: 0.4 → 1.0 al centrarse
- [x] Al hacer scroll rápido: colapsa rápido y se aleja

### Fase 5 — Modo edición ✅
- [x] `EditView`: sheet a pantalla completa, mismo fondo oscuro
- [x] Título del libro en la parte superior (pequeño, monospaced)
- [x] TextEditor grande para la cita (serif, ocupa el espacio)
- [x] Botón "+" para crear nueva nota (flota abajo a la derecha)
- [x] Guardar al cerrar con "listo"

---

## Pendiente / Ideas futuras
- [ ] Haptic feedback al hacer snap en el carrusel
- [x] Swipe izquierda → flip de tarjeta (animación interactiva + spring flubber)
- [x] Swipe derecha → flip de vuelta al frente
- [ ] Borrado de tarjeta: pendiente de definir cómo
- [x] Dorso: portada + sinopsis via Open Library (gratuita, sin API key)
- [ ] Borrado de tarjeta: pendiente de definir cómo
- [ ] Animación de transición más elaborada al abrir EditView (expand from card)
- [ ] Búsqueda por título o texto
- [ ] Exportar cita como imagen (compartir)
- [ ] Temas de color (claro / oscuro)
- [ ] Fuentes personalizadas opcionales
- [ ] Base de datos (SwiftData cuando lo necesitemos)

---

## Diseño — Paleta de colores

| Elemento          | Hex       | Descripción         |
|-------------------|-----------|---------------------|
| Fondo             | `#120F0D` | Negro cálido        |
| Tarjeta           | `#1C1815` | Marrón muy oscuro   |
| Título del libro  | `#947855` | Dorado apagado      |
| Texto de la cita  | `#EAE3D8` | Crema cálida        |
| Placeholder       | `#4A4035` | Gris cálido oscuro  |
| Acento / botones  | `#7A6248` | Cobre suave         |

---

## Notas técnicas
- **iOS 26+**, SwiftUI, Swift 6
- `@Observable` (más moderno que ObservableObject)
- `.scrollTransition` para animaciones de carrusel (iOS 17+)
- `.viewAligned` para snap suave (iOS 17+)
- Persistencia simple: JSON en Documents (sin CoreData por ahora)
- `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` → todo implícitamente en el hilo principal

---

## Por dónde vamos ahora

- `ContentView` presenta un único editor para crear y modificar tarjetas. Al cerrar la hoja, tanto con «Listo» como con un gesto, guarda el borrador.
- `QuotesStore.commit` agrupa los pasajes nuevos por título, conserva el orden de los anteriores y mantiene separadas las tarjetas sin título. Si falla la lectura, bloquea la escritura para proteger el archivo.
- `SwipeableCard` gira al superar el 35 % del ancho o deslizar hacia la izquierda a más de 500 puntos por segundo. El dorso muestra la ficha de Open Library. Se cierra con la cruz, deslizando a la derecha o al superar el final del texto.
- `BookService` busca por título, da preferencia al español y consulta la obra para obtener la sinopsis y una portada alternativa.

### Verificación

Las pruebas de `Tests/CoreChecks.swift` usan un archivo temporal y respuestas simuladas de Open Library. El comando para ejecutarlas figura al inicio del archivo.

Pendiente de validar en iPhone: búsqueda con red real, títulos homónimos, arrastre de párrafos de distintas alturas, cierre del editor y escáner con permisos denegados.
