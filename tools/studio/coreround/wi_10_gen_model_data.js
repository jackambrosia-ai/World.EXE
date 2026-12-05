const fs = require('fs');
const H = 'C:/WORLD.EXE-Art/Weapons/ForgeGUI_v1/handoff_final_v2_2026-12-04/';
const man = JSON.parse(fs.readFileSync(H + 'ROBLOX_IMPORT_MANIFEST.json', 'utf8'));
const v = a => `Vector3.new(${a.map(x => +x.toFixed(4)).join(', ')})`;
// animated parts and pivots (weapon frame) from HANDOFF.md section 5; eye distance behind AimSight from section 4
const extra = {
  kestrel: { class: 'Light', weapon: 'smg', eye: 0.78, motors: { Mag: [0.0031, 0.2372, -0.3917], Trigger: [0.0036, 0.160, -0.136], ChargingHandle: [0.007, 0.3965, 0.036] } },
  sextant: { class: 'Medium', weapon: 'ar', eye: 1.10, motors: { Mag: [-0.0047, 0.1407, -0.4322], Trigger: [0.0016, 0.211, -0.164], ChargingHandle: [0.008, 0.429, 0.072] } },
  bastion: { class: 'Heavy', weapon: 'lmg', eye: 0.80, motors: { Box: [0.0185, 0.146, -0.6228], BoxLid: [0.0185, 0.146, -0.6228], Trigger: [0.013, 0.135, -0.091], Belt: [0, 0, 0] } },
};
let o = `--!strict
-- WeaponModelData (Weapon Integration v1): geometry facts for the three finished v2 weapon models, GENERATED from the
-- Session 3 handoff (handoff_final_v2_2026-12-04: ROBLOX_IMPORT_MANIFEST.json + HANDOFF.md sections 4-5) by
-- tools/studio/coreround/wi_10_gen_model_data.js. Do not edit by hand; re-run the generator.
-- WEAPON FRAME: +X gun right, +Y up, -Z muzzle, studs, origin GripR. (The imported files are turned 180 deg about Y.)
-- Asset ids (meshes, images) are NOT here: they live in WeaponAssets.luau, filled in at import.
local D = {}

`;
for (const [g, w] of Object.entries(man.guns)) {
  const e = extra[g];
  const cap = g[0].toUpperCase() + g.slice(1);
  o += `D.${cap} = {\n\tid = "${g}", class = "${e.class}", weapon = "${e.weapon}", -- ClassKit.Weapons key this model presents\n`;
  o += `\tsize = ${v(w.expected_size_studs_width_height_length)}, -- width, height, length\n\ttriangles = ${w.triangles_total},\n`;
  o += `\tbodyCentre = ${v(w.body_bounds_centre_weapon_frame)},\n\teyeBehindAimSight = ${e.eye}, -- recommended ADS eye distance (studs)\n`;
  o += `\tattachments = {\n`;
  for (const [k, p] of Object.entries(w.attachments_weapon_frame)) o += `\t\t${k} = ${v(p)},\n`;
  o += `\t},\n\t-- parts: bounds centre and size in the weapon frame; set = "PBR" (4 maps) | "Parts" (3 maps, no normal) | "Dot" (neon)\n\tparts = {\n`;
  for (const m of w.meshes) {
    const short = m.name.replace(`WX_${cap}_`, '');
    const set = m.material.endsWith('_PBR') ? 'PBR' : m.material === 'WX_dot' ? 'Dot' : 'Parts';
    const mot = e.motors[short];
    o += `\t\t${short} = { mesh = "${m.name}", tris = ${m.triangles}, set = "${set}", doubleSided = ${m.double_sided === 'yes'}, centre = ${v(m.bounds_centre_weapon_frame)}, size = ${v(m.size_studs)}${mot ? `, pivot = ${v(mot)}` : ''} },\n`;
  }
  o += `\t},\n}\n\n`;
}
o += `D.Order = { "Kestrel", "Sextant", "Bastion" }
D.ByWeapon = { smg = D.Kestrel, ar = D.Sextant, lmg = D.Bastion }

return D
`;
fs.writeFileSync(process.argv[2], o);
console.log(o.split('\n').length, 'lines');
