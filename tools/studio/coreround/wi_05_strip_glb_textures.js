// Make a texture-free copy of a GLB: geometry, nodes and material names unchanged; images/textures removed
// (and their bytes dropped from the binary chunk) so the Roblox importer cannot create image assets from it.
const fs = require('fs');
const [src, dst] = process.argv.slice(2);
const b = fs.readFileSync(src);
const jl = b.readUInt32LE(12);
const j = JSON.parse(b.slice(20, 20 + jl).toString('utf8'));
const binStart = 20 + jl + 8;
const bin = b.slice(binStart, binStart + b.readUInt32LE(20 + jl));
const imgViews = new Set((j.images || []).map(i => i.bufferView));
// rebuild the buffer without the image bufferViews
const chunks = []; let off = 0; const map = {};
const views = [];
j.bufferViews.forEach((v, i) => {
  if (imgViews.has(i)) return;
  const data = bin.slice(v.byteOffset || 0, (v.byteOffset || 0) + v.byteLength);
  const pad = (4 - (off % 4)) % 4;
  if (pad) { chunks.push(Buffer.alloc(pad)); off += pad; }
  map[i] = views.length;
  views.push({ ...v, byteOffset: off });
  chunks.push(data); off += data.length;
});
j.bufferViews = views;
for (const a of j.accessors) if (a.bufferView !== undefined) a.bufferView = map[a.bufferView];
delete j.images; delete j.textures; delete j.samplers;
for (const m of j.materials || []) {
  const p = m.pbrMetallicRoughness || {};
  delete p.baseColorTexture; delete p.metallicRoughnessTexture;
  delete m.normalTexture; delete m.occlusionTexture; delete m.emissiveTexture;
}
let nb = Buffer.concat(chunks);
if (nb.length % 4) nb = Buffer.concat([nb, Buffer.alloc(4 - nb.length % 4)]);
j.buffers = [{ byteLength: nb.length }];
let js = Buffer.from(JSON.stringify(j), 'utf8');
if (js.length % 4) js = Buffer.concat([js, Buffer.alloc(4 - js.length % 4, 0x20)]);
const head = Buffer.alloc(12); head.writeUInt32LE(0x46546c67, 0); head.writeUInt32LE(2, 4); head.writeUInt32LE(12 + 8 + js.length + 8 + nb.length, 8);
const jh = Buffer.alloc(8); jh.writeUInt32LE(js.length, 0); jh.writeUInt32LE(0x4e4f534a, 4);
const bh = Buffer.alloc(8); bh.writeUInt32LE(nb.length, 0); bh.writeUInt32LE(0x004e4942, 4);
fs.writeFileSync(dst, Buffer.concat([head, jh, js, bh, nb]));
console.log(dst.split('/').pop(), fs.statSync(dst).size);
