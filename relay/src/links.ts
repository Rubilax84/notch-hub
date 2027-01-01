/** Which Mac may write to which chat. `secret` and `code` are hashes; times are in seconds. Each method is one step that others cannot come between. */
export interface NewLinks {
  /** False when there were too many today. */
  add(secret: Uint8Array, code: Uint8Array, now: number): Promise<boolean>;
}

export interface KnownLinks {
  /** Null when nobody knows the secret. */
  state(secret: Uint8Array): Promise<LinkState | null>;
  remove(secret: Uint8Array): Promise<void>;
}

export interface Sending {
  /** Checks all limits and counts the message before it is sent. */
  count(secret: Uint8Array, now: number): Promise<Counted | Refusal>;
}

export interface Chats {
  /** True for whoever brings a fresh code first. */
  take(code: Uint8Array, chat: number, name: string | null, now: number): Promise<boolean>;
  /** Deletes all links of the chat. */
  stop(chat: number): Promise<void>;
}

export interface Cleaning {
  clean(now: number): Promise<void>;
}

export type LinkStore = NewLinks & KnownLinks & Sending & Chats & Cleaning;

export interface LinkState {
  isConnected: boolean;
  /** Only known for a while. */
  name: string | null;
}

export interface Counted {
  chat: number;
  isLastToday: boolean;
}

/** `busy`: too many for all together. `unknown`: no such link, or nobody took it yet. */
export type Refusal = "busy" | "unknown" | "soon" | "day";
