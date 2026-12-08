import importlib.util
import unittest
from pathlib import Path

spec = importlib.util.spec_from_file_location(
    "sync_icons", Path(__file__).resolve().parents[2] / "scripts/sync-icons.py"
)
sync = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sync)

START = "{% capture arc_icons %}<svg><defs>\n"
END = "</defs></svg>{% endcapture %}\nOutside the sprite"
EXISTING = (
    '<symbol id="arc-icon-default" viewBox="0 0 32 32"><g stroke="currentColor"/></symbol>\n'
    '<symbol id="arc-icon-old" viewBox="0 0 1 1"><path d="M0 0"/></symbol>\n'
    '<symbol id="arc-icon-snowblind" viewBox="0 0 2 2"><path d="M0 0"/></symbol>\n'
)
ART = '<svg class="random-hash" viewBox="0 0 2 2"><g fill="currentColor"><path d="M0 0L2 2"/></g></svg>'
LINK = '<a href="/map-conditions/snowblind"><span>{}</span>Snowblind</a>'


class SyncIconsTest(unittest.TestCase):
    def test_extract_update_add_and_repeat(self):
        page = (
            '<nav class="changed"><section><div>'
            + LINK.format(ART) * 2
            + f'<a href="https://arcraiders.com/map-conditions/new-event">{ART}</a>'
            + '<a href="/map-conditions/map/the-blue-gate">Map</a>'
            + f'<a href="https://example.com/map-conditions/not-official">{ART}</a>'
            + '</div></section></nav>'
            + '<section>' + LINK.format('<svg onload="ignored()"/>') + '</section>'
        )
        icons = sync.extract(page)
        self.assertEqual(set(icons), {"new-event", "snowblind"})
        self.assertIn('viewBox="0 0 2 2"', icons["snowblind"])
        self.assertIn('<g fill="currentColor">', icons["snowblind"])
        self.assertNotIn("random-hash", icons["snowblind"])
        markup, changes = sync.refresh(START + EXISTING + END, icons)
        self.assertEqual(changes, {"snowblind": "Updated", "new-event": "Added"})
        self.assertIn(EXISTING.splitlines()[0], markup)
        self.assertIn(EXISTING.splitlines()[1], markup)
        self.assertTrue(markup.endswith(END))
        self.assertEqual(sync.refresh(markup, icons), (markup, {}))

    def test_missing_ambiguous_or_unsafe_source_is_rejected(self):
        for svg in (
            "",
            ART * 2,
            ART.replace("<path", '<path onclick="no()"'),
            ART.replace("<path", '<path fill="url(https://example.com)"'),
            ART.replace("</svg>", "<script>no()</script></svg>"),
            ART.replace('0 0 2 2', '0 0 0 2'),
        ):
            with self.subTest(svg=svg), self.assertRaises(ValueError):
                sync.extract("<nav>" + LINK.format(svg) + "</nav>")
        with self.assertRaises(ValueError):
            sync.extract(LINK.format(ART))
        with self.assertRaises(ValueError):
            sync.extract("<nav>" + LINK.format(ART) + LINK.format(ART.replace("L2", "L1")) + "</nav>")

    def test_sprite_guard(self):
        icons = sync.extract("<nav>" + LINK.format(ART) + "</nav>")
        with self.assertRaises(ValueError):
            sync.refresh("No sprite", icons)


if __name__ == "__main__":
    unittest.main()
