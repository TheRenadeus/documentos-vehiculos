// Datos del proyecto de Supabase que guarda los documentos en internet.
// Es el mismo proyecto de la Libreta de fiado: las cuentas (correo y contraseña) son las mismas,
// pero los datos van en otra tabla ("flotas") y los archivos en otro bucket ("documentos-vehiculos").
//   supabaseUrl: la "Project URL", por ejemplo https://abcdefghijkl.supabase.co
//   supabaseKey: la clave pública "anon" o "publishable" (NO la "service_role" ni la "secret").
// La clave pública está hecha para ir en la página: lo que protege los datos son las reglas
// de supabase/esquema.sql (cada cuenta solo puede leer y cambiar lo suyo).
// Si se dejan vacías, la página funciona igual pero guarda solo en el equipo.
window.VEHICULOS_CONFIG = {
  supabaseUrl: 'https://omwxzhxoornberxbamko.supabase.co',
  supabaseKey: 'sb_publishable_G3xvE7nTQ2NVABxg7fM7kA_-1eVkiwH'
};
