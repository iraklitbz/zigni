# Zigni · Worker de dibujos

Worker `zigni-api`, base D1 `zigni-library`. Las rutas GET de salud, ficha y dibujo son públicas. No guardar datos personales en estas tablas.

- `npm test` prueba el Worker con SQLite en memoria y una respuesta simulada. No consume saldo.
- `npm run verify` comprueba la base remota. `npm run setup` crea o reutiliza la base, prepara la configuración ignorada por Git y aplica migraciones. `npm run deploy` publica el Worker.
- `npm run rose` solicita el grabado de OL8996439W. Puede consumir saldo si la versión 4 no existe. El script lee ZIGNI_GENERATION_TOKEN del archivo privado ../../.env.local. El Worker usa los secretos GENERATION_TOKEN y OPENAI_API_KEY. Nunca incluirlos en el cliente.

## Grabados en el iPhone personal

Ejecutar el esquema local zigni desde Xcode en Debug una vez por dispositivo. Su variable ZIGNI_PERSONAL_TOKEN corresponde al secreto PERSONAL_TOKEN del Worker. El esquema queda fuera de Git. Debug guarda el token en el llavero local y lo usa también al abrir desde el icono. Para revocar el acceso, rotar PERSONAL_TOKEN en Cloudflare. Para actualizarlo en el teléfono, cambiar la variable del esquema y ejecutar de nuevo. No incluir claves de proveedores. Release solo lee grabados existentes.

Al girar una tarjeta se resuelve la obra en Open Library. La app busca el dibujo local y luego consulta GET /api/books/{workID}/illustration. Ante un 404 y una coincidencia de título, la sesión personal puede enviar un POST autorizado con el título, autores y hasta 1800 caracteres de la sinopsis de Open Library. No envía citas. El Quijote conserva su dibujo local.

Durante la fase de prueba no hay límite diario. D1 cuenta los intentos de modelo por día UTC, incluidos fallos. Para limitar el gasto, definir la variable DAILY_LIMIT en el Worker (por ejemplo, 10). Las lecturas y los aciertos de caché no consumen cuota. La reserva por obra vence a los cinco minutos. Si el POST devuelve 409, la app comprueba periódicamente si ya existe el dibujo. La descarga puede continuar al cerrar la ficha mientras la app siga activa. El grabado se anima al volver o al recibirse si el anverso ya está visible.

Para probar sin gastar saldo, ejecutar npm test. El test simula el modelo y comprueba la autorización, la concurrencia, el límite y la reutilización del grabado.

## Grabados v4

En una llamada, Terra identifica la obra por título, autor y sinopsis, elige un motivo principal y como máximo uno secundario y dibuja en SVG los contornos antes del sombreado. Si responde UNKNOWN, el Worker devuelve 422 sin guardar el dibujo. `src/paths.js` los convierte en las líneas y curvas que dibuja la app. No hay catálogo de motivos: `src/engraving.js` ya no interviene y se conserva como referencia de la versión 2. Los trazos no válidos se descartan y un dibujo sin trazos suficientes devuelve 502 sin guardarse.

Todas las obras usan la versión 4. El nombre de la rosa muestra su dibujo incluido en la app hasta recibir el nuevo.

## Diagnóstico de la prueba

Último despliegue verificado el 22 de diciembre de 2026, versión `48e8d114-75a9-45af-b73d-819d43986623` de `zigni-api`. El modelo configurado en `src/generate.js` es `gpt-6.1-terra`, con esfuerzo de razonamiento `medium`. El texto de la sinopsis sirve de contexto para la elección. El dibujo guardado incluye `scene`, la descripción de lo dibujado.

Para consultar el estado desde esta carpeta sin crear dibujos ni llamar al modelo, usar GET o las siguientes consultas de lectura. La consulta D1 requiere configuración remota local y sesión de Wrangler.

```sh
for id in OL1168083W OL3511459W; do
  curl -sS -o /dev/null -w "$id %{http_code}\n" "https://zigni-api.iraklitbz.workers.dev/api/books/$id/illustration?v=4&catalog=5"
done
npx wrangler d1 execute zigni-library --remote --config wrangler.remote.json --command "SELECT work_id, title, version, json_extract(drawing,'$.scene') AS plan FROM books LEFT JOIN book_illustrations USING(work_id) WHERE work_id IN ('OL1168083W','OL3511459W')"
npx wrangler d1 execute zigni-library --remote --config wrangler.remote.json --command "SELECT day, attempts FROM illustration_budget ORDER BY day DESC LIMIT 3"
```

| Resultado | Interpretación |
| --- | --- |
| GET 200 | Existe dibujo compartido. Si el teléfono muestra otro, revisar la copia local por título y por URL. |
| GET 404 | Sin dibujo para la versión activa. Es el estado normal antes del primer giro. |
| Sin POST tras GET 404 | Revisar ejecución desde Xcode, coincidencia de título, e identificación de obra. |
| POST 401 | Revisar la credencial personal sin imprimirla ni subir el esquema local a Git. |
| POST 409 | Otra solicitud está creando ese grabado. La app vuelve a consultar el resultado. |
| POST 429 | Límite diario del Worker alcanzado, solo si DAILY_LIMIT está definida. El contador cambia de día en UTC. |
| POST 502 | Revisar el error devuelto por el Worker, la respuesta del modelo y la validación de geometría. |

La tabla `book_illustrations` se vació el 22 de diciembre. Las fichas de `books` se conservan. Borrar en D1 no elimina las copias del iPhone: para descartarlas, cambiar el prefijo `store` en `RoseStudy.load`.

## Prueba local con Nano Banana

Añadir GEMINI_API_KEY a ../../.env.local (fuera de Git). Desde cloudflare, npm run banana
prueba El Señor de los Anillos. Para otra obra, usar npm run banana -- "Título" "Autor" "Sinopsis opcional".
Envía esos datos a Google en una llamada de dirección y la escena en otra de imagen.
Puede consumir saldo. Guarda JSON e imagen en previews/, sin escribir en D1 ni modificar la app.
npm test usa respuestas simuladas.

## Prueba de grabados Astra

Debug con ZIGNI_PERSONAL_TOKEN usa ?v=6 al abrir el dorso. Cada obra sin caché
puede consumir saldo de OpenAI. GPT-6.3 Astra usa el mismo prompt y trazos SVG
que Terra. Sin versión se mantiene Terra v4. Gemini sigue disponible con ?v=5.
Las tres versiones separan cachés y comparten cuota y bloqueo por obra.
La rosa incluida permanece oculta durante la prueba. El Quijote sigue local.
npm test no llama a los modelos.

## Volver a Gemini sin perder Astra

1. Comprobar con `npx wrangler secret list --config wrangler.remote.json` que existe
   `GEMINI_API_KEY`. Si falta, usar `npx wrangler secret put GEMINI_API_KEY --config wrangler.remote.json`.
   No incluir claves en la app ni en Git.
2. En `zigni/RoseStudy.swift`, cambiar solo la rama personal de `drawingVersion`
   de `v6` a `v5`. El indicador `testingAstra` comprueba la sesión personal, no el modelo.
   Mantener `v4` para el resto. No hace falta redesplegar el Worker actual.
3. Ejecutar `npm test` en cloudflare (modelos simulados). Compilar Debug con
   ZIGNI_PERSONAL_TOKEN. Al girar una tarjeta sin dibujo v5 se puede consumir saldo de Google.
   Para volver a Astra, restablecer `v6`. No borrar D1 ni las cachés.

El Worker elige proveedor por versión en `src/generate.js`. Para v5, `src/gemini.js`
usa gemini-nano-banana-3 con SVG_LAYERING, 3:2 y 2K. Descarta la previsualización
y convierte el SVG en trazos animables. Si falla no llama a Terra ni a Astra.
GET consulta el dibujo sin generarlo. Solo POST autorizado puede generarlo.
El mosaico se dibuja en SwiftUI y no forma parte del prompt.

## Sinopsis en español

En D1 nueva, aplicar las migraciones de `migrations/` en orden, incluida
`0004_synopsis.sql`, antes de desplegar. La base remota de Zigni ya recibió
0004 el 23 de diciembre de 2026. No hace falta volver a crear la biblioteca.

- GET `/api/books/{workID}/synopsis` devuelve `synopsis` y `sources` o 404.
  Lee `books.synopsis` y los enlaces de `synopsis_sources`; no genera contenido.
- POST sobre la misma ruta exige `PERSONAL_TOKEN`. Recibe título de catálogo,
  autores, texto de Open Library e idioma estimado por el dispositivo. No enviar
  citas del usuario. Devuelve primero el texto guardado si existe.
- El texto marcado como español se almacena sin IA. Para el resto,
  `src/synopsis.js` usa `OPENAI_API_KEY` con `gpt-6.1-terra`. La búsqueda web
  solo se habilita si falta el texto y requiere enlaces de fuentes. La app
  muestra esos enlaces en el dorso. No se guarda una respuesta UNKNOWN.
- `synopsis_jobs` bloquea por obra durante la petición, con caducidad de 90 s.
  Ante 409, el cliente consulta por GET. 422 indica que no se pudo validar
  el resultado. 429 indica cuota agotada. `SYNOPSIS_DAILY_LIMIT` limita los
  intentos de IA por día UTC (50 por defecto), no los tokens ni el coste total.
- La clave de caché local de la ficha usa versión de consulta 7, independiente
  de la revisión del dibujo. D1 guarda todavía una sola sinopsis por obra.
  No habilitar otros idiomas sin separar las claves de caché, bloqueo y datos.

Verificación desde `cloudflare/`: `npm test` usa SQLite y respuestas simuladas.
No hace solicitudes de pago. La prueba de una generación real se deja al usuario.

## Piloto v7 (feature/engraving-v7)

Solo en Debug personal, para OL274505W, OL8996439W y OL36287W. La versión 6 de Astra se mantiene intacta.
GET v7 consulta sin generar; el primer flip sin caché hace POST autorizado. Terra prepara la escena y
GPT Image 2.6 Sunburst genera un JPEG 1536x1024 xhigh. El Worker guarda el resultado en D1 v7.
EngravingTrace en iOS convierte la imagen en vectores locales; la consola muestra el uso devuelto
por ambos modelos en la primera generación. Si falla la conversión no eliminar D1: se puede repetir
sin volver a facturar la imagen. El resto de libros conserva su ruta anterior.

## v8: predeterminada para generación personal

Mismo flujo que v7, con composición más sencilla y menos detalle. Sin lista de títulos.
GET y POST v8 reutilizan ilustraciones existentes (v8 a v4) antes de generar.
Solo el cliente personal pide v8. El resto sigue en v4.

## Portadas editoriales
El catálogo de `editorial/catalog.json` asocia dibujos vectoriales a obras, alias y autores.
No subir esta carpeta al paquete iOS. Para actualizar D1 desde cloudflare:

    node scripts/editorial.js > /private/tmp/zigni-editorial.sql
    npx wrangler d1 execute zigni-library --config wrangler.remote.json --remote --file=/private/tmp/zigni-editorial.sql
    npm run deploy

La importación solo sustituye las filas editoriales indicadas. No borra dibujos de IA.
GET /api/editorial devuelve el catálogo completo, sin enviar títulos del teléfono.
El cliente conserva la última respuesta válida y revalida por ETag al abrir tras una hora.

## Autores
Aplicar 0006_authors.sql y 0007_author_index.sql. GET /api/authors?name=... busca
una persona en Wikidata, prioriza el artículo español y admite inglés. Los perfiles
se cachean siete días en D1. No se envían citas. La tabla authors identifica por QID;
book_authors relaciona obras y personas mediante IDs verificados, no por nombre.
Los enlaces existentes de libros no se infieren del campo de texto books.authors.

GET /api/authors/Q…/portrait solo consulta. POST con token personal o de generación
usa una referencia P18 de Commons de dominio público o CC0 y comparte el contador
diario con los libros. El cliente solo solicita generación en Debug autorizado.
La primera prueba real de edición de imagen se deja al usuario.
