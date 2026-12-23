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

## Prueba de grabados Gemini, rama feature/gmanai

La ejecución Debug con ZIGNI_PERSONAL_TOKEN activo consulta y solicita ilustraciones
con ?v=5 al abrir el dorso. Cada obra sin caché puede consumir saldo de Google.
El Worker usa GEMINI_API_KEY como secreto y Nano Banana 3 con SVG_LAYERING.
Descarta la previsualización, interpreta trazos SVG y guarda solo geometría animable en
D1 v5. Un SVG incompatible o demasiado grande falla sin guardar y sin llamar a Terra.
Las solicitudes sin v=5 conservan Terra v4. Ambas versiones comparten cuota y bloqueo
por obra. La rosa incluida permanece oculta durante la prueba. El Quijote sigue local.
npm test no llama a los modelos. El script npm run banana es una prueba antigua aparte.
