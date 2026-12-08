const assert = require('node:assert/strict');
const { test } = require('node:test');
const { coverage, checkRegion } = require('../../scripts/check-icons.cjs');
const now = Date.parse('2026-12-08T12:00:00Z');
const hour = 3600000;
const sprite = '<symbol id="arc-icon-default"/><symbol id="arc-icon-cold-snap"/>';
const event = (name, startTime, endTime = startTime + hour) => ({
  name, map: 'Dam', startTime, endTime,
});

test('checks transformed active and upcoming names and follows the exact Liquid ID lookup', t => {
  t.mock.method(Date, 'now', () => now);
  const data = [
    event(' Cold Snap ', now - hour / 2),
    event('Cold  Snap', now + hour),
    event('Cold  Snap', now + 2 * hour),
    event('New Event', now + hour),
    event('Already ended', now - 2 * hour),
    event('Outside the display window', now + 25 * hour),
    event('Malformed timestamp', 'bad'),
  ];
  assert.deepEqual(coverage({ data, cachedAt: now }, sprite), {
    count: 3, missing: ['Cold  Snap', 'New Event'],
  });
});

test('distinguishes an empty schedule from invalid or stale data', t => {
  t.mock.method(Date, 'now', () => now);
  assert.deepEqual(coverage({ data: [], cachedAt: now }, sprite), { count: 0, missing: [] });
  assert.throws(() => coverage({ data: {} }, sprite), /Invalid schedule/);
  assert.throws(() => coverage({ data: [event('Broken', 'bad')] }, sprite), /Invalid schedule/);
  assert.throws(() => coverage({ data: [], cachedAt: now - 4 * hour }, sprite), /stale/);
});

test('checks the configured regional endpoint and reports HTTP failures separately', async t => {
  t.mock.method(globalThis, 'fetch', async (url, options) => {
    assert.equal(url.href, 'https://metaforge.app/api/arc-raiders/events-schedule?region=east-asia');
    assert.equal(options.headers.Accept, 'application/json');
    assert.ok(options.signal instanceof AbortSignal);
    return new Response('Unavailable', { status: 503 });
  });
  await assert.rejects(checkRegion('east-asia', sprite), /MetaForge HTTP 503/);
});
