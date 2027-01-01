import { dayOf, limits } from "./limits.ts";
import type { Counted, LinkState, LinkStore, Refusal } from "./links.ts";

/** What is used of D1. */
export interface Database {
  prepare(sql: string): Statement;
}
export interface Statement {
  bind(...values: unknown[]): Statement;
  first(): Promise<unknown>;
  run(): Promise<unknown>;
}

/** The links in D1, by schema.sql, whose triggers count the links and messages of a day. */
export class D1Links implements LinkStore {
  readonly #database: Database;

  constructor(database: Database) {
    this.#database = database;
  }

  async add(secret: Uint8Array, code: Uint8Array, now: number): Promise<boolean> {
    const row = await this.#first(
      `INSERT INTO links (secret, code, made, used) SELECT ?1, ?2, ?3, ?3
       WHERE coalesce((SELECT links FROM days WHERE day = ?4), 0) < ?5 RETURNING made`,
      secret, code, now, dayOf(now), limits.newLinksOfDay,
    );
    return row !== null;
  }

  async state(secret: Uint8Array): Promise<LinkState | null> {
    const row = await this.#first("SELECT chat, name FROM links WHERE secret = ?1", secret);
    return row && { isConnected: row.chat !== null, name: row.name as string | null };
  }

  async remove(secret: Uint8Array): Promise<void> {
    await this.#run("DELETE FROM links WHERE secret = ?1", secret);
  }

  async count(secret: Uint8Array, now: number): Promise<Counted | Refusal> {
    const day = dayOf(now);
    const row = await this.#first(
      `UPDATE links SET sent = CASE day WHEN ?3 THEN sent + 1 ELSE 1 END, day = ?3, last = ?2, used = ?2
       WHERE secret = ?1 AND chat IS NOT NULL AND last <= ?2 - ?4 AND (day <> ?3 OR sent < ?5)
         AND coalesce((SELECT sent FROM days WHERE day = ?3), 0) < ?6
       RETURNING chat, sent`,
      secret, now, day, limits.betweenSent, limits.sentOfLink, limits.sentOfDay,
    );
    if (row) return { chat: row.chat as number, isLastToday: row.sent === limits.sentOfLink };
    return this.#refusal(secret, now, day);
  }

  /** Why nothing was counted. Asked only then, so that a message costs one statement. */
  async #refusal(secret: Uint8Array, now: number, day: number): Promise<Refusal> {
    const row = await this.#first(
      `SELECT coalesce((SELECT sent FROM days WHERE day = ?2), 0) AS everybody,
         (SELECT chat FROM links WHERE secret = ?1) AS chat, (SELECT last FROM links WHERE secret = ?1) AS last`,
      secret, day,
    );
    if ((row!.everybody as number) >= limits.sentOfDay) return "busy";
    if (row!.chat === null) return "unknown";
    return (row!.last as number) > now - limits.betweenSent ? "soon" : "day";
  }

  async take(code: Uint8Array, chat: number, name: string | null, now: number): Promise<boolean> {
    const row = await this.#first(
      `UPDATE links SET chat = ?2, name = ?3, code = NULL, used = ?4
       WHERE code = ?1 AND made > ?4 - ?5 AND (SELECT count(*) FROM links WHERE chat = ?2) < ?6 RETURNING made`,
      code, chat, name, now, limits.codeLives, limits.macsOfChat,
    );
    return row !== null;
  }

  async stop(chat: number): Promise<void> {
    await this.#run("DELETE FROM links WHERE chat = ?1", chat);
  }

  async clean(now: number): Promise<void> {
    await this.#run("DELETE FROM links WHERE (chat IS NULL AND made <= ?1) OR used <= ?2", now - limits.codeLives, now - limits.linkLives);
    await this.#run("UPDATE links SET name = NULL WHERE name IS NOT NULL AND made <= ?1", now - limits.nameLives);
  }

  async #first(sql: string, ...values: unknown[]): Promise<Record<string, unknown> | null> {
    return (await this.#database.prepare(sql).bind(...values).first()) as Record<string, unknown> | null;
  }

  async #run(sql: string, ...values: unknown[]): Promise<void> {
    await this.#database.prepare(sql).bind(...values).run();
  }
}
