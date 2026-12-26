// The Pages build renders both videos and the artwork before generating localized HTML.
"use strict";

const { createCanvas } = require("@napi-rs/canvas");
const { spawn } = require("node:child_process");
const { music } = require("./music");
const { once } = require("node:events");
const { createHash } = require("node:crypto");
const { readFileSync, renameSync, writeFileSync } = require("node:fs");
const { join } = require("node:path");

const timeline = readFileSync(join(__dirname, "tour.json"));
const { steps, duration } = JSON.parse(timeline);
const marker = createHash("sha256").update(timeline).digest("hex");
const fps = 24;
const screen = createCanvas(1280, 720);
const ctx = screen.getContext("2d");
const mono = '"Menlo", "DejaVu Sans Mono", monospace';
const serif = '"Georgia", "DejaVu Serif", serif';
const ivory = "#f3f6ff";
const blue = "#abc8ff";
const tau = 2 * Math.PI;
const ease = t => 1 - Math.pow(1 - Math.min(1, Math.max(0, t)), 3);

function text(value, x, y, size, color = ivory, font = mono) {
  ctx.font = size + "px " + font;
  ctx.fillStyle = color;
  ctx.fillText(value, x, y);
}

function disk(x, y, radius, color) {
  ctx.beginPath();
  ctx.arc(x, y, radius, 0, tau);
  ctx.fillStyle = color;
  ctx.fill();
}

// Shade a small cratered moon once. Its orbit and its satellite share a clock.
function makeMoon() {
  const moon = createCanvas(512, 512);
  const c = moon.getContext("2d");
  const pixels = c.createImageData(512, 512);
  const craters = [
    [-.41, -.42, .21], [-.12, .12, .15], [.2, -.46, .08], [.03, -.62, .05],
    [-.22, .57, .22], [-.48, .36, .05], [.37, .18, .17], [-.74, -.03, .09]
  ];
  for (let i = 0; i < 512 * 512; i++) {
    const x = (i % 512 - 255.5) / 255;
    const y = (Math.floor(i / 512) - 255.5) / 255;
    const z = Math.sqrt(1 - x * x - y * y);
    if (!Number.isFinite(z)) continue;
    let light = Math.max(0, -.77 * x - .56 * y + .26 * z);
    for (const [cx, cy, r] of craters) {
      const d = Math.hypot(x - cx, y - cy) / r;
      if (d < 1) light *= .82 + .16 * (x - cx + y - cy) / r;
      if (d >= 1 && d < 1.05) light *= 1.08;
    }
    const rim = Math.pow(1 - z, 4);
    const ridges = Math.sin(y * 68 + x * 51 + Math.cos(35 * x) + Math.sin(y * 23));
    const grain = Math.sin(i * i) * 7 + ridges * light * 3;
    pixels.data.set([38 + light * 212 + rim * 70 + grain, 50 + light * 205 + rim * 80 + grain,
      135 + light * 135 + rim * 110 + grain, Math.min(z * 3500, 255)], i * 4);
  }
  c.putImageData(pixels, 0, 0);
  return moon;
}

const moon = makeMoon();

function orbit(t, x, y, scale) {
  ctx.save();
  ctx.translate(x, y);
  ctx.scale(scale, scale);
  ctx.rotate(-.43);
  const a = t * .7 + .8;
  const satellite = () => disk(Math.cos(a) * 332, Math.sin(a) * 126, 23, "#b6fcda");
  for (const [rx, ry] of [[409, 196], [520, 281]]) {
    ctx.beginPath();
    ctx.ellipse(0, 0, rx, ry, 0, 0, tau);
    ctx.strokeStyle = "#bedaff66";
    ctx.lineWidth = 1.75;
    ctx.stroke();
  }
  for (const half of [1, 0]) {
    ctx.beginPath();
    ctx.ellipse(0, 0, 332, 126, 0, Math.PI * half, Math.PI * (half + 1));
    ctx.strokeStyle = "#d3e3ffcc";
    ctx.lineWidth = 3;
    ctx.stroke();
    if ((Math.sin(a) < 0) === Boolean(half)) satellite();
    if (half) ctx.drawImage(moon, -208, -208, 416, 416);
  }
  ctx.restore();
}

function cover(t) {
  const sky = ctx.createRadialGradient(940, 315, 90, 940, 315, 850);
  sky.addColorStop(0, "#5066d7");
  sky.addColorStop(1, "#101940");
  ctx.fillStyle = sky;
  ctx.fillRect(0, 0, 1280, 720);
  for (let i = 1; i < 126; i++) {
    disk(1280 * (i * .618 % 1), 720 * (i * .4783 % 1), i % 8 ? 1.4 : 2.7, "#f1f6ff99");
  }
  orbit(t, 950, 337 + 8 * Math.cos(t), .94 + .06 * ease(t));
  const rise = 36 * (1 - ease(t * 1.4));
  text("vfox-lua", 85, 135, 42, blue);
  text("Lua", 65, 365 + rise, 256, ivory, serif);
  text("5.4.7 / 5.3.6", 86, 476 + rise, 44, "#b6fcda");
}

function terminal(t, index) {
  const { commands, output, at } = steps[index];
  const elapsed = t - at;
  ctx.fillStyle = "#111934";
  ctx.fillRect(0, 0, 1280, 720);
  text("~/my-project", 70, 68, 34, blue);
  text("Bash", 370, 68, 30, blue);
  text("0" + index + "  /  0" + (steps.length - 1), 883, 66, 29, blue);
  orbit(t, 1150, 70, .215);
  ctx.fillStyle = "#263567";
  ctx.fillRect(70, 98, 1140, 5);
  ctx.fillStyle = "#b6fcda";
  ctx.fillRect(70, 98, 1140 * t / duration, 5);
  // Keep the command and its result above the mobile controls and captions.
  let y = 174;
  let count = Math.floor((elapsed - .18) * 21);
  for (const [i, cmd] of commands.entries()) {
    if (count < 0) break;
    if (!commands[i - 1]?.endsWith("\\")) text("$", 70, y, 49, "#b6fcda");
    const shown = cmd.slice(0, count);
    text(shown, 125, y, 49);
    const end = 125 + ctx.measureText(shown).width;
    if (end > 1220) throw new Error("Command exceeds safe width: " + cmd);
    if (count < cmd.length) ctx.fillRect(end + 3, y - 40, 7, 49);
    count -= cmd.length + 5;
    y += 70;
  }
  if (count >= 0) {
    ctx.globalAlpha = ease(count / 5);
    for (const line of output) {
      text(line.replaceAll("\t", "    "), 72, y + 6, 48, steps[index].id === "override" ? "#ffdd9e" : "#b6fcda");
      y += 70;
    }
    ctx.globalAlpha = 1;
  }

  // The activity marker follows the one-off run back to the project version.
  const alternate = steps[index].id === "override";
  const mix = ease((t - steps.find(s => s.id === "override").at) * 1.5)
    - ease((t - steps.find(s => s.id === "verify").at) * 1.5);
  const color = alternate ? "#ffdd9e" : "#b6fcda";
  ctx.fillStyle = "#43547d";
  ctx.fillRect(226, 462, 828, 2);
  for (let i = 0; i <= 40; i++) ctx.fillRect(226 + i * 20.7, 476, 2, i % 5 ? 6 : 12);
  disk(226, 463, 7, blue);
  disk(1054, 463, 7, blue);
  disk(226 + mix * 828, 463, 13, color);
  text("5.4.7", 70, 478, 38, alternate ? blue : color);
  text("5.3.6", 1095, 478, 38, alternate ? color : blue);
}

async function render() {
  const temp = ext => join(__dirname, "tour.partial." + ext);
  const media = ext => join(__dirname, "assets", "tour." + ext);
  cover(2);
  writeFileSync(temp("webp"), screen.toBuffer("image/webp", 92));
  writeFileSync(join(__dirname, "assets", "moon.webp"), moon.toBuffer("image/webp", 92));

  // Give every chapter a keyframe. A short first group helps the player start
  // while the rest of the video is still downloading.
  const keyframes = [0, 1, ...steps.slice(1).map(step => step.at)];
  const scoreHash = createHash("sha256").update(readFileSync(join(__dirname, "music.js"))).digest("hex");
  const track = music(duration, steps);
  const shared = [
    "-map", "0:v:0", "-map", "1:a:0",
    "-fflags", "+bitexact", "-pix_fmt", "yuv420p", "-g", String(5 * fps),
    "-force_key_frames", keyframes.join(","), "-metadata", "comment=tour.json:" + marker + " music.js:" + scoreHash
  ];
  const encoder = spawn("ffmpeg", [
    "-hide_banner", "-loglevel", "error", "-y", "-f", "rawvideo", "-pixel_format", "rgba",
    "-video_size", "1280x720", "-framerate", String(fps), "-i", "-", ...track.input,
    ...shared, ...track.mp4, "-c:v", "libx264", "-threads", "4", "-profile:v", "high", "-level:v", "3.1",
    "-preset", "slow", "-crf", "19", "-movflags", "+faststart", temp("mp4"),
    ...shared, ...track.webm, "-c:v", "libvpx-vp9", "-crf", "31", "-b:v", "0", "-threads", "4", "-row-mt", "1",
    "-cpu-used", "2",
    // Let browsers seek to a chapter before the full WebM has downloaded.
    "-cues_to_front", "1", temp("webm")
  ], { stdio: ["pipe", "inherit", "inherit"] });
  encoder.once("close", track.remove);
  const done = once(encoder, "close");
  for (let frame = 0; frame < duration * fps; frame++) {
    const t = frame / fps;
    const index = steps.findLastIndex(step => step.at <= t);
    if (index === 0) cover(t);
    else terminal(t, index);
    if (!encoder.stdin.write(screen.data())) await once(encoder.stdin, "drain");
  }
  encoder.stdin.end();
  const [code] = await done;
  if (code !== 0) throw new Error("FFmpeg exited with " + code);
  for (const ext of ["mp4", "webm", "webp"]) renameSync(temp(ext), media(ext));
}

render().catch(error => { console.error(error); process.exitCode = 1; });
