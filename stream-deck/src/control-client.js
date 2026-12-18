import { execFile } from "node:child_process";
import { readFile } from "node:fs/promises";
import { homedir } from "node:os";
import { join } from "node:path";
import { promisify } from "node:util";

const execFileAsync = promisify(execFile);

export const CONTROL_URL = "http://127.0.0.1:47820";
export const TOKEN_PATH = join(homedir(), "Library", "Application Support", "Sandia", "control-token");
export const APP_PATH = "/Applications/Sandia.app";

/** Client du canal local de Sandia (même jeton que l'application). */
export class SandiaClient {
	#baseUrl;
	#tokenPath;
	#fetch;

	constructor({ baseUrl = CONTROL_URL, tokenPath = TOKEN_PATH, fetchImpl = fetch } = {}) {
		this.#baseUrl = baseUrl;
		this.#tokenPath = tokenPath;
		this.#fetch = fetchImpl;
	}

	async #request(method, path, body) {
		const token = (await readFile(this.#tokenPath, "utf8")).trim();
		const response = await this.#fetch(`${this.#baseUrl}${path}`, {
			method,
			headers: {
				"X-Sandia-Token": token,
				...(body ? { "Content-Type": "application/json" } : {}),
			},
			body: body ? JSON.stringify(body) : undefined,
			signal: AbortSignal.timeout(1500),
		});
		if (!response.ok) throw new Error(`Sandia ${method} ${path}: HTTP ${response.status}`);
		return response.json();
	}

	state() {
		return this.#request("GET", "/state");
	}

	adjust(deltaPercent) {
		return this.#request("POST", "/adjust", { deltaPercent });
	}

	toggle() {
		return this.#request("POST", "/toggle");
	}

	setEnabled(enabled) {
		return this.#request("POST", "/toggle", { enabled });
	}
}

/** Lance Sandia en arrière-plan, sans voler le focus. */
export async function launchSandia(appPath = APP_PATH) {
	try {
		await execFileAsync("/usr/bin/open", ["-g", appPath]);
	} catch {
		// L'appelant réessaiera la requête et signalera l'échec.
	}
}

export const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
