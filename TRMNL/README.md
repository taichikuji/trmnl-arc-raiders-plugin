# ARC Raiders plugin guide

## Setup

Create a private plugin on TRMNL using Polling, Framework 3.4.7, Node Serverless and a 15-minute refresh interval.

Use [settings.yml](src/settings.yml) for the polling request and region selector. Add [transform.js](src/transform.js) as the serverless transform and copy the five Liquid files in [src/](src/) to their matching markup tabs.

Choose your matchmaking region in the plugin settings. Times use your TRMNL account time zone. The full view shows a countdown calculated at each refresh. Half Horizontal has separate Active and Upcoming columns. Half Vertical and Quadrant combine both into one list, with active conditions first. Every layout warns when the source data is more than three hours old.

## Previews

Sample schedule on TRMNL OG BWRY, not live conditions. Active accents are white on grayscale devices.

![Full layout](media/preview_full.webp)

| Half horizontal | Half vertical | Quadrant |
| --- | --- | --- |
| ![Half horizontal layout](media/preview_half_horizontal.webp) | ![Half vertical layout](media/preview_half_vertical.webp) | ![Quadrant layout](media/preview_quadrant.webp) |

## Checks

With Node.js 22 and Docker installed, run from the repository root:

```sh
node --test TRMNL/tests/transform.test.cjs
./scripts/preview
```

The preview command uses `trmnl/trmnlp:v0.32.3` to render fixed sample data on OG and X in both orientations, plus a 2-bit OG landscape sample. Fresh schedules use black groups on every device. Tests cover rounded edges on OG, OG BWRY, X in both orientations, Inky 6-ink and OpenFrame. Only active icons and timers use yellow on compatible palettes; they stay white on grayscale devices. Stale schedules stay neutral. Checks cover empty and stale schedules, long names, overnight events and daylight-saving changes. They also enforce minimum rendered text sizes of 16px on OG and 21 CSS px on X.

Cropped screenshots are written to `TRMNL/_build/previews/`; open `TRMNL/_build/report/index.html` for the browser test report. For a before/after comparison, run the same command on the base commit and the proposed change, then compare PNGs with the same scenario, device and layout. Use identical fixture data and Framework version on both sides. TRMNLP 0.32.3 exports grayscale PNGs; the color assertions check the browser's computed ink before export. Use TRMNL's device preview for a color screenshot.

## Publish

Run the checks above before merging. Changes to `TRMNL/src/` on `main` publish automatically; the publishing workflow can also be triggered manually. It uses the `TRMNL_API_KEY` and `TRMNL_PLUGIN_SETTING_ID` repository secrets.
