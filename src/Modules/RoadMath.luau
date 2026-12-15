--!strict
-- RoadMath.luau
-- Matematika Cubic Hermite Spline 3D, basis orientasi (Direction/Grade/Bank), dan adaptive subdivision.
-- Dipakai bersama oleh GizmoController, TerrainTools, dan RoadNetwork.

export type SampleFrame = {
	CFrame: CFrame,
	Position: Vector3,
	Right: Vector3,
	Up: Vector3,
	Look: Vector3,
	T: number,
}

local RoadMath = {}

-- Membentuk CFrame titik jalan dari sudut Direction (Yaw), Grade (Pitch/Tanjakan), dan Bank (Roll/Miring) dalam derajat.
-- Konvensi: arah maju segmen adalah -Z lokal (`LookVector`), kanan adalah +X (`RightVector`), atas adalah +Y (`UpVector`).
function RoadMath.MakeNodeCFrame(pos: Vector3, yawDeg: number, gradeDeg: number, bankDeg: number): CFrame
	local yaw = math.rad(yawDeg)
	local pitch = math.rad(gradeDeg)
	local roll = math.rad(bankDeg)
	return CFrame.new(pos) * CFrame.fromOrientation(pitch, yaw, roll)
end

-- Mengekstrak sudut Direction (Yaw), Grade (Pitch), dan Bank (Roll) dalam derajat dari CFrame.
function RoadMath.ExtractAngles(cf: CFrame): (number, number, number)
	local pitch, yaw, roll = cf:ToOrientation()
	return math.deg(yaw), math.deg(pitch), math.deg(roll)
end

-- Normalisasi sudut ke rentang (-180, 180] derajat agar angka di UI rapi.
function RoadMath.NormalizeDeg(deg: number): number
	local wrapped = (deg + 180) % 360 - 180
	if wrapped <= -180 then
		wrapped += 360
	end
	return wrapped
end

-- Pembulatan angka untuk tampilan UI & penyimpanan attribute yang bersih.
function RoadMath.Round(val: number, decimals: number?): number
	local mult = 10 ^ (decimals or 1)
	local r = math.floor(val * mult + 0.5) / mult
	if r == -0 then
		return 0
	end
	return r
end

-- Evaluasi posisi dan turunan pertama Cubic Hermite Spline pada t in [0, 1].
function RoadMath.EvalHermite(p0: Vector3, m0: Vector3, p1: Vector3, m1: Vector3, t: number): (Vector3, Vector3)
	local t2 = t * t
	local t3 = t2 * t

	local h00 = 2 * t3 - 3 * t2 + 1
	local h10 = t3 - 2 * t2 + t
	local h01 = -2 * t3 + 3 * t2
	local h11 = t3 - t2

	local pos = p0 * h00 + m0 * h10 + p1 * h01 + m1 * h11

	local dh00 = 6 * t2 - 6 * t
	local dh10 = 3 * t2 - 4 * t + 1
	local dh01 = -6 * t2 + 6 * t
	local dh11 = 3 * t2 - 2 * t

	local deriv = p0 * dh00 + m0 * dh10 + p1 * dh01 + m1 * dh11
	return pos, deriv
end

-- Menentukan jumlah segmen secara otomatis (adaptif) agar tidak butuh tombol Detail Level di UI:
-- jalan lurus datar cukup 1 segmen (hemat part), belokan/tanjakan/banking otomatis diperhalus.
function RoadMath.ComputeAdaptiveSteps(
	p0: Vector3,
	look0: Vector3,
	bank0: number,
	p1: Vector3,
	look1: Vector3,
	bank1: number,
	totalWidth: number
): number
	local chord = (p1 - p0).Magnitude
	if chord < 0.05 then
		return 1
	end

	local chordDir = (p1 - p0).Unit
	local dotStart = math.clamp(look0:Dot(chordDir), -1, 1)
	local dotEnd = math.clamp(look1:Dot(chordDir), -1, 1)
	local dotEnds = math.clamp(look0:Dot(look1), -1, 1)

	local angleBend = math.acos(dotStart) + math.acos(dotEnd) + math.acos(dotEnds) * 0.5
	local bankDiff = math.abs(bank1 - bank0)

	-- Jika benar-benar lurus tanpa perubahan tanjakan maupun banking, cukup 1 part saja
	if angleBend < 0.015 and bankDiff < 0.25 then
		return 1
	end

	-- Semakin lebar jalan & semakin tajam belokan, langkah subdivision diperhalus agar tepi luar tetap mulus
	local widthFactor = math.clamp(totalWidth / 16, 0.75, 2.5)
	local stepsByAngle = math.ceil((math.deg(angleBend) / 4.5) * math.sqrt(widthFactor))
	local stepsByBank = math.ceil(bankDiff / 3.0)
	local stepsByLen = math.ceil(chord / 10)
	local steps = math.max(stepsByAngle, stepsByBank, math.min(stepsByLen, 24), 4)
	return math.clamp(steps, 1, 72)
end

-- Menghasilkan daftar frame ortonormal sepanjang kurva Cubic Hermite dari Start ke End.
function RoadMath.SampleSegment(
	startPos: Vector3,
	startYaw: number,
	startGrade: number,
	startBank: number,
	endPos: Vector3,
	endYaw: number,
	endGrade: number,
	endBank: number,
	totalWidth: number,
	forcedSteps: number?
): { SampleFrame }
	local cf0 = RoadMath.MakeNodeCFrame(startPos, startYaw, startGrade, startBank)
	local cf1 = RoadMath.MakeNodeCFrame(endPos, endYaw, endGrade, endBank)

	local look0 = cf0.LookVector
	local look1 = cf1.LookVector
	local chord = (endPos - startPos).Magnitude
	local tangentScale = math.max(chord * 0.95, 1.0)
	local m0 = look0 * tangentScale
	local m1 = look1 * tangentScale

	local steps = forcedSteps
		or RoadMath.ComputeAdaptiveSteps(startPos, look0, startBank, endPos, look1, endBank, totalWidth)

	local frames: { SampleFrame } = {}
	for i = 0, steps do
		local t = i / steps
		local pos, deriv = RoadMath.EvalHermite(startPos, m0, endPos, m1, t)
		local look = if deriv.Magnitude > 1e-4 then deriv.Unit else look0

		-- Basis dasar menghadap look dengan acuan world-up, lalu putar roll sesuai interpolasi Bank
		local worldUp = Vector3.yAxis
		if math.abs(look:Dot(worldUp)) > 0.98 then
			worldUp = Vector3.zAxis
		end
		local baseRight = look:Cross(worldUp).Unit
		local baseUp = baseRight:Cross(look).Unit

		-- Interpolasi halus SmoothStep untuk Bank agar transisi miring tidak kaku
		local smoothT = t * t * (3 - 2 * t)
		local bankRad = math.rad(startBank + (endBank - startBank) * smoothT)
		local cosB = math.cos(bankRad)
		local sinB = math.sin(bankRad)

		local right = (baseRight * cosB + baseUp * sinB).Unit
		local up = right:Cross(look).Unit
		local frameCF = CFrame.fromMatrix(pos, right, up, -look)

		table.insert(frames, {
			CFrame = frameCF,
			Position = pos,
			Right = right,
			Up = up,
			Look = look,
			T = t,
		})
	end

	return frames
end

return RoadMath
