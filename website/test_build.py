"""Render the media first, then run python3 -m unittest discover -s website."""
import html
from html.parser import HTMLParser
import json
from pathlib import Path
import re
import tempfile
import unittest
from unittest.mock import patch

import build


class TourTags(HTMLParser):
    def __init__(self):
        super().__init__()
        self.downloads = []
        self.tracks = []
        self.sources = []
        self.starts = []

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if tag == "video":
            self.video = attrs
        elif tag == "a" and "download" in attrs:
            self.downloads.append(attrs)
        elif tag == "track":
            self.tracks.append(attrs)
        elif tag == "source":
            self.sources.append(attrs)
        elif "data-start" in attrs:
            self.starts.append(int(attrs["data-start"]))
        elif "data-language" in attrs and "#" in attrs["href"]:
            self.language = attrs["href"]


class TourTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.out = Path(temp.name)

    def test_score_change_invalidates_the_rendered_video(self):
        source = build.ROOT
        (self.out / "tour.json").write_bytes((source / "tour.json").read_bytes())
        (self.out / "music.js").write_text("// revised score", encoding="utf-8")
        (self.out / "assets").mkdir()
        for name in ("tour.mp4", "tour.webm"):
            (self.out / "assets" / name).write_bytes((source / "assets" / name).read_bytes())
        with patch.object(build, "ROOT", self.out), self.assertRaisesRegex(ValueError, r"tour\.mp4"):
            build.load_tour()

    def test_clean_checkout_explains_how_to_generate_missing_media(self):
        source = build.ROOT
        for name in ("tour.json", "music.js"):
            (self.out / name).write_bytes((source / name).read_bytes())
        assets = self.out / "assets"
        assets.mkdir()
        with patch.object(build, "ROOT", self.out):
            for name in ("tour.mp4", "tour.webm", "tour.webp", "moon.webp"):
                with self.subTest(name=name):
                    with self.assertRaisesRegex(ValueError, f"Missing {name}.*npm ci.*render-tour"):
                        build.load_tour()
                    (assets / name).write_bytes((source / "assets" / name).read_bytes())

    def test_published_routes_have_playable_sources_and_synchronized_transcripts(self):
        build.build(self.out, "http://shansan.top/vfox-lua/")
        timeline = json.loads((build.ROOT / "tour.json").read_bytes())
        starts = [step["at"] for step in timeline["steps"]]
        for locale, route, lang, prefix, alternate in [
            ("zh", "", "zh-CN", "", "en/#tour"),
            ("en", "en", "en", "../", "../#tour"),
        ]:
            with self.subTest(locale=locale):
                folder = self.out / route
                page = (folder / "index.html").read_text(encoding="utf-8")
                tags = TourTags()
                tags.feed(page)
                self.assertEqual(tags.language, alternate)
                self.assertIn("controls", tags.video)
                self.assertIn("muted", tags.video)
                self.assertNotIn("autoplay", tags.video)
                self.assertEqual(tags.video["preload"], "none")
                self.assertEqual(tags.video["poster"], prefix + "assets/tour.webp")
                self.assertEqual([s["src"] for s in tags.sources],
                                 [prefix + f"assets/tour.{ext}" for ext in ("mp4", "webm")])
                self.assertEqual(
                    [s["type"] for s in tags.sources],
                    ['video/mp4; codecs="avc1.64001f, mp4a.40.2"', 'video/webm; codecs="vp9, opus"'],
                )
                self.assertEqual({t["srclang"] for t in tags.tracks}, {"zh-CN", "en"})
                self.assertEqual([t["srclang"] for t in tags.tracks if "default" in t], [lang])
                downloads = tags.downloads
                self.assertEqual(
                    [a["href"] for a in downloads],
                    [item["src"] for item in tags.sources + tags.tracks],
                )
                self.assertEqual(
                    [a["download"] for a in downloads],
                    ["vfox-lua.mp4", "vfox-lua.webm"] + [f"vfox-lua-{t['srclang'][:2]}.vtt" for t in tags.tracks],
                )
                for link, track in zip(downloads[2:], tags.tracks, strict=True):
                    self.assertEqual(link["lang"], track["srclang"])
                    self.assertEqual(link["hreflang"], track["srclang"])
                for tag in tags.sources + tags.tracks:
                    self.assertTrue((folder / tag["src"]).is_file())
                default = next(t for t in tags.tracks if "default" in t)
                self.assertEqual(default["src"], prefix + f"assets/tour-{locale}.vtt")
                captions = (folder / default["src"]).read_text(encoding="utf-8")
                cues = re.findall(r"00:(\d\d):(\d\d)\.000 --> 00:(\d\d):(\d\d)\.000\n([^\n]+)", captions)
                self.assertEqual(len(cues), len(starts))
                self.assertEqual(tags.starts, starts)
                messages = json.loads((build.ROOT / "locales" / f"{locale}.json").read_bytes())
                for step, end, cue in zip(timeline["steps"], starts[1:] + [timeline["duration"]], cues):
                    m, s, em, es, caption = cue
                    self.assertEqual((int(m)*60 + int(s), int(em)*60 + int(es)), (step["at"], end))
                    self.assertEqual(html.unescape(caption), messages["cue_" + step["id"]])
                    self.assertIn(f"<span>{caption}</span>", page)
                    if step["commands"]:
                        script = "\n".join(step["commands"])
                        self.assertIn(html.escape(script), page.split('class="transcript"')[1])
                        if step["id"] in ("project", "override"):
                            example = page.split(f'data-result="{step["id"]}"')[1].split("</samp>")[0]
                            self.assertIn(html.escape(script), example)
                            self.assertIn("\n".join(step["output"]), example)

    def test_versioned_commands_are_excluded_from_cloudflare_email_obfuscation(self):
        build.build(self.out, "https://shansan.top/vfox-lua/")
        for route in ("", "en"):
            with self.subTest(route=route):
                page = (self.out / route / "index.html").read_text(encoding="utf-8")
                commands = re.findall(r"<code>(.*?)</code>", page, re.DOTALL)
                for example in ("vfox install lua@5.4.7", "vfox exec lua@5.3.6", "vfox-lua@5.4.7"):
                    self.assertTrue(any(example in text for text in commands), example)
                for text in commands:
                    if "@" in text:
                        self.assertTrue(text.startswith("<!--email_off-->"), text)
                        self.assertTrue(text.endswith("<!--/email_off-->"), text)

    def test_invalid_cues_fail_before_publication(self):
        tour = {"steps": [{"id": "test", "at": 0, "commands": []}], "duration": 5}
        for bad in ("  ", "line 1\nline 2"):
            with self.subTest(bad=bad), self.assertRaisesRegex(ValueError, "caption"):
                build.localize_tour(tour, {"cue_test": bad}, self.out / "test.vtt")
        for first, second in [(1, 2), (0, 0), (0, 2.5), (0, 5), (0, 6)]:
            with self.subTest(first=first, second=second), self.assertRaisesRegex(ValueError, "times"):
                steps = [{"at": first}, {"at": second}]
                build.localize_tour({"steps": steps, "duration": 5}, {}, self.out / "test.vtt")

    def test_new_timeline_requires_both_encodings_to_be_regenerated(self):
        assets = self.out / "assets"
        assets.mkdir()
        (assets / "tour.mp4").write_bytes((build.ROOT / "assets/tour.mp4").read_bytes())
        (assets / "tour.webm").write_bytes(b"stale")
        source = (build.ROOT / "tour.json").read_bytes()
        (self.out / "music.js").write_bytes((build.ROOT / "music.js").read_bytes())
        with patch.object(build, "ROOT", self.out):
            (self.out / "tour.json").write_bytes(source)
            with self.assertRaisesRegex(ValueError, "tour.webm"):
                build.load_tour()
            (self.out / "tour.json").write_bytes(source + b"\n")
            with self.assertRaisesRegex(ValueError, "tour.mp4"):
                build.load_tour()
