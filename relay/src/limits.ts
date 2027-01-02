/** Every limit in one place. Times are in seconds. */
export const limits = {
  eventBytes: 1_536,
  webhookBytes: 16 * 1024,
  codeLives: 15 * 60,
  nameLives: 15 * 60,
  linkLives: 90 * 86_400,
  macsOfChat: 5,
  newLinksOfDay: 5_000,
  sentOfDay: 20_000,
  sentOfLink: 60,
  betweenSent: 10,
  longestWait: 30,
  spread: 10,
  nameLength: 64,
} as const;

/** The day in UTC that the limits are counted for. */
export const dayOf = (now: number): number => Math.floor(now / 86_400);
