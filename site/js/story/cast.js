/** Who plays on this page: invented sessions, and what they ask. No time and no order here. */
export const SESSIONS = {
  checkout: { id: 'checkout', name: 'Checkout tests', place: 'shop', agent: 'Claude' },
  homepage: { id: 'homepage', name: 'New homepage', place: 'landing', agent: 'Claude' },
  query: { id: 'query', name: 'Slow query', place: 'api', agent: 'Claude' },
  importer: { id: 'importer', name: 'Nightly import', place: 'shop · dev-vm', agent: 'Claude' },
};

export const REQUESTS = {
  permission: {
    id: 'permission', kind: 'permission', session: SESSIONS.checkout, folder: '/work/shop',
    parts: [['command', 'git push origin checkout-redesign'], ['description', 'Publish the branch']],
  },
  question: {
    id: 'question', kind: 'question', session: SESSIONS.homepage, folder: '/work/landing', topic: 'Clean-up',
    text: 'The old pictures are still there. What now?',
    options: [
      { label: 'Delete them', detail: 'There is no way back', tone: 'red' },
      { label: 'Move them to the archive', detail: 'They take 2 GB there', tone: 'yellow' },
      { label: 'Keep them', detail: 'Nothing is changed', tone: 'green' },
      { label: 'Decide later', detail: 'It stays as it is' },
    ],
  },
  plan: {
    id: 'plan', kind: 'plan', session: SESSIONS.checkout, folder: '/work/shop', title: 'Move the shop to the new checkout',
    steps: ['Add the table orders_v2', 'Write to both tables for a week', 'Switch reading over', 'Take the old table out'],
    note: 'Nothing is deleted before the last step.',
  },
  server: {
    id: 'server', kind: 'permission', session: SESSIONS.importer, folder: '/srv/shop', on: 'dev-vm',
    parts: [['command', 'systemctl restart shop-import'], ['description', 'Start the import again']],
  },
};
