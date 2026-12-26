"use strict";

const labels = JSON.parse(document.body.dataset.copy);
const preferences = new URLSearchParams(location.search);
const tabs = [...document.querySelectorAll("[data-tab]")];
const panels = [...document.querySelectorAll("[data-panel]")];
document.body.classList.add("enhanced");
document.querySelector(".manager-tabs").setAttribute("role", "tablist");

function selectManager(tab) {
  for (const item of tabs) {
    const selected = item === tab;
    item.setAttribute("role", "tab");
    item.setAttribute("aria-selected", String(selected));
    item.tabIndex = selected ? 0 : -1;
  }
  for (const panel of panels) {
    panel.setAttribute("role", "tabpanel");
    panel.hidden = panel.dataset.panel !== tab.dataset.tab;
    panel.tabIndex = 0;
  }
}

for (const tab of tabs) {
  tab.addEventListener("click", () => selectManager(tab));
  tab.addEventListener("keydown", (event) => {
    let target;
    if (event.key === "ArrowRight") target = tabs[(tabs.indexOf(tab) + 1) % tabs.length];
    if (event.key === "ArrowLeft") target = tabs[(tabs.indexOf(tab) + tabs.length - 1) % tabs.length];
    if (event.key === "Home") target = tabs[0];
    if (event.key === "End") target = tabs[tabs.length - 1];
    if (target) {
      event.preventDefault();
      selectManager(target);
      target.focus();
    }
  });
}
selectManager(tabs.find(tab => tab.dataset.tab === preferences.get("manager")) || tabs[0]);

// Both sets of examples remain visible without the controls.
function choices(selector, panel, optionKey, panelKey) {
  const controls = [...document.querySelectorAll(selector)];
  const items = document.querySelectorAll(panel);
  function choose(control) {
    for (const button of controls) button.setAttribute("aria-pressed", String(button === control));
    for (const item of items) item.hidden = item.dataset[panelKey] !== control.dataset[optionKey];
  }
  for (const control of controls) control.addEventListener("click", () => choose(control));
  choose(controls.find(control => control.dataset[optionKey] === preferences.get(optionKey)) || controls[0]);
}
choices("[data-runtime]", "[data-result]", "runtime", "result");
choices("[data-os]", "[data-requirements]", "os", "requirements");

// Native controls and the transcript are also usable if the site script is blocked.
const video = document.querySelector("video");
const play = document.querySelector(".play");
const chapters = document.querySelector(".chapters");
const music = document.querySelector(".music");
function syncMusic() {
  const on = !video.muted && video.volume > 0;
  music.setAttribute("aria-pressed", String(on));
  music.querySelector("span").textContent = on ? music.dataset.on : music.dataset.off;
}

const sources = [...video.querySelectorAll("source")];
if (sources.some(source => video.canPlayType(source.type))) {
  music.addEventListener("click", () => {
    if (video.volume === 0) {
      video.volume = 0.5;
      video.muted = false;
    } else {
      video.muted = !video.muted;
    }
    syncMusic();
  });
  video.addEventListener("volumechange", syncMusic);
  syncMusic();
  music.hidden = false;
  const textChapters = chapters.cloneNode(true);
  chapters.classList.add("seekable");
  const rows = [...chapters.querySelectorAll("li")];
  const resume = Number(preferences.get("t"));
  const restore = location.hash === "#tour" && Number.isFinite(resume) && resume > 0;

  const latestFirst = rows.slice().reverse();
  function current() {
    const chosen = latestFirst.find(row => Number(row.dataset.start) <= video.currentTime);
    for (const row of rows) {
      if (row === chosen) row.firstChild.setAttribute("aria-current", "step");
      else row.firstChild.removeAttribute("aria-current");
    }
  }

  function showTranscript() {
    music.hidden = true;
    play.hidden = true;
    video.controls = false;
    video.removeEventListener("timeupdate", current);
    chapters.replaceWith(textChapters);
    const status = document.querySelector(".playback-status");
    if (status) status.textContent = status.dataset.unavailable;
    document.querySelector(".transcript").open = true;
  }
  video.addEventListener("error", showTranscript);
  // Source errors do not bubble. Only the final candidate exhausts the alternatives.
  sources.at(-1).addEventListener("error", showTranscript);

  function startAt(seconds) {
    play.hidden = true;
    video.controls = true;
    // Avoid overlapping cues at an exact shared boundary in Chromium.
    video.currentTime = seconds ? seconds + 0.05 : 0;
    video.play().catch(() => {}); // Keep native controls if playback was declined.
    video.focus({ preventScroll: true });
    video.scrollIntoView({ block: "nearest" });
  }

  for (const row of rows) {
    const button = document.createElement("button");
    button.type = "button";
    const intent = document.createElement("span");
    intent.className = "sr-only";
    intent.textContent = chapters.dataset.seek + " ";
    button.append(intent, ...row.childNodes);
    row.append(button);
    button.addEventListener("click", () => startAt(Number(row.dataset.start)));
  }
  current();
  video.addEventListener("timeupdate", current);
  video.addEventListener("loadedmetadata", () => {
    if (![...video.textTracks].some(t => t.mode === "showing")) {
      video.querySelector("track[default]").track.mode = "showing";
    }
    if (restore && resume < video.duration) video.currentTime = resume;
  }, { once: true });
  // A language change restores the position, but never starts playback.
  if (restore) {
    video.preload = "metadata";
    video.load();
  } else {
    video.controls = false;
    play.hidden = false;
    play.addEventListener("click", () => startAt(0));
  }
}

const copyStatus = document.getElementById("copy-status");
let activeCopy;
for (const button of document.querySelectorAll(".copy-button")) {
  const originalLabel = button.getAttribute("aria-label");
  const code = button.closest(".command-block").querySelector("code");
  button.addEventListener("click", async () => {
    activeCopy?.reset();
    const request = {
      reset() {
        clearTimeout(request.timer);
        button.textContent = labels.copy;
        button.setAttribute("aria-label", originalLabel);
        copyStatus.textContent = "";
        activeCopy = null;
      }
    };
    activeCopy = request;
    let copied = true;
    try {
      await navigator.clipboard.writeText(code.textContent);
    } catch {
      copied = false;
    }
    // An older permission prompt can settle after another command was clicked.
    if (request !== activeCopy) return;
    if (!copied) window.getSelection()?.selectAllChildren(code);
    button.removeAttribute("aria-label");
    copyStatus.textContent = button.textContent = copied ? labels.copied : labels.copy_error;
    request.timer = setTimeout(request.reset, 2200);
  });
}

// Preserve the section when switching between the fully rendered locale routes.
for (const link of document.querySelectorAll("[data-language]")) {
  const address = link.getAttribute("href");
  link.addEventListener("click", () => {
    const target = new URL(address, location.href);
    if (target.hash !== "#tour") target.hash = location.hash || (video.currentTime > 0 ? "#tour" : "");
    if (target.hash === "#tour" && video.currentTime > 0 && !video.ended) {
      target.searchParams.set("t", video.currentTime.toFixed(2));
    }
    const selections = {
      runtime: document.querySelector("[data-runtime][aria-pressed=true]").dataset.runtime,
      os: document.querySelector("[data-os][aria-pressed=true]").dataset.os,
      manager: document.querySelector("[data-tab][aria-selected=true]").dataset.tab
    };
    for (const [key, value] of Object.entries(selections)) {
      if (!["project", "linux", "vfox"].includes(value)) target.searchParams.set(key, value);
    }
    link.href = target.href;
  });
}
