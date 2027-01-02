import type { Event } from "./event.ts";

/** Those in relay/public/phone/picture, which scripts/phone-pictures.py draws. They are the same for everybody. */
export type Picture = "waiting" | "question" | "plan" | "stopped" | "build" | "review" | "start" | "test";

/** What stands above a notice. */
export function pictureOf(event: Event): Picture {
  switch (event.kind) {
    case "waits": return event.what === "question" || event.what === "plan" ? event.what : "waiting";
    case "failed": return "stopped";
    case "build":
    case "review":
    case "start":
    case "test": return event.kind;
  }
}
