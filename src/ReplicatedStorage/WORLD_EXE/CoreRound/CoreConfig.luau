--!strict
-- CoreConfig (Core Round Step 1 prototype, shared). Every tunable value of the Step 1 movement and combat
-- prototype lives here. All values are PROVISIONAL (Core Round v1.1 spec + closeout addendum, 2026-11-20).
--
-- Isolation: nothing in WORLD_EXE/CoreRound runs unless Workspace.WORLD_EXE_CoreRound == true. Only the
-- script-built Step 1 test place sets it (tools/studio/coreround/cr_20_build_yard.luau). Production places never do.
--
-- Live tuning: a Workspace number attribute "CoreTune_<Group>_<Key>" overrides Tuning[Group][Key]
-- (e.g. CoreTune_Move_RunSpeed = 32). Bad values (non-number, NaN, negative, >= 10000) are ignored.

local CoreConfig = {}

CoreConfig.GateAttribute = "WORLD_EXE_CoreRound"

function CoreConfig.Enabled(): boolean
	return workspace:GetAttribute(CoreConfig.GateAttribute) == true
end

-- Movement Foundation v1: the movement yard sets BOTH gates. Then MoveFoundationClient runs instead of the Core Round
-- client (no disc / shield) and the server accepts the "mf_*" requests. The Core Round test yard never sets this one.
CoreConfig.FoundationAttribute = "WORLD_EXE_MoveFoundation"
function CoreConfig.Foundation(): boolean
	return CoreConfig.Enabled() and workspace:GetAttribute(CoreConfig.FoundationAttribute) == true
end

-- Three-Class Combat Prototype v1 (2026-12-02): the class combat yard sets a THIRD gate on top of both above. Then the
-- weapons, specializations, gadgets, health and destruction of ClassCombat run, and players start on preset "K" (the
-- owner-selected base kit). The movement yard and the Core Round yard never set it.
CoreConfig.ClassCombatAttribute = "WORLD_EXE_ClassCombat"
function CoreConfig.ClassCombat(): boolean
	return CoreConfig.Foundation() and workspace:GetAttribute(CoreConfig.ClassCombatAttribute) == true
end

CoreConfig.Tuning = {
	-- ADS movement tilt (owner 2026-12-12, RIVALS-inspired): while aiming, the weapon and arms bank into strafes and
	-- slides, rolled about the camera's view axis so the sight stays on the aim point. Presentation only (no camera roll,
	-- shot, recoil or movement change). Live: CoreTune_AdsTilt_<key> / Tuning Lab Shared tab. Enabled 0 = old look.
	AdsTilt = {
		Enabled = 1,
		StrafeDeg = 7.5, -- full sideways input while aiming (owner range 6-9)
		SlideForwardDeg = 10, -- straight forward / back slide (owner range 8-12)
		SlideSideDeg = 13, -- sideways slide, toward the travel side (owner range 10-15)
		ForwardLeft = 1, -- forward-slide bank direction: 1 = top of the gun to the left, 0 = to the right
		MaxDeg = 15, -- cap on the total
		Response = 9, -- how fast the tilt follows (1/s; lower = more inertia)
		AirScale = 0.4, -- strafe tilt in the air
		MulSmg = 1, -- per-weapon multipliers (PMX, HK416, M249, RPG)
		MulAr = 1,
		MulLmg = 0.85,
		MulRpg = 0.7,
	},
	Move = {
		RunSpeed = 36, -- baseline Humanoid.WalkSpeed (studs/s). Step 1D: PROVISIONAL 36 (owner: running felt slow;
		-- 34 / 36 / 38 compared via CoreTune_Move_RunSpeed; was 30). Not an approved default.
		Charges = 2, -- Super Dash charges
		ChargeRegenSeconds = 2.5, -- each charge, one after the other, ground or air
		DashDistance = 26, -- normal dash distance ...
		DashSeconds = 0.25, -- ... over this time (speed = 104 studs/s)
		SuperWindow = 0.40, -- a second press up to this long after the first press turns the dash into a Super Dash
		SuperSeconds = 1.0, -- steerable burst
		SuperSpeed = 70,
		SuperTurnRate = 5.5, -- rad/s the burst heading turns toward the held direction / camera
		SuperReverseDegrees = 120, -- movement test: a held movement key further than this from the heading reverses the burst at once (0 = off)
		SuperKeepOnObstacle = 1, -- movement test: 1 = an obstacle no longer ends a Super Dash (it stops against / slides along it), 0 = old rule
		SlipSpeed = 38, -- every dash ends at this speed ...
		SlipSeconds = 1.0, -- ... easing back to RunSpeed over this time while you keep moving
		SoftCap = 45, -- all speed sources share this soft cap (Super Dash exempt while it lasts) ...
		SoftCapDecay = 30, -- ... speed above it decays at this rate (studs/s per s)
		AirCarryDecay = 6, -- boosted speed kept through a jump decays this fast in the air (studs/s per s)
		GroundCarryDecay = 8, -- Step 1D: ... and this fast on the ground while you keep moving (same as Step 1C at run 30)
		WallJumpBoost = 4, -- jumping off a wall-run adds this to the carried speed
		FovBase = 70,
		FovDash = 6, -- extra FOV degrees during a dash
		FovSuper = 10, -- extra FOV degrees during a Super Dash
		MinPressGap = 0.06, -- server: dash presses closer than this are ignored (input spam)
		-- Step 1B comparison switches (owner: sliding is the primary movement improvement; Super Dash optional)
		DashEnabled = 1, -- 0 = no dash at all
		SuperEnabled = 1, -- 0 = the second press does nothing (plain dash only)
		SpeedFovPerStud = 0.3, -- extra FOV per stud/s above RunSpeed (eased, capped by SpeedFovMax)
		SpeedFovMax = 9,
		LandingDipStuds = 0.45, -- camera dips this much on a hard landing (fall speed >= LandingDipFallSpeed), springs back
		LandingDipFallSpeed = 45,
	},
	-- Step 1B: momentum slide (Fortnite / Warframe / Titanfall 2 references: crouch while running starts it, a slide is
	-- mostly ground movement with reduced steering, downhill speeds it up, jumping out keeps the speed)
	Slide = {
		MinStartSpeed = 16, -- horizontal speed needed to start (from a run)
		-- added on entry ... Step 1D (owner: the slide must be a real burst, Sojourn reference): PROVISIONAL 16 (compared
		-- 12 / 16 / 20 via CoreTune_Slide_EntryBoost; was 8 in Step 1C). Not an approved default.
		EntryBoost = 16,
		BoostCooldown = 0.9, -- ... only if the last boosted slide started this long ago (rewards paced chaining, no spam)
		MaxEntrySpeed = 58, -- a boosted entry never exceeds this (chaining cannot run away). Step 1D: 46 -> 58 so a
		-- +20 boost on a 38 run is not silently discarded (= Slide.MaxSpeed)
		Friction = 13, -- studs/s per s on flat ground
		SlopeAccel = 75, -- downhill: + SlopeAccel * sin(slope angle); uphill: - (and friction)
		MaxSpeed = 58, -- hard cap while sliding
		MinSpeed = 15, -- slower than this: the slide ends into a run
		SteerRate = 1.7, -- rad/s toward the move input (limited steering)
		FaceRate = 12, -- movement test: rad/s the body turns to face the slide direction (0 = keep the entry yaw)
		MaxSeconds = 3.5,
		ReentryDelay = 0.25, -- seconds between slides
		JumpBoost = 2, -- Step 1C slide-jump (PowerJump = 0): keeps the slide speed plus this
		-- Step 1D: Power Slide Jump (jump while sliding cancels into a high jump; speed is traded for height)
		PowerJump = 1, -- 1 = Power Slide Jump, 0 = the Step 1C slide-jump (comparison)
		PowerJumpUp = 76, -- launch upward speed at PowerJumpFrom slide speed (normal jump: 50.5 -> 6.4 studs). Tuned in
		-- Step 1D from measured ledge tests: 68 could not reach a 16-stud ledge from a normal slide, 76 can ...
		PowerJumpFrom = 36, -- ... slide speed where the conversion starts (the run speed) ...
		PowerJumpConvert = 0.6, -- ... + this much upward speed per stud/s of slide speed above it ...
		PowerJumpMaxUp = 90, -- ... capped (rise ~20.6 studs: a 20-stud ledge needs a fast slide, e.g. downhill)
		PowerJumpKeep = 0.68, -- forward speed after the launch = slide speed * this (the rest became height) ...
		PowerJumpMinForward = 22, -- ... but never less than this
		PowerJumpHoldSeconds = 0.1, -- re-assert the launch this long (the Humanoid's own jump may land after it)
		CoyoteSeconds = 0.12, -- leaving a ledge keeps the slide state this long (no instant cancel on bumps)
		HeadHeight = 0.5, -- FALLBACK slide head centre above the root, for rigs that are not a standard R15 chain. Step 1C:
		-- the server and clients compute it per character from the rig (CoreGeom.PosedHeadOffset; default test avatar 0.19) ...
		BodyTop = 0.0, -- ... body capsule top / bottom relative to the root
		BodyBottom = -1.9,
		-- Step 1C (A1): pose AND hit-volume blend time. The server lowers / raises the slide hit volumes on the same eased
		-- curve over this time (CoreGeom.SlideWeight) that every client uses to draw the slide pose (was 0.12, pose only)
		PoseBlendSeconds = 0.22,
	},
	-- Step 1C (A1): third-person camera offset changes (slide drop, wall push, shoulder) reach ~95% in this time
	Cam = {
		BlendSeconds = 0.25,
	},
	-- Step 1C (owner feedback): the Disc charge ring starts wide and closes to a point on the crosshair at full charge
	Hud = {
		ChargeRingStart = 48, -- ring radius (pixels) when charging starts ...
		ChargeRingEnd = 0, -- ... and at full charge (the dots meet in one point)
	},
	-- Step 1C (A2): client-only speed presentation (screen-edge streaks + team-colour edge glow); off in Reduced FX
	SpeedFx = {
		Enabled = 1,
		MinSpeed = 40, -- streaks start above this horizontal speed (studs/s) ...
		FullSpeed = 75, -- ... and reach full intensity here
		Streaks = 24, -- hard cap on 2D streaks
		StreakAlpha = 0.55, -- max streak opacity
		GlowAlpha = 0.35, -- max edge-glow opacity (dash / Super Dash, and high speed at 60% of this)
		FadeSeconds = 0.25, -- intensity eases in / out over about this long
		ClearRadius = 0.55, -- streaks stay outside this fraction of the half-screen (crosshair, charge ring, arrows)
	},
	-- Step 1B: horizontal wall-run v2 (Titanfall 2 reference, translated to third person). Mode 2 = v2 (default),
	-- 1 = the Step 1 wall-run (upward climb, kept for comparison), 0 = off.
	WallRun2 = {
		Mode = 2,
		MinEntrySpeed = 16, -- speed ALONG the wall needed to attach (automatic while airborne; no button)
		EntryBoost = 5, -- reward for catching a wall. Step 1D: PROVISIONAL 5 (compared 3 / 5 / 8; was 3)
		MinSpeed = 26,
		TargetSpeed = 38, -- eases toward this when slower ...
		Accel = 10,
		MaxSpeed = 60, -- ... and never above this (approach momentum kept up to it). Step 1D: 50 -> 60 so a fast slide or
		-- Power Slide Jump arrival is not cut to a low cruise; still a hard cap, so wall chaining cannot accelerate forever
		RiseKeep = 12, -- at most this much of YOUR jump's upward speed is kept on entry (no added climb)
		EntryRise = 16, -- movement test: minimum upward speed when a wall-run starts (rise ~7 studs in ~0.9 s at Gravity 18; 0 = off)
		Gravity = 18, -- gentle pull down while on the wall (studs/s per s; tuned in Step 1B: 32 ended ground-level runs in 0.8 s) ...
		MaxSink = 12, -- ... capped
		Seconds = 1.8, -- then you drop off with your speed
		Reach = 3.3, -- side ray length from the root
		RequireTallWall = 0, -- 0 = a waist-height contact is enough (Titanfall 2 reference); 1 = also need a contact 1.6 higher
		Stick = 3, -- small pull toward the wall
		SameWallDelay = 0.6, -- the same wall cannot be re-caught for this long
		PeelDot = 0.6, -- pushing away from the wall this hard ...
		PeelSeconds = 0.1, -- ... this long detaches
		JumpOut = 48, -- wall jump: away from the wall. Step 1D (owner: jump off further): PROVISIONAL 48 (was 28; measured
		-- 12.3 -> 29.4 studs away from the wall, total 26.3 -> 39.5 studs; 40 + up 48 gave 23.5 / 35.4)
		-- Step 1D (owner: the outward push must be controllable): the camera aims the wall jump. JumpOut = looking AWAY;
		JumpOutMin = 20, -- ... looking toward the wall -> this small push (you still leave the wall) ...
		JumpOutNeutral = 40, -- ... looking along the wall -> this (measured: 34 -> 13.1 studs from the wall, 40 -> 15.7)
		JumpAim = 0.35, -- the launch turns this fraction of the way toward the look direction (never back into the wall)
		JumpSteerRate = 1.2, -- rad/s: during the push-off carry the movement keys steer the flight (speed kept; 2.5 was too strong)
		JumpUp = 48, -- wall jump: upward (Step 1D: 40 -> 48, a little more airtime for the longer push)
		JumpBoost = 4, -- wall jump: extra speed along the run (Titanfall: jumping off a wall boosts speed)
		JumpCarrySeconds = 0.6, -- the push-off keeps its direction this long (air control would cancel it), then normal air control (Step 1D: 0.35 -> 0.6)
		TiltDegrees = 10, -- body lean away from the wall (Step 1C: a blended joint pose; the physical root stays upright)
		CamTiltDegrees = 8, -- Step 1C (A3): optional camera roll away from the wall (0 = off; forced 0 in Reduced FX) ...
		CamTiltInSeconds = 0.25, -- ... eased in ...
		CamTiltOutSeconds = 0.3, -- ... and out
		AlignResponsiveness = 18, -- orientation easing (no snapping)
		CamPush = 1.2, -- third-person camera eases this far away from the wall
	},
	Disc = {
		Range = 70, -- outbound distance before turning back (rebound distance counts toward it)
		OutSpeed = 130,
		ReturnSpeed = 150,
		Radius = 0.6, -- disc collision radius for hits / walls
		CatchRadius = 3.0, -- auto-catch distance to the owner's root
		RethrowSeconds = 0.25, -- after a catch
		MaxFlightSeconds = 2.5, -- not caught by then: snaps back ...
		SnapPenaltySeconds = 1.5, -- ... and cannot be thrown for this long
		Bounces = 1, -- reflects once off an eligible wall
		HitTolerance = 0.15, -- extra radius on hit volumes
		-- Hit volumes (rig-agnostic, from the root part and the Head part):
		HeadRadius = 0.85, -- sphere around the Head part centre
		BodyRadius = 1.35, -- capsule radius ...
		BodyTop = 1.6, -- ... from root + this (studs, up) ...
		BodyBottom = -2.9, -- ... down to root + this
		-- Lag compensation (provisional; measured in the Step 1 latency test):
		RewindMode = 1, -- 0 = test against current server positions; 1 = rewind targets by the thrower's latency
		RewindMax = 0.25, -- seconds, cap
		-- rewind = thrower one-way latency + an interpolation term per TARGET type (Step 1 measurement, solo shaping:
		-- a server-moved dummy is seen ~one-way late with no extra buffer, so 0 gave the best agreement; player
		-- characters replicate through the physics interpolation buffer: 0.05 is an UNVERIFIED estimate)
		InterpSeconds = 0, -- server-moved targets (dummies)
		InterpPlayerSeconds = 0.05, -- other players' characters (needs two-client calibration)
		CatchUpMax = 0.12, -- the server disc is advanced by the thrower's one-way latency up to this (matches the predicted visual)
		-- Step 1E closeout (security): the AUTHORITATIVE rewind against player characters is a fixed server policy:
		-- rewind = server-measured one-way latency (capped by the engine's own ping, see Net.EnginePingMargin)
		-- + RewindPlayerOffset, capped at RewindMax. The thrower's reported view is DIAGNOSTICS ONLY (logged agreement
		-- measurement); it never selects or trains the rewind (the 615ac22 per-thrower estimate was trained by those
		-- claims and could be drifted to its cap: 3/3 forged hits). RewindPlayerOffset is the server's interpolation
		-- policy. Two-client sessions measured the honest drawn age (beyond the server-measured latency) at 0.08-0.16 s
		-- (2026-11-21) and 0.015-0.094 s (2026-11-22, latency ~0). Honest lead throws at a 49 st/s slider, 2026-11-22:
		-- offset 0.08 -> 0/9 confirmed, 0.05 -> 4/4, 0.03 -> 6/6. Separate from InterpPlayerSeconds (remote pose timing).
		RewindPlayerOffset = 0.05,
		ViewDiagMaxBack = 0.4, -- diagnostics: how far back a reported drawn position is searched for in server history
		ViewMatchTolerance = 1.0, -- studs: (diagnostics) a drawn position must lie on the target's recorded path
		-- Step 1E final head-hitbox correction: during a wall-run the head-hit centre is the drawn wall-run head (root +
		-- CoreGeom.WallHeadOffset, mirrored to the wall side the SERVER finds by raycast), eased in / out over this time
		-- (the clients' wall-run pose blend is 0.12 s). 0 = off (the physical Head part, the pre-correction behaviour).
		WallHeadBlendSeconds = 0.12,
		-- ... starting this long after the server's state change: other players draw the wall-run pose after the replicated
		-- state arrives + InterpPlayerSeconds (0.05) + Poses' wall-side check (two-client measurement 2026-11-22: the
		-- observer's pose changed ~0.13 s (in) / ~0.22 s (out, Poses holds the wall pose while a wall-jump launch may still
		-- be replicating) after the server state, while positions were only ~0.05-0.08 s old). Hit fairness follows the
		-- thrower's (an observer's) picture, so the head-hit centre follows that timing.
		WallHeadInDelaySeconds = 0.13,
		WallHeadOutDelaySeconds = 0.22,
		WallHeadEnabled = 1,
		OriginTolerance = 8, -- client-reported throw origin must be within this of the server root (+ speed * latency)
		-- Duplicate-hit protection. Step 1 finding: the returning disc homes back along nearly the same line, so with
		-- the v1.1 rule (out + return both count, 0.4 s dedupe) ONE throw at a still target lands two hits (~0.7 s
		-- apart) and a single head throw stuns (50 + 50). Default 1 = a throw hits a given target at most once (out OR
		-- return); 2 = the v1.1 rule (both passes, ReturnDedupeSeconds apart). Owner decision.
		SameTargetPerThrow = 1,
		ReturnDedupeSeconds = 0.4, -- (mode 2) a return-pass hit this soon after an outbound hit on the same target is ignored
		TrailSeconds = 0.6, -- trail stays visible this long
		FireRateLimit = 8, -- server: max throw requests per second (spam guard)
		-- Step 1B: hold-to-charge (Knockout City reference: tap = quick throw, hold = charged throw). Charge only
		-- changes flight speed / range / recovery: never damage, stun values or shield blocking.
		TapSeconds = 0.15, -- released sooner than this = an uncharged (tap) throw
		ChargeSeconds = 0.9, -- hold time from tap threshold to full charge
		ChargedOutSpeed = 200, -- out speed at full charge (tap = OutSpeed)
		ChargedRange = 115, -- range at full charge (tap = Range)
		ChargedReturnSpeed = 175, -- return speed at full charge (tap = ReturnSpeed)
		ChargedMaxFlightSeconds = 3.2, -- snap timeout at full charge (tap = MaxFlightSeconds)
		ChargedRethrowSeconds = 0.6, -- recovery after catching a full-charge throw (tap = RethrowSeconds)
		ChargeMoveScale = 1.0, -- movement speed while charging (1 = no slow)
		ChargeSlack = 0.08, -- server: claimed charge may exceed the server-timed charge by at most this
		MaxHoldSeconds = 10, -- server: a charge held longer is treated as stale (falls back to the server time cap)
	},
	Disrupt = {
		Body = 30,
		Head = 50,
		Threshold = 100,
		DecayDelay = 2.5, -- seconds without a hit before the meter drains ...
		DecayRate = 40, -- ... at this rate per second
		StunSeconds = 0.8,
		ImmuneSeconds = 3.0, -- after a stun: no meter gain
		NudgeStuds = 3, -- small flinch push on a non-stunning hit
	},
	Shield = {
		Width = 8,
		Height = 7,
		Forward = 3, -- panel centre this far in front of the root
		Lift = 0.5, -- panel centre this far above the root
		Energy = 100,
		DrainPerSecond = 20,
		BlockCost = 15,
		RegenDelay = 1.0,
		RegenPerSecond = 25,
		BrokenSeconds = 2.5,
		SpeedScale = 0.7, -- movement speed while raised
		AimRate = 12, -- client aim updates per second while raised
		RaiseSeconds = 0.12, -- deploy animation (visual only; blocking starts at once on the server)
	},
	Net = {
		RateLimitPerSecond = 30, -- generic remote budget per player
		RttBiasSeconds = 0.025, -- removed from the server-measured round trip (frame quantisation, measured in Step 1)
		-- Step 1E closeout: the script ping depends on the client answering promptly (a client could delay its pongs to
		-- inflate its rewind), so the latency used for rewind is capped at the engine's Player:GetNetworkPing() (not
		-- scriptable by the client) + this margin.
		EnginePingMargin = 0.02,
		-- Step 1B server movement monitor (bounded speed): horizontal speed above the cap for the reported movement
		-- state, sustained for SpeedGraceSeconds, is logged as a violation (detection only in the prototype; see doc).
		SpeedCapRun = 52, -- run / air carry (soft cap 45 + margin)
		SpeedCapSlide = 64, -- slide (max 58 + margin)
		SpeedCapWall = 86, -- wall-run (Step 1D: max 60; a wall-jump exit is up to (60 + 4) along + 48 out = 80 horizontal)
		CarrySeconds = 1.0, -- Step 1D: after a slide / wall-run ends, its cap still applies this long (carried speed)
		VerticalCapNormal = 58, -- Step 1D: upward speed above this is logged ... (normal jump 50.5, wall jump 48)
		VerticalCapPower = 96, -- LEGACY (Core Round yard / Found.MoveModel = 1 comparison only): within PowerJumpWindow
		PowerJumpWindow = 0.5, -- after a server-validated slide ended (max launch 90). Never applies under MoveModel 3.
		-- Movement Foundation v3 envelopes (Found.MoveModel = 3)
		VerticalCapJump3 = 26, -- ordinary jump launch is 19.3 studs/s
		SpeedCapSlide3 = 40, -- slide hard cap 1.6 x Light sprint = 36.8, + margin
		SpeedCapRun3 = 42, -- run / air carry: the shared carry cap (Slide.MaxSpeed 37 in the yard) + margin
		VerticalCapVault3 = 58, -- during a reported vault / mantle (a scripted climb), VaultWindowSeconds long
		VaultWindowSeconds = 1.2,
		SpeedCapBurst = 125, -- dash / Super Dash windows (dash 104)
		SpeedGraceSeconds = 0.35,
		TeleportStuds = 30, -- a single-frame position jump larger than this (not explained by speed) is logged
		-- Movement Foundation v1: while a server-validated grapple is active (and CarrySeconds after it) these caps apply
		SpeedCapGrapple = 84, -- grapple MaxSpeed 72 + margin
		VerticalCapGrapple = 84,
	},
	-- ===== Movement Foundation v1 (2026-12-02). Used ONLY when Workspace.WORLD_EXE_MoveFoundation == true (the
	-- movement yard). Every value is PROVISIONAL (not an approved default). Scale: 1 m = 3.4896 studs (Neto basis).
	-- Class movement profiles (studs/s, studs/s^2, studs). Sprint = standard baseline; SprintFast = the faster baseline
	-- comparison (Found.FastSprint = 1). Found.EqualSpeed = 1 makes every class use ClassMedium.
	-- Owner 2026-12-02: run ("Walk") and sprint MATCH THE FINALS (maps will be of similar scale). Official 12.00 patch notes
	-- (2026-10-20), forward speeds x 3.4896 studs/m:
	--   Light  run 5.1 m/s -> 17.8, sprint 6.6 m/s -> 23.0     Heavy run 4.35 m/s -> 15.2, sprint 6.0 m/s -> 20.9
	--   Medium: no official number found -> ESTIMATE between them: run 4.7 m/s -> 16.4, sprint 6.3 m/s -> 22.0
	-- SprintFast (dev "Fast sprint" switch) = the earlier WORLD.EXE pace (36 / 33 / 29) for comparison.
	-- History: walk 17/15/13 -> 13/12/10.5 -> 15/14/12.5 (sprint 36/33/29) -> FINALS-matched (this).
	ClassLight = { Walk = 17.8, Sprint = 23.0, SprintFast = 36, Accel = 120, Jump = 7.4, AirAccel = 60, Climb = 15, MantleScale = 1.15 },
	ClassMedium = { Walk = 16.4, Sprint = 22.0, SprintFast = 33, Accel = 100, Jump = 6.8, AirAccel = 48, Climb = 13, MantleScale = 1.0 },
	ClassHeavy = { Walk = 15.2, Sprint = 20.9, SprintFast = 29, Accel = 80, Jump = 6.0, AirAccel = 38, Climb = 11, MantleScale = 0.8 },
	Found = {
		EqualSpeed = 0, -- 1 = all classes move with the Medium profile (comparison)
		FastSprint = 0, -- 1 = SprintFast baseline instead of Sprint
		AutoSprint = 0, -- 1 = always sprint when moving forward (no sprint key)
		SprintMaxAngle = 65, -- sprint only while moving within this many degrees of the camera's forward
		Decel = 140, -- sprint -> walk speed-cap reduction rate (studs/s^2)
		CrouchScale = 0.5, -- crouch-walk speed = Walk * this
		AirControl = 1, -- 1 = air acceleration limited to the class AirAccel (momentum kept in the air), 0 = Roblox default
		CoyoteSeconds = 0.12, -- jump still allowed this long after walking off a ledge
		JumpBufferSeconds = 0.15, -- a jump pressed this long before landing fires on landing
		-- Owner 2026-12-02: sell speed with the camera instead of raw speed (FINALS-matched speeds felt slow). Extra FOV =
		-- (horizontal speed - class run speed) x SpeedFovPerStud, capped, eased by Movement (sprint ~ +4, slide ~ +9 deg).
		SpeedFovPerStud = 0.6,
		SpeedFovMax = 10,
		-- Movement Foundation v3 (owner directive 2026-12-04, "THE FINALS Jumping & Sliding Revision"):
		-- 3 = revised jump + slide (Jump3 / Slide3 below; the intended gameplay configuration)
		-- 1 = the previous behaviour (SlideLegacy + class Jump heights), kept for in-Play comparison ONLY. It can be
		--     selected only through the dev switch of the Studio test host (mf_dev, never in a live server).
		MoveModel = 3,
	},
	-- ===== Movement Foundation v3: ordinary jump. No published THE FINALS numbers exist for jump height or airtime and
	-- no calibrated footage was available on 2026-12-04, so Height / Airtime are ESTIMATES (see
	-- docs/prototypes/MOVEMENT_V3.md); they are the two numbers to replace when a measurement arrives.
	-- Workspace.Gravity is NOT changed: during an ordinary jump / fall the owning client applies a per-character upward
	-- force so the character feels an effective gravity of 8 * Height / Airtime^2. OWNER RULE 2026-12-11:
	-- this base gravity applies at ALL times. An ability keeps its own physics only while it owns the velocity; once it
	-- lets go (grapple, jump pad, knockback, wall-run / wall-jump, vault, dash) the fall uses this jump gravity again.
	Jump3 = {
		Height = 4.1, -- apex above the standing position, studs (1.18 m). Medium
		HeightLight = 4.1, -- no evidence of a class difference was found, so all three are equal
		HeightHeavy = 4.1,
		Airtime = 0.85, -- seconds from take-off to landing on level ground
		LandDipMinSpeed = 12, -- camera: a landing faster than this dips the view ...
		LandDipPerSpeed = 0.012, -- ... by this many studs per stud/s of fall speed ...
		LandDipMax = 0.5, -- ... capped
		RecoverSeconds = 0.6, -- after a slide ends below sprint speed, sprint returns at RecoverAccel for this long
		RecoverAccel = 40,
	},
	-- ===== Movement Foundation v3: slide. Qualitative reference only (official 10.3.0 notes: the speed needed to start
	-- a slide was "slightly decreased"; community: a delay between slides, slopes keep a slide going, a jump out of a
	-- slide keeps its speed). Numbers are ESTIMATES scaled to the official sprint speeds; nothing adds speed beyond
	-- the small entry boost, and that is capped and on a cooldown.
	Slide3 = {
		MinStartFrac = 0.85, -- needs this fraction of the class sprint speed (so: sprinting). Slower = crouch
		EntryBoostFrac = 0.15, -- entry adds this fraction of the class sprint speed ...
		EntryCapFrac = 1.15, -- ... but never to more than this x sprint (a faster arrival keeps its own speed)
		BoostCooldown = 1.5, -- ... and only once per this many seconds (chained slides get no second boost)
		Friction = 12, -- studs/s^2 on level ground
		SlopeAccel = 45, -- x sin(slope): downhill adds, uphill removes (the effective gravity of the v3 jump)
		MaxFrac = 1.6, -- hard cap = this x class sprint (downhill)
		MinSpeed = 10, -- slower than this the slide ends (into a crouch if still held, else standing)
		SteerRate = 1.7, -- rad/s toward the move input
		FaceRate = 12,
		MaxSeconds = 6, -- safety cap (a long downhill)
		ReentryDelay = 0.3,
		CoyoteSeconds = 0.12,
		JumpCarryDecay = 0, -- studs/s per s lost in the air after a slide-jump (0 = the slide's speed is carried to the landing)
		StandHeight = 5.9, -- headroom above the feet needed to stand up (standing body 5.7, low collider top ~4.4)
	},
	-- vault / mantle (heights are measured from the feet; R15 test avatar ~5.2 studs tall)
	Vault = {
		Enabled = 1,
		AutoMantle = 1, -- 1 = airborne + pushing into a reachable ledge mantles without a press
		MinHeight = 1.3, -- lower than this is a step (the Humanoid climbs it)
		VaultMax = 4.2, -- a thin obstacle up to this high is vaulted over (railing, low wall ~1.2 m)
		VaultDepth = 4.0, -- ... if its top ends within this distance (else it is mantled onto)
		MantleMax = 6.0, -- highest ledge top above the FEET that can be mantled (~1.7 m; from a jump apex this adds to the
		-- jump height); x class MantleScale
		Reach = 3.2, -- forward detection distance from the root
		VaultSeconds = 0.36,
		MantleBaseSeconds = 0.28, -- mantle time = base + PerStud * height
		MantlePerStud = 0.04,
		Clearance = 0.5, -- extra lift above the edge while moving over it
		ExitSpeedMin = 14, -- vault exit horizontal speed is at least this (entry speed kept, capped at the class sprint)
		MantleExitSpeed = 12,
		Cooldown = 0.25,
	},
	-- Light-class Grappling Hook v2 (owner directive 2026-12-02 + input correction): tap Q to fire a visible three-pronged
	-- hook; it extends, attaches and reels you in automatically; WASD + camera steer / swing; tap Q again to detach
	-- (momentum kept) or to cancel an extending shot. States: Idle -> Extending -> Attached -> Retracting.
	Grapple = {
		-- owner 2026-12-12 "Yes, 25 m" (THE FINALS wiki: 25 m max range) x 3.4896 studs/m; was 200 (~57 m). Dev switch Grapple_Range
		Range = 87.2,
		-- Cooldown matches a real THE FINALS match (official 12.00 notes, 2026-10-20: variable, depends on how long the
		-- grapple was active, min 4 s, max 7.5 s, one charge; the exact curve is not published). Here: starts at DETACH,
		-- 4 s + 3.5 s x (attached time / MaxSeconds). (The owner clip's 1-2 s re-throws were a practice / event arena.)
		CooldownMin = 4.0,
		CooldownMax = 7.5,
		MissCooldown = 0.4, -- a miss / cancel / invalid surface only blocks re-firing this long
		MaxSeconds = 4.0, -- maximum attached time, then automatic detachment
		-- extension / retraction
		ExtendSpeed = 420, -- hook travel speed (200 studs in ~0.48 s)
		RetractSpeed = 320, -- hook return speed after detach / miss / cancel (visual only)
		-- reel-in pull (cable tension model; the player is NOT driven to a coordinate)
		PullSpeed = 62, -- maximum reel-in speed along the cable
		PullAccel = 320, -- reel-in acceleration along the cable (strong initial pull; above gravity so it lifts)
		GravityScale = 0.3, -- fraction of gravity felt while attached (measured: 0.55 sagged a 74-stud roof-to-roof pull
		-- below the next roof edge; 0.3 keeps the line, swings still come from steering)
		-- control
		SteerAccel = 60, -- WASD + camera steering acceleration across the cable (swing / approach angle)
		SwingDamp = 0.35, -- per-second damping of the speed across the cable (no violent oscillation)
		MaxSpeed = 72, -- hard cap on total speed while attached and at release
		-- near the anchor: the reel-in eases off so you are never slammed into the surface; no auto-detach
		NearDistance = 7,
		HoldDistance = 2.8, -- reel-in stops at this distance from the anchor
		StuckSeconds = 0.5, -- attached and not moving (blocked by geometry) this long -> automatic detach
		-- release
		ReleaseUpCap = 70, -- release vertical speed cap (not applied while ReleaseKeep = 1)
		-- owner 2026-12-12: "the momentum of the pull of the grapple should be carried upon release". 1 = the velocity at
		-- the moment of release is kept intact (no MaxSpeed / ReleaseUpCap clamp at release) and, until the next landing,
		-- only base gravity, air drag (Move.AirCarryDecay above the run speed) and class air control (AirAccel, steering
		-- only: no input does not brake) act on it. 0 = the previous behaviour (clamped; no input brakes at AirAccel).
		ReleaseKeep = 1,
		-- owner 2026-12-12 (community guide: W flies you "directly to the point", S gives "a slight boost above" it, trading
		-- forward momentum for upward): on a plain anchor (no ledge goal, not ground / underside / moving prop) the pull
		-- aims the FEET at the anchor (1) instead of the waist (0); holding back (S) raises the aim point by up to BackLift
		-- studs above that, so the same pull speed turns from forward into upward
		-- owner 2026-12-12 follow-up ("pulls you a little too much upward"; owner clip 1cf0df0a 19.5 s: with no keys the eyes
		-- end only slightly above the hook): the aim point is raised by this FRACTION of the root height (1 = feet, 0 = waist)
		FeetToAnchor = 0.25,
		BackLift = 8,
		-- owner 2026-12-12 ("in the finals ... it carries on my momentum and I keep flying. Here it stops you at the point";
		-- owner clip: full speed until the wall, no slowdown): 1 = on a plain anchor the reel keeps full speed until HoldDistance
		-- and then goes slack (no braking), so a release near the point keeps the speed; 0 = previous easing to a stop
		ArriveCarry = 1,
		ReleaseFloorClass = 1, -- carried release speed (air drag, landing slide) falls to the class sprint speed (0 = old Move.RunSpeed 36)
		ArriveUpCap = 14, -- ArriveCarry at a ledge: upward speed at the let-go is capped to this (a hop over the lip)
		-- owner clip 19.5 s (no keys, wall): about 1.3 s hanging at the wall, then you drop. Detach this long after arriving
		-- within HoldDistance + 0.5 of a plain anchor (0 = off: hang until MaxSeconds)
		HangSeconds = 1.3,
		-- owner 2026-12-12 (THE FINALS: grappling the ground ahead carries you slightly upward): on a GROUND anchor the pull
		-- aims the feet (not the waist) at the anchor point, and if you are on the floor when it attaches you pop up at
		-- this upward speed (studs/s; 0 = off). First value, not measured from the reference.
		GroundPop = 16,
		-- owner 2026-12-12 ("Yes, keep speed"): landing from a grapple release with no key held keeps the carried speed
		-- and slides it down at this rate (studs/s per s) to the run speed, instead of stopping at once; 0 = previous
		ReleaseGroundDecay = 8,
		GroundLift = 2.5, -- ... and the feet aim this far ABOVE the ground anchor, so you stay just off the floor over it
		AssistDistance = 9, -- detaching this close to a top surface / ledge lip ...
		AssistUp = 14, -- ... raises upward speed to at least this (small landing assist, not a launch)
		JumpOffUp = 18, -- jump while attached: detach + this upward speed (a deliberate hop)
		UndersideNormalY = -0.35, -- surfaces facing down more than this count as UNDERSIDES (ceilings, overhang soffits)
		AllowUndersides = 1, -- owner 2026-12-02 (reference footage): undersides can be grappled - you hang / swing under
		-- them and, where the overhang has a reachable rim, are swung up over it (no launch: speed into the ceiling removed)
		AllowLooseParts = 1, -- owner 2026-12-02: unanchored props (e.g. a cube on a rope) can be grappled; the anchor follows
		-- the part (never another character)
		RimSearch = 14, -- how far past an underside anchor the overhang rim is searched for
		LipSearch = 10, -- Combat Dev bug fix 2026-12-11: a wall anchor with a ledge lip up to this far above it pulls you
		-- over the lip (was a fixed 5.5: anchors 5.5-10 under a roof edge hung on the wall until the time-out)
		-- v2.2 arrival (measured ~9 studs past an over-the-rim goal with no input): braking + settle near the goal
		GoalBrake = 220, -- final goal stage: reel speed <= sqrt(2 x this x distance left) (studs/s^2)
		GoalSettleDistance = 10, -- within this of the goal, with NO steering input ...
		GoalSettleDamp = 6, -- ... the speed across the cable is damped this much per second (steering: SwingDamp)
		-- v2.3 ground pulls / pull direction (owner footage 33-36 s: fire at the ground, dive, skim along it at speed)
		GroundAnchorRise = 2, -- a top surface at most this far above your feet is a GROUND anchor (pulled through it)
		GroundThroughDistance = 5, -- the cable lets go this close to a ground anchor (or once moving past it); speed kept
		GroundSteerAccel = 140, -- steering across the cable on a ground pull (air / wall pulls keep SteerAccel)
		DownPullSlope = 0.5, -- reduced gravity fades to full gravity as the cable slopes down to this (0.5 = 30 deg)
		-- v2.4 exit-momentum variants: 0 = A baseline (v2.3: release speed clamped to the shared carry cap
		-- Slide.MaxSpeed), 1 = B, 2 = C (release speed eased down to that cap over ExitCarryB / C s).
		-- Owner decision 2026-12-02: B is the default ("B (recommended)"); A / C stay switchable for comparison.
		ExitCarry = 1,
		ExitCarryB = 0.7,
		ExitCarryC = 1.0,
		ExitCarryTurnRate = 3.0, -- rad/s the carried direction turns toward the held direction (gradual steering)
		ExitCarryCancelDeg = 120, -- holding further than this from the carry direction (reversing) ends the carry
		LosEvery = 0.1, -- cable line-of-sight re-check interval (cut cable -> detach)
		-- server validation
		ServerRangeSlack = 2, -- attach point may be this much beyond Range from the recorded fire origin
		ServerPointTolerance = 2.0, -- attach point must lie this close to the fired line / the server's own ray hit
		OriginTolerance = 8, -- fire origin must be this close to the server's root (+ speed x latency)
		ServerTravelSlack = 0.15, -- attach may arrive this much (+ 2 x latency) sooner than the hook could travel
		-- v2.2 security bounds (not gameplay tuning)
		LooseMaxSpeed = 60, -- a moving prop's speed counted in the attach slack is capped here (studs/s)
		ServerLeashSlack = 20, -- the server ends an attachment if the root is farther than Range + this from the anchor
	},
	FCam = {
		FirstPerson = 0, -- 0 = third person (default), 1 = first person (dev toggle V)
		ThirdPersonZoom = 9, -- owner 2026-12-02: closer camera reads faster (was 11)
	},
	-- Optional wall-run (copied from PR #22 Rev 15s values; owner-reviewed there). Not needed for any objective.
	WallRun = {
		MinSpeed = 8,
		Speed = 36,
		Seconds = 4.0,
		ClimbSpeed = 30,
		AirClimbScale = 0.75,
		ClimbSeconds = 1.0,
		MaxSink = 6,
		TopClearance = 2.6,
		SideFacingMaxDot = 0.5,
		Gravity = 9,
		Reach = 3.2,
		Stick = 4,
		JumpOut = 40,
		JumpUp = 50,
		JumpCarrySeconds = 0.5,
		EdgeJumpGrace = 0.3,
		LeanDegrees = 8,
		ReattachDelay = 0.35,
		Flow = 2,
		EntryBlendSeconds = 0.14,
		MaxEntrySpeed = 52,
		SpeedSettle = 18,
		BackBrake = 40,
		MinCruise = 16,
		PeelDot = 0.6,
		PeelSeconds = 0.12,
		PeelOut = 16,
		ExitCarrySeconds = 0.25,
		ForwardLeanDegrees = 7,
		AnimRate = 1.5,
		RunAnimStuds = 14.8,
		StepsVolume = 0.45,
		CamPushOut = 2.5,
		CamLift = 0.6,
		PlantedLeanDegrees = 18,
	},
}

-- Movement Foundation v1: values that differ ONLY in the movement yard (CoreConfig.Foundation()); the Core Round yard
-- keeps the Tuning values above. Owner 2026-12-02: slide speeds scaled to the FINALS-matched sprint. There is no
-- official FINALS slide number, so the Core Round slide was scaled by the same factor as sprint (23 / 36 = 0.64):
-- entry = sprint + 10 (Light ~33 studs/s, about 1.44 x sprint as before), friction / slope scaled so a slide lasts
-- about as long as before; slides start only above every class's run speed (19.5 > 17.8).
CoreConfig.FoundationOverrides = {
	-- Owner 2026-12-02: camera and speed effects tuned for the FINALS-matched speeds (yard only)
	Move = {
		FovBase = 74, -- Roblox FieldOfView is vertical: 70 -> 74 (a slightly wider view, more ground rushing past)
	},
	SpeedFx = {
		MinSpeed = 19, -- streaks start just below the slowest sprint (Heavy 20.9; was 40, never reached at FINALS speeds)
		FullSpeed = 34, -- full at slide speed (was 75)
		StreakAlpha = 0.4, -- a little fainter, as they now show during every sprint (was 0.55)
	},
	Slide = {
		MinStartSpeed = 19.5,
		EntryBoost = 10,
		MaxEntrySpeed = 37,
		MaxSpeed = 37,
		Friction = 8.3,
		SlopeAccel = 48,
		MinSpeed = 9.6,
		PowerJumpFrom = 23,
		PowerJumpMinForward = 14,
	},
}

function CoreConfig.Tune(group: string, key: string): number
	local v = workspace:GetAttribute("CoreTune_" .. group .. "_" .. key)
	if typeof(v) == "number" and v == v and v >= 0 and v < 10000 then
		return v
	end
	local fo = (CoreConfig.FoundationOverrides :: any)[group]
	if fo and fo[key] ~= nil and workspace:GetAttribute(CoreConfig.FoundationAttribute) == true then
		return fo[key]
	end
	local g = (CoreConfig.Tuning :: any)[group]
	local d = g and g[key]
	assert(typeof(d) == "number", "unknown tuning " .. group .. "." .. key)
	return d
end

-- Team colours (team = Roblox Team; dummies use the CR_Team attribute). Unknown -> neutral white.
CoreConfig.TeamColors = {
	Cyan = Color3.fromRGB(40, 220, 255),
	Orange = Color3.fromRGB(255, 140, 40),
}
CoreConfig.NeutralColor = Color3.fromRGB(235, 235, 235)

return CoreConfig
