import type { Agent, Event, Rest, What, Why } from "./event.ts";
import { projectName } from "./projectName.ts";
import { sessionName } from "./sessionName.ts";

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

/** Everything that the relay can write of an event. */
export function sentence(event: Event, isLastToday = false): string {
  const said = [main(event)];
  if (event.kind !== "test" && event.more) said.push(remaining(event.more, event.rest));
  if (isLastToday) said.push("That was the last message for today.");
  return said.join(" ");
}

function remaining(more: number, rest: Rest | "agents" = "agents"): string {
  const [one, many] = others[rest];
  return more === 1 ? `And one more${one}.` : `And ${more} more${many}.`;
}

function main(event: Event): string {
  const project = placeOf(event.project);
  switch (event.kind) {
    case "test": return "This is a test from Notch Hub.";
    case "build": return `A build has failed${project}.`;
    case "review": return `A review is waiting for you${project}.`;
    case "start": return `envai has stopped the start of ${event.agent ? names[event.agent] : "an agent"}${project}.`;
    case "waits": return `${names[event.agent]} ${event.what ? waits[event.what] : "is waiting for you"}${placeOf(event.project, event.chat)}.`;
    case "failed": {
      const name = names[event.agent], place = placeOf(event.project, event.chat);
      return event.why ? `${name} has stopped${place}. ${reasons[event.why]}` : `${name} has stopped with an error${place}.`;
    }
  }
}

/** The session, or else the project. A session may be called anything, so it stands in quotes: whoever reads it sees where our own words end. */
function placeOf(project?: string, chat?: string): string {
  const session = chat === undefined ? null : sessionName(chat);
  if (session !== null) return `, in “${session}”`;
  const name = project === undefined ? null : projectName(project);
  return name === null ? "" : `, in ${name}`;
}

/** What the bot answers in the chat. */
export const replies = {
  connected: "Connected to Notch Hub on a Mac. Not yours? Send /stop.",
  refused: "This link was used already or is too old, or this chat has five Macs. For a new link open the settings of Notch Hub.",
  stopped: "Disconnected from Notch Hub. No more notices will come.",
  help: "This bot only sends notices from Notch Hub. Connect it in the settings of the app. /stop disconnects it.",
} as const;
