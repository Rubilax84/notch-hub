/** The newest version, read from the list the app itself updates from. Where that cannot be had, the link in the page stands. */
const HOME = 'https://notch.layerflow3d.com';

/** @returns {null | { version: string, url: string }} Only an image of ours, from our own place: the list decides nothing else. */
export function newest(items) {
  const usable = items.filter(({ version, url }) => /^\d+(\.\d+){1,3}$/.test(version ?? '') && isOurs(url, version));
  return usable.sort((a, b) => compare(b.version, a.version))[0] ?? null;
}

const isOurs = (url, version) => url === `${HOME}/mac/notchHubMac_${version}.dmg`;

function compare(a, b) {
  const left = a.split('.').map(Number), right = b.split('.').map(Number);
  for (let i = 0; i < Math.max(left.length, right.length); i++) if ((left[i] ?? 0) !== (right[i] ?? 0)) return (left[i] ?? 0) - (right[i] ?? 0);
  return 0;
}

const SPARKLE = 'http://www.andymatuschak.org/xml-namespaces/sparkle';

export async function followRelease(page) {
  if (location.origin !== HOME) return; // a copy elsewhere has no list beside it
  try {
    const answer = await fetch('/mac/appcast.xml', { credentials: 'omit' });
    if (!answer.ok) return;
    const list = new DOMParser().parseFromString(await answer.text(), 'text/xml');
    const items = [...list.querySelectorAll('item')].map((item) => {
      const image = item.querySelector('enclosure');
      return { version: item.getElementsByTagNameNS(SPARKLE, 'shortVersionString')[0]?.textContent ?? image?.getAttributeNS(SPARKLE, 'shortVersionString'), url: image?.getAttribute('url') };
    });
    const found = newest(items);
    if (!found) return;
    page.querySelectorAll('[data-download]').forEach((link) => { link.href = found.url; });
    page.querySelectorAll('[data-version]').forEach((place) => { place.textContent = found.version; });
  } catch { /* the link in the page is good */ }
}
