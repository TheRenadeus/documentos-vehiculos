# Documentos de vehículos

Una página para subir y tener al día los documentos de tus vehículos: permiso de circulación, SOAP, revisión técnica, padrón, seguro y lo que necesites. Te dice qué está vencido, qué vence pronto y qué falta subir.

Hecha con la misma base que la [Libreta de fiado](https://github.com/TheRenadeus/libreta-fiado): un solo `index.html`, sin dependencias, funciona sin internet y con cuenta se ve igual en el computador y en el celular.

- **Vehículos**: busca por patente o nombre; cada tarjeta muestra si está al día, si algo vence pronto o si falta un documento. Al costado, los próximos vencimientos.
- **Cada vehículo**: los documentos habituales siempre a la vista (los que faltan aparecen como «falta»; si no corresponde, «No aplica»). Fotos y PDF adjuntos, que se ven en la misma página.
- **Renovar**: sube la versión nueva; la anterior queda guardada como historial.
- **Fechas sugeridas**: permiso y SOAP al 31 de marzo; revisión técnica y seguro a un año de la emisión. Se pueden cambiar.
- **Por vencer**: lo vencido, lo que vence en 30 días y lo que falta subir, con botón para renovar o subir de inmediato.
- **Calendario**: qué vence cada mes, los próximos 12 meses de un vistazo, y qué ya se renovó.
- **Versión gratis: 1 vehículo por cuenta.** Las cuentas pagadas no tienen límite: se marcan en Supabase → Table Editor → `planes` (una fila con el `user_id` de la cuenta; `pagado_hasta` vacío = sin vencimiento). Si una cuenta gratis ya tenía más vehículos, los conserva pero no puede sumar otros. El servidor lo revisa al guardar y al recibir un traspaso (migración `20261210120000_plan_gratis.sql`).
- **Administrador**: la cuenta que esté en la tabla `admins` tiene la sección «Administración»: indicadores (cuentas, pagadas, activas, vehículos, espacio usado de 1 GB), búsqueda por correo, patente o nota, filtros (pago por vencer, pago vencido, gratis con su vehículo, documentos vencidos, correo sin confirmar, inactivas), orden, exportación a Excel y una ficha por cuenta donde se cambia el plan (atajos +1 mes, +1 año, sin vencimiento) con historial de cambios. No tiene límite de vehículos. Se agrega desde SQL Editor (migraciones `20261210130000_administrador.sql`, `20261210140000_admin_mas_info.sql` y `20261210150000_admin_historial.sql`).
- **Acceso con cuenta**: al abrir la app se pide correo y contraseña (o crear una cuenta) antes de ver cualquier vehículo. Los datos quedan en internet y se ven igual en todos los equipos.
- **Exportar para Excel** (todo o por mes).
- **Avisos por correo**: cada mañana el servidor manda un correo con lo que vence en 30 días, 7 días, mañana o ya venció (cada aviso una sola vez). Se activa siguiendo [`supabase/CORREOS.md`](supabase/CORREOS.md).
- **Entrar sin contraseña**: con un enlace al correo o con Google (el botón aparece cuando Google está activado en Supabase).
- **Avisos en el calendario del teléfono**: un archivo `.ics` con cada vencimiento y alarmas 30 días, 7 días y el día antes.
- **Cerrar sesión limpia el equipo**: si todo ya está en internet, se borra la copia local para que nadie más la vea en ese equipo.
- **Enlace público por vehículo (para tarjeta NFC)**: un enlace secreto de solo lectura (`ver.html#<token>`) que muestra los documentos vigentes con sus fotos y PDF, sin cuenta. Se actualiza solo al renovar. Se elige qué documentos mostrar (el padrón va oculto por defecto), y se puede cambiar o desactivar. En Chrome de Android se graba directo en la tarjeta con el botón «Grabar en tarjeta NFC».
- Las fotos grandes se achican solas (máx. 2200 px) para no gastar espacio. Límite: 15 MB por archivo.
- **Lectura del PDF**: al subir el PDF original (permiso, SOAP, revisión técnica, padrón) se leen solos el vencimiento, la emisión, el número, quién lo emite y los datos del vehículo (marca, modelo, año, color, motor, chasis). Avisa si la patente del PDF no calza o si el PDF es de otro documento. Se lee en el navegador, con pdf.js; no se manda a ningún lado. Las fotos no se leen (eso necesitaría OCR).
- **Dibujo del vehículo**: se arma solo con el tipo (auto, camioneta, SUV, furgón, moto, camión, bus) y el color que vienen en los documentos; aparece en la lista, en el vehículo y en la página de la tarjeta. Se puede corregir en «Editar».
- **Dónde renovar**: lo vencido o lo que falta trae el enlace a la página oficial (ChileAtiende, CMF). En cada vehículo, enlaces para revisar multas impagas y anotaciones vigentes (copia la patente para pegarla).
- **En caso de choque**: la página de la tarjeta tiene un botón con 133, 131 y 132, los pasos a seguir, los datos del SOAP y del seguro, y un contacto de emergencia opcional.
- **Lecturas de la tarjeta**: en «Enlace público / NFC» se ve cuándo se abrió el enlace (solo la hora; no se guarda IP ni quién).
- **Flotas**: conductor a cargo de cada vehículo, enlace para que el conductor mande documentos sin cuenta (`subir.html#<token>`; quedan en una bandeja hasta que el dueño los acepta) e informe para imprimir o guardar como PDF.
- **Traspaso**: al vender, se genera un código de 12 caracteres; el comprador lo escribe en su cuenta y recibe el vehículo con sus documentos y archivos, y la tarjeta NFC pasa a su cuenta.

## Activar las cuentas (una sola vez)

Usa su **propio proyecto de Supabase** (aparte del de la libreta de fiado), con sus propias cuentas de correo y contraseña.

1. En **SQL Editor**, ejecutar en orden los archivos de [`supabase/migrations/`](supabase/migrations/): el primero crea la tabla `flotas` y el bucket privado `documentos-vehiculos`; el segundo, la tabla `publicaciones`, la función `ver_vehiculo` y el bucket público `documentos-publicos` para los enlaces de solo lectura. El tercero agrega el historial de lecturas, el enlace del conductor (tablas `enlaces_conductor` y `envios`, bucket `documentos-entrantes`) y los traspasos (tabla `traspasos`, bucket `traspasos`). Las reglas hacen que cada cuenta solo vea y cambie lo suyo, y que un enlace solo se pueda abrir sabiendo su token.
2. En **Authentication → URL Configuration**, poner como *Site URL* `https://documentos.voxbodwms.com/` (es adonde llevan los correos de confirmar cuenta y de cambiar contraseña).
3. Opcional: en **Authentication → Sign In / Providers → Email**, desactivar *Confirm email* si no se quiere confirmar el correo al crear la cuenta.
4. [`config.js`](config.js) tiene la *Project URL* y la clave pública del proyecto. Nunca poner ahí la clave *secret* / *service_role*.

El plan gratis de Supabase trae 1 GB para archivos: alcanza para varios miles de fotos achicadas.

## Cómo se guardan los datos

- La lista de vehículos y documentos: en el navegador (`localStorage`) y, con cuenta, en la tabla `flotas` (un documento por cuenta).
- Las fotos y PDF: en el navegador (IndexedDB) y, con cuenta, en el bucket privado `documentos-vehiculos/<id de la cuenta>/`.
- Cada vehículo y documento lleva la fecha de su último cambio, y lo borrado deja una marca. Al sincronizar se juntan las versiones de cada equipo: gana el cambio más nuevo y lo borrado sigue borrado.
- Si se abre en un equipo nuevo, los archivos se bajan recién cuando se abren, y quedan guardados para verlos sin internet.

Los datos y archivos no están en este repositorio: viven solo en el navegador de cada persona y en su cuenta.
