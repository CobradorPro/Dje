--[[
	MONSTRO CINZA  |  LocalScript único (mobile e PC)
	Onde colocar: StarterPlayer > StarterPlayerScripts

	Como é um LocalScript, o modelo aparece somente na SUA tela.
	Tudo é gerado por código: nenhum asset ou mesh externo.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

---------------------------------------------------------------------
-- CONFIGURAÇÃO
---------------------------------------------------------------------
local NOME_MODELO = "MonstroCinza_Local"
local NOME_GUI = "MonstroCinzaUI"
local ESCALA_INICIAL = 1      -- 1 = 10 studs de altura
local DETALHE_CALCA = 1       -- use 0.7 em celular fraco
local PPS = 140.7             -- "pixels da foto" por stud

local rgb = Color3.fromRGB
local COR = {
	pele      = rgb(188, 185, 190),
	peleSombra= rgb(146, 141, 150),
	veia      = rgb(176, 172, 180),
	sulco     = rgb(105, 99, 110),
	dente     = rgb(226, 220, 204),
	boca      = rgb(36, 20, 26),
	mamilo    = rgb(162, 148, 156),
	unha      = rgb(166, 155, 163),
	calca     = rgb(24, 23, 28),
	calcaLuz  = rgb(30, 29, 35),
	calcaSomb = rgb(18, 17, 22),
	faixa     = rgb(21, 20, 25),
	faixaLuz  = rgb(34, 33, 40),
}

---------------------------------------------------------------------
-- NÚCLEO DE GEOMETRIA
-- Todas as medidas abaixo são em pixels da foto de referência:
-- x = horizontal, y = vertical (para baixo), d = profundidade (frente +)
---------------------------------------------------------------------
local specs = {}        -- lista de peças a criar
local pele = {}         -- elipsoides de pele (para "colar" detalhes na superfície)
local grupoAtual, tAtual = nil, nil

local function P(x, y, d)
	return Vector3.new((490 - x) / PPS, (1652 - y) / PPS, -(d or 0) / PPS)
end

local function add(s)
	s.grupo, s.t = grupoAtual, tAtual
	specs[#specs + 1] = s
end

-- elipsoide decorativo (não entra no mapa de superfície)
local function deco(x, y, d, rx, ry, rz, cor, giro, mat)
	add({ k = "e", pos = P(x, y, d), rot = CFrame.Angles(0, 0, math.rad(giro or 0)),
		size = Vector3.new(2 * rx, 2 * ry, 2 * rz) / PPS, cor = cor or COR.pele, mat = mat })
end

-- elipsoide de pele (músculos, ossos...)
local function carne(x, y, d, rx, ry, rz, giro, cor)
	deco(x, y, d, rx, ry, rz, cor or COR.pele, giro)
	local a = math.rad(giro or 0)
	pele[#pele + 1] = { x = x, y = y, d = d, rx = rx, ry = ry, rz = rz, c = math.cos(a), s = math.sin(a) }
end

-- profundidade da superfície frontal da pele no ponto (x, y)
local function superficie(x, y)
	local melhor = nil
	for _, e in ipairs(pele) do
		local dx, dy = x - e.x, y - e.y
		local u = (dx * e.c + dy * e.s) / e.rx
		local v = (-dx * e.s + dy * e.c) / e.ry
		local q = 1 - u * u - v * v
		if q > 0 then
			local d = e.d + e.rz * math.sqrt(q)
			if not melhor or d > melhor then melhor = d end
		end
	end
	return melhor
end

local function catmull(a, b, c, d, t)
	return 0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t * t * t)
end

local function curva(pts, divisoes)
	local out = {}
	for i = 1, #pts - 1 do
		local p0, p1, p2, p3 = pts[i - 1] or pts[i], pts[i], pts[i + 1], pts[i + 2] or pts[i + 1]
		for j = 0, divisoes - 1 do
			local t, q = j / divisoes, {}
			for n = 1, #p1 do q[n] = catmull(p0[n], p1[n], p2[n], p3[n], t) end
			out[#out + 1] = q
		end
	end
	out[#out + 1] = pts[#pts]
	return out
end

-- tubo orgânico liso: pontos {x, y, d, raio}
local function tubo(pts, cor, semPele, aoCriar)
	local fino = curva(pts, 40)
	local acumulado = 0
	for i, q in ipairs(fino) do
		if i > 1 then
			local a = fino[i - 1]
			acumulado += math.sqrt((q[1] - a[1]) ^ 2 + (q[2] - a[2]) ^ 2 + (q[3] - a[3]) ^ 2)
		end
		local ponta = i == 1 or i == #fino
		if ponta or acumulado >= math.max(q[4] * 0.38, 2) then
			acumulado = 0
			if aoCriar then aoCriar((i - 1) / (#fino - 1)) end
			local a, b = fino[math.max(i - 1, 1)], fino[math.min(i + 1, #fino)]
			local dir = P(b[1], b[2], b[3]) - P(a[1], a[2], a[3])
			local r = q[4] / PPS
			-- alonga na direção do tubo; nas pontas fica esférico
			local borda = math.min(i - 1, #fino - i) / 40
			local alongar = 1 + math.min(borda * 2, 1)
			local rot = CFrame.new()
			if dir.Magnitude > 1e-5 then rot = CFrame.lookAt(Vector3.new(0, 0, 0), dir.Unit) end
			add({ k = "e", pos = P(q[1], q[2], q[3]), rot = rot,
				size = Vector3.new(2 * r, 2 * r, 2 * r * alongar), cor = cor or COR.pele })
			if not semPele then
				pele[#pele + 1] = { x = q[1], y = q[2], d = q[3], rx = q[4], ry = q[4], rz = q[4], c = 1, s = 0 }
			end
		end
	end
end

-- segmento alongado entre dois pontos 3D (veias, sulcos, tendões)
local function segmento(a, b, raio, cor, mat)
	local delta = b - a
	local len = delta.Magnitude
	if len < 1e-4 then return end
	local r = raio / PPS
	add({ k = "e", pos = (a + b) / 2, rot = CFrame.lookAt(Vector3.new(0, 0, 0), delta.Unit),
		size = Vector3.new(2 * r, 2 * r, len + 3.6 * r), cor = cor, mat = mat })
end

-- linha colada na pele: pontos {x, y}
local function linha(pts, raio, cor, elevar)
	local anterior = nil
	for _, q in ipairs(curva(pts, 4)) do
		local d = superficie(q[1], q[2])
		if d then
			local atual = P(q[1], q[2], d + (elevar or 0))
			if anterior then segmento(anterior, atual, raio, cor) end
			anterior = atual
		else
			anterior = nil
		end
	end
end

local function veia(pts, raio)
	linha(pts, raio or 2.4, COR.veia, (raio or 2.4) * 0.15)
end

local function sulco(pts, raio)
	linha(pts, raio or 2, COR.peleSombra, -(raio or 2) * 0.35)
end

-- ponto de pele elevado (nariz, sobrancelha, lábios)
local function relevo(pts, cor)
	local q3 = {}
	for i, q in ipairs(pts) do
		q3[i] = { q[1], q[2], (superficie(q[1], q[2]) or 40) + q[3], q[4] }
	end
	tubo(q3, cor or COR.pele, true)
end

-- triângulo 3D feito com duas WedgeParts
local function triangulo(a, b, c, cor, mat)
	local ab, ac, bc = b - a, c - a, c - b
	local abd, acd, bcd = ab:Dot(ab), ac:Dot(ac), bc:Dot(bc)
	if abd > acd and abd > bcd then
		c, a = a, c
	elseif acd > bcd and acd > abd then
		a, b = b, a
	end
	ab, ac, bc = b - a, c - a, c - b
	local cruz = ac:Cross(ab)
	if cruz.Magnitude < 1e-6 then return end
	local right = cruz.Unit
	local up = bc:Cross(right).Unit
	local back = bc.Unit
	local altura = math.abs(ab:Dot(up))
	add({ k = "w", pos = (a + b) / 2, rot = CFrame.fromMatrix(Vector3.new(0, 0, 0), right, up, back),
		size = Vector3.new(0.02, altura, math.abs(ab:Dot(back))), cor = cor, mat = mat })
	add({ k = "w", pos = (a + c) / 2, rot = CFrame.fromMatrix(Vector3.new(0, 0, 0), -right, up, -back),
		size = Vector3.new(0.02, altura, math.abs(ac:Dot(back))), cor = cor, mat = mat })
end

---------------------------------------------------------------------
-- TRONCO
---------------------------------------------------------------------
local function interpolar(perfil, y)
	if y <= perfil[1][1] then return perfil[1] end
	for i = 1, #perfil - 1 do
		local a, b = perfil[i], perfil[i + 1]
		if y <= b[1] then
			local t, q = (y - a[1]) / (b[1] - a[1]), {}
			for n = 1, #a do q[n] = a[n] + (b[n] - a[n]) * t end
			return q
		end
	end
	return perfil[#perfil]
end

local function tronco()
	-- caixa torácica, barriga e quadril (volumes grandes = superfície lisa)
	carne(488, 528, -4, 141, 93, 66)
	carne(490, 606, -5, 119, 108, 60)
	carne(492, 696, -6, 100, 112, 55)
	carne(492, 772, -4, 100, 56, 58)

	-- dorsais
	carne(366, 562, -14, 26, 72, 40, -18)
	carne(612, 562, -14, 26, 72, 40, 18)

	-- peitorais
	carne(424, 492, 30, 68, 34, 40, 14)
	carne(556, 492, 30, 68, 34, 40, -14)
	carne(419, 522, 39, 69, 55, 43, 10)
	carne(562, 522, 39, 68, 55, 43, -10)
	carne(442, 540, 35, 45, 35, 39, 0)
	carne(540, 540, 35, 45, 35, 39, 0)

	-- abdômen (tanquinho)
	local gomos = {
		{ 595, 22, 464, 523, 37 }, { 629, 22, 465, 522, 36 },
		{ 663, 22, 466, 521, 35 }, { 713, 40, 469, 519, 31 },
	}
	for _, g in ipairs(gomos) do
		local frente = superficie(g[3], g[1]) or 45
		carne(g[3], g[1], frente - 8.5, g[5], g[2], 14, 7)
		carne(g[4], g[1], frente - 8.5, g[5], g[2], 14, -7)
	end

	-- serráteis e costelas
	for i = 0, 3 do
		local y = 578 + i * 21
		carne(382 + i * 8, y, 17, 20, 9, 20, 32)
		carne(600 - i * 8, y, 17, 20, 9, 20, -32)
	end

	-- oblíquos
	tubo({ { 394, 650, 2, 11 }, { 408, 695, 17, 17 }, { 428, 740, 26, 14 }, { 450, 775, 30, 9 } })
	tubo({ { 590, 650, 2, 11 }, { 578, 695, 17, 17 }, { 560, 740, 26, 14 }, { 538, 775, 30, 9 } })

	-- clavículas
	tubo({ { 486, 464, 46, 4.5 }, { 450, 456, 45, 5.5 }, { 405, 451, 31, 5 }, { 362, 462, 16, 4 } })
	tubo({ { 498, 464, 46, 4.5 }, { 534, 456, 45, 5.5 }, { 578, 451, 31, 5 }, { 620, 462, 16, 4 } })
end

---------------------------------------------------------------------
-- PESCOÇO E OMBROS
---------------------------------------------------------------------
local function pescoco()
	carne(488, 456, -12, 94, 32, 47)
	tubo({ { 470, 372, 6, 37 }, { 476, 404, 2, 37 }, { 485, 438, -2, 44 }, { 490, 466, -6, 52 } })
	-- esternocleidomastoideos
	tubo({ { 438, 366, 12, 7 }, { 451, 398, 26, 9 }, { 473, 442, 37, 9 }, { 488, 466, 48, 7 } })
	tubo({ { 507, 366, 12, 7 }, { 506, 398, 26, 9 }, { 501, 442, 37, 9 }, { 494, 466, 48, 7 } })
	-- trapézios
	carne(424, 450, -14, 62, 27, 33, -24)
	carne(552, 450, -14, 62, 27, 33, 24)
	tubo({ { 455, 392, -18, 17 }, { 436, 426, -18, 23 }, { 398, 449, -18, 27 }, { 348, 475, -12, 27 } })
	tubo({ { 514, 392, -18, 17 }, { 540, 426, -18, 23 }, { 582, 449, -18, 27 }, { 632, 475, -12, 27 } })
	-- tendões do pescoço
	veia({ { 455, 392 }, { 462, 420 }, { 478, 450 } }, 2.6)
	veia({ { 500, 388 }, { 498, 420 }, { 493, 455 } }, 2.2)
	veia({ { 438, 390 }, { 436, 418 }, { 420, 440 }, { 398, 452 } }, 2.2)
	veia({ { 520, 392 }, { 522, 420 }, { 540, 442 }, { 568, 450 } }, 2.2)
	sulco({ { 480, 405 }, { 484, 430 }, { 490, 458 } }, 2)
end

---------------------------------------------------------------------
-- BRAÇOS E MÃOS
---------------------------------------------------------------------
local function bracos()
	-- deltoides (3 feixes)
	carne(318, 508, -4, 53, 69, 54, 28)
	carne(343, 493, 19, 33, 52, 37, 36)
	carne(298, 520, 8, 30, 52, 40, 22)
	carne(660, 508, -4, 53, 69, 54, -28)
	carne(635, 493, 19, 33, 52, 37, -36)
	carne(680, 520, 8, 30, 52, 40, -22)

	-- braço: bíceps e tríceps
	tubo({ { 325, 505, -4, 40 }, { 292, 585, -2, 40 }, { 264, 645, -2, 34 }, { 247, 692, -2, 30 } })
	tubo({ { 652, 505, -4, 40 }, { 678, 585, -2, 40 }, { 698, 645, -2, 34 }, { 712, 692, -2, 30 } })
	carne(298, 598, 17, 31, 64, 31, 27)
	carne(264, 598, -20, 29, 70, 34, 23)
	carne(674, 598, 17, 31, 64, 31, -25)
	carne(706, 598, -20, 29, 70, 34, -23)

	-- antebraço
	tubo({ { 248, 688, -2, 29 }, { 232, 735, 2, 36 }, { 217, 782, 3, 30 }, { 204, 830, 2, 23 }, { 193, 866, 0, 18 }, { 190, 892, 0, 19 } })
	tubo({ { 711, 688, -2, 29 }, { 732, 735, 2, 36 }, { 753, 782, 3, 30 }, { 770, 830, 2, 23 }, { 783, 866, 0, 18 }, { 787, 892, 0, 19 } })
	carne(236, 735, 13, 25, 56, 30, 29)
	carne(213, 738, 2, 23, 52, 28, 22)
	carne(728, 735, 13, 25, 56, 30, -29)
	carne(751, 738, 2, 23, 52, 28, -22)

	-- definição e veias (lado esquerdo e direito)
	sulco({ { 296, 466 }, { 322, 500 }, { 332, 545 } }, 2.2)
	sulco({ { 682, 466 }, { 658, 500 }, { 645, 545 } }, 2.2)
	sulco({ { 275, 500 }, { 285, 530 }, { 305, 552 } }, 1.8)
	sulco({ { 705, 500 }, { 693, 530 }, { 674, 552 } }, 1.8)
	veia({ { 322, 548 }, { 300, 590 }, { 282, 630 }, { 262, 672 }, { 252, 700 } }, 3)
	veia({ { 655, 548 }, { 678, 590 }, { 694, 630 }, { 708, 672 }, { 718, 700 } }, 3)

	local veiasEsq = {
		{ { 262, 690 }, { 240, 718 }, { 236, 748 }, { 218, 772 }, { 215, 800 }, { 198, 835 }, { 197, 865 } },
		{ { 236, 748 }, { 244, 775 }, { 228, 805 }, { 214, 838 }, { 205, 872 } },
		{ { 240, 718 }, { 216, 738 }, { 210, 765 }, { 196, 795 }, { 190, 830 } },
		{ { 218, 772 }, { 203, 798 }, { 205, 822 }, { 188, 860 } },
		{ { 258, 715 }, { 252, 745 }, { 238, 768 } },
	}
	for _, v in ipairs(veiasEsq) do
		veia(v, 2)
		local m = {}
		for i, q in ipairs(v) do m[i] = { 978 - q[1], q[2] } end
		veia(m, 2)
	end
end

local function mao(esp) -- esp = true para a mão direita
	local function X(x) if esp then return 978 - x end return x end
	local function T(pts)
		local n = {}
		for i, q in ipairs(pts) do n[i] = { X(q[1]), q[2], q[3], q[4] } end
		tubo(n)
	end
	-- palma
	T({ { 191, 882, 0, 19 }, { 193, 915, 2, 23 }, { 193, 945, 0, 22 } })
	T({ { 186, 895, -4, 16 }, { 180, 925, -6, 17 }, { 184, 950, -10, 13 } })
	T({ { 200, 895, 6, 16 }, { 209, 915, 16, 15 }, { 205, 940, 14, 11 } })
	-- polegar
	T({ { 205, 910, 16, 13 }, { 224, 928, 26, 13 }, { 236, 950, 30, 10.5 }, { 238, 965, 31, 9 }, { 239, 981, 30, 8 } })
	-- indicador, médio, anelar, mínimo
	T({ { 190, 935, 12, 12 }, { 186, 968, 24, 11 }, { 192, 993, 26, 9 }, { 208, 1009, 24, 8 }, { 228, 1022, 20, 6.5 } })
	T({ { 187, 940, -2, 11 }, { 181, 978, 6, 10 }, { 188, 1002, 6, 8.5 }, { 203, 1018, 4, 7.5 }, { 220, 1026, 2, 6.5 } })
	T({ { 186, 940, -15, 10 }, { 184, 978, -12, 9 }, { 192, 1000, -12, 8 }, { 206, 1014, -14, 7 }, { 219, 1018, -15, 6 } })
	T({ { 188, 938, -27, 9 }, { 190, 970, -28, 8 }, { 198, 994, -28, 7 }, { 209, 1006, -28, 6 } })
	-- unhas
	deco(X(239), 978, 37, 5.5, 9, 3, COR.unha)
	deco(X(227), 1018, 26, 6, 4, 3, COR.unha, esp and -30 or 30)
	-- tendões
	veia({ { X(188), 878 }, { X(192), 905 }, { X(186), 935 } }, 1.8)
	veia({ { X(196), 885 }, { X(204), 912 }, { X(218), 930 } }, 1.6)
	veia({ { X(188), 895 }, { X(178), 915 }, { X(180), 945 } }, 1.6)
end

---------------------------------------------------------------------
-- CABEÇA E ROSTO
---------------------------------------------------------------------
local function cabeca()
	carne(470, 299, 10, 52, 54, 56)
	carne(470, 310, -5, 50, 54, 54)
	carne(470, 340, 17, 45, 40, 47)
	carne(470, 372, 27, 30, 23, 32)
	carne(470, 385, 39, 19, 13, 20)           -- queixo
	carne(443, 332, 40, 19, 17, 22, 25)       -- maçãs do rosto
	carne(497, 332, 40, 19, 17, 22, -25)
	carne(421, 322, 2, 5, 14, 9, -8)         -- orelhas
	carne(519, 322, 2, 5, 14, 9, 8)
	deco(420, 322, 11, 2, 7, 2, COR.peleSombra, -8)
	deco(520, 322, 11, 2, 7, 2, COR.peleSombra, 8)

	-- sulcos ramificados da testa
	local sulcos = {
		{ { 455, 289 }, { 464, 304 }, { 461, 316 }, { 465, 328 } },
		{ { 479, 286 }, { 479, 302 }, { 474, 315 }, { 475, 328 } },
		{ { 431, 301 }, { 442, 314 }, { 455, 324 }, { 462, 334 } },
		{ { 510, 297 }, { 501, 312 }, { 489, 323 }, { 478, 334 } },
		{ { 422, 304 }, { 426, 318 }, { 434, 327 }, { 446, 331 } },
		{ { 519, 304 }, { 515, 318 }, { 507, 327 }, { 494, 331 } },
		{ { 441, 274 }, { 452, 286 }, { 455, 298 }, { 451, 306 } },
		{ { 493, 273 }, { 486, 287 }, { 488, 302 }, { 494, 309 } },
		{ { 436, 289 }, { 446, 293 }, { 453, 299 } },
		{ { 503, 288 }, { 494, 293 }, { 487, 298 } },
		{ { 464, 264 }, { 461, 276 }, { 466, 284 } },
		{ { 427, 329 }, { 443, 337 }, { 454, 341 } },
		{ { 513, 329 }, { 497, 338 }, { 486, 342 } },
	}
	for _, s in ipairs(sulcos) do
		linha(s, 1.2, COR.sulco, -0.2)
		local lado = s[1][1] < 470 and -4 or 4
		local r = {}
		for i, q in ipairs(s) do r[i] = { q[1] + lado, q[2] + 1 } end
		linha(r, 2.2, COR.pele, -1.9)
	end

	-- arcada das sobrancelhas
	relevo({ { 424, 309, -2, 3 }, { 440, 312, -1, 4.5 }, { 454, 322, -1, 4.5 }, { 466, 332, -1, 3.5 } })
	relevo({ { 516, 309, -2, 3 }, { 500, 312, -1, 4.5 }, { 486, 322, -1, 4.5 }, { 474, 332, -1, 3.5 } })

	-- olhos em fenda
	linha({ { 435, 320 }, { 446, 325 }, { 459, 334 } }, 2.2, COR.boca, 0.3)
	linha({ { 505, 320 }, { 494, 325 }, { 481, 334 } }, 2.2, COR.boca, 0.3)

	-- nariz pontudo
	relevo({ { 470, 296, -2, 2 }, { 470, 312, -1, 3.5 }, { 470, 330, 3, 5.5 }, { 470, 342, 5, 7 } })
	deco(463, 346, (superficie(463, 346) or 62) + 2, 3.2, 2.4, 3, COR.boca, 25)
	deco(477, 346, (superficie(477, 346) or 62) + 2, 3.2, 2.4, 3, COR.boca, -25)

	-- boca: sorriso enorme
	local cima  = { { 433, 337 }, { 445, 348 }, { 458, 352 }, { 471, 353 }, { 484, 351 }, { 497, 345 }, { 509, 332 } }
	local baixo = { { 433, 339 }, { 445, 362 }, { 458, 370 }, { 471, 372 }, { 484, 369 }, { 497, 359 }, { 509, 334 } }
	local c, b = curva(cima, 8), curva(baixo, 8)

	for i = 1, #c, 2 do
		local x, y1, y2 = c[i][1], c[i][2], b[i][2]
		local ym = (y1 + y2) / 2
		deco(x, ym, (superficie(x, ym) or 55) - 2, 4.5, (y2 - y1) / 2 + 1.2, 3.6, COR.boca)
	end
	local total = 15
	for n = 0, total - 1 do
		local i = 1 + math.floor((n + 0.5) / total * (#c - 1) + 0.5)
		local x, y1, h = c[i][1], c[i][2], b[i][2] - c[i][2]
		if h > 3 then
			for _, f in ipairs({ 0.29, 0.73 }) do
				local y = y1 + h * f
				deco(x, y, (superficie(x, y1 + h * 0.5) or 55) + 1.4, 2.75, h * 0.25, 2.6, COR.dente)
			end
		end
	end
	linha(cima, 1.7, COR.peleSombra, 1.4)
	linha(baixo, 1.9, COR.peleSombra, 1.2)
	linha({ { 431, 334 }, { 444, 346 }, { 458, 349 }, { 471, 349 }, { 484, 348 }, { 498, 341 }, { 511, 329 } }, 2.2, COR.pele, 0.6)
	linha({ { 433, 345 }, { 445, 366 }, { 458, 374 }, { 471, 377 }, { 484, 373 }, { 497, 363 }, { 510, 340 } }, 2.4, COR.pele, -1.3)
	sulco({ { 449, 380 }, { 470, 384 }, { 491, 379 } }, 1.5)
	linha({ { 484, 381 }, { 483, 390 } }, 1.6, COR.sulco, 0.3)

	-- veias do crânio
	veia({ { 448, 262 }, { 455, 272 }, { 450, 282 }, { 432, 292 }, { 424, 303 } }, 1.5)
	veia({ { 496, 260 }, { 488, 272 }, { 500, 282 }, { 512, 292 } }, 1.5)
	veia({ { 470, 252 }, { 474, 266 }, { 468, 280 }, { 470, 292 } }, 1.3)
	veia({ { 436, 345 }, { 440, 362 }, { 452, 380 } }, 1.6)
	veia({ { 506, 345 }, { 500, 362 }, { 489, 380 } }, 1.6)
end

---------------------------------------------------------------------
-- DETALHES DO TRONCO (depois dos músculos prontos)
---------------------------------------------------------------------
local function detalhes()
	-- contorno inferior e superior dos peitorais
	sulco({ { 352, 542 }, { 374, 568 }, { 414, 579 }, { 456, 579 }, { 484, 568 }, { 491, 545 } }, 2.6)
	sulco({ { 628, 542 }, { 607, 568 }, { 567, 579 }, { 527, 579 }, { 500, 568 }, { 493, 545 } }, 2.6)
	sulco({ { 491, 467 }, { 492, 500 }, { 491, 545 }, { 493, 580 } }, 2.4)
	sulco({ { 408, 462 }, { 382, 483 }, { 362, 515 }, { 352, 542 } }, 2.2)
	sulco({ { 572, 462 }, { 598, 483 }, { 618, 515 }, { 628, 542 } }, 2.2)
	-- linha alba e laterais do abdômen
	sulco({ { 493, 580 }, { 494, 640 }, { 493, 690 }, { 496, 748 } }, 2.3)
	sulco({ { 437, 588 }, { 437, 630 }, { 442, 690 }, { 452, 748 } }, 2)
	sulco({ { 551, 588 }, { 551, 630 }, { 546, 690 }, { 537, 748 } }, 2)
	for _, y in ipairs({ 611, 645, 679 }) do
		sulco({ { 442, y + 3 }, { 465, y - 1 }, { 490, y + 2 } }, 1.7)
		sulco({ { 497, y + 2 }, { 522, y - 1 }, { 546, y + 3 } }, 1.7)
	end
	-- mamilos e umbigo
	for _, x in ipairs({ 396, 586 }) do
		local d = superficie(x, 556) or 80
		deco(x, 556, d - 0.5, 6, 5, 3.5, COR.mamilo)
		deco(x, 556, d + 2.5, 2.4, 2.2, 2.2, COR.mamilo)
	end
	deco(496, 706, (superficie(496, 706) or 50) - 0.5, 3.5, 5.5, 3, COR.sulco)
	-- veias
	veia({ { 448, 752 }, { 446, 726 }, { 430, 706 }, { 424, 682 } }, 1.7)
	veia({ { 540, 752 }, { 544, 724 }, { 558, 702 }, { 562, 676 } }, 1.7)
	veia({ { 365, 505 }, { 388, 500 }, { 400, 486 }, { 424, 480 } }, 1.1)
	veia({ { 612, 500 }, { 590, 497 }, { 578, 482 }, { 552, 476 } }, 1.1)
	veia({ { 302, 480 }, { 310, 505 }, { 303, 530 }, { 312, 552 } }, 1.7)
	veia({ { 678, 480 }, { 668, 505 }, { 676, 530 }, { 666, 552 } }, 1.7)
end

---------------------------------------------------------------------
-- COSTAS (a foto não mostra: anatomia coerente com a frente)
---------------------------------------------------------------------
local function costas()
	-- escápulas, trapézio baixo e lombar
	deco(442, 522, -52, 50, 58, 22, COR.pele, -22)
	deco(540, 522, -52, 50, 58, 22, COR.pele, 22)
	deco(491, 490, -55, 34, 68, 18, COR.pele)
	deco(415, 590, -44, 34, 70, 22, COR.pele, 28)
	deco(567, 590, -44, 34, 70, 22, COR.pele, -28)
	deco(474, 695, -47, 19, 82, 17, COR.pele, -4)
	deco(510, 695, -47, 19, 82, 17, COR.pele, 4)

	-- linhas coladas na superfície de trás
	local function fundo(x, y)
		local melhor = nil
		for _, s in ipairs(specs) do
			if s.k == "e" and not s.grupo then
				local c, h = s.pos, s.size / 2
				if s.size.X > 30 / PPS then
					local dx = ((490 - x) / PPS - c.X) / h.X
					local dy = ((1652 - y) / PPS - c.Y) / h.Y
					local q = 1 - dx * dx - dy * dy
					if q > 0 then
						local z = c.Z + h.Z * math.sqrt(q)
						if not melhor or z > melhor then melhor = z end
					end
				end
			end
		end
		return melhor
	end
	local function risco(pts, raio)
		local anterior = nil
		for _, q in ipairs(curva(pts, 5)) do
			local z = fundo(q[1], q[2])
			if z then
				local atual = Vector3.new((490 - q[1]) / PPS, (1652 - q[2]) / PPS, z - 0.004)
				if anterior then segmento(anterior, atual, raio, COR.peleSombra) end
				anterior = atual
			end
		end
	end
	risco({ { 491, 440 }, { 491, 540 }, { 492, 640 }, { 492, 750 } }, 2.6)
	risco({ { 470, 488 }, { 425, 500 }, { 405, 545 }, { 430, 580 }, { 480, 560 } }, 2)
	risco({ { 512, 488 }, { 557, 500 }, { 577, 545 }, { 552, 580 }, { 502, 560 } }, 2)
	risco({ { 388, 610 }, { 430, 650 }, { 462, 700 }, { 476, 750 } }, 1.8)
	risco({ { 594, 610 }, { 552, 650 }, { 520, 700 }, { 506, 750 } }, 1.8)
end

---------------------------------------------------------------------
-- CANELAS E PÉS
---------------------------------------------------------------------
local function pernas()
	tubo({ { 336, 1345, 0, 47 }, { 335, 1420, 0, 37 }, { 330, 1480, 0, 26 }, { 325, 1530, -2, 27 }, { 322, 1568, -4, 31 } })
	tubo({ { 654, 1345, 0, 47 }, { 660, 1420, 0, 37 }, { 665, 1480, 0, 26 }, { 672, 1530, -2, 27 }, { 676, 1568, -4, 31 } })

	local function pe(dir)
		local s = dir and -1 or 1
		local function X(x) if dir then return 998 - x end return x end
		local function T(pts)
			local n = {}
			for i, q in ipairs(pts) do n[i] = { X(q[1]), q[2], q[3], q[4] } end
			tubo(n)
		end
		-- o pé direito da foto abre um pouco mais para fora
		local extra = dir and 14 or 0
		carne(X(323), 1622, -12, 27, 28, 36)
		carne(X(308), 1549, 0, 11, 15, 16)       -- maléolos
		carne(X(343), 1545, -4, 9, 14, 15)
		T({ { 323, 1560, -6, 31 }, { 313 - extra * 0.4, 1598, 24, 34 }, { 297 - extra, 1619, 62, 28 } })
		carne(X(308 - extra * 0.5), 1627, 20, 33, 23, 56)   -- sola
		carne(X(290 - extra), 1626, 58, 46, 23, 34, -20 * s)
		local dedos = {
			{ { 316, 1614, 62, 19 }, { 325, 1630, 92, 18 }, { 327, 1633, 110, 16 } },
			{ { 298, 1613, 62, 14 }, { 289, 1628, 90, 13 }, { 286, 1636, 104, 12.5 } },
			{ { 284, 1612, 56, 12 }, { 269, 1628, 84, 11.5 }, { 264, 1636, 96, 11 } },
			{ { 272, 1610, 50, 11 }, { 255, 1627, 74, 10.5 }, { 250, 1635, 86, 10 } },
			{ { 264, 1606, 42, 10 }, { 246, 1624, 60, 9.5 }, { 239, 1632, 73, 9 } },
		}
		for _, dedo in ipairs(dedos) do
			local d2 = {}
			for i, q in ipairs(dedo) do d2[i] = { q[1] - extra, q[2], q[3], q[4] } end
			T(d2)
			local f = d2[#d2]
			deco(X(f[1]), f[2] - f[4] * 0.62, f[3] + f[4] * 0.55, f[4] * 0.55, f[4] * 0.34, f[4] * 0.5, COR.unha)
		end
		-- tendões do peito do pé
		for _, v in ipairs({
			{ { 322, 1545 }, { 318, 1575 }, { 320, 1605 }, { 324, 1622 } },
			{ { 318, 1550 }, { 305, 1585 }, { 292, 1612 }, { 286, 1626 } },
			{ { 312, 1570 }, { 290, 1596 }, { 272, 1620 } },
			{ { 310, 1565 }, { 292, 1580 }, { 264, 1612 } },
		}) do
			local m = {}
			for i, q in ipairs(v) do m[i] = { X(q[1] - (i > 1 and extra or 0)), q[2] } end
			veia(m, 1.8)
		end
		-- veias da canela
		for _, v in ipairs({
			{ { 308, 1388 }, { 326, 1415 }, { 322, 1445 }, { 338, 1475 }, { 334, 1510 }, { 322, 1545 } },
			{ { 362, 1390 }, { 350, 1420 }, { 334, 1440 }, { 318, 1468 }, { 316, 1505 } },
			{ { 338, 1388 }, { 344, 1420 }, { 340, 1455 }, { 346, 1490 } },
			{ { 304, 1415 }, { 314, 1440 }, { 310, 1465 } },
		}) do
			local m = {}
			for i, q in ipairs(v) do m[i] = { X(q[1]), q[2] } end
			veia(m, 2)
		end
	end
	pe(false)
	pe(true)
end

---------------------------------------------------------------------
-- CALÇA LARGA + FAIXA
---------------------------------------------------------------------
local function gauss(a, centro, largura)
	local dif = math.atan2(math.sin(a - centro), math.cos(a - centro))
	return math.exp(-(dif / largura) ^ 2)
end

-- perfil: {y, esquerda, direita, profundidade}; dobra(u, angulo) = deformação
local function tecido(perfil, lados, aneis, dobra)
	local y0, y1 = perfil[1][1], perfil[#perfil][1]
	local grade, def = {}, {}
	for i = 0, aneis do
		local u = i / aneis
		local y = y0 + (y1 - y0) * u
		local q = interpolar(perfil, y)
		local cx, rx, rz = (q[2] + q[3]) / 2, (q[3] - q[2]) / 2, q[4]
		grade[i], def[i] = {}, {}
		for j = 0, lados - 1 do
			local a = j / lados * math.pi * 2
			local f = dobra(u, a)
			def[i][j] = f
			grade[i][j] = P(cx + math.sin(a) * rx * (1 + f * 0.75), y, math.cos(a) * rz * (1 + f * 1.3))
		end
	end
	for i = 0, aneis - 1 do
		for j = 0, lados - 1 do
			local k = (j + 1) % lados
			local f = (def[i][j] + def[i][k] + def[i + 1][j] + def[i + 1][k]) / 4
			local cor = COR.calca
			if f > 0.035 then cor = COR.calcaLuz elseif f < -0.03 then cor = COR.calcaSomb end
			local a, b, c, d = grade[i][j], grade[i][k], grade[i + 1][j], grade[i + 1][k]
			triangulo(a, b, c, cor, Enum.Material.Fabric)
			triangulo(b, d, c, cor, Enum.Material.Fabric)
		end
	end
end

local function aro(cx, y, rx, rz, raio, cor, inclinacao, fase)
	local n = 30
	local pts = {}
	for i = 0, n do
		local a = i / n * math.pi * 2
		local yy = y + math.sin(a) * (inclinacao or 0) + math.sin(a * 3 + (fase or 0)) * 2.5
		pts[i] = P(cx + math.sin(a) * rx, yy, math.cos(a) * rz)
	end
	for i = 1, n do
		local a, b = pts[i - 1], pts[i]
		local eixo = (b - a).Unit
		local lado = eixo:Cross(Vector3.new(0, 1, 0)).Unit
		add({ k = "c", pos = (a + b) / 2, rot = CFrame.fromMatrix(Vector3.new(0, 0, 0), eixo, lado:Cross(eixo).Unit),
			size = Vector3.new((b - a).Magnitude, 2 * raio / PPS, 2 * raio / PPS), cor = cor, mat = Enum.Material.Fabric })
		add({ k = "e", pos = b, rot = CFrame.new(), size = Vector3.new(2, 2, 2) * (raio / PPS), cor = cor, mat = Enum.Material.Fabric })
	end
end

local function calca()
	local seg = math.floor(28 * DETALHE_CALCA)
	-- quadril
	tecido({
		{ 790, 384, 604, 68 }, { 835, 361, 622, 79 }, { 885, 336, 642, 86 },
		{ 945, 317, 658, 88 }, { 1000, 318, 658, 84 }, { 1036, 400, 592, 42 },
	}, seg + 4, math.floor(8 * DETALHE_CALCA), function(u, a)
		local pregas = math.sin(a * 11 + u * 2) * 0.035 * (1 - u * 0.5)
		return pregas + 0.05 * gauss(a, -0.55 - u * 0.5, 0.14) + 0.05 * gauss(a, 0.55 + u * 0.5, 0.14)
			- 0.06 * gauss(a, 0, 0.1) * u
	end)

	-- pernas
	local esquerda = {
		{ 930, 326, 490, 76 }, { 1000, 309, 495, 82 }, { 1040, 303, 494, 82 }, { 1090, 283, 481, 80 },
		{ 1140, 259, 473, 80 }, { 1190, 238, 465, 83 }, { 1230, 232, 457, 86 }, { 1275, 239, 445, 86 },
		{ 1310, 251, 431, 79 }, { 1340, 272, 413, 66 }, { 1362, 283, 396, 55 },
	}
	local direita = {
		{ 930, 490, 652, 76 }, { 1000, 494, 668, 82 }, { 1040, 497, 676, 82 }, { 1090, 505, 694, 80 },
		{ 1140, 508, 716, 80 }, { 1190, 510, 736, 83 }, { 1240, 514, 756, 86 }, { 1280, 525, 753, 86 },
		{ 1310, 541, 739, 79 }, { 1340, 571, 720, 66 }, { 1362, 592, 712, 55 },
	}
	for lado, perfil in ipairs({ esquerda, direita }) do
		local s = lado == 1 and 1 or -1
		tecido(perfil, seg, math.floor(14 * DETALHE_CALCA), function(u, a)
			local ang = a * s
			local f = math.sin(a * 5 + u * 5 + lado) * 0.022 + math.sin(a * 9 - u * 13) * 0.012
			-- dobra principal que desce em diagonal
			local c1 = 0.75 - u * 1.5
			f += 0.11 * gauss(ang, c1 + 0.2, 0.2) - 0.09 * gauss(ang, c1 - 0.12, 0.14)
			-- dobras do "balão" perto do tornozelo
			if u > 0.55 then
				local v = (u - 0.55) / 0.45
				local c2 = -0.9 + v * 1.7
				f += (0.1 * gauss(ang, c2, 0.22) - 0.09 * gauss(ang, c2 - 0.35, 0.16)) * math.sin(v * math.pi)
			end
			if u > 0.86 then f += math.sin(a * 11) * 0.07 * (u - 0.86) / 0.14 end
			return f
		end)
	end

	-- pregas soltas que caem da faixa
	local function prega(pts)
		local q = curva(pts, 5)
		for i = 2, #q do
			segmento(P(q[i - 1][1], q[i - 1][2], q[i - 1][3]), P(q[i][1], q[i][2], q[i][3]), q[i][4], COR.calcaLuz, Enum.Material.Fabric)
		end
	end
	prega({ { 470, 805, 68, 7 }, { 447, 870, 78, 9 }, { 412, 945, 81, 8 }, { 388, 1020, 72, 4 } })
	prega({ { 505, 805, 68, 7 }, { 522, 880, 80, 9 }, { 556, 955, 80, 8 }, { 578, 1040, 74, 4 } })
	prega({ { 488, 805, 70, 6 }, { 493, 900, 79, 7 }, { 494, 1000, 68, 5 }, { 494, 1030, 40, 3 } })

	-- barras (elástico no tornozelo)
	for i, x in ipairs({ 333, 652 }) do
		local rx = i == 1 and 45 or 50
		aro(x, 1362, rx, 48, 12, COR.calca, 3, i)
		aro(x, 1378, rx - 1, 47, 11, COR.faixa, 3, i + 2)
		deco(x, 1366, 0, rx, 9, 48, COR.calcaSomb, 0, Enum.Material.Fabric)
	end

	-- faixa enrolada na cintura
	aro(492, 752, 107, 68, 11, COR.faixaLuz, 3, 0)
	aro(492, 766, 108, 70, 13, COR.faixa, -7, 1)
	aro(492, 782, 110, 73, 13, COR.calca, 8, 2)
	aro(492, 797, 110, 74, 12, COR.faixa, -3, 3)
	aro(492, 775, 112, 75, 6, COR.faixaLuz, 17, 4)
end

---------------------------------------------------------------------
-- CAUDA BIFURCADA
---------------------------------------------------------------------
local function cauda()
	grupoAtual = "cauda"
	tubo({
		{ 540, 768, -52, 21 }, { 618, 763, -82, 21 }, { 690, 745, -78, 20 }, { 752, 710, -66, 20 },
		{ 791, 662, -60, 19 }, { 803, 612, -60, 19 }, { 791, 571, -60, 18.5 }, { 762, 535, -60, 18 },
		{ 737, 498, -60, 18 }, { 725, 462, -60, 17.5 }, { 724, 436, -60, 19 }, { 727, 417, -60, 19 },
		{ 719, 398, -60, 14 }, { 710, 386, -60, 12.5 },
	}, COR.pele, true, function(t) tAtual = t end)
	-- ramo lateral (nasce na bifurcação)
	tubo({
		{ 725, 455, -60, 15 }, { 737, 439, -60, 15.5 }, { 757, 436, -60, 15 }, { 780, 443, -60, 13.5 },
		{ 801, 453, -60, 13 }, { 815, 461, -60, 12 },
	}, COR.pele, true, function(t) tAtual = 0.8 + t * 0.2 end)

	-- veias da cauda
	local function veiaCauda(pts, t0, t1)
		local q = curva(pts, 4)
		for i = 2, #q do
			tAtual = t0 + (t1 - t0) * i / #q
			segmento(P(q[i - 1][1], q[i - 1][2], q[i - 1][3]), P(q[i][1], q[i][2], q[i][3]), 2, COR.veia)
		end
	end
	veiaCauda({ { 640, 752, -62 }, { 690, 748, -57 }, { 725, 730, -55 }, { 750, 705, -46 } }, 0.15, 0.3)
	veiaCauda({ { 798, 640, -42 }, { 806, 612, -41 }, { 796, 580, -43 }, { 770, 548, -42 } }, 0.4, 0.55)
	veiaCauda({ { 745, 515, -43 }, { 729, 482, -43 }, { 725, 450, -42 }, { 729, 424, -41 }, { 718, 396, -45 } }, 0.62, 0.95)
	grupoAtual, tAtual = nil, nil
end

---------------------------------------------------------------------
-- GERA TODA A RECEITA DO MODELO
---------------------------------------------------------------------
local gerado = false
local function gerar()
	if gerado then return end
	tronco()
	pescoco()
	bracos()
	mao(false)
	mao(true)
	cabeca()
	detalhes()
	costas()
	task.wait()
	pernas()
	calca()
	cauda()
	gerado = true
end

---------------------------------------------------------------------
-- CRIAÇÃO DO MODELO NO MAPA
---------------------------------------------------------------------
local modelo, raiz = nil, nil
local escala = ESCALA_INICIAL
local animar = true
local pecasCauda, relCauda, tCauda = {}, {}, {}
local construindo = false

local function remover()
	if modelo then modelo:Destroy() end
	modelo, raiz = nil, nil
	pecasCauda, relCauda, tCauda = {}, {}, {}
end

local function novaPeca(classe)
	local p = Instance.new(classe)
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.Massless = true
	return p
end

local function construir(origem, progresso)
	gerar()
	remover()
	local m = Instance.new("Model")
	m.Name = NOME_MODELO

	local r = novaPeca("Part")
	r.Name = "Raiz"
	r.Size = Vector3.new(0.2, 0.2, 0.2)
	r.Transparency = 1
	r.CanQuery = false
	r.CFrame = origem
	r.Parent = m
	m.PrimaryPart = r
	m.Parent = workspace
	modelo, raiz = m, r

	local total = #specs
	for i, s in ipairs(specs) do
		local p = novaPeca(s.k == "w" and "WedgePart" or "Part")
		p.CanQuery = false
		p.Color = s.cor
		p.Material = s.mat or Enum.Material.SmoothPlastic
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth

		local tam = s.size * escala
		local real = Vector3.new(math.max(tam.X, 0.05), math.max(tam.Y, 0.05), math.max(tam.Z, 0.05))
		if s.k == "c" then p.Shape = Enum.PartType.Cylinder end
		p.Size = real
		if s.k == "e" then
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Scale = Vector3.new(tam.X / real.X, tam.Y / real.Y, tam.Z / real.Z)
			mesh.Parent = p
		end
		p.CastShadow = math.max(tam.X, tam.Y, tam.Z) > 0.22 * escala

		local rel = CFrame.new(s.pos * escala) * s.rot
		p.CFrame = origem * rel
		p.Parent = m

		if s.grupo == "cauda" then
			local n = #pecasCauda + 1
			pecasCauda[n], relCauda[n], tCauda[n] = p, rel, s.t or 0
		end

		if i % 300 == 0 then
			if progresso then progresso(i / total) end
			task.wait()
			if modelo ~= m then return end
		end
	end

	-- colisores invisíveis (para ninguém atravessar o monstro)
	for _, c in ipairs({
		{ 335, 1300, 130, 700, 120 }, { 650, 1300, 130, 700, 120 }, { 490, 910, 300, 260, 150 },
		{ 490, 620, 280, 340, 130 }, { 470, 325, 100, 155, 110 },
	}) do
		local p = novaPeca("Part")
		p.Name = "Colisor"
		p.Transparency = 1
		p.CanCollide = true
		p.CastShadow = false
		p.Size = Vector3.new(c[3], c[4], c[5]) / PPS * escala
		p.CFrame = origem * CFrame.new(P(c[1], c[2], 0) * escala)
		p.Parent = m
	end
end

---------------------------------------------------------------------
-- POSICIONAMENTO
---------------------------------------------------------------------
local function chao(pos, alvo)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignorar = {}
	if player.Character then ignorar[#ignorar + 1] = player.Character end
	if modelo then ignorar[#ignorar + 1] = modelo end
	params.FilterDescendantsInstances = ignorar

	local hit = workspace:Raycast(pos + Vector3.new(0, 8, 0), Vector3.new(0, -600, 0), params)
	local base = hit and hit.Position or (pos - Vector3.new(0, 3, 0))
	local olhar = Vector3.new(alvo.X, base.Y, alvo.Z)
	if (olhar - base).Magnitude < 0.1 then olhar = base + Vector3.new(0, 0, -1) end
	return CFrame.lookAt(base, olhar)
end

---------------------------------------------------------------------
-- INTERFACE
---------------------------------------------------------------------
local antiga = playerGui:FindFirstChild(NOME_GUI)
if antiga then antiga:Destroy() end
local velho = workspace:FindFirstChild(NOME_MODELO)
if velho then velho:Destroy() end

local gui = Instance.new("ScreenGui")
gui.Name = NOME_GUI
gui.ResetOnSpawn = false
gui.DisplayOrder = 20
gui.Parent = playerGui

local function canto(obj, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r or 8)
	c.Parent = obj
end

local painel = Instance.new("Frame")
painel.AnchorPoint = Vector2.new(1, 0)
painel.Position = UDim2.new(1, -12, 0, 60)
painel.Size = UDim2.fromOffset(214, 270)
painel.BackgroundColor3 = rgb(20, 20, 25)
painel.BackgroundTransparency = 0.08
painel.Active = true
painel.ClipsDescendants = true
painel.Parent = gui
canto(painel, 14)

local borda = Instance.new("UIStroke")
borda.Color = rgb(120, 118, 130)
borda.Thickness = 1.5
borda.Parent = painel

local uiEscala = Instance.new("UIScale")
uiEscala.Parent = painel
local camera = workspace.CurrentCamera
local function ajustarTela()
	uiEscala.Scale = math.clamp(camera.ViewportSize.Y / 430, 0.7, 1.15)
end
ajustarTela()
camera:GetPropertyChangedSignal("ViewportSize"):Connect(ajustarTela)

local titulo = Instance.new("TextLabel")
titulo.BackgroundTransparency = 1
titulo.Position = UDim2.fromOffset(12, 0)
titulo.Size = UDim2.new(1, -50, 0, 36)
titulo.Font = Enum.Font.GothamBlack
titulo.Text = "MONSTRO CINZA"
titulo.TextSize = 15
titulo.TextColor3 = rgb(240, 238, 244)
titulo.TextXAlignment = Enum.TextXAlignment.Left
titulo.Active = true
titulo.Parent = painel

local function botao(texto, x, y, w, h, cor)
	local b = Instance.new("TextButton")
	b.Position = UDim2.fromOffset(x, y)
	b.Size = UDim2.fromOffset(w, h)
	b.BackgroundColor3 = cor or rgb(48, 47, 58)
	b.Font = Enum.Font.GothamBold
	b.Text = texto
	b.TextSize = 13
	b.TextColor3 = rgb(245, 245, 250)
	b.AutoButtonColor = true
	b.Parent = painel
	canto(b)
	return b
end

local bMin = botao("–", 176, 6, 30, 26)
local bColocar = botao("COLOCAR NO MAPA", 10, 40, 194, 44, rgb(222, 219, 228))
bColocar.TextColor3 = rgb(20, 20, 25)
bColocar.TextSize = 15
local bEscolher = botao("TOCAR PARA ESCOLHER", 10, 90, 194, 32)
local bGirarE = botao("⟲ GIRAR", 10, 128, 94, 30)
local bGirarD = botao("GIRAR ⟳", 110, 128, 94, 30)
local bMenor = botao("− MENOR", 10, 164, 94, 30)
local bMaior = botao("+ MAIOR", 110, 164, 94, 30)
local bAnimar = botao("CAUDA: MOVENDO", 10, 200, 94, 30)
bAnimar.TextSize = 10
local bRemover = botao("REMOVER", 110, 200, 94, 30, rgb(130, 42, 52))

local status = Instance.new("TextLabel")
status.BackgroundTransparency = 1
status.Position = UDim2.fromOffset(10, 236)
status.Size = UDim2.fromOffset(194, 28)
status.Font = Enum.Font.Gotham
status.TextSize = 12
status.TextWrapped = true
status.TextColor3 = rgb(175, 172, 185)
status.Text = "Pronto."
status.Parent = painel

local minimizado = false
bMin.Activated:Connect(function()
	minimizado = not minimizado
	painel.Size = UDim2.fromOffset(214, minimizado and 38 or 270)
	bMin.Text = minimizado and "+" or "–"
end)

-- arrastar pelo título
local arrastando, inicio, posInicial = nil, nil, nil
titulo.InputBegan:Connect(function(i)
	if i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1 then
		arrastando, inicio, posInicial = i, i.Position, painel.Position
	end
end)

local conexoes = {}
conexoes[#conexoes + 1] = UserInputService.InputChanged:Connect(function(i)
	if arrastando and (i == arrastando or i.UserInputType == Enum.UserInputType.MouseMovement) then
		local d = i.Position - inicio
		painel.Position = UDim2.new(posInicial.X.Scale, posInicial.X.Offset + d.X, posInicial.Y.Scale, posInicial.Y.Offset + d.Y)
	end
end)
conexoes[#conexoes + 1] = UserInputService.InputEnded:Connect(function(i)
	if arrastando and (i == arrastando or i.UserInputType == Enum.UserInputType.MouseButton1) then
		arrastando = nil
	end
end)

local function montar(origem)
	if construindo then return end
	construindo = true
	status.Text = "Esculpindo..."
	local ok, erro = pcall(construir, origem, function(f)
		status.Text = string.format("Construindo %d%%", math.floor(f * 100))
	end)
	construindo = false
	if ok then
		status.Text = string.format("No mapa! Tamanho x%.2f", escala)
	else
		warn("[MonstroCinza]", erro)
		status.Text = "Erro (veja o console F9)"
	end
end

local function colocarEm(origem)
	if construindo then return end
	if modelo then
		modelo:PivotTo(origem)
		status.Text = "Movido!"
	else
		montar(origem)
	end
end

local escolhendo = false
local function cancelarEscolha()
	escolhendo = false
	bEscolher.Text = "TOCAR PARA ESCOLHER"
end

bColocar.Activated:Connect(function()
	cancelarEscolha()
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then status.Text = "Espere o personagem nascer."; return end
	local frente = Vector3.new(hrp.CFrame.LookVector.X, 0, hrp.CFrame.LookVector.Z)
	frente = frente.Magnitude > 0.01 and frente.Unit or Vector3.new(0, 0, -1)
	colocarEm(chao(hrp.Position + frente * (8 + 6 * escala), hrp.Position))
end)

bEscolher.Activated:Connect(function()
	escolhendo = not escolhendo
	bEscolher.Text = escolhendo and "TOQUE NO CHÃO..." or "TOCAR PARA ESCOLHER"
end)

local function tocouMundo(pos)
	if not escolhendo or construindo then return end
	local raio = camera:ScreenPointToRay(pos.X, pos.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character, modelo }
	local hit = workspace:Raycast(raio.Origin, raio.Direction * 1500, params)
	if not hit then status.Text = "Toque em uma superfície."; return end
	cancelarEscolha()
	colocarEm(chao(hit.Position, camera.CFrame.Position))
end

conexoes[#conexoes + 1] = UserInputService.TouchTapInWorld:Connect(function(pos, naUI)
	if not naUI then tocouMundo(pos) end
end)
conexoes[#conexoes + 1] = UserInputService.InputBegan:Connect(function(i, processado)
	if not processado and i.UserInputType == Enum.UserInputType.MouseButton1 then
		tocouMundo(i.Position)
	end
end)

local function girar(graus)
	if modelo and not construindo then
		modelo:PivotTo(raiz.CFrame * CFrame.Angles(0, math.rad(graus), 0))
	end
end
bGirarE.Activated:Connect(function() girar(-30) end)
bGirarD.Activated:Connect(function() girar(30) end)

local function redimensionar(delta)
	if construindo then return end
	escala = math.clamp(escala + delta, 0.5, 4)
	if modelo then
		montar(raiz.CFrame)
	else
		status.Text = string.format("Tamanho x%.2f", escala)
	end
end
bMenor.Activated:Connect(function() redimensionar(-0.25) end)
bMaior.Activated:Connect(function() redimensionar(0.25) end)

bAnimar.Activated:Connect(function()
	animar = not animar
	bAnimar.Text = animar and "CAUDA: MOVENDO" or "CAUDA: PARADA"
end)

bRemover.Activated:Connect(function()
	cancelarEscolha()
	remover()
	status.Text = "Removido."
end)

---------------------------------------------------------------------
-- ANIMAÇÃO DA CAUDA
---------------------------------------------------------------------
local cfs = {}
conexoes[#conexoes + 1] = RunService.Heartbeat:Connect(function()
	if not (animar and modelo and raiz and not construindo) or #pecasCauda == 0 then return end
	local agora = os.clock()
	local base = raiz.CFrame
	table.clear(cfs)
	for i = 1, #pecasCauda do
		local t = tCauda[i]
		local peso = t * t
		local desvio = Vector3.new(
			math.sin(agora * 1.7 - t * 3.2) * 0.4 * peso,
			math.sin(agora * 1.2 - t * 2) * 0.08 * t,
			math.cos(agora * 1.7 - t * 3.2) * 0.35 * peso
		) * escala
		cfs[i] = base * (relCauda[i] + desvio)
	end
	workspace:BulkMoveTo(pecasCauda, cfs, Enum.BulkMoveMode.FireCFrameChanged)
end)

gui.Destroying:Connect(function()
	for _, c in ipairs(conexoes) do c:Disconnect() end
	remover()
end)
