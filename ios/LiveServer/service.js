import { instructions, requestFor, plan } from "./tools.js";
import { createServer } from "node:http";
import { timingSafeEqual } from "node:crypto";
import WebSocket from "ws";
import { Ledger } from "./ledger.js";

export function service({
  key,
  owner,
  toolLimit = 0,
  pass,
  limit,
  file,
  connect = (url, headers) =>
    new WebSocket(url, { headers, handshakeTimeout: 8000 }),
  create = fetch,
}) {
  if (!key || (!owner && (!pass || pass.length < 24)))
    throw Error("Missing provider credential or access pass");
  const ledger = new Ledger(file, Number(limit));
  const auth = { Authorization: "Bearer " + key };
  const expected = Buffer.from("Bearer " + pass);
  const active = new Map();
  const starting = new Map();
  function monitor(id, remote, seconds) {
    const socket = connect(
      "wss://api.openai.com/v1/live/sessions/" +
        encodeURIComponent(remote) +
        "/attach",
      auth,
    );
    let ready = false,
      closing = false,
      finalized = false;
    function stop() {
      if (closing) return;
      closing = true;
      if (socket.readyState === WebSocket.OPEN)
        socket.send(JSON.stringify({ type: "session.close" }));
      else socket.terminate();
    }
    active.set(id, stop);
    const timer = setTimeout(stop, Math.max(1, seconds) * 1000);
    return new Promise((resolve, reject) => {
      socket.on("open", () => {
        ready = true;
        resolve();
      });
      socket.on("message", (data) => {
        let event;
        try {
          event = JSON.parse(data.toString());
        } catch {
          stop();
          return;
        }
        if (event.type === "error")
          console.warn("Live error", event.error?.code);
        if (event.type === "session.closed") {
          if (
            Number.isFinite(event.usage?.seconds) &&
            event.usage.seconds >= 0
          ) {
            ledger.finish(id, event.usage.seconds);
            finalized = true;
          }
          socket.close();
        }
        if (
          event.type === "session.usage.updated" &&
          event.usage?.seconds >= seconds
        )
          stop();
      });
      socket.on("error", () => socket.terminate());
      socket.on("close", () => {
        active.delete(id);
        clearTimeout(timer);
        if (!ready) reject(Error("Control connection failed"));
        if (!finalized)
          console.warn("Sitzung ohne Endbeleg. Reservierung bleibt gesperrt.");
      });
    });
  }
  for (const row of ledger.pending()) {
    if (row.remote)
      monitor(row.id, row.remote, 0)
        .then(() => active.get(row.id)?.())
        .catch(() => {});
  }

  return createServer(async (req, res) => {
    function send(status, data = {}) {
      res.writeHead(status, {
        "Content-Type": "application/json",
        "Cache-Control": "no-store",
      });
      res.end(JSON.stringify(data));
    }
    const supplied = Buffer.from(req.headers.authorization || "");
    // Only behind local Tailscale Serve, which sets the authenticated identity.
    if (
      owner
        ? req.headers["tailscale-user-login"] !== owner ||
          req.headers.origin ||
          req.headers["x-percepta"] !== "ios"
        : supplied.length !== expected.length ||
          !timingSafeEqual(supplied, expected)
    )
      return send(401);
    if (req.method === "GET" && req.url === "/balance")
      return send(200, {
        seconds: ledger.balance(),
        pending: ledger.pending().length > 0,
      });
    if (req.method !== "POST") return send(404);
    let data;
    try {
      let body = "";
      for await (const chunk of req) {
        body += chunk;
        if (body.length > 128000) return send(413);
      }
      data = JSON.parse(body);
    } catch {
      return send(400);
    }
    if (
      !data ||
      typeof data.id !== "string" ||
      !/^[a-f0-9-]{36}$/i.test(data.id)
    )
      return send(400);
    const { id, seconds, sdp } = data;
    const video = data.video !== false;
    if (req.url === "/tools") {
      if (!active.has(id)) return send(409);
      let body;
      try {
        body = requestFor(data.input, data.previous, data.pending);
      } catch {
        return send(400);
      }
      if (!ledger.reserveTool(id, data.request, toolLimit)) return send(429);
      try {
        const result = await plan(create, auth, body);
        if (!active.has(id)) return send(409);
        return send(200, result);
      } catch {
        return send(502);
      }
    }
    if (req.url === "/stop") {
      if (starting.has(id)) starting.set(id, true);
      else active.get(id)?.();
      return send(200);
    }
    if (
      req.url !== "/start" ||
      typeof sdp !== "string" ||
      video !== sdp.includes("m=video") ||
      !sdp.includes("m=audio")
    )
      return send(400);
    try {
      ledger.reserve(id, seconds);
    } catch {
      return send(409);
    }
    try {
      starting.set(id, false);
      const reply = await create("https://api.openai.com/v1/live/sessions", {
        method: "POST",
        headers: { ...auth, "Content-Type": "application/json" },
        body: JSON.stringify({
          session: {
            model: "gpt-live-1.2",
            audio: {
              output: {
                voice: ["juni", "flitz", "nuri"].includes(data.voice)
                  ? data.voice
                  : "nuri",
              },
            },
            instructions,
            input: [
              {
                type: "message",
                role: "developer",
                content: [
                  {
                    type: "input_text",
                    text: "Begrüße sofort kurz auf Deutsch: Hallo, hier ist Percepta. Wie kann ich dir helfen? Warte dann. Kamera aus. Bei App-Aufträgen delegiere.",
                  },
                ],
              },
            ],
            store: false,
            delegation: { type: "client", acknowledgement_delay_ms: 800 },
          },
          transport: { type: "webrtc", sdp },
        }),
        signal: AbortSignal.timeout(13000),
      });
      if (!reply.ok) {
        const info = await reply.json().catch(() => ({}));
        console.warn(
          "Live HTTP",
          reply.status,
          info?.error?.code,
          info?.error?.param,
        );
        ledger.finish(id, 0);
        return send(502);
      }
      const result = await reply.json();
      const remote = result.session?.id;
      if (!remote || !result.transport?.sdp) throw Error("Invalid session");
      ledger.assign(id, remote);
      await monitor(id, remote, seconds);
      if (starting.get(id) || res.destroyed || !active.has(id)) {
        active.get(id)?.();
        return send(503);
      } else send(200, { sdp: result.transport.sdp });
    } catch (e) {
      console.warn("Live failed", e.name);
      send(502);
    } finally {
      starting.delete(id);
    }
  });
}
