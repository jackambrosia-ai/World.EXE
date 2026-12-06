--!strict
-- WeaponAssets (Weapon Integration v1): the Roblox asset ids created for the three finished v2 weapon models.
-- All private, on the owner's account, uploaded 2026-12-04 under the owner-approved scope (34 meshes + 21 images +
-- 3 model containers = 58). Full log with moderation state: docs/prototypes/WEAPON_INTEGRATION_V1.md.
-- Mesh assets were created by Roblox when each model container was uploaded; the assembled weapons live in the place
-- under ReplicatedStorage.WeaponModels (built once by tools/studio/coreround/wi_20_assemble_weapon.luau). Never
-- re-upload to make a copy: clone the assembled model.
local A = {}

A.Kestrel = {
	model = 134779103055519, -- container: "WX Kestrel v2 meshes"
	PBR = { ColorMap = 139831822433716, NormalMap = 86816478302987, RoughnessMap = 98841082064595, MetalnessMap = 127049016107308 },
	Parts = { ColorMap = 138088258428512, RoughnessMap = 135615477105914, MetalnessMap = 109607069777553 },
}

A.Sextant = {
	model = 71939537253069,
	PBR = { ColorMap = 75128811633953, NormalMap = 110560765428323, RoughnessMap = 100551139982682, MetalnessMap = 86985234869929 },
	Parts = { ColorMap = 86006885071112, RoughnessMap = 132783063267512, MetalnessMap = 116239807891678 },
}

A.Bastion = {
	model = 136370902578796,
	PBR = { ColorMap = 114790398867612, NormalMap = 87378103449335, RoughnessMap = 128178528512150, MetalnessMap = 99160155888509 },
	Parts = { ColorMap = 136648883146381, RoughnessMap = 120108162804681, MetalnessMap = 140259795486247 },
}

return A
