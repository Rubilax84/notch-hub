/** "9 s", "72 s", "4 min", "2 hr": how long something took, in one number that is read once and does not tick. Never more than it was. */
export function inShort(milliseconds) {
  const seconds = Math.max(1, Math.floor(milliseconds / 1000));
  if (seconds < 120) return `${seconds} s`;
  return seconds < 7200 ? `${Math.floor(seconds / 60)} min` : `${Math.floor(seconds / 3600)} hr`;
}
