// Partes que comparten la app (index.html), la vista pública (ver.html) y la página del conductor (subir.html):
//  * el dibujo del vehículo según su tipo y color (se arma solo con los datos de los documentos), y
//  * la lectura de los PDF: fechas, número, patente, quién lo emite y los datos del vehículo.
// Todo corre en el navegador: los PDF no se mandan a ningún lado para leerlos.
window.DV = (() => {
  const sinTildes = s => String(s || '').normalize('NFD').replace(/[̀-ͯ]/g, '').toLowerCase();
  const pad = n => String(n).padStart(2, '0');

  // ---------- colores del padrón ----------
  const COLORES = [
    ['blanc', '#F2F2EE'], ['perla', '#ECE9E0'], ['negr', '#202428'], ['grafito', '#4A5057'], ['plom', '#7B8389'], ['gris', '#8C9399'],
    ['plat', '#C3C8CD'], ['roj', '#C0322B'], ['burdeo', '#6E1F2A'], ['granate', '#6E1F2A'], ['vino', '#6E1F2A'], ['azul', '#2B55A6'],
    ['celeste', '#78B4DE'], ['calipso', '#1E9C9C'], ['turquesa', '#1E9C9C'], ['verde', '#2E7A4B'], ['amarill', '#E4B624'],
    ['naranj', '#E07A23'], ['cafe', '#6C4A31'], ['marron', '#6C4A31'], ['chocolate', '#5A3A26'], ['beige', '#D8C6A2'],
    ['champa', '#D6C49E'], ['arena', '#CDBB93'], ['dorad', '#C8A24A'], ['ocre', '#B88A2E'], ['morad', '#62458F'],
    ['violeta', '#62458F'], ['lila', '#9C86C4'], ['rosad', '#E38FA6'], ['fucsia', '#C2347A'], ['bronce', '#8C6239'], ['cobre', '#A0582E'],
  ];
  function colorHex(nombre) {
    for (const w of sinTildes(nombre).split(/[^a-z]+/)) for (const [k, hex] of COLORES) if (w.startsWith(k)) return hex;
    return null;
  }
  const rgb = h => [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16));
  const mezclar = (h, con, k) => '#' + rgb(h).map((c, i) => pad(Math.round(c + (rgb(con)[i] - c) * k).toString(16))).join('');
  const luz = h => { const [r, g, b] = rgb(h).map(c => c / 255); return 0.2126 * r + 0.7152 * g + 0.0722 * b; };

  // ---------- tipo de vehículo ----------
  const TIPOS = [['auto', 'Auto'], ['camioneta', 'Camioneta'], ['suv', 'SUV / jeep'], ['furgon', 'Furgón'], ['moto', 'Moto'], ['camion', 'Camión'], ['bus', 'Bus / minibús']];
  const MODELOS = {
    camioneta: 'hilux l200 navara frontier np300 ranger d-max dmax amarok bt-50 bt50 hunter tunland wingle poer strada saveiro montana t60 t90 colorado silverado f-150 f150 ram 700 1500 gladiator alaskan musso landtrek toro oroch triton tacoma tundra s10 luv cannon kavak',
    suv: 'rav4 rav-4 cr-v crv hr-v hrv wr-v tucson sportage x-trail xtrail outlander santa fe sorento 4runner fortuner prado land cruiser creta kona jimny vitara grand duster captur kicks qashqai jolion h6 h2 tiguan t-cross taos compass renegade cherokee cx-5 cx5 cx-3 cx-30 cx-50 tiggo territory explorer everest pajero montero forester xv outback rush raize corolla cross seltos sonet venue tracker groove captiva trailblazer ecosport bronco arona ateca x1 x3 x5 q3 q5 gla glc 2008 3008 5008 c3 aircross koleos arkana song yuan atto tank dashing x70 cs35 cs55 uni-t',
    furgon: 'sprinter h-1 h1 staria hiace master transit boxer ducato jumper partner berlingo kangoo expert jumpy vito crafter porter carry nv350 urvan grand starex starex van k2700 v80 cargo ec35 ev30',
    camion: 'npr nqr nmr frr fvr canter atego actros accelo axor fh fm fmx vm cargo constellation delivery aumark auman 300 500 dutro 816 916 1016 cascadia',
    bus: 'bus minibus marcopolo caio volare coaster rosa county',
  };
  const MARCAS_MOTO = 'yamaha kawasaki ktm bajaj harley-davidson harley royal enfield benelli keeway ducati vespa piaggio zontes loncin tvs hero motomel um voge cfmoto cf moto italika takasaki zongshen husqvarna triumph aprilia';
  const MARCAS_CAMION = 'hino scania freightliner kenworth international mack iveco volvo trucks sinotruk howo shacman';
  function tipoDesdeTexto(t) {
    const s = ' ' + sinTildes(t) + ' ';
    if (/motocicleta|\bmoto\b|motoneta|scooter|cuatrimoto/.test(s)) return 'moto';
    if (/tracto|\bcamion\b|camion simple|chasis cabina/.test(s)) return 'camion';
    if (/camioneta|pick ?up/.test(s)) return 'camioneta';
    if (/station|\bjeep\b|todo terreno|\bsuv\b/.test(s)) return 'suv';
    if (/furgon|\bvan\b|furgoneta/.test(s)) return 'furgon';
    if (/minibus|\bbus\b|microbus/.test(s)) return 'bus';
    if (/automovil|sedan|hatch|coupe|\bauto\b/.test(s)) return 'auto';
    return '';
  }
  function tipoDesdeModelo(marca, modelo) {
    const ma = sinTildes(marca), mo = ' ' + sinTildes(modelo) + ' ';
    if (MARCAS_MOTO.split(' ').some(m => ma === m || ma.startsWith(m + ' '))) return 'moto';
    if (MARCAS_CAMION.split(' ').some(m => ma === m)) return 'camion';
    for (const [tipo, lista] of Object.entries(MODELOS)) {
      for (const m of lista.split(' ')) if (new RegExp(`[\\s(]${m.replace(/[-.]/g, '\\$&')}[\\s,)]`).test(mo)) return tipo;
    }
    if (ma === 'honda' && /\b(cb|xr|crf|cg|nc|cbr|wave|navi|pcx|xre|nxr|biz)\s?\d*/.test(mo)) return 'moto';
    if (ma === 'suzuki' && /\b(gn|gsx|dr|v-?strom|gixxer|an|burgman)\b/.test(mo)) return 'moto';
    return '';
  }

  // ---------- dibujo de costado (mira a la derecha) ----------
  // Es una ilustración simple: tipo de carrocería y color del padrón, nada más. No pretende ser el modelo exacto.
  function dibujo(f, o = {}) {
    f = f || {};
    const base = colorHex(f.color) || '#AEB6BC';
    const borde = mezclar(base, '#000000', luz(base) > 0.6 ? 0.42 : 0.3);
    const brillo = mezclar(base, '#FFFFFF', 0.28);
    const vidrio = luz(base) < 0.25 ? '#8FA3B0' : '#26343D';
    const tipo = TIPOS.some(t => t[0] === f.tipo) ? f.tipo : 'auto';
    const rueda = (x, y, r) => `<circle cx="${x}" cy="${y}" r="${r + 1.6}" fill="#11161A" opacity=".18"/><circle cx="${x}" cy="${y}" r="${r}" fill="#1D2328"/><circle cx="${x}" cy="${y}" r="${(r * 0.45).toFixed(1)}" fill="#C9CFD3"/><circle cx="${x}" cy="${y}" r="${(r * 0.16).toFixed(1)}" fill="#59636A"/>`;
    const cuerpo = d => `<path d="${d}" fill="${base}" stroke="${borde}" stroke-width="1.4" stroke-linejoin="round"/>`;
    const vid = d => `<path d="${d}" fill="${vidrio}"/>`;
    const faro = (x, y) => `<rect x="${x}" y="${y}" width="5" height="3" rx="1.2" fill="#FFF3C4" stroke="${borde}" stroke-width=".6"/>`;
    const luzT = (x, y) => `<rect x="${x}" y="${y}" width="3" height="3.4" rx="1" fill="#D8463B"/>`;
    let s = '';
    if (tipo === 'auto') {
      s = cuerpo('M8 44 V36 Q8 31 14 30 L32 28 L44 19 Q47 16.5 52 16.5 H76 Q81 16.5 85 19.5 L96 28 L108 30 Q113 31 113 36 V44 Q113 46 110 46 H11 Q8 46 8 44 Z')
        + vid('M36 28 L45.5 20 H61 V28 Z') + vid('M64 28 V20 H78 Q81.5 20 84 22 L91 28 Z')
        + `<path d="M12 35 H110" stroke="${brillo}" stroke-width="1.2" opacity=".8"/>` + faro(106, 32) + luzT(8.5, 32.5)
        + rueda(30, 45, 8) + rueda(92, 45, 8);
    } else if (tipo === 'camioneta') {
      s = cuerpo('M6 45 V30 H50 L56 18 Q58 15.5 62 15.5 H80 Q84 15.5 86.5 18.5 L95 29 L108 31 Q114 32 114 37 V45 Q114 47 111 47 H9 Q6 47 6 45 Z')
        + vid('M57 29 L62 19 H72 V29 Z') + vid('M75 29 V19 H81.5 Q84 19 85.5 21 L91.5 29 Z')
        + `<path d="M8 33 H48" stroke="${borde}" stroke-width="1" opacity=".55"/><path d="M50 30 V45" stroke="${borde}" stroke-width="1" opacity=".5"/>`
        + faro(107, 33) + luzT(6.5, 32) + rueda(27, 46, 9) + rueda(93, 46, 9);
    } else if (tipo === 'suv') {
      s = cuerpo('M7 45 V24 Q7 15.5 14 15 H78 Q83 15 86.5 18.5 L96 28 L108 30 Q114 31 114 37 V45 Q114 47 111 47 H10 Q7 47 7 45 Z')
        + vid('M13 28 V19 H34 V28 Z') + vid('M37 28 V19 H58 V28 Z') + vid('M61 28 V19 H79.5 Q82.5 19 84.5 21 L91 28 Z')
        + `<path d="M11 13.5 H70" stroke="${borde}" stroke-width="1.6" stroke-linecap="round"/>`
        + faro(107, 32) + luzT(7.5, 30) + rueda(29, 46, 9) + rueda(93, 46, 9);
    } else if (tipo === 'furgon') {
      s = cuerpo('M6 46 V14 Q6 9 12 9 H84 Q90 9 93 13 L104 28 L110 30 Q114 31 114 36 V46 Q114 48 111 48 H9 Q6 48 6 46 Z')
        + vid('M64 26 V14 H82 V26 Z') + vid('M86 28 V14 H89.5 Q92 14 93.5 16 L101.5 28 Z')
        + `<path d="M60 12 V44 M40 12 V44" stroke="${borde}" stroke-width="1" opacity=".45"/>`
        + faro(108, 32) + luzT(6.5, 30) + rueda(26, 47, 8.5) + rueda(94, 47, 8.5);
    } else if (tipo === 'camion') {
      s = `<rect x="4" y="6" width="70" height="38" rx="2.5" fill="#E9ECEA" stroke="#7E878C" stroke-width="1.4"/>`
        + `<path d="M4 39 H74" stroke="#7E878C" stroke-width="1"/>`
        + cuerpo('M76 45 V14 Q76 10.5 80 10.5 H96 Q100 10.5 102 14.5 L110 28 Q114 30 114 35 V45 Q114 47 111 47 H78 Q76 47 76 45 Z')
        + vid('M80 26 V15 H96 Q98 15 99 17 L104.5 26 Z') + `<rect x="71" y="40" width="7" height="4" fill="#3A4247"/>`
        + faro(108, 33) + luzT(4.5, 34) + rueda(18, 47, 8.5) + rueda(36, 47, 8.5) + rueda(98, 47, 8.5);
    } else if (tipo === 'bus') {
      s = cuerpo('M4 45 V11 Q4 6 9 6 H107 Q114 6 115 12 V45 Q115 47 112 47 H7 Q4 47 4 45 Z')
        + [10, 28, 46, 64, 82].map(x => vid(`M${x} 24 V12 H${x + 15} V24 Z`)).join('') + vid('M101 30 V12 H109 Q112 12 112.5 15 V30 Z')
        + `<path d="M6 30 H98" stroke="${brillo}" stroke-width="2" opacity=".9"/>` + faro(108.5, 38) + luzT(4.5, 36)
        + rueda(24, 46, 8.5) + rueda(94, 46, 8.5);
    } else {   // moto
      s = rueda(28, 44, 11) + rueda(92, 44, 11)
        + `<path d="M28 44 L46 32 L64 42 M46 32 L60 30 L84 22 M92 44 L85 20" stroke="#3A4247" stroke-width="3" fill="none" stroke-linecap="round" stroke-linejoin="round"/>`
        + `<rect x="50" y="32" width="16" height="10" rx="2" fill="#4A545B"/>`
        + cuerpo('M44 30 Q47 21 60 21 H70 Q77 21 79 26 L74 30 Z') + cuerpo('M26 27 Q34 23 46 25.5 L44 30 H30 Q25.5 30 26 27 Z')
        + `<path d="M80 17 L88 15.5" stroke="#3A4247" stroke-width="2.6" stroke-linecap="round"/>` + faro(85, 21);
    }
    const sombra = `<ellipse cx="60" cy="${tipo === 'moto' ? 55 : 54}" rx="${tipo === 'moto' ? 40 : 54}" ry="2.6" fill="#000" opacity=".12"/>`;
    const etiqueta = String(o.alt || '').replace(/[<>&"]/g, '');
    return `<svg viewBox="0 0 120 60" ${o.clase ? `class="${o.clase}"` : ''} role="img" aria-label="${etiqueta || 'Dibujo del vehículo'}" xmlns="http://www.w3.org/2000/svg">${sombra}${s}</svg>`;
  }

  // ---------- leer PDF (pdf.js, incluido en vendor/) ----------
  let pdfjs = null;
  function cargarPdfjs() {
    return pdfjs || (pdfjs = new Promise((res, rej) => {
      if (window.pdfjsLib) return res(window.pdfjsLib);
      const sc = document.createElement('script'); sc.src = 'vendor/pdfjs/pdf.min.js';
      sc.onload = () => { window.pdfjsLib.GlobalWorkerOptions.workerSrc = 'vendor/pdfjs/pdf.worker.min.js'; res(window.pdfjsLib); };
      sc.onerror = () => { pdfjs = null; rej(new Error('No se pudo cargar el lector de PDF')); };
      document.head.append(sc);
    }));
  }
  // Texto del PDF por líneas (agrupando por altura). Se saltan los textos girados, como las marcas de agua.
  async function textoPdf(blob, maxPag = 3) {
    const lib = await cargarPdfjs();
    const doc = await lib.getDocument({ data: new Uint8Array(await blob.arrayBuffer()), isEvalSupported: false }).promise;
    const lineas = [];
    for (let i = 1; i <= Math.min(doc.numPages, maxPag); i++) {
      const pag = await doc.getPage(i);
      const tc = await pag.getTextContent();
      const filas = [];
      for (const it of tc.items) {
        if (!it.str || !it.str.trim()) continue;
        const [a, b, c, , x, y] = it.transform;
        if (Math.abs(b) > 0.01 || Math.abs(c) > 0.01 || a <= 0) continue;
        let f = filas.find(r => Math.abs(r.y - y) < 2.5);
        if (!f) filas.push(f = { y, items: [] });
        f.items.push({ x, s: it.str });
      }
      filas.sort((p, q) => q.y - p.y);
      for (const f of filas) lineas.push(f.items.sort((p, q) => p.x - q.x).map(z => z.s).join(' ').replace(/\s+/g, ' ').trim());
    }
    doc.destroy && doc.destroy();
    return lineas.filter(Boolean).join('\n');
  }

  // ---------- entender el texto ----------
  const MESES = { ene: 1, feb: 2, mar: 3, abr: 4, may: 5, jun: 6, jul: 7, ago: 8, sep: 9, set: 9, oct: 10, nov: 11, dic: 12 };
  const ymd = (y, m, d) => {
    y = Number(y); m = Number(m); d = Number(d);
    if (y < 1980 || y > 2100 || m < 1 || m > 12 || d < 1 || d > 31) return '';
    const f = new Date(y, m - 1, d); if (f.getMonth() !== m - 1) return '';
    return `${y}-${pad(m)}-${pad(d)}`;
  };
  function fechas(t) {
    const out = [];
    const add = (i, len, f) => { if (f && !out.some(o => i < o.i + o.len && o.i < i + len)) out.push({ i, len, f }); };
    let m;
    const largo = /(\d{1,2})\s+de\s+(enero|febrero|marzo|abril|mayo|junio|julio|agosto|septiembre|setiembre|octubre|noviembre|diciembre)\s+(?:de|del)\s+(\d{4})/gi;
    while ((m = largo.exec(t))) add(m.index, m[0].length, ymd(m[3], MESES[sinTildes(m[2]).slice(0, 3)], m[1]));
    const corto = /\b(\d{1,2})[\s\-\/.]+(ene|feb|mar|abr|may|jun|jul|ago|sep|set|oct|nov|dic)[a-z]*\.?[\s\-\/.]+(\d{4})\b/gi;
    while ((m = corto.exec(t))) add(m.index, m[0].length, ymd(m[3], MESES[m[2].toLowerCase()], m[1]));
    const iso = /\b(\d{4})-(\d{2})-(\d{2})\b/g;
    while ((m = iso.exec(t))) add(m.index, m[0].length, ymd(m[1], m[2], m[3]));
    const num = /\b(\d{1,2})[\/\-.](\d{1,2})[\/\-.](\d{4})\b/g;
    while ((m = num.exec(t))) add(m.index, m[0].length, ymd(m[3], m[2], m[1]));
    return out.sort((a, b) => a.i - b.i);
  }
  const ET_VENCE = /(v[aá]lid[oa]\s+hasta|vigente\s+hasta|vigencia\s+hasta|fin\s+de\s+(?:la\s+)?vigencia|t[eé]rmino(?:\s+de\s+(?:la\s+)?vigencia)?|fecha\s+de\s+vencimiento|vencimiento|vence|hasta|pr[oó]xima\s+revisi[oó]n|pr[oó]ximo\s+control)/gi;
  const ET_EMISION = /(fecha\s+de\s+pago|pagad[oa]\s+el|fecha\s+de\s+emisi[oó]n|emisi[oó]n|emitid[oa]|inicio\s+de\s+(?:la\s+)?vigencia|vigencia\s+desde|vigente\s+desde|desde|fecha\s+de\s+revisi[oó]n|fecha\s+de\s+inspecci[oó]n|fecha\s+de\s+inscripci[oó]n|fecha\s+de\s+adquisici[oó]n)/gi;
  function ultimaEtiqueta(re, txt) { let m, fin = -1, cual = ''; re.lastIndex = 0; while ((m = re.exec(txt))) { fin = m.index + m[0].length; cual = m[0]; } return { fin, cual }; }

  const TIPOS_DOC = [
    ['soap', /seguro\s+obligatorio|\bsoap\b|ley\s+(?:n[°º.]?\s*)?18\.?490/i],
    ['permiso', /permiso\s+de\s+circulaci[oó]n/i],
    ['revision', /revisi[oó]n\s+t[eé]cnica|certificado\s+de\s+revisi[oó]n|planta\s+de\s+revisi[oó]n/i],
    ['padron', /certificado\s+de\s+inscripci[oó]n|padr[oó]n|registro\s+(?:nacional\s+)?de\s+veh[ií]culos\s+motorizados/i],
    ['seguro', /p[oó]liza\s+de\s+seguro|seguro\s+(?:automotriz|de\s+veh[ií]culo|full|todo\s+riesgo)/i],
  ];
  const INFORMES = [
    ['Autofact', /\bautofact\b/i],
    ['informe del vehículo', /\binforme\s+(?:hist[oó]rico\s+)?(?:del\s+)?veh[ií]culo\b|\bhistorial\s+de\s+propietarios\b/i],
  ];
  const ASEGURADORAS = 'BCI Seguros|HDI|Mapfre|Sura|Liberty|Zurich|Chubb|Consorcio|Reale|Renta Nacional|FID|Southbridge|Orion|Unnio|Mutual de Seguros|AXA|Penta|BNP|Cardif|Falabella|Ripley|Bice|Continental|Contempora|Assurant|Suramericana';
  const MARCAS = 'Toyota|Nissan|Chevrolet|Hyundai|Kia|Suzuki|Mazda|Mitsubishi|Ford|Peugeot|Renault|Volkswagen|VW|Subaru|Honda|Chery|MG|Great Wall|Haval|JAC|Changan|Citro[eë]n|Fiat|Jeep|RAM|Dodge|BMW|Mercedes[- ]Benz|Mercedes|Audi|Volvo|Opel|SsangYong|KGM|Maxus|BYD|Geely|DFSK|Foton|JMC|Isuzu|Hino|Mahindra|Tata|Skoda|Seat|Cupra|Mini|Lexus|Land Rover|Porsche|Jetour|Omoda|GAC|Dongfeng|Baic|Kaiyi|Exeed|FAW|Iveco|Scania|Freightliner|Kenworth|Yamaha|Kawasaki|KTM|Bajaj|Harley[- ]Davidson|Royal Enfield|Benelli|Keeway|Ducati|Vespa|Piaggio|Zontes|Lifan|Loncin|TVS|Hero|Motomel|Voge|CFMoto|Takasaki|Shineray|Brilliance|Lifan|Samsung|Daewoo|SEAT|Alfa Romeo|Jaguar|Tesla|Zotye|Hafei|Chana|Zx Auto|ZNA|Karry|Kyc|Sinotruk|Shacman|Howo';
  const RE_VEH = new RegExp(`\\b(${MARCAS})\\s+([A-Za-z0-9][A-Za-z0-9\\-\\.\\/ ]{0,30}?)\\s+((?:19|20)\\d{2})\\b(?:\\s*,\\s*([A-Za-zÁÉÍÓÚÑáéíóúñ ]{3,25}))?`, 'i');
  const CORTE = /\s+(?:modelo|a[ñn]o|color|tipo|n[°º]|nro|marca|motor|chasis|vin|serie|combustible|ppu|patente|propietario|rut|peso|carga|asientos|puertas|cilindrada)\b.*$/i;
  const limpio = s => String(s || '').replace(CORTE, '').replace(/[\s:;,.\-]+$/, '').replace(/^[\s:;\-]+/, '').trim();
  const titulo = s => s.toLowerCase().replace(/(^|[\s\-])([a-záéíóúñ])/g, (m, a, b) => a + b.toUpperCase());
  const busca = (re, t) => { const m = re.exec(t); return m ? limpio(m[1]) : ''; };

  function analizar(texto) {
    const t = String(texto || '');
    const r = { tipo: '', vence: '', emision: '', numero: '', patente: '', emisor: '', ficha: {} };
    if (!t.trim()) return r;
    // informes que resumen el vehículo (Autofact y parecidos): nombran el permiso, la revisión, etc., pero no son ninguno.
    // De ellos solo sirven la patente y los datos del vehículo; sus fechas son las del informe.
    const inf = INFORMES.find(([, re]) => re.test(t));
    if (inf) r.informe = inf[0];
    // qué documento es: el primero que aparece (el título va arriba)
    let mejor = Infinity;
    if (!inf) for (const [id, re] of TIPOS_DOC) { const m = re.exec(t); if (m && m.index < mejor) { mejor = m.index; r.tipo = id; } }
    // fechas, según la etiqueta más cercana antes de cada una
    const fs = fechas(t), vence = [], emision = [], sueltas = [];
    fs.forEach((x, k) => {
      // la etiqueta tiene que estar entre la fecha anterior y esta; si no hay, se mira justo después (hay PDF que ponen el valor primero)
      const desde = k ? fs[k - 1].i + fs[k - 1].len : 0;
      let antes = t.slice(Math.max(desde, x.i - 90), x.i);
      let v = ultimaEtiqueta(ET_VENCE, antes), e = ultimaEtiqueta(ET_EMISION, antes);
      if (v.fin < 0 && e.fin < 0) {
        const fin = x.i + x.len, hasta = k < fs.length - 1 ? fs[k + 1].i : t.length;
        antes = t.slice(fin, Math.min(hasta, fin + 30)).replace(/^[\s\S]*?(?=[A-Za-zÁÉÍÓÚáéíóú]{3})/, '');
        const pv = ET_VENCE.exec((ET_VENCE.lastIndex = 0, antes)), pe = ET_EMISION.exec((ET_EMISION.lastIndex = 0, antes));
        v = { fin: pv && pv.index === 0 ? 1 : -1, cual: pv ? pv[0] : '' };
        e = { fin: pe && pe.index === 0 ? 1 : -1, cual: pe ? pe[0] : '' };
        if (v.fin > 0 && e.fin > 0) e.fin = -1;
      }
      if (v.fin < 0 && e.fin < 0) sueltas.push(x.f);
      else if (v.fin > e.fin) vence.push(x.f);
      else emision.push({ f: x.f, emi: /emisi/i.test(e.cual) });
    });
    if (vence.length) r.vence = vence.sort().at(-1);
    if (emision.length) r.emision = (emision.find(x => x.emi) || emision[0]).f;
    if (!r.vence && !r.emision && sueltas.length) {
      const ord = [...sueltas].sort();
      const hoy = new Date().toISOString().slice(0, 10);
      if (ord.length > 1) { r.emision = ord[0]; r.vence = ord.at(-1); }
      else if (ord[0] > hoy) r.vence = ord[0]; else r.emision = ord[0];
    }
    if (r.tipo === 'padron') r.vence = '';
    if (r.vence && r.emision && r.vence < r.emision) r.vence = '';
    if (inf) r.vence = r.emision = '';
    // número o folio (con al menos un dígito)
    const NUMS = r.tipo === 'padron'
      // el padrón / CAV trae también la póliza del SOAP: su número es el folio del certificado
      ? [/folio\s*[:#]?\s*([A-Z0-9]*\d[A-Z0-9\-]{3,30})/i,
         /(?:n[°º]\.?|nro\.?|n[uú]mero)\s*(?:de\s+)?(?:certificado|documento)\s*[:#]?\s*([A-Z0-9][A-Z0-9\-\/.]{2,30})/i]
      : [/(?:n[°º]\.?|nro\.?|n[uú]mero)\s*(?:de\s+)?(?:la\s+)?(?:permiso|p[oó]liza|folio|certificado|documento|comprobante)\s*[:#]?\s*([A-Z0-9][A-Z0-9\-\/.]{2,30})/i,
         /(?:p[oó]liza|folio|certificado)\s*(?:n[°º]\.?|nro\.?)?\s*[:#]?\s*([A-Z0-9]*\d[A-Z0-9\-\/.]{2,30})/i];
    if (!inf) for (const re of NUMS) { const m = re.exec(t); if (m && /\d/.test(m[1])) { r.numero = m[1].replace(/[.\-\/]+$/, ''); break; } }
    // patente
    const PAT = '([A-Z]{2}[\\s·.\\-]?[A-Z]{2}[\\s·.\\-]?\\d{2}|[A-Z]{2}[\\s·.\\-]?\\d{2}[\\s·.\\-]?\\d{2}|[A-Z]{3}[\\s·.\\-]?\\d{2,3})';
    let m = new RegExp(`(?:patente|p\\.?p\\.?u\\.?|placa(?:\\s+patente)?(?:\\s+[uú]nica)?)\\s*[:#]?\\s*${PAT}`, 'i').exec(t)
      || /\b([B-DF-HJ-LP-TV-Z]{2}[\s·.\-]?[B-DF-HJ-LP-TV-Z]{2}[\s·.\-]?\d{2})\b/.exec(t);
    if (m) r.patente = m[1].toUpperCase().replace(/[^A-Z0-9]/g, '');
    // quién lo emite
    const lineas = t.split('\n').map(s => s.trim()).filter(Boolean);
    const muni = /((?:ilustre\s+)?municipalidad\s+de\s+[A-Za-zÁÉÍÓÚÑáéíóúñ .]{2,40})/i.exec(t);
    const aseg = new RegExp(`\\b(${ASEGURADORAS})\\b[^\\n]{0,40}`, 'i').exec(t);
    const planta = /planta(?:\s+de\s+revisi[oó]n\s+t[eé]cnica)?\s*[:\-]\s*([^\n]{3,60})/i.exec(t);
    if (inf) r.emisor = '';
    else if (r.tipo === 'permiso' && muni) r.emisor = limpio(muni[1]);
    else if ((r.tipo === 'soap' || r.tipo === 'seguro') && aseg) r.emisor = limpio(aseg[0]);
    else if ((r.tipo === 'soap' || r.tipo === 'seguro')) {
      const l = lineas.find(s => /(seguros|s\.\s?a\.|aseguradora|compa[nñ][ií]a)/i.test(s) && !/obligatorio|p[oó]liza|prima|vigencia|\bsoap\b/i.test(s) && s.length < 80);
      if (l) r.emisor = l;
    } else if (r.tipo === 'revision' && planta) r.emisor = limpio(planta[1]);
    // "Registro Civil" puede venir partido ("SERVICIO DE REGISTRO … / CIVIL E IDENTIFICACIÓN") o como registrocivil.gob.cl
    else if (r.tipo === 'padron') r.emisor = /registro\s*civil|servicio\s+de\s+registro\b|\bSRCeI\b/i.test(t) ? 'Registro Civil' : '';
    else if (muni) r.emisor = limpio(muni[1]);
    // datos del vehículo (el padrón los trae con etiqueta; los demás suelen traer "Marca Modelo Año, color")
    const f = r.ficha;
    f.marca = busca(/\bmarca\s*[:\-]?\s*([^\n]{2,30})/i, t);
    f.modelo = busca(/\bmodelo\s*[:\-]?\s*([^\n]{1,40})/i, t);
    f.anio = busca(/\ba[ñn]o(?:\s+de\s+fabricaci[oó]n)?\s*[:\-]?\s*((?:19|20)\d{2})\b/i, t);
    f.color = busca(/\bcolor\s*[:\-]?\s*([A-Za-zÁÉÍÓÚÑáéíóúñ ]{3,30})/i, t);
    // el n° de motor puede traer un espacio ("CWS 563899"); la segunda parte tiene que llevar un dígito para no tomar la palabra siguiente
    f.motor = busca(/(?:n[°º]\.?|nro\.?|n[uú]mero)\s*(?:de\s+)?motor\s*[:\-]?\s*([A-Z0-9][A-Z0-9\-]{1,25}(?:[ ](?=[A-Z0-9\-]*\d)[A-Z0-9\-]{2,20})?)/i, t);
    if (f.motor.replace(/\s/g, '').length < 4) f.motor = '';
    f.chasis = busca(/(?:n[°º]\.?|nro\.?|n[uú]mero)\s*(?:de\s+)?(?:chasis|chassis|vin|serie)\s*[:\-]?\s*([A-Z0-9][A-Z0-9\-]{5,25})/i, t);
    const tv = /tipo(?:\s+de)?\s+veh[ií]culo\s*[:\-]?\s*([A-ZÁÉÍÓÚÑa-záéíóúñ ]{3,25})/i.exec(t);
    const v = RE_VEH.exec(t);
    if (v) {
      if (!f.marca) f.marca = v[1];
      if (!f.modelo) f.modelo = v[2].trim();
      if (!f.anio) f.anio = v[3];
      if (!f.color && v[4]) f.color = limpio(v[4]);
    }
    if (f.marca && f.marca === f.marca.toUpperCase()) f.marca = titulo(f.marca);
    if (f.color) f.color = f.color.toLowerCase();
    f.tipo = (tv && tipoDesdeTexto(tv[1])) || tipoDesdeModelo(f.marca, f.modelo);
    for (const k of Object.keys(f)) if (!f[k]) delete f[k];
    return r;
  }
  // Para vehículos sin datos de documentos: se saca lo que se pueda de su descripción ("Toyota Hilux 2019 blanca").
  function fichaDeTexto(s) {
    const t = String(s || '');
    const f = {}; const v = new RegExp(`\\b(${MARCAS})\\s+([A-Za-z0-9][A-Za-z0-9\\-\\.\\/ ]{0,30}?)(?:\\s+((?:19|20)\\d{2}))?(?:\\s*,?\\s+|$)`, 'i').exec(t);
    if (v) { f.marca = v[1]; f.modelo = v[2]; if (v[3]) f.anio = v[3]; }
    const c = sinTildes(t).split(/[^a-z]+/).find(w => COLORES.some(([k]) => w.startsWith(k)));
    if (c) f.color = c;
    f.tipo = tipoDesdeTexto(t) || (f.marca ? tipoDesdeModelo(f.marca, f.modelo || '') : '');
    return f;
  }

  return { TIPOS, colorHex, dibujo, textoPdf, analizar, fichaDeTexto, tipoDesdeTexto, cargarPdfjs, sinTildes };
})();
