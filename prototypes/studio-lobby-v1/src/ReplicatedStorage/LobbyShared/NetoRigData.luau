--!strict
-- Neto R15 rig data for the lobby display character (derived from Characters/Neto_Studio_Test/data/neto_character.json,
-- the owner-approved 2026-11-25 Studio test rig; joint layout only, no geometry). Credit: Neto model created by @evanciao.
return {
	studs_per_metre = 3.4896,
	root_above_ground = 3.473,
	hrp_size = {1.7, 1.8, 0.92},
	order = {"LowerTorso", "UpperTorso", "Head", "LeftUpperArm", "LeftLowerArm", "LeftHand", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperArm", "RightLowerArm", "RightHand", "RightUpperLeg", "RightLowerLeg", "RightFoot"},
	parts = {
		LowerTorso = {parent = "HumanoidRootPart", joint = "Root", size = {1.095, 0.554, 0.688}, centre = {0, -0.1225, -0.0034}, c0 = {0, -0.2248, 0}, c1 = {0, -0.1024, 0.0034}},
		UpperTorso = {parent = "LowerTorso", joint = "Waist", size = {0.71, 1.144, 0.628}, centre = {0, 0.7265, -0.0685}, c0 = {0, 0.2768, -0.062}, c1 = {0, -0.5721, 0.0031}},
		Head = {parent = "UpperTorso", joint = "Neck", size = {0.865, 0.837, 0.804}, centre = {0, 1.708, 0.0575}, c0 = {0, 0.6005, 0.0722}, c1 = {0, -0.381, -0.0538}},
		LeftUpperArm = {parent = "UpperTorso", joint = "LeftShoulder", size = {0.248, 0.72, 0.33}, centre = {-0.3423, 0.6375, 0.129}, c0 = {-0.3465, 0.1864, 0.2226}, c1 = {-0.0042, 0.2754, 0.0251}},
		LeftLowerArm = {parent = "LeftUpperArm", joint = "LeftElbow", size = {0.202, 0.805, 0.217}, centre = {-0.3433, -0.0551, 0.1744}, c0 = {-0.0042, -0.3601, 0.0251}, c1 = {-0.0033, 0.3325, -0.0203}},
		LeftHand = {parent = "LeftLowerArm", joint = "LeftWrist", size = {0.15, 0.339, 0.205}, centre = {-0.3465, -0.6271, 0.1541}, c0 = {-0.0033, -0.4027, -0.0203}, c1 = {0, 0.1693, 0}},
		LeftUpperLeg = {parent = "LowerTorso", joint = "LeftHip", size = {0.559, 1.652, 0.592}, centre = {-0.3031, -0.9045, 0.0022}, c0 = {-0.3032, -0.1024, 0.0034}, c1 = {0, 0.6797, -0.0022}},
		LeftLowerLeg = {parent = "LeftUpperLeg", joint = "LeftKnee", size = {0.427, 1.663, 0.381}, centre = {-0.2798, -2.3883, 0.0077}, c0 = {0, -0.8261, -0.0022}, c1 = {-0.0234, 0.6578, -0.0077}},
		LeftFoot = {parent = "LeftLowerLeg", joint = "LeftAnkle", size = {0.421, 0.348, 0.791}, centre = {-0.2745, -3.3134, -0.2283}, c0 = {-0.0234, -0.8315, -0.0077}, c1 = {-0.0287, 0.0935, 0.2283}},
		RightUpperArm = {parent = "UpperTorso", joint = "RightShoulder", size = {0.256, 0.72, 0.33}, centre = {0.3386, 0.6375, 0.129}, c0 = {0.3465, 0.1864, 0.2226}, c1 = {0.008, 0.2754, 0.0251}},
		RightLowerArm = {parent = "RightUpperArm", joint = "RightElbow", size = {0.206, 0.806, 0.217}, centre = {0.3432, -0.0546, 0.1748}, c0 = {0.008, -0.3601, 0.0251}, c1 = {0.0034, 0.332, -0.0208}},
		RightHand = {parent = "RightLowerArm", joint = "RightWrist", size = {0.153, 0.339, 0.205}, centre = {0.3465, -0.6271, 0.1541}, c0 = {0.0034, -0.4031, -0.0208}, c1 = {0, 0.1693, 0}},
		RightUpperLeg = {parent = "LowerTorso", joint = "RightHip", size = {0.604, 1.77, 0.624}, centre = {0.2807, -0.8453, -0.014}, c0 = {0.3032, -0.1024, 0.0034}, c1 = {0.0225, 0.6205, 0.014}},
		RightLowerLeg = {parent = "RightUpperLeg", joint = "RightKnee", size = {0.427, 1.663, 0.381}, centre = {0.2798, -2.3883, 0.0077}, c0 = {0.0225, -0.8852, 0.014}, c1 = {0.0234, 0.6578, -0.0077}},
		RightFoot = {parent = "RightLowerLeg", joint = "RightAnkle", size = {0.421, 0.348, 0.791}, centre = {0.2745, -3.3134, -0.2283}, c0 = {0.0234, -0.8315, -0.0077}, c1 = {0.0287, 0.0935, 0.2283}},
	},
}
