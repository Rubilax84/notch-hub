/** "9 seconds", "1 minute 12 seconds": how long something took, in words that are read once and do not tick. */
export function inWords(milliseconds) {
  const seconds = Math.max(1, Math.round(milliseconds / 1000));
  const hours = Math.floor(seconds / 3600), minutes = Math.floor((seconds % 3600) / 60), rest = seconds % 60;
  if (hours) return [count(hours, 'hour'), minutes && count(minutes, 'minute')].filter(Boolean).join(' ');
  return [minutes && count(minutes, 'minute'), (rest || !minutes) && count(rest, 'second')].filter(Boolean).join(' ');
}

/** "9 s", "1 min 12 s", "2 hr 5 min": the same where it stands large. */
export function inShort(milliseconds) {
  const seconds = Math.max(1, Math.round(milliseconds / 1000));
  const hours = Math.floor(seconds / 3600), minutes = Math.floor((seconds % 3600) / 60), rest = seconds % 60;
  if (hours) return minutes ? `${hours} hr ${minutes} min` : `${hours} hr`;
  if (!minutes) return `${rest} s`;
  return rest ? `${minutes} min ${rest} s` : `${minutes} min`;
}

const count = (number, unit) => `${number} ${unit}${number === 1 ? '' : 's'}`;
