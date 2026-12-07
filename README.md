# Documentos de vehículos

Una página para subir y tener al día los documentos de tus vehículos: permiso de circulación, SOAP, revisión técnica, padrón, seguro y lo que necesites. Te dice qué está vencido, qué vence pronto y qué falta subir.

Hecha con la misma base que la [Libreta de fiado](https://github.com/TheRenadeus/libreta-fiado): un solo `index.html`, sin dependencias, funciona sin internet y con cuenta se ve igual en el computador y en el celular.

- **Vehículos**: busca por patente o nombre; cada tarjeta muestra si está al día, si algo vence pronto o si falta un documento. Al costado, los próximos vencimientos.
- **Cada vehículo**: los documentos habituales siempre a la vista (los que faltan aparecen como «falta»; si no corresponde, «No aplica»). Fotos y PDF adjuntos, que se ven en la misma página.
- **Renovar**: sube la versión nueva; la anterior queda guardada como historial.
- **Fechas sugeridas**: permiso y SOAP al 31 de marzo; revisión técnica y seguro a un año de la emisión. Se pueden cambiar.
- **Por vencer**: lo vencido, lo que vence en 30 días y lo que falta subir, con botón para renovar o subir de inmediato.
- **Calendario**: qué vence cada mes, los próximos 12 meses de un vistazo, y qué ya se renovó.
- **Exportar para Excel** (todo o por mes) y **respaldo** en un archivo `.json` con las fotos y PDF incluidos.
- Las fotos grandes se achican solas (máx. 2200 px) para no gastar espacio. Límite: 15 MB por archivo.

## Activar las cuentas (una sola vez)

Usa el **mismo proyecto de Supabase** que la libreta de fiado: las cuentas son las mismas, pero los datos van en otra tabla y los archivos en otra carpeta.

1. El esquema está en [`supabase/migrations/`](supabase/migrations/): crea la tabla `flotas` y el bucket privado `documentos-vehiculos`, con reglas para que cada cuenta solo vea lo suyo. Con la integración de Supabase con GitHub se aplica solo al llegar a `main`; si no, pegarlo en **SQL Editor** y ejecutarlo.
2. En **Authentication → URL Configuration → Redirect URLs**, agregar `https://therenadeus.github.io/documentos-vehiculos/` (para que los correos de confirmar cuenta y cambiar contraseña vuelvan a esta página y no a la libreta).
3. [`config.js`](config.js) ya tiene la *Project URL* y la clave pública del proyecto. Nunca poner ahí la clave *service_role* / *secret*.

El plan gratis de Supabase trae 1 GB para archivos: alcanza para varios miles de fotos achicadas.

## Cómo se guardan los datos

- La lista de vehículos y documentos: en el navegador (`localStorage`) y, con cuenta, en la tabla `flotas` (un documento por cuenta).
- Las fotos y PDF: en el navegador (IndexedDB) y, con cuenta, en el bucket privado `documentos-vehiculos/<id de la cuenta>/`.
- Cada vehículo y documento lleva la fecha de su último cambio, y lo borrado deja una marca. Al sincronizar se juntan las versiones de cada equipo: gana el cambio más nuevo y lo borrado sigue borrado.
- Si se abre en un equipo nuevo, los archivos se bajan recién cuando se abren, y quedan guardados para verlos sin internet.

Los datos y archivos no están en este repositorio: viven solo en el navegador de cada persona y en su cuenta.
