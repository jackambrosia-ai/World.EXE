// Weapon Stage C: generate WeaponSockets.luau from Session 4's Stage A socket files (review\stageA\<KEY>_sockets.json).
//   node tools/studio/coreround/wc_10_gen_sockets.js [stageA dir]
// Weapon frame (same as WeaponModelData): +X right, +Y up, -Z muzzle, origin GripR, studs (3.4896 per metre).
// S1 re-derived every socket from the Blender metres on 2026-12-10 (max difference 0.0005 studs) before this generator.
const fs = require("fs"), path = require("path");
const DIR = process.argv[2] || "C:/WORLD.EXE-Art/Weapons/WeaponProductionV1/review/stageA";
const OUT = path.resolve(__dirname, "../../../src/ReplicatedStorage/WORLD_EXE/CoreRound/WeaponSockets.luau");
const S = 3.4896, KEYS = { PMX: "pmx", HK416: "hk416", M249: "m249", RPG: "rpg7" };
const v = (a) => `Vector3.new(${a.map((x) => +x.toFixed(4)).join(", ")})`;
let out = `--!strict
-- WeaponSockets (Weapon Stage C): attachment points of the confirmed base weapons, GENERATED from Session 4's Stage A
-- socket files by tools/studio/coreround/wc_10_gen_sockets.js. Do not edit by hand; re-run the generator.
-- WEAPON FRAME: +X gun right, +Y up, -Z muzzle, studs, origin GripR. Placement by S4 (side renders, about +-1 cm);
-- ADS points are refined by the Studio check once the meshes are imported.
local W = {}
`;
for (const [K, id] of Object.entries(KEYS)) {
  const j = JSON.parse(fs.readFileSync(path.join(DIR, `${K}_sockets.json`), "utf8"));
  const sk = j.sockets, g = sk.GripR.blender_m;
  out += `\nW.${id} = {\n\tsource = "${K}_sockets.json", lengthM = ${j.length_m}, heightM = ${j.height_m},\n\tattachments = {\n`;
  for (const [n, s] of Object.entries(sk)) {
    const b = s.blender_m, c = [-(b[1] - g[1]) * S, (b[2] - g[2]) * S, -(b[0] - g[0]) * S];
    const e = Math.max(...c.map((x, i) => Math.abs(x - s.weapon_frame_studs[i])));
    if (e > 0.002) throw new Error(`${K}.${n}: conversion differs by ${e}`);
    out += `\t\t${n === "AmmoSocket" ? "AmmoSocket" : n} = ${v(s.weapon_frame_studs)},${s.EjectDir ? ` -- EjectDir ${s.EjectDir}` : ""}\n`;
  }
  out += `\t},\n\tcomponents = { ${j.components.map((c) => `"${c}"`).join(", ")} },\n}\n`;
}
out += "\nreturn W\n";
fs.writeFileSync(OUT, out);
console.log("wrote", OUT);
