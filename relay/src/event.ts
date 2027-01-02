import { parse } from "./json.ts";

/** What a Mac may tell. Every value is one of a few, but for `chat`, `project` and `question`, which are a stranger's text until
 * `sessionName`, `projectName` and `askedQuestion` have seen them. */
export type Event = (AgentEvent | CodeEvent | StartEvent) & {
  more?: number;
  /** What the others are. Without it they are agents: apps 0.10.0 and 0.10.1 know no others. */
  rest?: Rest;
  project?: string;
};
interface AgentEvent {
  kind: "waits" | "failed" | "test";
  agent: Agent;
  what?: What;
  why?: Why;
  /** The name of the session, which its app calls a chat. A Mac sends it in place of `project`, and apps 0.10.0 and 0.10.1 do not know it. */
  chat?: string;
  /** What it asks, in its words. Only beside `what: "question"`. Apps before 0.12.0 do not know it. */
  question?: string;
}
/** A build has failed, or the user is asked for a review. */
interface CodeEvent {
  kind: "build" | "review";
}
/** envai has stopped the start of an agent, or of one that has no name here. */
interface StartEvent {
  kind: "start";
  agent?: Agent;
}

const agentKinds = ["waits", "failed", "test"] as const;
const codeKinds = ["build", "review"] as const;
const agents = ["claude", "codex", "antigravity"] as const;
const whats = ["command", "edit", "read", "web", "tool", "question", "plan"] as const;
const whys = ["limit", "billing", "signIn"] as const;
const rests = ["builds", "reviews", "others"] as const;
export type Agent = (typeof agents)[number];
export type What = (typeof whats)[number];
export type Why = (typeof whys)[number];
export type Rest = (typeof rests)[number];

const fields = ["v", "kind", "agent", "what", "why", "more", "rest", "chat", "project", "question"];

/** Null for anything that is not exactly an event: an unknown field or value is refused, never skipped. */
export function readEvent(bytes: Uint8Array): Event | null {
  const read = parse(bytes);
  if (typeof read !== "object" || read === null || Array.isArray(read)) return null;
  const { v, kind, agent, what, why, more, rest, chat, project, question } = read as Record<string, unknown>;
  const isOfAgent = isOne(agentKinds, kind);
  const isRight =
    Object.keys(read).every((field) => fields.includes(field)) &&
    v === 1 && (isOfAgent ? isOne(agents, agent) : isOne(codeKinds, kind) ? agent === undefined : kind === "start" && (agent === undefined || isOne(agents, agent))) &&
    (what === undefined || (kind === "waits" && isOne(whats, what))) &&
    (why === undefined || (kind === "failed" && isOne(whys, why))) &&
    (more === undefined || (Number.isInteger(more) && (more as number) >= 1 && (more as number) <= 9)) &&
    (rest === undefined || (more !== undefined && isOne(rests, rest))) &&
    (chat === undefined || (isOfAgent && typeof chat === "string")) &&
    (question === undefined || (what === "question" && typeof question === "string")) &&
    (project === undefined || typeof project === "string");
  return isRight ? ({ kind, agent, what, why, more, rest, chat, project, question } as Event) : null;
}

const isOne = (values: readonly string[], value: unknown): boolean => values.includes(value as string);
