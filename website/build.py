"""Build the two localized Pages routes with only the Python standard library."""
import argparse
import hashlib
import html
import json
from pathlib import Path
import re
import shutil
from urllib.parse import urlsplit, urlunsplit

ROOT = Path(__file__).resolve().parent
REPOSITORY = ROOT.parent
TOKEN = re.compile(r"\{\{([a-z0-9_]+)\}\}")


def clock(t):
    return f"{t // 60:02}:{t % 60:02}"


def rendered_asset(name):
    path = ROOT / "assets" / name
    if not path.is_file() or not path.stat().st_size:
        raise ValueError(
            f"Missing {name}. Run npm ci --prefix website --ignore-scripts "
            "and then node website/render-tour.js from the repository root."
        )
    return path


def load_tour():
    """Movie chapters and terminal text must describe the generated videos."""
    source = (ROOT / "tour.json").read_bytes()
    marker = b"tour.json:" + hashlib.sha256(source).hexdigest().encode("ascii")
    marker += b" music.js:" + hashlib.sha256((ROOT / "music.js").read_bytes()).hexdigest().encode("ascii")
    for ext in ("mp4", "webm"):
        if marker not in rendered_asset(f"tour.{ext}").read_bytes():
            raise ValueError(f"Stale tour.{ext}. Run node website/render-tour.js")
    for name in ("tour.webp", "moon.webp"):
        if rendered_asset(name).read_bytes()[8:12] != b"WEBP":
            raise ValueError(f"Expected a WebP image in {name}")
    return json.loads(source)


def localize_tour(tour, messages, track):
    """One timeline drives captions, chapter navigation and runnable examples."""
    steps = tour["steps"]
    times = [step["at"] for step in steps] + [tour["duration"]]
    if (not steps or times[0] != 0 or any(type(t) is not int for t in times)
            or any(a >= b for a, b in zip(times, times[1:])) or times[-1] >= 3600):
        raise ValueError("Tour times must start at zero and increase in whole seconds under one hour")
    cues, chapters, script = ["WEBVTT\n"], [], []
    for step, stop in zip(steps, times[1:]):
        name, start = step["id"], step["at"]
        caption = messages.pop("cue_" + name).strip()
        if not caption or len(caption.splitlines()) != 1:
            raise ValueError(f"Expected one line of caption text for {name}")
        safe = html.escape(caption, quote=False)
        cues.append(f"00:{clock(start)}.000 --> 00:{clock(stop)}.000\n{safe}\n")
        chapters.append(
            f'<li data-start="{start}"><time datetime="PT{start}S">{clock(start)}</time>'
            f'<span>{safe}</span></li>'
        )
        if step["commands"]:
            script.extend([f"# {clock(start)}  {caption}", *step["commands"]])
            script.extend("# " + line for line in step["output"])
            script.append("")
        if name in ("project", "override"):
            messages[name + "_command"] = "\n".join(step["commands"])
            messages[name + "_output"] = "\n".join(step["output"])

    track.write_text("\n".join(cues), encoding="utf-8")
    messages["tour_duration"] = clock(tour["duration"])
    messages["tour_script"] = "\n".join(script).strip()
    return "\n".join(chapters)


def build(destination, base_url):
    parts = urlsplit(base_url)
    if parts.scheme not in {"http", "https"} or not parts.netloc or parts.query or parts.fragment:
        raise ValueError("base URL must be an HTTP(S) site URL without query or fragment")
    # The existing Pages domain serves HTTPS; canonical links use that secure URL.
    base_url = urlunsplit(("https", parts.netloc, parts.path.rstrip("/"), "", ""))
    metadata = (REPOSITORY / "metadata.lua").read_text()
    version = re.search(r'PLUGIN.version = "([0-9.]+)"', metadata).group(1)
    min_version = re.search(r'PLUGIN.minRuntimeVersion = "([0-9.]+)"', metadata).group(1)
    utils = (REPOSITORY / "lib/utils.lua").read_text()
    supported = re.search(r"local windows_luabinaries_versions = \{([^}]+)\}", utils).group(1)
    windows_versions = ", ".join(re.findall(r'"([0-9.]+)"', supported))
    template = (ROOT / "template.html").read_text()
    tour = load_tour()
    keys = set(TOKEN.findall(template))
    destination.mkdir(parents=True, exist_ok=True)
    shutil.copytree(ROOT / "assets", destination / "assets", dirs_exist_ok=True)
    locales = []
    for locale, route, language in [("zh", "", "zh-CN"), ("en", "en/", "en")]:
        messages = json.loads((ROOT / "locales" / f"{locale}.json").read_text())
        locales.append(set(messages))
        messages = {key: value.format(min_version=min_version, windows_versions=windows_versions)
                    for key, value in messages.items()}
        chapters = localize_tour(tour, messages, destination / "assets" / f"tour-{locale}.vtt")
        messages.update(locale=locale, other_locale="zh" if route else "en", lang=language, version=version, asset_prefix="../" if route else "",
                        language_href="../" if route else "en/", language_lang="zh-CN" if route else "en", canonical=base_url + "/" + route,
                        site_url=base_url, copy_data=json.dumps({key: messages[key] for key in
                        ("copy", "copied", "copy_error")}, ensure_ascii=False))
        messages.pop("copied")
        messages.pop("copy_error")
        if set(messages) != keys:
            raise ValueError(f"{locale}: missing {keys - set(messages)}, unused {set(messages) - keys}")
        rendered = TOKEN.sub(lambda match: html.escape(messages[match[1]], quote=True), template)
        rendered = rendered.replace("<!-- chapters -->", chapters)
        # Cloudflare otherwise turns lua@5.4.7 into an email link that needs JS to decode.
        rendered = re.sub(r"<code>([^<]*@[^<]*)</code>",
                          r"<code><!--email_off-->\1<!--/email_off--></code>", rendered)
        output = destination / route
        output.mkdir(parents=True, exist_ok=True)
        (output / "index.html").write_text(rendered)
    if locales[0] != locales[1]:
        raise ValueError("Chinese and English translation keys differ")
    (destination / ".nojekyll").touch()
    (destination / "robots.txt").write_text(f"User-agent: *\nAllow: /\nSitemap: {base_url}/sitemap.xml\n")
    (destination / "sitemap.xml").write_text(
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n' +
        "".join(f"<url><loc>{html.escape(base_url + '/' + route)}</loc></url>\n" for route in ("", "en/")) +
        "</urlset>\n")
    print(f"Built Chinese and English pages for plugin {version}: {destination}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=REPOSITORY / "_site")
    parser.add_argument("--base-url", default="https://shansan.top/vfox-lua")
    arguments = parser.parse_args()
    build(arguments.output, arguments.base_url)
