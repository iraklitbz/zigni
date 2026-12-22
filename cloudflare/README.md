# Zigni · Prueba de grabados

Worker `zigni-api`, base D1 `zigni-library`. Las rutas GET de salud, ficha y dibujo son públicas. No guardar datos personales en estas tablas.

- `npm test` prueba el Worker con SQLite en memoria y una respuesta simulada. No consume saldo.
- `npm run verify` comprueba la base remota. `npm run setup` crea o reutiliza la base, prepara la configuración ignorada por Git y aplica migraciones. `npm run deploy` publica el Worker.
- `npm run rose` solicita el grabado de OL8996439W. Puede consumir saldo si la versión 1 no existe. El script lee ZIGNI_GENERATION_TOKEN del archivo privado ../../.env.local. El Worker usa los secretos GENERATION_TOKEN y OPENAI_API_KEY. Nunca incluirlos en el cliente.

## Grabados en el iPhone personal

Ejecutar el esquema local zigni desde Xcode en Debug. Su variable ZIGNI_PERSONAL_TOKEN corresponde al secreto PERSONAL_TOKEN del Worker. El esquema queda fuera de Git. Al cambiar de Mac, crear una credencial personal nueva y configurar ambos lados. No usar aquí GENERATION_TOKEN ni OPENAI_API_KEY. Release y los arranques independientes del depurador solo leen grabados existentes.

Al girar una tarjeta se resuelve la obra en Open Library. La app busca el dibujo local y luego consulta GET /api/books/{workID}/illustration. Ante un 404 y una coincidencia de título, la sesión personal puede enviar un POST autorizado con el título, autores y hasta 1800 caracteres de la sinopsis de Open Library. No envía citas. El Quijote conserva su dibujo local.

D1 limita los intentos de modelo a 10 por día UTC en total, incluidos fallos. Las lecturas y los aciertos de caché no consumen cuota. La reserva por obra vence a los cinco minutos. Si el POST devuelve 409, la app comprueba periódicamente si ya existe el dibujo. La descarga puede continuar al cerrar la ficha mientras la app siga activa. El grabado se anima al volver o al recibirse si el anverso ya está visible.

Para probar sin gastar saldo, ejecutar npm test. El test simula el modelo y comprueba la autorización, la concurrencia, el límite y la reutilización del grabado.

## Grabados v2

El modelo identifica una referencia concreta de la historia y escoge un motivo, un entorno y una inclinación del catálogo de src/engraving.js. El Worker calcula curvas y sombreados, valida el resultado y guarda la composición con los trazos. Hay trece motivos y pueden repetirse entre obras. Para ampliar el catálogo, añadir la función del motivo a motifs y ejecutar npm test. Los dibujos ya guardados se conservan.

El nombre de la rosa conserva la versión 1. Para las demás obras se consulta la versión 2 tanto en D1 como en el dispositivo. Los datos de la versión anterior quedan disponibles para recuperación. Al actualizar la app, girar una vez cada tarjeta para descargar el nuevo dibujo.

El catálogo 3 conserva los grabados v2 existentes. Si el modelo no encuentra un motivo apropiado, el Worker devuelve 422 sin guardar un dibujo. La app espera 24 horas antes de volver a intentarlo con el mismo tipo de contexto. Una sinopsis nueva permite reintentar antes si solo se disponía de título y autor. La limpieza local de los dos grabados retirados utiliza huellas de contenido para conservar las demás entradas.

## Diagnóstico de la prueba

Último despliegue verificado el 22 de diciembre de 2026, versión `b9021399-e4b4-447c-854d-5338f3329785` de `zigni-api`. El modelo configurado en `src/generate.js` es `gpt-6-luna`, con esfuerzo de razonamiento `none`. El texto de la sinopsis sirve de contexto para la elección. La composición guardada incluye `subject`, `setting` y `tilt`. Las curvas y los sombreados los genera `src/engraving.js`.

Para consultar el estado desde esta carpeta sin crear dibujos ni llamar al modelo, usar GET o las siguientes consultas de lectura. La consulta D1 requiere configuración remota local y sesión de Wrangler.

```sh
for id in OL1168083W OL3511459W; do
  curl -sS -o /dev/null -w "$id %{http_code}\n" "https://zigni-api.iraklitbz.workers.dev/api/books/$id/illustration?v=2&catalog=3"
done
npx wrangler d1 execute zigni-library --remote --config wrangler.remote.json --command "SELECT work_id, title, version, json_extract(drawing,'$.composition') AS plan FROM books LEFT JOIN book_illustrations USING(work_id) WHERE work_id IN ('OL1168083W','OL3511459W')"
npx wrangler d1 execute zigni-library --remote --config wrangler.remote.json --command "SELECT day, attempts FROM illustration_budget ORDER BY day DESC LIMIT 3"
```

| Resultado | Interpretación |
| --- | --- |
| GET 200 | Existe dibujo compartido. Si el teléfono muestra otro, revisar la copia local por título y por URL. |
| GET 404 | Sin dibujo para la versión activa. Es el estado esperado antes de repetir las dos pruebas. |
| Sin POST tras GET 404 | Revisar ejecución desde Xcode, coincidencia de título, identificación de obra y posible espera tras un 422. |
| POST 401 | Revisar la credencial personal sin imprimirla ni subir el esquema local a Git. |
| POST 409 | Otra solicitud está creando ese grabado. La app vuelve a consultar el resultado. |
| POST 422 | Motivo descartado. La espera local de 24 horas evita gastar en cada giro. |
| POST 429 | Límite diario del Worker alcanzado. El contador cambia de día en UTC. |
| POST 502 | Revisar el error devuelto por el Worker, la respuesta del modelo y la validación de geometría. |

Las dos obras retiradas conservan sus fichas. La eliminación de D1 no borra automáticamente los archivos del iPhone. La limpieza específica de esta sesión está en `RoseStudy.cleanup` y `BookCache.removeDrawings`. Para futuras retiradas conviene diseñar una invalidación remota por obra.
