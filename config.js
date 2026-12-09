// Datos del proyecto de Supabase que guarda los documentos en internet (proyecto propio, aparte de la libreta).
// Se sacan de Supabase → Project Settings → API Keys:
//   supabaseUrl: la "Project URL", por ejemplo https://abcdefghijkl.supabase.co
//   supabaseKey: la clave pública "publishable" o "anon" (NO la "secret" ni la "service_role").
// La clave pública está hecha para ir en la página: lo que protege los datos son las reglas
// de supabase/migrations/ (cada cuenta solo puede leer y cambiar lo suyo).
// Si se dejan vacías, la página funciona igual pero guarda solo en el equipo.
window.VEHICULOS_CONFIG = {
  supabaseUrl: 'https://nsgaqfzuvqlzdlwpfyyh.supabase.co',
  supabaseKey: 'sb_publishable_MucYI_owzEnRAoJFWQnS6g_7vvbI0jX',
  // Para la página de precios (precios.html): número de WhatsApp con código de país, por ejemplo '56912345678'.
  // Si se deja vacío, los botones "Pedir" llevan a la app.
  contacto: { whatsapp: '' },
  // Botón "Entrar con un enlace a mi correo" en la pantalla de acceso. Dejarlo en false hasta configurar el SMTP propio
  // en Supabase (supabase/CORREOS.md, paso 4); si no, el correo no llega y la persona ve un error.
  enlaceCorreo: false
};
