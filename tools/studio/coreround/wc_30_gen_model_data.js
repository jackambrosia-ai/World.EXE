// Weapon Stage C: generate WeaponModelDataC.luau (PMX, HK416, M249, RPG7) from S4's export <KEY>_parts_sockets.json.
// Same shape as WeaponModelData entries; parts are keyed by full mesh name; hand-socket aliases (MagWell, MagGrip,
// ShoulderRef, ChargingHandle pivot) are derived and marked as such. Asset ids come from the upload log.
//   node tools/studio/coreround/wc_30_gen_model_data.js <exportDir>
const fs = require("fs"), path = require("path");
const IN = process.argv[2];
const GUNS = [
  { key: "PMX", name: "PMX", id: "pmx", cls: "Light", weapon: "smg", eye: 0.78, container: "138924555854559" },
  { key: "HK416", name: "HK416", id: "hk416", cls: "Medium", weapon: "ar", eye: 1.1, container: "91791668801063" },
  { key: "M249", name: "M249", id: "m249", cls: "Heavy", weapon: "lmg", eye: 0.8, container: "76074303568714" },
  { key: "RPG", name: "RPG7", id: "rpg7", cls: "Heavy", weapon: "Rpg", eye: 1.0, container: "81704268049940" },
];
// S4 colour retune v2 (2026-12-10, MATERIAL_TABLE_S1.md): Color by class (last name token); Material unchanged.
const COLOR_V2 = { Receiver: "#6A6F78", Steel: "#80848C", MetalDark: "#565A61", Polymer: "#4C4F54", Mag: "#5C5F64", Grip: "#3A3C40", Rubber: "#303134" };
// Moving parts (Stage C fixes): joint name per part, matching the FPAnimConfig clip tracks
function jointOf(gun, n) {
  const t = n.split("_");
  if (t[1] === "Mag") return "Mag";
  if (t[1] === "ChargingHandle" || (gun === "PMX" && t[1] === "Bolt")) return "ChargingHandle";
  if (t[1] === "AmmoBox") return "Box";
  if (t[1] === "Belt") return "Belt";
  return null;
}
// per-model hand socket overrides: { Gun: { socketName: { at, pos } } }, offsets added to FPAnimConfig's, set by eye
const HANDS = JSON.parse(fs.readFileSync(path.join(__dirname, "wc_31_hands.json")));
const v = (a) => `Vector3.new(${a.map((t) => +(+t).toFixed(4)).join(", ")})`;
let out = `--!strict
-- WeaponModelDataC (Weapon Stage C): geometry facts for the four Stage C guns, GENERATED from S4's
-- WeaponProductionV1/export/<KEY>_parts_sockets.json by tools/studio/coreround/wc_30_gen_model_data.js. Do not edit.
-- WEAPON FRAME: +X right, +Y up, -Z muzzle, studs, origin GripR. Uploaded as Model containers (owner-approved 48 assets);
-- the Roblox importer turns these files 180 deg about Y, the assembler turns them back.
-- Aliases marked "derived" are not S4 sockets: they map the new sockets onto the hand-pose names FPAnimConfig uses.
local D = {}
`;
for (const g of GUNS) {
  const j = JSON.parse(fs.readFileSync(path.join(IN, g.key + "_parts_sockets.json")));
  const S = Object.fromEntries(Object.entries(j.sockets).map(([n, s]) => [n, s.weapon_frame_studs]));
  const P = j.parts, anchor = P[j.anchor_part];
  let mn = [1e9, 1e9, 1e9], mx = [-1e9, -1e9, -1e9];
  for (const p of Object.values(P)) for (let a = 0; a < 3; a++) { mn[a] = Math.min(mn[a], p.bbox_center_studs[a] - p.size_studs[a] / 2); mx[a] = Math.max(mx[a], p.bbox_center_studs[a] + p.size_studs[a] / 2); }
  const A = { ...S };
  const ammo = S.AmmoSocket || S.Muzzle;
  A.MagWell = ammo; // derived alias
  A.MagGrip = [ammo[0], ammo[1] - 0.33, ammo[2]]; // derived
  A.ShoulderRef = [0, (S.AimSight || [0, 0.5])[1] - 0.25, mx[2]]; // derived: rear of the gun at sight height
  // moving parts: the group leader (most tris) gets a Motor6D named after the joint, the rest weld to it
  const groups = {};
  for (const n of Object.keys(P)) { const jn = jointOf(g.key, n); if (jn) (groups[jn] = groups[jn] || []).push(n); }
  const piv = {}, lead = {};
  for (const [jn, ns] of Object.entries(groups)) {
    const L = ns.slice().sort((a, b) => P[b].tris - P[a].tris)[0];
    lead[jn] = L;
    const c = P[L].bbox_center_studs, sz = P[L].size_studs;
    piv[jn] = jn === "Mag" ? ammo : jn === "Box" ? [c[0], c[1] + sz[1] / 2, c[2]] : c;
  }
  const jointField = (n) => { const jn = jointOf(g.key, n); return jn ? `, joint = "${jn}", lead = ${lead[jn] === n}, pivot = ${v(piv[jn])}` : ""; };
  const ch = lead.ChargingHandle;
  out += `\nD.${g.name} = {\n\tid = "${g.id}", class = "${g.cls}", weapon = "${g.weapon}", sourceAsset = ${g.container},\n`;
  out += `\tsize = ${v(mx.map((t, a) => t - mn[a]))}, triangles = ${j.total_tris},\n\tanchor = "${j.anchor_part}", bodyCentre = ${v(anchor.bbox_center_studs)},\n`;
  out += `\teyeBehindAimSight = ${g.eye}, -- stand-in value, tune by eye\n\tattachments = {\n`;
  for (const [n, p] of Object.entries(A)) out += `\t\t${n} = ${v(p)},${["MagWell", "MagGrip", "ShoulderRef"].includes(n) ? " -- derived" : ""}\n`;
  out += `\t},\n\tparts = {\n`;
  for (const [n, p] of Object.entries(P)) out += `\t\t${n} = { mesh = "${n}", tris = ${p.tris}, color = "${COLOR_V2[n.split("_").pop()] || p.color}", material = "${p.roblox_material}", centre = ${v(p.bbox_center_studs)}, size = ${v(p.size_studs)}${n.includes("_Iron") ? ", hideWithOptic = true" : ""}${n.includes("_Warhead_") ? ", ammo = true" : ""}${jointField(n)} },\n`;
  out += `\t\tMag = { pivot = ${v(ammo)} }, -- derived alias (no mesh)\n`;
  out += `\t\tChargingHandle = { pivot = ${v(ch ? piv.ChargingHandle : S.Ejection || ammo)} }, -- derived alias (no mesh)\n\t},\n`;
  const H = Object.assign({}, HANDS[g.name] || {});
  const ADS = H.ads; delete H.ads;
  if (ADS) out += `	ads = { ${Object.entries(ADS).map(([k, x]) => k + " = " + (Array.isArray(x) ? "{ " + x.map(v => JSON.stringify(v)).join(", ") + " }" : x)).join(", ")} }, -- per-model ADS presentation (wc_31_hands.json ads)
`;
  const hl = Object.entries(H).map(([k, h]) => `\n\t\t${k} = { at = "${h.at}", pos = ${v(h.pos)} },`).join("");
  out += `\thands = {${hl}${hl ? "\n\t" : " "}}, -- per-model hand socket overrides (wc_31_hands.json)\n}\n`;
}
out += `\nD.Order = { "PMX", "HK416", "M249", "RPG7" }\nreturn D\n`;
fs.writeFileSync("src/ReplicatedStorage/WORLD_EXE/CoreRound/WeaponModelDataC.luau", out);
console.log("ok", out.split("\n").length, "lines");
