// Weapon Stage C: split S4's export .glb files into one JSON per mesh (positions in weapon-frame studs, normals,
// triangles) for the in-Studio EditableMesh -> Mesh asset path (owner: exactly 44 Mesh assets, no model containers).
//   node tools/studio/coreround/wc_20_glb_to_meshdata.js <exportDir> <outDir>
const fs = require("fs"), path = require("path");
const [IN, OUT] = process.argv.slice(2);
const mul = (a, b) => { const r = new Array(16).fill(0); for (let i = 0; i < 4; i++) for (let j = 0; j < 4; j++) for (let k = 0; k < 4; k++) r[j * 4 + i] += a[k * 4 + i] * b[j * 4 + k]; return r; };
function trs(n) {
  if (n.matrix) return n.matrix;
  const [x, y, z, w] = n.rotation || [0, 0, 0, 1], [sx, sy, sz] = n.scale || [1, 1, 1], [tx, ty, tz] = n.translation || [0, 0, 0];
  return [(1 - 2 * (y * y + z * z)) * sx, 2 * (x * y + z * w) * sx, 2 * (x * z - y * w) * sx, 0,
    2 * (x * y - z * w) * sy, (1 - 2 * (x * x + z * z)) * sy, 2 * (y * z + x * w) * sy, 0,
    2 * (x * z + y * w) * sz, 2 * (y * z - x * w) * sz, (1 - 2 * (x * x + y * y)) * sz, 0, tx, ty, tz, 1];
}
const index = [];
for (const f of fs.readdirSync(IN).filter((f) => f.endsWith(".glb"))) {
  const buf = fs.readFileSync(path.join(IN, f));
  const jl = buf.readUInt32LE(12), gl = JSON.parse(buf.slice(20, 20 + jl).toString());
  const bin = buf.slice(20 + jl + 8);
  const acc = (i) => {
    const a = gl.accessors[i], bv = gl.bufferViews[a.bufferView], n = { SCALAR: 1, VEC2: 2, VEC3: 3, VEC4: 4 }[a.type];
    const off = (bv.byteOffset || 0) + (a.byteOffset || 0), out = [];
    const T = { 5126: [4, "readFloatLE"], 5125: [4, "readUInt32LE"], 5123: [2, "readUInt16LE"], 5121: [1, "readUInt8"] }[a.componentType];
    const stride = bv.byteStride || T[0] * n;
    for (let e = 0; e < a.count; e++) for (let c = 0; c < n; c++) out.push(bin[T[1]](off + e * stride + c * T[0]));
    return out;
  };
  const walk = (ni, parent) => {
    const node = gl.nodes[ni], M = mul(parent, trs(node));
    if (node.mesh !== undefined) {
      const P = [], N = [], I = [];
      for (const pr of gl.meshes[node.mesh].primitives) {
        const base = P.length / 3, p = acc(pr.attributes.POSITION), nn = pr.attributes.NORMAL !== undefined ? acc(pr.attributes.NORMAL) : null;
        for (let v = 0; v < p.length; v += 3) {
          const [x, y, z] = [p[v], p[v + 1], p[v + 2]];
          P.push(M[0] * x + M[4] * y + M[8] * z + M[12], M[1] * x + M[5] * y + M[9] * z + M[13], M[2] * x + M[6] * y + M[10] * z + M[14]);
          if (nn) { const [a, b, c] = [nn[v], nn[v + 1], nn[v + 2]]; let q = [M[0] * a + M[4] * b + M[8] * c, M[1] * a + M[5] * b + M[9] * c, M[2] * a + M[6] * b + M[10] * c]; const l = Math.hypot(...q) || 1; N.push(...q.map((t) => +(t / l).toFixed(4))); }
        }
        const id = pr.indices !== undefined ? acc(pr.indices) : [...Array(p.length / 3).keys()];
        for (const k of id) I.push(k + base);
      }
      const name = node.name || gl.meshes[node.mesh].name;
      const mn = [0, 1, 2].map((a) => Math.min(...P.filter((_, i) => i % 3 === a))), mx = [0, 1, 2].map((a) => Math.max(...P.filter((_, i) => i % 3 === a)));
      fs.writeFileSync(path.join(OUT, name + ".json"), JSON.stringify({ name, p: P.map((t) => +t.toFixed(5)), n: N, i: I }));
      index.push({ gun: f.replace(".glb", ""), name, verts: P.length / 3, tris: I.length / 3, min: mn.map((t) => +t.toFixed(4)), max: mx.map((t) => +t.toFixed(4)) });
    }
    for (const c of node.children || []) walk(c, M);
  };
  for (const r of gl.scenes[gl.scene || 0].nodes) walk(r, [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);
}
fs.writeFileSync(path.join(OUT, "index.json"), JSON.stringify(index, null, 1));
console.log("meshes", index.length, "tris", index.reduce((s, m) => s + m.tris, 0), "max verts", Math.max(...index.map((m) => m.verts)));
