-- Game Passes (achats en Robux) : identifiants créés par Antoine sur le tableau de bord Roblox (Créations > le jeu >
-- Monétisation > Passes). Tant qu'un identifiant vaut 0, l'objet correspondant reste caché dans le jeu.
-- Tenues Robux (D121, divergence assumée avec D15 : elles donnent le Drip maximal, voir design/DECISIONS.md).

-- Prix conseillés en commentaire (D129, design/06_MONETISATION.md) : le prix réel est celui du Creator Hub, le jeu le lit
-- sur Roblox.

return {
	-- Ensemble (StyleSets, id) -> identifiant du Game Pass
	StyleSets = {
		CosmicEmperor = 2092438182, -- 399 R$ (D158, 599 avant)
		GoldenTitan = 2093512155, -- 399 R$ (D158, 599 avant)
		NeonPhantom = 2094484138, -- 149 R$ (D158, 299 avant)
		GymDragon = 2094370204, -- 299 R$ (D158, 499 avant ; D122)
		EternalSun = 2092636210, -- 249 R$ (D158, 399 avant)
		MechaMogger = 2094406171, -- 249 R$ (D158, 399 avant)
		MarbleStatue = 2092726212, -- 149 R$ (D158, 299 avant)
		InfernalDemon = 2093134096, -- 299 R$ (D158, 499 avant)
	},
}
