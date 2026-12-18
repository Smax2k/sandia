import assert from "node:assert/strict";
import { test } from "node:test";
import { barColor, dialFeedback, offlineFeedback, reductionPercent, rotationDelta } from "./warmth.js";

test("le bandeau affiche le filtre actif et sa phase", () => {
	const day = dialFeedback({ enabled: true, mode: "scheduled", phase: "day", reduction: 0.34, paused: false });
	assert.equal(day.title, "Sandia · Jour");
	assert.equal(day.value, "34 %");
	// La barre suit le curseur de l'app : pleine à 0 %, vide à 100 %.
	assert.equal(day.indicator.value, 66);

	const night = dialFeedback({ enabled: true, mode: "scheduled", phase: "night", reduction: 0.72, paused: false });
	assert.equal(night.title, "Sandia · Nuit");
	assert.equal(night.value, "72 %");
	assert.equal(night.indicator.value, 28);
});

test("un état désactivé, en pause ou darkroom reste lisible", () => {
	const off = dialFeedback({ enabled: false, mode: "disabled", phase: "night", reduction: 0.5 });
	assert.equal(off.value, "Désactivé");
	assert.equal(off.indicator.value, 0);

	const paused = dialFeedback({ enabled: true, mode: "paused", phase: "day", reduction: 0.2, paused: true });
	assert.equal(paused.title, "Sandia · Pause");
	assert.equal(paused.value, "20 %");

	const darkroom = dialFeedback({ enabled: true, mode: "darkroom", phase: "night", reduction: 0.5 });
	assert.equal(darkroom.title, "Sandia · Darkroom");
	assert.equal(darkroom.value, "Rouge");
});

test("le libellé personnalisé remplace Sandia", () => {
	const feedback = dialFeedback({ enabled: true, mode: "scheduled", phase: "day", reduction: 0 }, "Écran");
	assert.equal(feedback.title, "Écran · Jour");
});

test("les valeurs hors plage sont bornées", () => {
	assert.equal(reductionPercent({ reduction: -1 }), 0);
	assert.equal(reductionPercent({ reduction: 2 }), 100);
	assert.equal(reductionPercent({ reduction: Number.NaN }), 0);
	assert.equal(barColor(-10), "#8fb8ff");
	assert.equal(barColor(110), "#ff9d4d");
});

test("hors ligne reste explicite", () => {
	assert.equal(offlineFeedback().value, "Hors ligne");
});

test("la molette suit le sens du curseur de Sandia : gauche plus chaud, droite plus froid", () => {
	assert.equal(rotationDelta(1), -5);
	assert.equal(rotationDelta(-2), 10);
});
