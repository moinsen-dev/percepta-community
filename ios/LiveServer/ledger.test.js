import test from "node:test";
import assert from "node:assert/strict";
import { Ledger } from "./ledger.js";
test("Zeit reservieren und Differenz genau einmal zurückgeben", () => {
  const db = new Ledger(":memory:", 180);
  db.reserve("a", 120);
  assert.equal(db.balance(), 60);
  assert.throws(() => db.reserve("b", 30));
  db.finish("a", 17);
  db.finish("a", 20);
  assert.equal(db.balance(), 163);
  assert.throws(() => db.reserve("a", 120));
  db.reserve("b", 120);
  db.finish("b", 150);
  assert.equal(db.balance(), 43);
});
test("Grenzen und ungültige Werte", () => {
  const db = new Ledger(":memory:", 60);
  for (const bad of [0, 61, -1, 121, NaN, 0.5, "1"])
    assert.throws(() => db.reserve("a", bad));
  db.reserve("a", 60);
  assert.throws(() => db.finish("a", -3));
  assert.equal(db.balance(), 0);
  db.finish("a", 0);
  assert.equal(db.balance(), 60);
});
test("Nur laufende Sitzung, keine doppelte Werkzeuganforderung, dauerhaftes Limit", () => {
  const db = new Ledger(":memory:", 120);
  assert.equal(db.reserveTool("a", "u", 1), false);
  db.reserve("a", 30);
  assert.equal(db.reserveTool("a", "u", 0), false);
  assert.equal(db.reserveTool("a", "u", 1), true);
  assert.equal(db.reserveTool("a", "u", 2), false);
  db.finish("a", 15);
  assert.equal(db.reserveTool("a", "v", 2), false);
  db.reserve("b", 30);
  assert.equal(db.reserveTool("b", "w", 1), false);
  assert.equal(db.reserveTool("b", "w", 81), false);
});
