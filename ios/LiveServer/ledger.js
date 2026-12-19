import { DatabaseSync } from "node:sqlite";

export class Ledger {
  constructor(file, seconds) {
    if (!Number.isSafeInteger(seconds) || seconds < 0)
      throw Error("Invalid budget");
    this.db = new DatabaseSync(file);
    this.db
      .exec(`CREATE TABLE IF NOT EXISTS tool_requests(call TEXT, request TEXT,PRIMARY KEY(call, request));
CREATE TABLE IF NOT EXISTS calls(
      id TEXT PRIMARY KEY, reserved INTEGER NOT NULL, billed INTEGER, remote TEXT);
      CREATE UNIQUE INDEX IF NOT EXISTS one_active ON calls((1)) WHERE billed IS NULL;`);
    this.limit = seconds;
  }
  reserveTool(id, request, cap) {
    if (
      !Number.isSafeInteger(cap) ||
      cap < 1 ||
      cap > 80 ||
      typeof request !== "string" ||
      !request.length ||
      request.length > 140
    )
      return false;
    return (
      this.db
        .prepare(
          "INSERT OR IGNORE INTO tool_requests SELECT ?,? WHERE (SELECT COUNT(*) FROM tool_requests) < ? AND EXISTS (SELECT 1 FROM calls WHERE id=? AND billed IS NULL)",
        )
        .run(id, request, cap, id).changes === 1
    );
  }
  balance() {
    return Math.max(
      0,
      this.limit -
        this.db
          .prepare(
            "SELECT coalesce(sum(coalesce(billed,reserved)),0) AS used FROM calls",
          )
          .get().used,
    );
  }
  reserve(id, seconds) {
    if (!Number.isInteger(seconds) || seconds < 1 || seconds > 120)
      throw Error("Invalid duration");
    this.db.exec("BEGIN IMMEDIATE");
    try {
      if (seconds > this.balance()) throw Error("Insufficient time");
      this.db
        .prepare("INSERT INTO calls(id,reserved) VALUES(?,?)")
        .run(id, seconds);
      this.db.exec("COMMIT");
    } catch (e) {
      this.db.exec("ROLLBACK");
      throw e;
    }
  }
  assign(id, remote) {
    this.db
      .prepare("UPDATE calls SET remote=? WHERE id=? AND billed IS NULL")
      .run(remote, id);
  }
  finish(id, seconds) {
    if (!Number.isFinite(seconds) || seconds < 0) throw Error("Invalid usage");
    this.db
      .prepare(
        "UPDATE calls SET billed=min(reserved,?),remote=NULL WHERE id=? AND billed IS NULL",
      )
      .run(Math.ceil(seconds), id);
  }
  pending() {
    return this.db
      .prepare("SELECT id,remote FROM calls WHERE billed IS NULL")
      .all();
  }
}
