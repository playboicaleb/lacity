-- RagdollService, Copyright (c) 2026 Brawldude2, MIT (docs/physics/licenses/RagdollService.txt)
local NECK_LIMITS = { MaxFrictionTorque = 55, UpperAngle = 15, TwistLowerAngle = -25, TwistUpperAngle = 25 }
local WAIST_LIMITS = { MaxFrictionTorque = 25, UpperAngle = 40, TwistLowerAngle = -45, TwistUpperAngle = 40 }
local SHOULDER_LIMITS =
	{ MaxFrictionTorque = 25, UpperAngle = 60, TwistLowerAngle = -180, TwistUpperAngle = 180 }
local ELBOW_LIMITS = { MaxFrictionTorque = 25, UpperAngle = 5, TwistLowerAngle = -20, TwistUpperAngle = 160 }
local HIP_LIMITS = { MaxFrictionTorque = 25, UpperAngle = 50, TwistLowerAngle = -30, TwistUpperAngle = 30 }
local KNEE_LIMITS = { MaxFrictionTorque = 25, UpperAngle = 5, TwistLowerAngle = -50, TwistUpperAngle = 10 }
local WRIST_LIMITS = { MaxFrictionTorque = 25, UpperAngle = 20, TwistLowerAngle = -70, TwistUpperAngle = 40 }
local ANKLE_LIMITS = { MaxFrictionTorque = 25, UpperAngle = 10, TwistLowerAngle = -45, TwistUpperAngle = 25 }

return {
	Sockets = {
		Neck = NECK_LIMITS,
		Waist = WAIST_LIMITS,

		LeftShoulder = SHOULDER_LIMITS,
		LeftElbow = ELBOW_LIMITS,
		LeftWrist = WRIST_LIMITS,

		RightShoulder = SHOULDER_LIMITS,
		RightElbow = ELBOW_LIMITS,
		RightWrist = WRIST_LIMITS,

		RightHip = HIP_LIMITS,
		RightKnee = KNEE_LIMITS,
		RightAnkle = ANKLE_LIMITS,

		LeftHip = HIP_LIMITS,
		LeftKnee = KNEE_LIMITS,
		LeftAnkle = ANKLE_LIMITS,
	},
	NoCollisionConstraints = {
		{ "HumanoidRootPart", "UpperTorso" },
		{ "HumanoidRootPart", "LowerTorso" },
		{ "HumanoidRootPart", "Head" },
		{ "HumanoidRootPart", "RightUpperArm" },
		{ "HumanoidRootPart", "LeftUpperArm" },
		{ "HumanoidRootPart", "RightLowerArm" },
		{ "HumanoidRootPart", "LeftLowerArm" },
		{ "HumanoidRootPart", "RightHand" },
		{ "HumanoidRootPart", "LeftHand" },
		{ "HumanoidRootPart", "RightUpperLeg" },
		{ "HumanoidRootPart", "LeftUpperLeg" },
		{ "HumanoidRootPart", "RightLowerLeg" },
		{ "HumanoidRootPart", "LeftLowerLeg" },
		{ "HumanoidRootPart", "RightFoot" },
		{ "HumanoidRootPart", "LeftFoot" },

		{ "UpperTorso", "Head" },
		{ "RightUpperArm", "Head" },
		{ "LeftUpperArm", "Head" },
		{ "RightLowerArm", "Head" },
		{ "LeftLowerArm", "Head" },
		{ "LeftLowerArm", "LeftHand" },
		{ "LeftHand", "LeftUpperArm" },
		{ "RightLowerArm", "RightHand" },
		{ "RightHand", "RightUpperArm" },
		{ "LeftUpperArm", "LeftLowerArm" },
		{ "RightUpperArm", "RightLowerArm" },
		{ "UpperTorso", "LeftUpperArm" },
		{ "UpperTorso", "RightUpperArm" },
		{ "LeftLowerLeg", "LeftFoot" },
		{ "LeftUpperLeg", "LeftLowerLeg" },
		{ "LeftFoot", "LeftLowerLeg" },
		{ "LowerTorso", "UpperTorso" },
		{ "RightLowerLeg", "UpperTorso" },
		{ "LeftUpperLeg", "UpperTorso" },
		{ "LeftHand", "UpperTorso" },
		{ "RightHand", "UpperTorso" },
		{ "LowerTorso", "LeftUpperLeg" },
		{ "LeftUpperLeg", "RightUpperLeg" },
		{ "RightLowerLeg", "RightFoot" },
		{ "RightUpperLeg", "RightLowerLeg" },
		{ "RightFoot", "RightLowerLeg" },
		{ "HumanoidRootPart", "LowerTorso" },
		{ "RightUpperLeg", "LowerTorso" },
		{ "LeftLowerLeg", "LowerTorso" },
		{ "UpperTorso", "LowerTorso" },
		{ "LeftHand", "LowerTorso" },
		{ "RightHand", "LowerTorso" },
		{ "LowerTorso", "RightUpperLeg" },
	},
}
