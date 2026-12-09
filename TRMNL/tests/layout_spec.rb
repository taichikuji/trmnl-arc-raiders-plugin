require 'json'
require 'fileutils'

RSpec.describe 'ARC Raiders layouts' do
  fixture = JSON.parse(File.read(File.join(__dir__, 'fixtures/schedule.json')))
  now = '2026-11-17T18:15:00Z'
  epoch = Time.iso8601(now).to_i * 1000
  crowded = Marshal.load(Marshal.dump(fixture))
  crowded['data'] += fixture['data'].drop(4).map { it.merge('startTime' => epoch - 600000, 'endTime' => epoch + 3600000) }
  long_names = Marshal.load(Marshal.dump(fixture))
  long_names['data'][0].merge!('name' => 'Electromagnetic Storm', 'map' => 'Dam Battlegrounds', 'endTime' => epoch + 60000)
  long_names['data'][1]['name'] = 'An unfamiliar condition with a very long name & <script>alert(1)</script>'
  long_names['region'] = 'north-america'
  overnight = Marshal.load(Marshal.dump(fixture))
  overnight['data'].each { it['startTime'] += 4 * 3600000; it['endTime'] += 4 * 3600000 }
  overnight['cachedAt'] += 4 * 3600000
  fallback = {
    'region' => 'europe',
    'data' => [
      { 'name' => 'Night Raid', 'map' => 'Dam',
        'startTime' => Time.iso8601('2026-10-25T00:00:00Z').to_i * 1000,
        'endTime' => Time.iso8601('2026-10-25T01:00:00Z').to_i * 1000 },
      { 'name' => 'Cold Snap', 'map' => 'Spaceport',
        'startTime' => Time.iso8601('2026-10-25T00:30:00Z').to_i * 1000,
        'endTime' => Time.iso8601('2026-10-25T01:30:00Z').to_i * 1000 }
    ]
  }
  late_condition = {
    'region' => 'north-america',
    'data' => [{ 'name' => 'Electromagnetic Storm', 'map' => 'Dam Battlegrounds',
                 'startTime' => epoch + 86340000, 'endTime' => epoch + 89940000 }]
  }
  fifth_active = fixture['data'][4].merge('startTime' => epoch - 600000, 'endTime' => epoch + 3600000)
  cases = {
    'ordinary' => [fixture, now],
    'three-active' => [fixture.merge('data' => fixture['data'].take(3) + fixture['data'].drop(4)), now],
    'crowded' => [crowded, now],
    'long-names' => [long_names, now],
    'empty' => [fixture.merge('data' => []), now],
    'unavailable' => [fixture.merge('data' => { 'error' => 'backend down' }), now],
    'stale' => [fixture.merge('cachedAt' => epoch - 4 * 3600000), now],
    'overnight' => [overnight, '2026-11-17T22:15:00Z'],
    'dst-fallback' => [fallback, '2026-10-25T00:15:00Z'],
    'long-countdown' => [late_condition, now],
    'future-only' => [fixture.merge('data' => fixture['data'].drop(4)), now],
    'active-only' => [fixture.merge('data' => fixture['data'].take(4)), now],
    'five-active' => [fixture.merge('data' => fixture['data'].take(4) + [fifth_active] + fixture['data'].drop(5)), now]
  }
  views = %w[full half_horizontal half_vertical quadrant]
  devices = {
    'og' => { model: 'og_png', width: 800, height: 480, bit_depth: 1, screen_classes: 'screen screen--og_png screen--md screen--1bit' },
    'openframe' => { model: 'openframe', width: 800, height: 480, bit_depth: 1, screen_classes: 'screen screen--openframe screen--md screen--1bit' },
    'og-bwry' => { model: 'og_bwry', width: 800, height: 480, bit_depth: 4, screen_classes: 'screen screen--og screen--md screen--color-4bwry' },
    'inky-6a' => { model: 'inky_impression_7_3', width: 800, height: 480, bit_depth: 4, screen_classes: 'screen screen--inky_impression_7_3 screen--md screen--color-6a' },
    'x' => { model: 'v2', width: 1872, height: 1404, bit_depth: 4, screen_classes: 'screen screen--v2 screen--lg screen--4bit' },
    'x-portrait' => { model: 'v2', width: 1404, height: 1872, bit_depth: 4, screen_classes: 'screen screen--v2 screen--lg screen--4bit screen--portrait' },
    'og-portrait' => { model: 'og_plus', width: 480, height: 800, bit_depth: 2, screen_classes: 'screen screen--ogv2 screen--md screen--2bit screen--portrait' },
    'og-2bit' => { model: 'og_plus', width: 800, height: 480, bit_depth: 2, screen_classes: 'screen screen--ogv2 screen--md screen--2bit' }
  }
  %w[x x-portrait og-portrait].each do |name|
    devices["#{name}-preview"] = devices.fetch(name)
  end

  cases.each do |scenario, (data, time)|
    devices.each do |name, device|
      preview = name.end_with?('-preview')
      next if preview && !%w[ordinary crowded stale].include?(scenario)
      next if name == 'openframe' && !%w[ordinary crowded stale].include?(scenario)
      next if name == 'og-2bit' && !%w[ordinary five-active].include?(scenario)
      color = %w[og-bwry inky-6a].include?(name)
      next if color && !%w[ordinary crowded future-only stale empty].include?(scenario)

      views.each do |view|
        it "renders #{scenario} #{name} #{view}" do
          variables = preview ? { trmnl: { device: { width: 800, height: 480, model: 'og_plus', orientation: 'landscape' } } } : {}
          screen = trmnl.render(view: view, device: device, now: time, data: data, variables: variables)
          FileUtils.mkdir_p('_build/previews')
          image = MiniMagick::Image.read(screen.png_bytes)
          box = screen.box('.view')
          image.crop("#{box.width.round}x#{box.height.round}+#{box.left.round}+#{box.top.round}")
          image.write("_build/previews/#{scenario}-#{name}-#{view}.png")
          expect(screen).to have_no_transform_error
          expect(screen).to have_no_leaked_text
          expect(screen).to have_no_problems
          expect(screen).to have_no_overflow
          expect(screen).to have_no_text_clamped_with_room_to_spare
          expect(screen).to have_no_overlapping_text
          small_text = screen.evaluate(<<~JS)
            (() => {
              const tooSmall = [], minimum = #{device[:model] == 'v2' ? 21 : 16};
              const walker = document.createTreeWalker(document.querySelector('.view'), NodeFilter.SHOW_TEXT);
              for (let node; node = walker.nextNode();) {
                const text = node.textContent.trim(), el = node.parentElement;
                if (!text || el.closest('svg') || !el.getClientRects().length) continue;
                const pixels = parseFloat(getComputedStyle(el).fontSize);
                if (pixels < minimum - 0.1) tooSmall.push({ text, pixels });
              }
              return tooSmall;
            })()
          JS
          expect(small_text).to be_empty
          expect(screen).to have_no_css('footer')
          if view == 'full'
            expect(screen).to have_css('header.border--h-black', count: 1)
            expect(screen).to have_no_css('main .border--h-black')
            expect(screen).to have_css('.qr-code', count: 1)
            qr_bottom = screen.evaluate('[...document.querySelectorAll(".qr-code")].find(el => el.getClientRects().length).getBoundingClientRect().bottom')
            expect(qr_bottom).to be_within(0.5).of(box.bottom)
          else
            expect(screen).to have_no_css('[data-feature]')
            expect(screen).to have_no_css('.qr-code')
          end
          expect(screen.text.upcase.gsub(/\s+/, '')).to include('ENDS02:00CET') if scenario == 'dst-fallback'
          expect(screen).to have_text('STALE SOURCE') if scenario == 'stale'

          # Only icons for fresh, active conditions may use the yellow accent.
          icons = screen.evaluate(<<~JS)
            [...document.querySelectorAll('.arc-condition-icon')]
              .filter(icon => icon.getClientRects().length)
              .map(icon => {
                const [r, g, b] = getComputedStyle(icon).color.match(/\\d+/g).map(Number);
                return { active: icon.closest('[data-active]')?.dataset.active === 'true',
                         yellow: Math.min(r, g) > b * 1.5 };
              })
          JS
          expect(icons).not_to be_empty if color && scenario == 'ordinary'
          expected_icons = icons.map { |icon| color && scenario != 'stale' && icon.fetch('active') }
          expect(icons.map { |icon| icon.fetch('yellow') }).to eq(expected_icons)

          dark_rows = scenario != 'stale'
          row_groups = screen.evaluate(<<~JS)
            [...document.querySelectorAll('[data-overflow]')].flatMap(list =>
              ['true', 'false'].map(active => [...list.querySelectorAll('.arc-condition-row')]
                .filter(row => row.getClientRects().length && row.dataset.active === active)
                .map(row => {
                  const style = getComputedStyle(row);
                  return { dark: style.backgroundColor === 'rgb(0, 0, 0)',
                           first: style.borderTopLeftRadius,
                           last: style.borderBottomLeftRadius };
                })))
          JS
          row_groups.each do |group|
            group.each_with_index do |row, index|
              expect(row.fetch('dark')).to eq(dark_rows)
              expect(row.fetch('first')).to eq(dark_rows && index.zero? ? '5px' : '0px')
              expect(row.fetch('last')).to eq(dark_rows && index == group.length - 1 ? '5px' : '0px')
            end
          end

          b = screen.result.data.fetch('briefing')
          if preview
            expect(screen.result.data.dig('trmnl', 'device').values_at('width', 'height', 'model', 'orientation')).to eq([800, 480, 'og_plus', 'landscape'])
            expect(screen.evaluate('document.querySelector(".screen").classList.value.split(/\s+/)')).to include(*device[:screen_classes].split)
          end
          rows = screen.all('[data-entry]')
          active_count = rows.count { |row| row['data-active'] == 'true' }
          upcoming_count = rows.size - active_count
          active = b['live'].take(active_count)
          upcoming = b['next'].take(upcoming_count)
          expected = active + upcoming
          if view == 'half_horizontal'
            if expected.any?
              active_column = screen.find('section[aria-label="Active conditions"]')
              upcoming_column = screen.find('section[aria-label="Upcoming conditions"]')
              expect(active_column.all('[data-entry]').map { |row| row['data-active'] }).to eq(['true'] * active.size)
              expect(upcoming_column.all('[data-entry]').map { |row| row['data-active'] }).to eq(['false'] * upcoming.size)
              expect(active_column.text).to include('No active conditions') if active.empty?
              expect(upcoming_column.text).to include('No upcoming conditions') if upcoming.empty?
            end
          elsif upcoming.any?
            expect(active_count).to eq(b['live'].size)
          end
          expect(rows.size).to eq(expected.size)
          expect(rows.map { it['data-active'] }).to eq(expected.map { it['active'].to_s })
          rows.zip(expected).each do |row, entry|
            expect(row.text).to include("#{entry['active'] ? 'Ends' : 'Starts'} #{entry['time']}") unless view == 'full'
            if view == 'full' && entry['active']
              if row['data-feature'] == 'true'
                expect(row.find('[data-fit-value]').text).to eq(entry['time'].upcase)
                expect(row.text).to include(entry['until_label'].upcase)
              else
                expect(row.text).to include(entry['when'], entry['until_label'])
                expect(row.text.index(entry['when'])).to be < row.text.index(entry['until_label']) if entry['when'].size == 11
              end
            end
            next if entry['name'].start_with?('An unfamiliar')

            expect(row.find('[data-condition-name]').text.downcase).to eq(entry['name'].downcase)
          end
          omitted_active = b['live'].size - expected.count { |entry| entry['active'] }
          omitted_next = b['next'].size - expected.count { |entry| !entry['active'] }
          labels = screen.all('[data-overflow-label="true"]')
          expect(labels.sum { |label| label.text[/\d+/].to_i }).to eq(omitted_active + omitted_next)
          expect(labels.empty?).to eq((omitted_active + omitted_next).zero?)
          expect(screen.text.downcase).to include(b['status'].downcase) unless b['status'] == 'Schedule ready'
          fit = screen.evaluate(<<~JS)
            [...document.querySelectorAll('[data-overflow="true"]')].every(list => {
              const bottom = list.parentElement.getBoundingClientRect().bottom;
              return [...list.children].filter(row => row.getClientRects().length)
                .every(row => row.getBoundingClientRect().bottom <= bottom + 0.5);
            })
          JS
          expect(fit).to be(true)
          expect(screen.evaluate("[...document.querySelectorAll('.view img')].every(img => img.complete && img.naturalWidth > 0)")).to be(true)
        end
      end
    end
  end
end
