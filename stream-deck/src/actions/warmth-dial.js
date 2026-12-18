import { SingletonAction } from "@elgato/streamdeck";
import { SandiaClient, launchSandia, sleep } from "../control-client.js";
import { dialFeedback, offlineFeedback, rotationDelta } from "../warmth.js";

const POLL_MS = 5000;

/**
 * Molette : règle le filtre que la barre unique de Sandia suit en ce moment
 * (jour ou nuit), dans le sens du curseur de l'app : rotation à gauche = plus
 * chaud, à droite = plus froid (écran neutre) ; appui ou toucher = activer /
 * désactiver Sandia. L'état est relu toutes les 5 s tant que la molette est
 * visible, pour suivre le passage jour/nuit et les réglages pris dans l'app.
 */
export class WarmthDialAction extends SingletonAction {
	manifestId = "fr.jbahu.sandia.warmth";
	#client;
	#launch;
	#settings = new Map();
	#states = new Map();
	#polls = new Map();
	#queues = new Map();
	#sequences = new Map();

	constructor({ client = new SandiaClient(), launch = launchSandia } = {}) {
		super();
		this.#client = client;
		this.#launch = launch;
	}

	onWillAppear(ev) {
		const action = ev.action;
		this.#settings.set(action.id, ev.payload.settings ?? {});
		const timer = setInterval(() => void this.#poll(action), POLL_MS);
		this.#polls.set(action.id, timer);
		void this.#poll(action);
	}

	onWillDisappear(ev) {
		clearInterval(this.#polls.get(ev.action.id));
		this.#polls.delete(ev.action.id);
		this.#settings.delete(ev.action.id);
		this.#states.delete(ev.action.id);
		this.#queues.delete(ev.action.id);
		this.#sequences.delete(ev.action.id);
	}

	async onDidReceiveSettings(ev) {
		this.#settings.set(ev.action.id, ev.payload.settings ?? {});
		const state = this.#states.get(ev.action.id);
		if (state) await this.#render(ev.action, state);
	}

	#label(action) {
		const label = this.#settings.get(action.id)?.label;
		return typeof label === "string" && label.trim() !== "" ? label : "Sandia";
	}

	async #render(action, state) {
		if (!action.isDial()) return;
		try {
			await action.setFeedback(dialFeedback(state, this.#label(action)));
		} catch {
			// L'action a pu disparaître entre-temps.
		}
	}

	async #renderOffline(action) {
		if (!action.isDial()) return;
		try {
			await action.setFeedback(offlineFeedback(this.#label(action)));
		} catch {
			// L'action a pu disparaître entre-temps.
		}
	}

	/** N'accepte une réponse que si aucune requête plus récente n'a été lancée. */
	#accept(action, sequence, state) {
		if (sequence < (this.#sequences.get(action.id) ?? 0)) return;
		this.#states.set(action.id, state);
		void this.#render(action, state);
	}

	async #poll(action) {
		if (!action.isDial()) return;
		if (this.#queues.get(action.id)) return; // une rotation est en cours
		const sequence = (this.#sequences.get(action.id) ?? 0) + 1;
		this.#sequences.set(action.id, sequence);
		try {
			const state = await this.#client.state();
			if (!this.#queues.get(action.id)) this.#accept(action, sequence, state);
		} catch {
			if ((this.#sequences.get(action.id) ?? 0) === sequence) {
				this.#states.delete(action.id);
				await this.#renderOffline(action);
			}
		}
	}

	#enqueue(action, task) {
		const previous = this.#queues.get(action.id) ?? Promise.resolve();
		const next = previous.catch(() => {}).then(task);
		this.#queues.set(action.id, next);
		next.finally(() => {
			if (this.#queues.get(action.id) === next) this.#queues.delete(action.id);
		});
		return next;
	}

	/** Première requête : si Sandia est fermé, on le lance et on réessaie. */
	async #requestWithLaunch(request) {
		try {
			return await request();
		} catch {
			await this.#launch();
			let lastError;
			for (let attempt = 0; attempt < 15; attempt++) {
				await sleep(200);
				try {
					await this.#client.state();
					return await request();
				} catch (error) {
					lastError = error;
				}
			}
			throw lastError ?? new Error("Sandia indisponible");
		}
	}

	async #mutate(action, request) {
		const sequence = (this.#sequences.get(action.id) ?? 0) + 1;
		this.#sequences.set(action.id, sequence);
		try {
			const state = await this.#requestWithLaunch(request);
			this.#accept(action, sequence, state);
		} catch {
			await action.showAlert();
			this.#states.delete(action.id);
			await this.#renderOffline(action);
		}
	}

	onDialRotate(ev) {
		const ticks = ev.payload.ticks;
		if (!ticks) return;
		const action = ev.action;
		return this.#enqueue(action, () =>
			this.#mutate(action, () => this.#client.adjust(rotationDelta(ticks))),
		);
	}

	#toggle(ev) {
		const action = ev.action;
		return this.#enqueue(action, () =>
			this.#mutate(action, () => this.#client.toggle()),
		);
	}

	onDialDown(ev) {
		return this.#toggle(ev);
	}

	onTouchTap(ev) {
		return this.#toggle(ev);
	}
}
