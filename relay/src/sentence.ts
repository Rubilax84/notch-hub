import type { Agent, Event, Rest, What, Why } from "./event.ts";
import { projectName } from "./projectName.ts";
import { askedQuestion, sessionName } from "./plainWords.ts";
import type { Words } from "./telegram.ts";

const names: Record<Agent, string> = { claude: "Claude", codex: "Codex", antigravity: "Antigravity" };

const waits: Record<What, string> = {
  command: "wants to run a command",
  edit: "wants to edit files",
  read: "wants to read a file",
  web: "wants to use the web",
  tool: "wants to use a tool",
  question: "has a question",
  plan: "has a plan ready",
};

const reasons: Record<Why, string> = {
  limit: "It has reached a limit.",
  billing: "There is a problem with billing.",
  signIn: "You need to sign in again.",
};

const others: Record<Rest | "agents", [one: string, many: string]> = {
  agents: [" agent", " agents"],
  builds: [" build", " builds"],
  reviews: [" review", " reviews"],
  others: ["", ""],
};

/** Everything that the relay can write of an event. What others have written has a line of its own each, behind a word of ours that says what it is. */
export function wordsOf(event: Event, isLastToday = false): Words {
  const lines = event.kind === "test" ? [] : [nameOf(event), questionOf(event)].filter((line) => line !== null), after: string[] = [];
  if (event.kind !== "test" && event.more) after.push(remaining(event.more, event.rest));
  if (isLastToday) after.push("That was the last message for today.");
  if (after.length > 0) lines.push(after.join(" "));
  return { title: title(event), lines };
}

function remaining(more: number, rest: Rest | "agents" = "agents"): string {
  const [one, many] = others[rest];
  return more === 1 ? `And one more${one}.` : `And ${more} more${many}.`;
}

function title(event: Event): string {
  switch (event.kind) {
    case "test": return "This is a test from Notch Hub";
    case "build": return "A build has failed";
    case "review": return "A review is waiting for you";
    case "start": return `envai has stopped the start of ${event.agent ? names[event.agent] : "an agent"}`;
    case "waits": return `${names[event.agent]} ${event.what ? waits[event.what] : "is waiting for you"}`;
    case "failed": return event.why ? `${names[event.agent]} has stopped. ${reasons[event.why]}` : `${names[event.agent]} has stopped with an error`;
  }
}

/** The session, or else the project. Null where neither may be sent. */
function nameOf(event: Event): string | null {
  const session = "chat" in event && event.chat !== undefined ? sessionName(event.chat) : null;
  if (session !== null) return `Chat: ${session}`;
  const project = event.project === undefined ? null : projectName(event.project);
  return project === null ? null : `Project: ${project}`;
}

function questionOf(event: Event): string | null {
  const question = "question" in event && event.question !== undefined ? askedQuestion(event.question) : null;
  return question === null ? null : `Question: ${question}`;
}

/** What the bot answers in the chat. */
export const replies = {
  connected: "Connected to Notch Hub on a Mac. Not yours? Send /stop.",
  refused: "This link was used already or is too old, or this chat has five Macs. For a new link open the settings of Notch Hub.",
  stopped: "Disconnected from Notch Hub. No more notices will come.",
  help: "This bot only sends notices from Notch Hub. Connect it in the settings of the app. /stop disconnects it.",
} as const;
