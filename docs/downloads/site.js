'use strict';

const repo = 'seiiimy/VanillaDeluxeGodot';
const releases = 'https://github.com/' + repo + '/releases';
const preview = 'v1.0.4-ports.1';
const windows = releases + '/download/v1.0.4/VanillaDeluxe-1.0.4';
const guide = 'https://github.com/' + repo + '/blob/ports/1.0.4/docs/CAMPAIGN_PORT.md';
const screenshots = [
  ['hero', 'World 4-3 · Windows Deluxe', 'Mario and Luigi crossing treetops in World 4-3 on Windows'],
  ['style-original', 'Original graphics · Windows', 'The original DS graphics in the Windows player'],
  ['map', 'World map · Windows', 'A world map showing the route between courses'],
  ['castle', 'World 8 castle · Windows', 'The castle in World 8'],
  ['forest', 'Lush Forest · Windows', 'The Lush Forest graphics option on Windows'],
  ['style-newui', 'Updated menus · Windows', 'Original graphics with the updated Windows interface']
];
const el = id => document.getElementById(id);
let index = 0;
function slide(delta) {
  index = (index + delta + screenshots.length) % screenshots.length;
  const [name, caption, alt] = screenshots[index];
  el('picture').alt = alt;
  el('picture').src = 'assets/' + name + '.jpg';
  el('caption').textContent = caption;
  el('counter').textContent = [index + 1, screenshots.length].map(n => String(n).padStart(2, '0')).join(' / ');
}
el('next').onclick = () => slide(1);
el('prev').onclick = () => slide(-1);
document.querySelector('figure').onkeydown = e => {
  if (e.key === 'ArrowLeft' || e.key === 'ArrowRight') {
    e.preventDefault();
    slide(e.key === 'ArrowRight' ? 1 : -1);
  }
};

const platforms = {
  windows: ['Windows', 'Windows 10 and 11', 'x86-64 · Crossplay preview', 'For rooms with Mac, Android, Linux and iOS, use the matching Windows Crossplay ZIP. Keep vd.dll beside VanillaDeluxe.exe. The stable release uses separate online rooms.', 'Get Crossplay ZIP', 'Windows.zip'],
  android: ['Android', 'Android preview', 'ARM64 and x86-64 · Debug signed', 'Install the APK, then select your own game file. Touch controls work in portrait and landscape. Tested in the Android emulator.', 'Download APK', 'Android.apk'],
  mac: ['Mac', 'macOS 11 or later', 'Apple silicon and Intel · Ad hoc signed', 'Extract the ZIP and open Vanilla Deluxe. The app passed a headless launch on Apple silicon. This preview has not been notarized, so macOS may block it.', 'Download ZIP', 'Mac.zip'],
  ios: ['iOS', 'iPhone and iPad', 'iOS 15 or later · Xcode project', 'This is a developer project for a Mac with Xcode. It requires signing before installation. There is no public TestFlight invite yet.', 'Get Xcode project', 'iOS-Xcode.zip'],
  linux: ['Linux', 'Linux preview', 'x86-64 · ZIP archive', 'Extract the ZIP. Keep libvd.so beside the executable, give the executable permission to run and open it to choose your game file.', 'Download ZIP', 'Linux.zip']
};
const keys = Object.keys(platforms);
const query = new URLSearchParams(location.search).get('platform');
const ua = navigator.userAgent;
let selected = keys.includes(query) ? query : /Android/i.test(ua) ? 'android'
  : /iPhone|iPod|iPad/i.test(ua) || (/Macintosh/i.test(ua) && navigator.maxTouchPoints > 1) ? 'ios'
  : /Macintosh/i.test(ua) ? 'mac' : /Linux/i.test(ua) ? 'linux' : 'windows';
const published = new Set();
function icon(name) {
  return '<svg aria-hidden="true"><use href="#' + name + '"/></svg>';
}
function show(id) {
  selected = id;
  const [, title, label, copy, action, file] = platforms[id];
  for (const button of el('platforms').children) button.setAttribute('aria-pressed', button.dataset.id === id);
  const isWindows = id === 'windows';
  const asset = 'Vanilla-Deluxe-1.0.4-' + file;
  const available = published.has(asset);
  const url = available ? releases + '/download/' + preview + '/' + asset : releases;
  const sub = isWindows ? [windows + '.zip', 'Windows stable 1.0.4 ↗']
    : available && published.has('SHA256SUMS.txt') ? [releases + '/download/' + preview + '/SHA256SUMS.txt', 'Verify SHA-256 ↗']
    : [guide, 'Portable guide ↗'];
  const captures = id === 'ios' ? ['iPhone', 'iPad'] : id === 'android' ? ['Android'] : [];
  const links = captures.map(kind => '<a href="assets/' + kind + '.png">' + kind + ' menu ↗</a>').join('');
  el('details').innerHTML = '<div><h3>' + title + '</h3><span class="label">' + label +
    '</span><p>' + copy + '</p>' + (links ? '<div class="captures">' + links + '</div>' : '') +
    '</div><div class="actions">' +
    (available ? '' : '<span class="label">Preview download pending</span>') +
    '<a class="btn" href="' + url + '">' + (available ? icon('get') + action : 'Check releases ↗') +
    '</a><a class="sub" href="' + sub[0] + '">' + sub[1] + '</a></div>';
}
for (const [i, id] of keys.entries()) {
  const button = document.createElement('button');
  button.dataset.id = id;
  button.innerHTML = icon(id) + platforms[id][0];
  button.setAttribute('aria-controls', 'details');
  button.onclick = () => show(id);
  button.onkeydown = e => {
    const step = {ArrowLeft: -1, ArrowRight: 1}[e.key];
    if (!step) return;
    e.preventDefault();
    const target = el('platforms').children[(i + step + keys.length) % keys.length];
    target.focus();
    target.click();
  };
  el('platforms').append(button);
}
show(selected);

// Only activate exact public release assets. Never trust a URL from a remote response.
async function loadBuilds() {
  try {
    const response = await fetch('https://api.github.com/repos/' + repo + '/releases/tags/' + preview, {credentials:'omit'});
    if (!response.ok) return;
    const data = await response.json();
    if (data.tag_name !== preview || data.draft !== false || !Array.isArray(data.assets)) return;
    for (const a of data.assets) if (a.state === 'uploaded' && a.size > 0) published.add(a.name);
    if (!el('details').contains(document.activeElement)) show(selected);
  } catch { /* Keep the link to GitHub when offline or rate limited. */ }
}
loadBuilds();
