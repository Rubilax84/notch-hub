/** The figures of the Mac and the limits on this page. Invented, and always the same: a figure that moves draws the eye for nothing. */
export const MAC = {
  processor: 38, heat: 74, memory: 21, power: 16,
  heaviest: { name: 'swift-test', cores: '2.4 cores' },
  jobs: [
    { name: 'swift-test', place: 'shop', cores: '2.4 cores', share: 1, symbol: 'hammer', plate: 'waiting', bar: 'orange' },
    { name: 'Google Chrome', cores: '0.6', share: 0.25, symbol: 'window', plate: 'app', bar: 'sky' },
    { name: 'macOS and others', cores: '0.4', share: 0.17, symbol: 'gear', plate: 'idle', bar: 'grey' },
  ],
  /** The last minute, 0 to 1, the newest last. */
  lastMinute: [0.27, 0.22, 0.38, 0.33, 0.47, 0.42, 0.68, 0.6, 0.56, 0.75, 0.66, 0.46, 0.41, 0.36, 0.38, 0.33, 0.28, 0.36, 0.48, 0.56, 0.8, 0.72, 0.52, 0.42],
};

export const LIMITS = [
  { name: 'Claude', login: 'work', short: 'work', week: 0.41, hours: 0.93, colours: ['purple', 'yellow'], isNear: true },
  { name: 'Claude', short: 'Claude', week: 0.59, hours: 0.44, colours: ['coral', 'orange'] },
  { name: 'Codex', short: 'Codex', week: 0.12, hours: 0.3, colours: ['mint', 'green'] },
  { name: 'Antigravity', short: 'Antigravity', week: 0.25, hours: 0.1, colours: ['blue', 'sky'] },
];

/** What stands in the hub while the page tells of something else: a script on its way, and what envai has held back. */
export const RESTING_PROGRAM = { title: 'Photo backup', from: 'backup', progress: 0.64 };
export const HELD_BACK = [
  { name: 'deploy-helper', why: 'downloads code and runs it', when: '3 min ago' },
  { name: 'free-skills', why: 'downloads code and runs it', when: '1 hr ago' },
];
