import { parse } from "./json.ts";

/** What a Mac may tell. Every value is one of a few, but for `chat` and `project`, which are a stranger's text until `sessionName` and `projectName` have seen them. */
export interface Event {
  kind: Kind;
  agent: Agent;
  what?: What;
  why?: Why;
  more?: number;
  /** The name of the session, which its app calls a chat. A Mac sends it in place of `project`, and apps 0.10.0 and 0.10.1 do not know it. */
  chat?: string;
  project?: string;
}

const kinds = ["waits", "failed", "test"] as const;
const agents = ["claude", "codex", "antigravity"] as const;
const whats = ["command", "edit", "read", "web", "tool", "question", "plan"] as const;
const whys = ["limit", "billing", "signIn"] as const;
export type Kind = (typeof kinds)[number];
export type Agent = (typeof agents)[number];
export type What = (typeof whats)[number];
export type Why = (typeof whys)[number];

const fields = ["v", "kind", "agent", "what", "why", "more", "chat", "project"];

/** Null for anything that is not exactly an event: an unknown field or value is refused, never skipped. */
export function readEvent(bytes: Uint8Array): Event | null {
  const read = parse(bytes);
  if (typeof read !== "object" || read === null || Array.isArray(read)) return null;
  const { v, kind, agent, what, why, more, chat, project } = read as Record<string, unknown>;
  const isRight =
    Object.keys(read).every((field) => fields.includes(field)) &&
    v === 1 && isOne(kinds, kind) && isOne(agents, agent) &&
    (what === undefined || (kind === "waits" && isOne(whats, what))) &&
    (why === undefined || (kind === "failed" && isOne(whys, why))) &&
    (more === undefined || (Number.isInteger(more) && (more as number) >= 1 && (more as number) <= 9)) &&
    (chat === undefined || typeof chat === "string") &&
    (project === undefined || typeof project === "string");
  return isRight ? ({ kind, agent, what, why, more, chat, project } as Event) : null;
}

const isOne = (values: readonly string[], value: unknown): boolean => values.includes(value as string);
