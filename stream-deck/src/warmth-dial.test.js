import assert from "node:assert/strict";
import { test } from "node:test";
import { WarmthDialAction } from "./actions/warmth-dial.js";

const tick = () => new Promise((resolve) => setTimeout(resolve, 0));

function fakeAction(id = "dial-1") {
	const action = {
		id,
		feedbacks: [],
		alerts: 0,
		isDial: () => true,
		setFeedback: async (feedback) => {
			action.feedbacks.push(feedback);
		},
		showAlert: async () => {
			action.alerts += 1;
		},
		get last() {
			return action.feedbacks.at(-1);
		},
	};
	return action;
}

function fakeClient(initial) {
	let state = { ...initial };
	let offline = false;
	return {
		get stateValue() {
			return state;
		},
		get offline() {
			return offline;
		},
		setOffline(value) {
			offline = value;
		},
		async state() {
			if (offline) throw new Error("offline");
			return { ...state };
		},
		async adjust(deltaPercent) {
			if (offline) throw new Error("offline");
			const reduction = Math.max(0, Math.min(1, state.reduction + deltaPercent / 100));
			state = { ...state, reduction };
			return { ...state };
		},
		async toggle() {
			if (offline) throw new Error("offline");
			state = { ...state, enabled: !state.enabled, mode: state.enabled ? "disabled" : "scheduled" };
			return { ...state };
		},
	};
}

const BASE = {
	enabled: true,
	mode: "scheduled",
	phase: "day",
	reduction: 0.2,
	kelvin: 3200,
	dayReduction: 0.2,
	nightReduction: 0.5,
	darkroom: false,
	paused: false,
};

test("apparition : lit l'état, puis la rotation à gauche réchauffe le filtre actif", async () => {
	const action = fakeAction();
	const client = fakeClient(BASE);
	const dial = new WarmthDialAction({ client, launch: async () => {} });
	dial.onWillAppear({ action, payload: { settings: {} } });
	await tick();
	assert.equal(action.last.title, "Sandia · Jour");
	assert.equal(action.last.value, "20 %");

	await dial.onDialRotate({ action, payload: { settings: {}, ticks: -2 } });
	assert.equal(Math.round(client.stateValue.reduction * 100), 30);
	assert.equal(action.last.value, "30 %");

	await dial.onDialDown({ action, payload: { settings: {} } });
	assert.equal(client.stateValue.enabled, false);
	assert.equal(action.last.value, "Désactivé");

	await dial.onTouchTap({ action, payload: { settings: {} } });
	assert.equal(client.stateValue.enabled, true);
	assert.equal(action.last.value, "30 %");

	dial.onWillDisappear({ action });
});

test("plusieurs crans rapides sont appliqués dans l'ordre", async () => {
	const action = fakeAction();
	const client = fakeClient(BASE);
	const dial = new WarmthDialAction({ client, launch: async () => {} });
	dial.onWillAppear({ action, payload: { settings: { label: "Écran" } } });
	await tick();
	await Promise.all([
		dial.onDialRotate({ action, payload: { settings: {}, ticks: -1 } }),
		dial.onDialRotate({ action, payload: { settings: {}, ticks: -1 } }),
	]);
	assert.equal(Math.round(client.stateValue.reduction * 100), 30);
	assert.equal(action.last.title, "Écran · Jour");
	dial.onWillDisappear({ action });
});

test("hors ligne : affiche Hors ligne puis relance Sandia à la première rotation", async () => {
	const action = fakeAction();
	const client = fakeClient(BASE);
	client.setOffline(true);
	let launches = 0;
	const dial = new WarmthDialAction({
		client,
		launch: async () => {
			launches += 1;
			client.setOffline(false);
		},
	});
	dial.onWillAppear({ action, payload: { settings: {} } });
	await tick();
	assert.equal(action.last.value, "Hors ligne");

	await dial.onDialRotate({ action, payload: { settings: {}, ticks: 1 } });
	assert.equal(launches, 1);
	// Un cran à droite refroidit : 20 % → 15 %.
	assert.equal(Math.round(client.stateValue.reduction * 100), 15);
	assert.equal(action.last.value, "15 %");
	dial.onWillDisappear({ action });
});

test("si le lancement échoue, la molette alerte et reste hors ligne", async () => {
	const action = fakeAction();
	const client = fakeClient(BASE);
	client.setOffline(true);
	const dial = new WarmthDialAction({
		client,
		launch: async () => {
			throw new Error("open failed");
		},
	});
	await dial.onDialRotate({ action, payload: { settings: {}, ticks: 1 } });
	assert.equal(action.alerts, 1);
	assert.equal(action.last.value, "Hors ligne");
});
