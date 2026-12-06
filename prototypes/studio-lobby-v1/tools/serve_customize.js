// Lobby Customization v1 local source server (127.0.0.1 only): serves this worktree's runtime Luau sources to Studio
// (tools/sync_customize.luau) and accepts POSTed evidence into C:/WORLD.EXE-Art/Studio/LobbyCustomize/evidence.
//   node serve_customize.js [port]
const http = require('http'), fs = require('fs'), path = require('path');
const SRC = path.join(__dirname, '..', 'src');
const EVID = 'C:/WORLD.EXE-Art/Studio/LobbyCustomize/evidence';
const PORT = +(process.argv[2] || 8795);
const walk = (d, out = []) => { for (const n of fs.readdirSync(d)) { const f = path.join(d, n); fs.statSync(f).isDirectory() ? walk(f, out) : out.push(path.relative(SRC, f).split(path.sep).join('/')); } return out; };
http.createServer((req, res) => {
  const u = new URL(req.url, 'http://x');
  const send = (code, body, type) => { res.writeHead(code, { 'Content-Type': type || 'application/json' }); res.end(body); };
  try {
    if (req.method === 'POST' && u.pathname === '/evidence') {
      let b = ''; req.on('data', d => b += d); req.on('end', () => {
        fs.writeFileSync(path.join(EVID, (u.searchParams.get('name') || 'post').replace(/[^\w.-]/g, '_')), b); send(200, '{"ok":true}'); });
      return;
    }
    if (u.pathname === '/list') return send(200, JSON.stringify(walk(SRC).filter(n => n.endsWith('.luau'))));
    if (u.pathname.startsWith('/src/')) {
      const f = path.join(SRC, u.pathname.slice(5));
      if (!f.startsWith(SRC) || !fs.existsSync(f)) return send(404, '');
      return send(200, fs.readFileSync(f, 'utf8'), 'text/plain');
    }
    send(404, '{}');
  } catch (e) { send(500, JSON.stringify({ err: String(e) })); }
}).listen(PORT, '127.0.0.1', () => console.log('LOBBY_CUSTOMIZE_SERVE ' + PORT));
