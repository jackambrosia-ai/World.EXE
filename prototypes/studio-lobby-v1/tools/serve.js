// Studio Lobby v1 local data server (127.0.0.1 only): serves the exported geometry JSON in chunks and the upload textures,
// and accepts POSTed evidence (perf JSON, logs) from Studio into ../evidence.  node serve.js [port]
const http = require('http'), fs = require('fs'), path = require('path');
const ROOT = 'C:/WORLD.EXE-Art/Studio/BedroomLobby';
const PORT = +(process.argv[2] || 8794);
let geom = null;
const loadGeom = () => { geom = JSON.parse(fs.readFileSync(path.join(ROOT, 'data/lobby_v1_geom.json'), 'utf8')); };
http.createServer((req, res) => {
  const u = new URL(req.url, 'http://x');
  const send = (code, body, type) => { res.writeHead(code, { 'Content-Type': type || 'application/json' }); res.end(body); };
  try {
    if (req.method === 'POST' && u.pathname === '/evidence') {
      let b = ''; req.on('data', d => b += d); req.on('end', () => {
        const name = (u.searchParams.get('name') || 'post').replace(/[^\w.-]/g, '_');
        fs.writeFileSync(path.join(ROOT, 'evidence', name), b); send(200, '{"ok":true}');
      }); return;
    }
    if (u.pathname === '/geom/meta') { loadGeom(); const n = 300;
      return send(200, JSON.stringify({ parts: geom.parts.length, chunk: n, chunks: Math.ceil(geom.parts.length / n), decals: geom.decals.length })); }
    if (u.pathname === '/geom/chunk') { if (!geom) loadGeom(); const i = +u.searchParams.get('i'), n = 300;
      return send(200, JSON.stringify(geom.parts.slice(i * n, (i + 1) * n))); }
    if (u.pathname === '/geom/decals') { if (!geom) loadGeom(); return send(200, JSON.stringify(geom.decals)); }
    if (u.pathname === '/ref') return send(200, fs.readFileSync(path.join(ROOT, 'data/lobby_v1_ref.json')));
    if (u.pathname.startsWith('/tex/')) {
      const f = path.join(ROOT, 'textures/upload', path.basename(u.pathname));
      if (!fs.existsSync(f)) return send(404, '{}');
      return send(200, fs.readFileSync(f), f.endsWith('.png') ? 'image/png' : 'application/json');
    }
    if (u.pathname.startsWith('/neto/')) {   // read-only: the unchanged 2026-11-25 Neto test data modules (no re-export)
      const b = path.basename(u.pathname);
      if (!/^Neto(Mesh|Tex)Data_\d+\.module\.luau$/.test(b)) return send(403, '');
      const f = path.join('C:/WORLD.EXE-Art/Characters/Neto_Studio_Test/data', b);
      if (!fs.existsSync(f)) return send(404, '');
      return send(200, fs.readFileSync(f, 'utf8'), 'text/plain');
    }
    if (u.pathname === '/neto-list') return send(200, JSON.stringify(fs.readdirSync('C:/WORLD.EXE-Art/Characters/Neto_Studio_Test/data').filter(n => /^Neto(Mesh|Tex)Data_\d+\.module\.luau$/.test(n))));
    if (u.pathname.startsWith('/src/')) {   // runtime Luau sources from the repo worktree
      const f = path.join(ROOT, 'wt-lobby/prototypes/studio-lobby-v1/src', u.pathname.slice(5));
      if (!fs.existsSync(f)) return send(404, '');
      return send(200, fs.readFileSync(f, 'utf8'), 'text/plain');
    }
    send(404, '{}');
  } catch (e) { send(500, JSON.stringify({ err: String(e) })); }
}).listen(PORT, '127.0.0.1', () => console.log('LOBBY_SERVE ' + PORT));
