import assert from 'node:assert/strict';
import { existsSync, readFileSync } from 'node:fs';
import { test } from 'node:test';

const read = (name) => readFileSync(new URL(`../${name}`, import.meta.url), 'utf8');
const page = read('index.html'), HOME = 'https://notch.layerflow3d.com/';
const one = (pattern) => { const all = [...page.matchAll(pattern)]; assert.equal(all.length, 1, `${pattern}`); return all[0][1]; };

test('what a search shows is there once and is not cut', () => {
  assert.ok(one(/<title>(.*?)<\/title>/g).length <= 60);
  assert.ok(one(/<meta name="description" content="(.*?)">/g).length <= 155);
  one(/<h1>(.*?)<\/h1>/gs);
});

test('the page has one address everywhere', () => {
  assert.equal(one(/<link rel="canonical" href="(.*?)">/g), HOME);
  assert.equal(one(/<meta property="og:url" content="(.*?)">/g), HOME);
  assert.deepEqual([...read('sitemap.xml').matchAll(/<loc>(.*?)<\/loc>/g)].map((found) => found[1]), [HOME, `${HOME}privacy.html`]);
});

test('the data for a search can be read, and names only what is there', () => {
  const [site, app] = JSON.parse(one(/<script type="application\/ld\+json">(.*?)<\/script>/gs))['@graph'];
  assert.deepEqual([site['@type'], app['@type'], site.url, app.url], ['WebSite', 'SoftwareApplication', HOME, HOME]);
  assert.equal(app.description, one(/<meta name="description" content="(.*?)">/g));
  for (const picture of [app.image, ...app.screenshot]) assert.ok(existsSync(new URL(`../${picture.slice(HOME.length)}`, import.meta.url)), picture);
});
