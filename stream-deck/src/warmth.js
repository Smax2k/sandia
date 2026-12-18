/** Pas d'un cran de molette, en points de réduction du bleu (20 crans sur la plage). */
export const STEP = 5;

/**
 * Variation de réduction pour une rotation, dans le sens du curseur de Sandia :
 * filtre maximal (chaud) à gauche, écran neutre à droite. Un cran vers la
 * droite retire donc 5 points de filtre.
 */
export function rotationDelta(ticks) {
	return -ticks * STEP;
}

/** Position de la barre, comme le curseur de l'app : pleine à 0 %, vide à 100 %. */
export function indicatorPosition(percent) {
	return 100 - clampPercent(percent);
}

export function clampPercent(percent) {
	if (!Number.isFinite(percent)) return 0;
	return Math.max(0, Math.min(100, percent));
}

export function reductionPercent(state) {
	return Math.round(clampPercent((state?.reduction ?? 0) * 100));
}

/** Barre de la molette : bleu pâle à 0 %, ambre chaud à 100 %. */
export function barColor(percent) {
	const t = clampPercent(percent) / 100;
	const from = [143, 184, 255];
	const to = [255, 157, 77];
	const mix = (index) => Math.round(from[index] + (to[index] - from[index]) * t);
	return `#${[0, 1, 2].map((index) => mix(index).toString(16).padStart(2, "0")).join("")}`;
}

/**
 * Contenu du bandeau tactile ($B1) pour un état renvoyé par Sandia.
 * La molette règle toujours le filtre actif (jour ou nuit).
 */
export function dialFeedback(state, label = "Sandia") {
	if (!state || !state.enabled || state.mode === "disabled") {
		return {
			title: label,
			value: "Désactivé",
			indicator: { value: 0, bar_fill_c: "#6B7280" },
		};
	}
	if (state.mode === "darkroom") {
		return {
			title: `${label} · Darkroom`,
			value: "Rouge",
			indicator: { value: 100, bar_fill_c: "#C0392B" },
		};
	}
	const percent = reductionPercent(state);
	const phase = state.phase === "night" ? "Nuit" : "Jour";
	const paused = state.paused || state.mode === "paused";
	return {
		title: paused ? `${label} · Pause` : `${label} · ${phase}`,
		value: `${percent} %`,
		indicator: { value: indicatorPosition(percent), bar_fill_c: barColor(percent) },
	};
}

export function offlineFeedback(label = "Sandia") {
	return {
		title: label,
		value: "Hors ligne",
		indicator: { value: 0, bar_fill_c: "#6B7280" },
	};
}
