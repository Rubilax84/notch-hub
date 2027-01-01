import { readFileSync } from "node:fs";
import { DatabaseSync } from "node:sqlite";
import type { Database, Statement } from "../../src/d1Links.ts";

/** D1 as far as the relay uses it, over `node:sqlite` in memory. It counts what is asked of it, and fails when told to. */
export class FakeD1 implements Database {
  readonly sqlite = new DatabaseSync(":memory:");
  /** Statements since the last `count`, each of them one round trip. */
  asked: string[] = [];
  /** How many statements still go well; the next one fails. */
  failsAfter = Infinity;

  constructor() {
    this.sqlite.exec(readFileSync(new URL("../../schema.sql", import.meta.url), "utf8"));
  }

  prepare(sql: string): Statement {
    const run = async (values: unknown[]): Promise<unknown> => {
      if (this.asked.length >= this.failsAfter) throw new Error(`D1_ERROR: made up, near ${sql}`);
      this.asked.push(sql);
      if (values.includes(undefined)) throw new Error("D1_TYPE_ERROR");
      const row = this.sqlite.prepare(sql).get(...(values as never[]));
      return row === undefined ? null : { ...row };
    };
    const bound = (values: unknown[]): Statement => ({ bind: (...more) => bound(more), first: () => run(values), run: () => run(values) });
    return bound([]);
  }

  /** What `act` costs: statements, rows changed (by triggers too, without entries of indexes), and whether a whole table was read. */
  async count(act: () => Promise<unknown>): Promise<{ statements: number; changed: number; scans: number }> {
    const changes = (): number => Number(this.sqlite.prepare("SELECT total_changes() AS n").get()!.n);
    this.asked = [];
    const before = changes();
    await act();
    const plans = this.asked.flatMap((sql) => this.sqlite.prepare(`EXPLAIN QUERY PLAN ${sql}`).all().map((step) => String(step.detail)));
    return { statements: this.asked.length, changed: changes() - before, scans: plans.filter((step) => /^SCAN (?!CONSTANT)/.test(step)).length };
  }

  rows(table: "links" | "days"): Record<string, unknown>[] {
    return this.sqlite.prepare(`SELECT * FROM ${table}`).all().map((row) => ({ ...row }));
  }
}
