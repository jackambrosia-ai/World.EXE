--!strict
-- Lobby display character: forward kinematics for the Neto R15 rig (no Humanoid, no physics - the lobby character is a
-- posed display model, so every part CFrame is computed directly and deterministically).
-- Part1 = Part0 * C0 * R(joint) * C1:Inverse()  (C0/C1 are translations; R from the pose table, degrees XYZ).
-- Poses: IDLE = v5e feet-up lounge; VR = upright head for the headset. Blend(t) interpolates every joint.
local Data = require(script.Parent:WaitForChild("NetoRigData"))

local NetoRig = {}
NetoRig.Data = Data

local function rad(v: {number}): CFrame
	return CFrame.Angles(math.rad(v[1]), math.rad(v[2]), math.rad(v[3]))
end

-- joint angles in degrees (x = pitch: + lifts a limb forward / tips a torso back, y = yaw, z = roll)
NetoRig.POSES = {
	IDLE = { -- fitted to v5e frame 1 (pelvis/neck/head-top/ankles/toe within 0.1-0.45 studs; hands ~0.4)
		Root = {20, 0, 0}, Waist = {2, 0, 0}, Neck = {-22, 14, 0},
		LeftHip = {89, 0, 8}, LeftKnee = {-6, 0, 0}, LeftAnkle = {25, 0, 0},
		RightHip = {88, 0, -7}, RightKnee = {-8, 0, 0}, RightAnkle = {25, 0, 0},
		LeftShoulder = {6, 0, -16}, LeftElbow = {48, 0, 0}, LeftWrist = {0, 0, 0},
		RightShoulder = {6, 0, 16}, RightElbow = {48, 0, 0}, RightWrist = {0, 0, 0},
	},
	VR = { -- v5e frame 112: sits up a little, head level and forward for the headset; feet stay on the desk
		Root = {14, 0, 0}, Waist = {0, 0, 0}, Neck = {-8, 0, 0},
		LeftHip = {95, 0, 8}, LeftKnee = {-6, 0, 0}, LeftAnkle = {25, 0, 0},
		RightHip = {94, 0, -7}, RightKnee = {-8, 0, 0}, RightAnkle = {25, 0, 0},
		LeftShoulder = {10, 0, -16}, LeftElbow = {52, 0, 0}, LeftWrist = {0, 0, 0},
		RightShoulder = {10, 0, 16}, RightElbow = {52, 0, 0}, RightWrist = {0, 0, 0},
	},
}

-- the chair seat frame: HRP placement in the lobby (Roblox space). Tuned so the pelvis sits on the v5e seat.
NetoRig.ROOT = CFrame.new(11.86, 2.42, -2.47) -- facing -Z (toward the desk), like the v5e chair (heading 90)

local function lerpPose(a, b, t: number)
	local out = {}
	for k, va in pairs(a) do
		local vb = b[k] or va
		out[k] = {va[1] + (vb[1] - va[1]) * t, va[2] + (vb[2] - va[2]) * t, va[3] + (vb[3] - va[3]) * t}
	end
	return out
end
NetoRig.lerpPose = lerpPose

-- returns {partName = CFrame} for the rig in the given pose (root = HumanoidRootPart CFrame)
function NetoRig.solve(root: CFrame, pose): {[string]: CFrame}
	local out: {[string]: CFrame} = {HumanoidRootPart = root}
	for _, name in ipairs(Data.order) do
		local d = Data.parts[name]
		local parent = out[d.parent]
		local r = pose[d.joint] and rad(pose[d.joint]) or CFrame.identity
		local c0 = CFrame.new(d.c0[1], d.c0[2], d.c0[3])
		local c1 = CFrame.new(d.c1[1], d.c1[2], d.c1[3])
		out[name] = parent * c0 * r * c1:Inverse()
	end
	return out
end

function NetoRig.blend(t: number): {[string]: CFrame}
	return NetoRig.solve(NetoRig.ROOT, lerpPose(NetoRig.POSES.IDLE, NetoRig.POSES.VR, math.clamp(t, 0, 1)))
end

-- headset on the head (from v5e frame 112: pivot 0.34 above the neck joint and 0.47 in front of it; the headset's local
-- Z runs up the head, Y backwards, X to the left) -> expressed relative to the Head part centre
NetoRig.HEADSET_ON_HEAD = CFrame.fromMatrix(Vector3.new(0, -0.16, -0.5), -- lowered 0.12 after the play-test close-up (it rode on the forehead)
	 Vector3.new(-1, 0, 0), Vector3.new(0, 0, 1), Vector3.new(0, 1, 0))

return NetoRig
