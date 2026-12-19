import { test } from "node:test";
import assert from "node:assert/strict";
import { plan, requestFor } from "./tools.js";
test("Begrenzte Auftragsauswahl ohne Werkzeuge oder Speicher beim Anbieter", async () => {
  const data = requestFor(
    "Pack die Milch noch auf die Liste!",
    undefined,
    false,
  );
  const body = JSON.parse(data);
  assert.equal(body.store, false);
  assert.equal(body.max_output_tokens, 400);
  assert.equal(body.text.format.strict, true);
  assert.equal(body.tools, undefined);
  assert.throws(() => requestFor(""));
  const mocked = (action) => async () =>
    Response.json({
      status: "completed",
      output: [
        {
          type: "message",
          content: [
            {
              type: "output_text",
              text: JSON.stringify({
                actions: [{ action, text: "Milch", ort: "", wert: "" }],
              }),
            },
          ],
        },
      ],
    });
  assert.equal(
    (await plan(mocked("einkaufen"), {}, data)).actions[0].text,
    "Milch",
  );
  await assert.rejects(plan(mocked("execute"), {}, data));
  await assert.rejects(
    plan(async () => Response.json({ status: "incomplete" }), {}, data),
  );
});
