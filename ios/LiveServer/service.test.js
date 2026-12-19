import { test } from "node:test";
import { EventEmitter, once } from "node:events";
import { randomUUID } from "node:crypto";
import { service } from "./service.js";
import assert from "node:assert/strict";

test("Zugang, Sperre, Abbruch, Endbeleg und Freigabe über lokales HTTP", async (t) => {
  const pass = randomUUID();
  const socket = new EventEmitter();
  socket.readyState = 1;
  socket.close = () => socket.emit("close");
  socket.send = (message) => {
    assert.equal(JSON.parse(message).type, "session.close");
    socket.emit(
      "message",
      JSON.stringify({ type: "session.closed", usage: { seconds: 11 } }),
    );
  };
  let count = 0;
  const server = service({
    key: "fixture",
    pass,
    limit: 90,
    file: ":memory:",
    connect: (url) => {
      assert.match(url, /\/sessions\/example\/attach$/);
      queueMicrotask(() => socket.emit("open"));
      return socket;
    },
    create: async (_, init) => {
      count++;
      assert.equal(JSON.parse(init.body).session.model, "gpt-live-1.2");
      return Response.json({
        session: { id: "example" },
        transport: { sdp: "answer" },
      });
    },
  });
  server.listen(0, "127.0.0.1");
  await once(server, "listening");
  t.after(() => server.close());
  const call = (route, data, token = pass) =>
    fetch("http://127.0.0.1:" + server.address().port + "/" + route, {
      headers: { Authorization: "Bearer " + token },
      method: data ? "POST" : "GET",
      body: JSON.stringify(data),
    });
  const request = { id: randomUUID(), sdp: "m=video m=audio", seconds: 60 };
  assert.equal((await call("start", request, "wrong")).status, 401);
  assert.equal((await call("start", { ...request, seconds: 91 })).status, 409);
  assert.equal(count, 0);
  assert.equal((await (await call("start", request)).json()).sdp, "answer");
  assert.equal(
    (await call("start", { ...request, id: randomUUID(), seconds: 20 })).status,
    409,
  );
  assert.deepEqual(await (await call("balance")).json(), {
    seconds: 30,
    pending: true,
  });
  await call("stop", request);
  await call("stop", request);
  assert.deepEqual(await (await call("balance")).json(), {
    seconds: 79,
    pending: false,
  });
  assert.equal(count, 1);
});

test("Stopp während des Aufbaus verhindert die Medienfreigabe", async (t) => {
  const pass = randomUUID();
  const request = { id: randomUUID(), sdp: "m=video m=audio", seconds: 30 };
  const socket = new EventEmitter();
  socket.readyState = 1;
  socket.close = () => socket.emit("close");
  socket.send = () =>
    socket.emit(
      "message",
      JSON.stringify({ type: "session.closed", usage: { seconds: 0 } }),
    );
  const server = service({
    key: "fixture",
    pass,
    limit: 30,
    file: ":memory:",
    connect: () => {
      queueMicrotask(() => socket.emit("open"));
      return socket;
    },
    create: async () => {
      const stopped = await call("stop");
      assert.equal(stopped.status, 200);
      return Response.json({
        session: { id: "example" },
        transport: { sdp: "answer" },
      });
    },
  });
  server.listen(0, "127.0.0.1");
  await once(server, "listening");
  t.after(() => server.close());
  const call = (path) =>
    fetch("http://127.0.0.1:" + server.address().port + "/" + path, {
      headers: { Authorization: "Bearer " + pass },
      method: path === "balance" ? "GET" : "POST",
      body: path === "balance" ? undefined : JSON.stringify(request),
    });
  const response = await call("start");
  assert.equal(response.status, 503);
  assert.deepEqual(await response.json(), {});
  assert.deepEqual(await (await call("balance")).json(), {
    seconds: 30,
    pending: false,
  });
});

test("Privater Zugang, Sprachsitzung ohne Kamera und keine Speichervorgabe", async (t) => {
  let payload;
  const server = service({
    key: "fixture",
    owner: "test",
    limit: 60,
    file: ":memory:",
    create: async (_, init) => {
      payload = JSON.parse(init.body);
      return Response.json({}, { status: 503 });
    },
  });
  server.listen(0, "127.0.0.1");
  await once(server, "listening");
  t.after(() => server.close());
  const headers = { "tailscale-user-login": "test", "x-percepta": "ios" };
  const base = "http://127.0.0.1:" + server.address().port;
  for (const h of [
    {},
    { "x-percepta": "ios" },
    { ...headers, origin: "https://example.org" },
    { ...headers, "tailscale-user-login": "other" },
  ]) {
    assert.equal((await fetch(base + "/balance", { headers: h })).status, 401);
  }
  const request = {
    id: randomUUID(),
    sdp: "m=audio",
    seconds: 20,
    video: false,
    voice: "juni",
  };
  const start = (data) =>
    fetch(base + "/start", {
      headers,
      method: "POST",
      body: JSON.stringify(data),
    });
  assert.equal(
    (await start({ ...request, sdp: "m=audio m=video" })).status,
    400,
  );
  assert.equal((await start(request)).status, 502);
  assert.equal(payload.session.model, "gpt-live-1.2");
  assert.equal(payload.session.store, false);
  assert.equal(payload.session.audio.output.voice, "juni");
  assert.match(payload.session.instructions, /Kamera ist anfangs aus/);
});
