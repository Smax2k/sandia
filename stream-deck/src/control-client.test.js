import assert from "node:assert/strict";
import { mkdtemp, writeFile } from "node:fs/promises";
import { createServer } from "node:http";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { SandiaClient } from "./control-client.js";

const STATE = {
	enabled: true,
	mode: "scheduled",
	phase: "day",
	reduction: 0.4,
	kelvin: 2000,
	dayReduction: 0.4,
	nightReduction: 0.5,
	darkroom: false,
	paused: false,
};

async function fixture() {
	const dir = await mkdtemp(join(tmpdir(), "sandia-plugin-test-"));
	const tokenPath = join(dir, "control-token");
	await writeFile(tokenPath, "secret-token\n");
	const calls = [];
	const server = createServer((req, res) => {
		let body = "";
		req.on("data", (chunk) => (body += chunk));
		req.on("end", () => {
			calls.push({ method: req.method, url: req.url, token: req.headers["x-sandia-token"], body });
			if (req.headers["x-sandia-token"] !== "secret-token") {
				res.writeHead(401, { "Content-Type": "application/json" });
				res.end(JSON.stringify({ error: "unauthorized" }));
				return;
			}
			res.writeHead(200, { "Content-Type": "application/json" });
			if (req.url === "/adjust") {
				const delta = JSON.parse(body).deltaPercent;
				res.end(JSON.stringify({ ...STATE, reduction: STATE.reduction + delta / 100 }));
				return;
			}
			if (req.url === "/toggle") {
				res.end(JSON.stringify({ ...STATE, enabled: !STATE.enabled }));
				return;
			}
			res.end(JSON.stringify(STATE));
		});
	});
	await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
	const { port } = server.address();
	const baseUrl = `http://127.0.0.1:${port}`;
	return {
		baseUrl,
		client: new SandiaClient({ baseUrl, tokenPath }),
		calls,
		close: () => new Promise((resolve) => server.close(resolve)),
	};
}

test("le client lit l'état et envoie le jeton", async () => {
	const { client, calls, close } = await fixture();
	try {
		const state = await client.state();
		assert.equal(state.mode, "scheduled");
		assert.equal(calls[0].token, "secret-token");
		assert.equal(calls[0].method, "GET");
	} finally {
		await close();
	}
});

test("adjust envoie deltaPercent et récupère l'état mis à jour", async () => {
	const { client, calls, close } = await fixture();
	try {
		const state = await client.adjust(5);
		assert.equal(Math.round(state.reduction * 100), 45);
		assert.deepEqual(JSON.parse(calls[0].body), { deltaPercent: 5 });
	} finally {
		await close();
	}
});

test("toggle et setEnabled passent par /toggle", async () => {
	const { client, calls, close } = await fixture();
	try {
		const toggled = await client.toggle();
		assert.equal(toggled.enabled, false);
		assert.equal(calls[0].body, "");
		await client.setEnabled(true);
		assert.deepEqual(JSON.parse(calls[1].body), { enabled: true });
	} finally {
		await close();
	}
});

test("un mauvais jeton est refusé", async () => {
	const { baseUrl, close } = await fixture();
	const dir = await mkdtemp(join(tmpdir(), "sandia-plugin-test-"));
	const badToken = join(dir, "control-token");
	await writeFile(badToken, "wrong-token");
	const badClient = new SandiaClient({ baseUrl, tokenPath: badToken });
	try {
		await assert.rejects(() => badClient.state(), /HTTP 401/);
	} finally {
		await close();
	}
});
