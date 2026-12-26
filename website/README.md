# Lua walkthrough

[简体中文](https://shansan.top/vfox-lua/#tour) · [English](https://shansan.top/vfox-lua/en/#tour)

## Preview and check

Run these commands from the repository root. Use Python 3.10+, Node.js 24 with npm, ffprobe, FFmpeg with libx264, libvpx-vp9, AAC, libopus and `cues_to_front` support, and DejaVu Serif and DejaVu Sans Mono (Georgia and Menlo on macOS). On Ubuntu 24.04, install `ffmpeg` and `fonts-dejavu-core`. The local preview server supports byte ranges for seeking.

```sh
npm ci --prefix website --ignore-scripts --no-audit --no-fund
node website/render-tour.js
python3 -m unittest discover -s website
python3 website/build.py
npx --yes http-server@14.1.1 _site -a 127.0.0.1 -p 8080 -c-1
```

Open [Chinese](http://127.0.0.1:8080/) and [English](http://127.0.0.1:8080/en/). The version, minimum vfox version and Windows binary list come from the plugin. The Pages workflow builds both routes on PRs, deploys from main and refreshes after plugin releases.

The Pages workflow also checks both built routes in Chrome. To run the same checks locally with Google Chrome installed, build the site first and then run the following from the repository root.

```sh
npm install --prefix .tour-tools --ignore-scripts --no-save --no-package-lock playwright@1.62.0
NODE_PATH="$PWD/.tour-tools/node_modules" node website/check_browser.js
```

Pass `webkit` or `firefox` as the last argument to use an installed Playwright browser. The check simulates clipboard permission responses without changing your clipboard. It serves the build on loopback, returns a 404 for MP4 to exercise WebM playback and paused language changes, then returns 404 for both videos to check the text fallback.

## Design and behavior

The Lua site uses a lunar orbit to compare two interpreters in the same project. Mint marks the project version. Amber marks the one-off override. The selected controls, commands and observed outputs also identify the active version without relying on color. Keep the switch within the command example. The page never executes a visitor's code.

The moon illustration is generated locally. The header uses the unmodified [Lua logo](assets/LUA-LOGO-LICENSE.txt). Preserve the dark sky, the light reading surface and a clear space between the heading and the moon, including with fallback fonts at 320 px. Motion follows an explicit choice. Respect reduced motion and avoid autoplay.

Both native caption tracks, the timestamped text, the complete Bash example, downloads and platform instructions are available without the site script. JavaScript enables chapter jumps, selected examples, clipboard feedback and manager tabs. Language links carry the selected runtime, system and manager in the URL. Switching at `#tour` also restores the playback position, paused.

## Update the examples

The 42-second video demonstrates a fresh project with Bash on macOS and vfox 1.1.1. The terminal output is abridged. To verify the example, follow the setup instructions, run the commands in the transcript in a new project and compare the two outputs.

- Lua 5.4.7 prints `Lua 5.4` and `function` because it provides a global `warn`.
- The explicit 5.3.6 invocation prints `Lua 5.3` and `nil`.
- A subsequent `vfox exec lua -- lua -v` still reports 5.4.7.

Edit both files in `locales/` to translate the page and its `cue_*` captions. The builder uses `tour.json` to synchronize WebVTT, chapter buttons, the transcript and both interactive examples. Keep chapter starts in whole seconds, beginning at zero. Preserve the `project`, `override` and `verify` steps when changing the comparison.

## Regenerate media

Commit the sources and any npm dependency changes, including the lockfile. Pages renders `tour.mp4`, `tour.webm`, `tour.webp` and `moon.webp` under `website/assets/` before the tests. Git ignores these files. Rerun `node website/render-tour.js` after changing the timeline, music or artwork. Once the media exists, caption-only edits need just the Python build. The videos embed the SHA-256 digests of the timeline and score. Browsers without H.264 support can use VP9 WebM.

At 568 × 320 and 844 × 390, open each language at `#tour`. Tap Play, then jump to 00:19 to check the project version. After each tap, check that the full picture, captions and seek bar fit without scrolling by hand.

Check both languages on a phone-sized viewport and a desktop. Jump straight to 00:27 with the keyboard before pressing Play. Check the captions, switch languages and confirm the player stays paused near the same point. Test the full video and downloads, including a browser using WebM. Keep terminal output above the region reserved for native caption and playback controls.

## Optional background music

The Lua demo starts paused and muted. Toggle **Music** or **音乐** to hear the instrumental track. The switch follows the native volume controls. Both downloads include the music. The captions and transcript cover every step with the sound off.

Edit the two-bar theme and chord voicings in `website/music.js`. The renderer fits the score to `tour.json`, cues the chapter changes and fades out before the last frame. Run `node website/render-tour.js` again after an edit. The local build needs no music service or audio download. Keep generated media out of Git.

Before publishing, check that the music stays on across a chapter jump and that muting the player updates the switch. The tests check for stereo AAC in MP4, stereo Opus in WebM and audible music in every chapter.
