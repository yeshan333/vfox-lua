"use strict";

// Exercise the generated pages without touching the system clipboard or the deploy artifact.
const assert = require("node:assert/strict");
const fs = require("node:fs");
const { createServer } = require("node:http");
const path = require("node:path");
const playwright = require("playwright");

const site = path.join(__dirname, "..", "_site");
const unavailable = new Set();
const types = {
  ".html": "text/html", ".js": "text/javascript", ".css": "text/css", ".gif": "image/gif",
  ".mp4": "video/mp4", ".webm": "video/webm", ".vtt": "text/vtt", ".webp": "image/webp"
};

// Use a real HTTP origin and byte ranges so playback and seeking also work in WebKit.
const server = createServer((request, response) => {
  const name = new URL(request.url, "http://localhost").pathname.replace(/\/$/, "/index.html");
  const file = path.join(site, name);
  const type = types[path.extname(name)];
  if (!type || unavailable.has(name) || !fs.existsSync(file)) {
    response.writeHead(404).end();
    return;
  }
  const bytes = fs.readFileSync(file);
  const range = /^bytes=(\d+)-(\d*)$/.exec(request.headers.range);
  response.setHeader("Content-Type", type);
  response.setHeader("Accept-Ranges", "bytes");
  response.setHeader("Cache-Control", "no-store");
  if (!range) return response.end(bytes);
  const start = Number(range[1]);
  const end = Math.min(Number(range[2] || Infinity), bytes.length - 1);
  response.writeHead(206, {
    "Content-Range": `bytes ${start}-${end}/${bytes.length}`,
    "Content-Length": end - start + 1
  }).end(bytes.subarray(start, end + 1));
});

async function checkCopy(page, url) {
  await page.clock.install({ time: new Date("2026-01-01T00:00:00Z") });
  await page.clock.pauseAt(new Date("2026-01-01T00:00:01Z"));
  await page.goto(url);
  const labels = await page.evaluate(() => {
    window.writes = [];
    Object.defineProperty(navigator, "clipboard", { value: {
      writeText(text) {
        return new Promise((resolve, reject) => writes.push({ text, resolve, reject }));
      }
    }});
    return JSON.parse(document.body.dataset.copy);
  });
  const buttons = page.locator("#panel-vfox .copy-button");
  const commands = await page.locator("#panel-vfox code").allTextContents();
  const label = await buttons.first().getAttribute("aria-label");
  assert(label && commands[0] && commands[1] && commands[0] !== commands[1]);

  let count = 0;
  async function click(index, outcome) {
    await buttons.nth(index).press("Enter");
    const id = count++;
    assert.deepEqual(await page.evaluate(() => [writes.length, writes.at(-1).text]), [count, commands[index]]);
    const finish = result => page.evaluate(([i, value]) => writes[i][value](), [id, result]);
    if (outcome) await finish(outcome);
    return finish;
  }

  async function expectFeedback(index, message, selection = "") {
    const actual = await page.evaluate(() => ({
      buttons: [...document.querySelectorAll("#panel-vfox .copy-button")].slice(0, 2)
        .map(button => [button.textContent, button.getAttribute("aria-label")]),
      status: document.getElementById("copy-status").textContent,
      selection: getSelection().toString()
    }));
    assert.deepEqual(actual, {
      buttons: [0, 1].map(i => i === index ? [message, null] : [labels.copy, label]),
      status: message, selection
    });
  }

  await click(0, "resolve");
  await expectFeedback(0, labels.copied);
  const oldSuccess = await click(0);
  await expectFeedback(null, ""); // A permission prompt is still pending.
  await click(0, "reject");
  await expectFeedback(0, labels.copy_error, commands[0]);
  await oldSuccess("resolve");
  await expectFeedback(0, labels.copy_error, commands[0]);
  await page.evaluate(() => getSelection().removeAllRanges());

  await page.clock.runFor(1500);
  await click(1, "resolve");
  await expectFeedback(1, labels.copied);
  await page.clock.runFor(1000); // The previous command's reset would fire here.
  await expectFeedback(1, labels.copied);

  const oldFailure = await click(0);
  await expectFeedback(null, "");
  await click(1, "resolve");
  await oldFailure("reject");
  await expectFeedback(1, labels.copied);
  await page.clock.runFor(2500);
  await expectFeedback(null, "");
}

async function main() {
  const engine = process.argv[2] || "chrome";
  const browser = engine === "chrome"
    ? await playwright.chromium.launch({ channel: "chrome" }) : await playwright[engine].launch();
  try {
    await new Promise(resolve => server.listen(0, "127.0.0.1", resolve));
    for (const route of ["/", "/en/"]) {
      const url = `http://127.0.0.1:${server.address().port}${route}`;
      for (const check of [checkCopy]) {
        const page = await browser.newPage({ reducedMotion: "reduce" });
        const errors = [];
        page.on("pageerror", error => errors.push(error.message));
        await check(page, url);
        assert.deepEqual(errors, []);
        await page.close();
        console.log(`${engine} ${route} ${check.name} passed`);
      }
    }
  } finally {
    await browser.close();
    server.close();
  }
}

main().catch(error => { console.error(error); process.exitCode = 1; });
