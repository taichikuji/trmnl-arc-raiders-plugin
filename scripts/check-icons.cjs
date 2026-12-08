const { readFileSync, appendFileSync } = require('node:fs');
const { join } = require('node:path');
const { run } = require('../TRMNL/src/transform.js');

const regions = ['europe', 'north-america', 'brazil', 'east-asia', 'oceania'];

function coverage(schedule, sprites) {
  const { briefing } = run(schedule);
  if (briefing.status === 'Schedule unavailable') throw new Error('Invalid schedule');
  if (briefing.stale) throw new Error('Schedule is stale');

  const names = [...new Set([...briefing.live, ...briefing.next].map(event => event.name))].sort();
  const missing = names.filter(name => {
    // Match the exact ID arc_icon looks up in shared.liquid.
    const id = 'arc-icon-' + name.toLowerCase().replaceAll(' ', '-');
    return !sprites.includes(`id="${id}"`);
  });
  return { count: names.length, missing };
}

async function checkRegion(region, sprites) {
  const url = new URL('https://metaforge.app/api/arc-raiders/events-schedule');
  url.searchParams.set('region', region);
  const response = await fetch(url, {
    headers: { Accept: 'application/json' },
    signal: AbortSignal.timeout(10000),
  });
  if (!response.ok) throw new Error(`MetaForge HTTP ${response.status}`);
  return coverage(await response.json(), sprites);
}

async function main() {
  const shared = readFileSync(join(__dirname, '../TRMNL/src/shared.liquid'), 'utf8');
  const sprites = shared.match(/{% capture arc_icons %}([\s\S]*?){% endcapture %}/)?.[1];
  if (!sprites?.includes('id="arc-icon-default"')) throw new Error('Could not read the ARC icon sprite');

  const lines = [];
  for (const region of regions) {
    try {
      const { count, missing } = await checkRegion(region, sprites);
      lines.push(missing.length
        ? `${region}: missing icons ${JSON.stringify(missing)} (${count} conditions checked)`
        : `${region}: ${count ? `all ${count} conditions have icons` : 'no conditions in the display window'}`);
    } catch (error) {
      lines.push(`${region}: could not check (${JSON.stringify(error.message)})`);
      process.exitCode = 1;
    }
  }

  console.log(lines.join('\n'));
  if (process.env.GITHUB_STEP_SUMMARY) {
    appendFileSync(process.env.GITHUB_STEP_SUMMARY, '### ARC Raiders icon coverage\n\n' +
      lines.map(line => '    ' + line).join('\n') + '\n');
  }
}

if (require.main === module) main().catch(error => {
  console.error(error.message);
  process.exitCode = 1;
});

module.exports = { coverage, checkRegion };
