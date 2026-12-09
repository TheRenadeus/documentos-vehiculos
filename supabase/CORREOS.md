# Activar los correos y el acceso con Google

Hay dos tipos de correo. Los dos usan el mismo servicio de correo:

- **Avisos de vencimiento.** Los manda la base de datos cada mañana.
- **Correos para entrar.** Son el enlace de acceso y el de "Olvidé mi contraseña". Los manda Supabase Auth.

El servicio de correo por defecto de Supabase solo entrega a los miembros del proyecto. Para que les llegue a tus clientes, necesitas uno propio.

## 1. Elegir el servicio de correo

| | Resend | Brevo |
|---|---|---|
| Necesita dominio propio | Sí (ej. `midominio.cl`) | No: verificas tu correo como remitente |
| Calidad de entrega | Mejor (con tu dominio) | Buena; con Gmail como remitente puede caer en spam |
| Plan gratuito | Sí | Sí |

**Recomendación.**
- Si tienes o compras un dominio (un `.cl` cuesta poco al año en NIC Chile), usa **Resend**.
- Para partir hoy sin dominio, usa **Brevo**.

**Resend.**
1. Crea una cuenta en resend.com.
2. Entra a **Domains** y agrega tu dominio. Copia los registros DNS que te da donde compraste el dominio y espera a que diga *Verified*.
3. Entra a **API Keys**, crea una clave y cópiala. Empieza con `re_`.

**Brevo.**
1. Crea una cuenta en brevo.com.
2. Entra a **Senders, Domains & Dedicated IPs → Senders** y agrega tu correo como remitente. Confírmalo con el enlace que te llega.
3. Entra a **SMTP & API → API Keys** y crea una clave. Empieza con `xkeysib-`.

> La clave es secreta. No la pegues en la página, en GitHub ni en un chat: solo va en Supabase, como se explica abajo.

## 2. Guardar la clave en Supabase (Vault)

1. Abre Supabase → **Project Settings → Vault** (o **Integrations → Vault**).
2. Toca **Add new secret**.
3. En **Name**, escribe exactamente: `avisos_api_key`.
4. En **Secret**, pega la clave del paso 1.

## 3. Instalar los avisos

1. Abre Supabase → **SQL Editor**.
2. Pega completo el archivo `supabase/migrations/20261209120000_avisos_correo.sql`.
3. Ejecútalo con **Run**. Si aparece un aviso de "operación destructiva", confírmalo: el archivo solo crea tablas y funciones nuevas.
4. En el mismo SQL Editor, configura el remitente con esto (cambia el correo):

```sql
insert into public.avisos_config (id, proveedor, remitente)
values (1, 'resend', 'avisos@midominio.cl')        -- con Brevo: 'brevo' y tu correo verificado
on conflict (id) do update set proveedor = excluded.proveedor, remitente = excluded.remitente, activo = true;
```

Los avisos salen todos los días a las 12:00 UTC: las 9:00 en Chile en verano y las 8:00 en invierno.

Cada documento se avisa una sola vez en cada momento:
- 30 días antes
- 7 días antes
- el día anterior
- cuando vence

Cada persona puede desactivar los avisos en la app, en **Cuenta → Avisos por correo**.

**Probar.**
1. Entra a la app y abre **Cuenta → Avisos por correo**.
2. Toca **Enviarme un correo de prueba**.

Si no llega, revisa lo que respondió el servicio de correo con esta consulta en el SQL Editor:

```sql
select created, status_code, content from net._http_response order by created desc limit 5;
```

## 4. Correos para entrar (enlace de acceso y recuperar contraseña)

1. Abre Supabase → **Authentication → Emails → SMTP Settings**.
2. Activa **Enable Custom SMTP**.
3. Completa los datos según tu servicio:
   - **Resend:**
     - Host: `smtp.resend.com`
     - Puerto: `465`
     - Usuario: `resend`
     - Contraseña: la clave `re_…`
     - Remitente: el mismo del paso 3
   - **Brevo:**
     - Host: `smtp-relay.brevo.com`
     - Puerto: `587`
     - Usuario y contraseña: los que muestra Brevo en **SMTP & API → SMTP** (es una "SMTP key", distinta de la API key)
     - Remitente: tu correo verificado

Revisa también **Authentication → URL Configuration**:
- **Site URL:** `https://therenadeus.github.io/documentos-vehiculos/`
- **Redirect URLs:** agrega esa misma dirección.

**Mostrar el botón del enlace en la app.** El botón "Entrar con un enlace a mi correo" está escondido hasta que este paso funcione.
1. Prueba primero que el correo llega: en la app, toca "Olvidé mi contraseña" con tu correo.
2. Si te llega, abre `config.js` en GitHub y cambia `enlaceCorreo: false` por `enlaceCorreo: true`.

**Plantilla del enlace de acceso en español.**
1. Abre **Authentication → Emails → Templates → Magic Link**.
2. En **Subject**, escribe: `Tu enlace para entrar`
3. En el cuerpo, pega:

```html
<h2>Entrar a Documentos de vehículos</h2>
<p>Toca el botón para entrar. El enlace sirve una sola vez y vence en una hora.</p>
<p><a href="{{ .ConfirmationURL }}" style="display:inline-block;background:#2457C2;color:#fff;padding:12px 18px;border-radius:12px;text-decoration:none;font-weight:700">Entrar</a></p>
<p style="color:#566570;font-size:13px">Si no pediste este correo, ignóralo.</p>
```

## 5. Entrar con Google

1. En **console.cloud.google.com**, crea un proyecto o usa uno existente.
2. Abre **APIs y servicios → Pantalla de consentimiento de OAuth**:
   - Tipo: Externo.
   - Nombre de la app: "Documentos de vehículos".
   - Agrega tu correo de soporte.
   - Publícala para que cualquiera pueda entrar.
3. Abre **APIs y servicios → Credenciales → Crear credenciales → ID de cliente de OAuth**:
   - Tipo: **Aplicación web**.
   - En **URI de redireccionamiento autorizados**, agrega: `https://nsgaqfzuvqlzdlwpfyyh.supabase.co/auth/v1/callback`
   - Copia el **ID de cliente** y el **secreto**.
4. En Supabase, abre **Authentication → Sign In / Providers → Google**:
   - Actívalo.
   - Pega el ID de cliente y el secreto.
   - Guarda.

No hay que cambiar nada en la app: el botón **Continuar con Google** aparece solo cuando Google está activado en Supabase.
