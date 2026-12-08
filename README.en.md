# DJI 4G Hub

[简体中文](README.md) · **English**

![platform](https://img.shields.io/badge/platform-macOS%2013%2B-000000?logo=apple&logoColor=white)
![python](https://img.shields.io/badge/Python-3.9%20stdlib-3776AB?logo=python&logoColor=white)
![dependencies](https://img.shields.io/badge/dependencies-0-2ea44f)
![contributors](https://img.shields.io/badge/contributors-2-6f42c1)
![license](https://img.shields.io/badge/license-MIT-blue)

> One screen for everything happening on a 4G link.

Plug in a **DJI Cellular Dongle 2** (`2ca3:4009` · Fibocom NL668T-GL) and macOS System Settings → Network stays exactly as it was. The modem runs a user-space `pppd` session and hands you `ppp0` — an interface that cannot be enumerated, so the OS never creates a visible network service for it, and `networksetup` cannot create one either.

The modem was recognized. The system simply has no UI for it.

**DJI 4G Hub is that UI**: device detection, dial state, local/peer addresses, default route, DNS, signal quality, live throughput, and public exit IP — all in a local panel bound to `127.0.0.1`. The menu bar keeps a single status word (`4G` / `4G…` / `4G‖` / `4G!`); a click opens the panel in your default browser, with no embedded window.

![Overview · dark](docs/screens/overview-dark.png)

One-line install:

```bash
curl -fsSL https://raw.githubusercontent.com/ColinJasonLee/dji4g-hub/main/install.sh | bash
```

---

## What it solves

| Pain | Reality | What this project does |
| --- | --- | --- |
| The link is invisible | `ppp0` never shows up in System Settings | Translates `ifconfig` / `route` / `netstat` into readable state |
| No idea whether traffic uses 4G | Proxies and TUN steal the default route | The overview names the default-route interface and whether 4G actually carries it |
| No idea how good the signal is | The OS tells you online or offline, never dBm | Shows the upstream RSRP / RSRQ / RSSI and turns them into plain words |
| No idea how much actually moved | There are no counters anywhere | 2.5-minute chart + session bytes + interface totals, three separate scopes |
| No idea what happened after a drop | There is no log | An event timeline of state changes and every action taken |

---

## Features (M1)

One job — getting online — done properly.

| Area | Capability |
| --- | --- |
| **Link** | State machine (waiting / connecting / connected / paused / error), uptime, `ppp0` local & peer address, MTU |
| **Device** | `ioreg` match on `2ca3:4009`, appears on the Network page within 5 s of insertion, before any dial |
| **Routing** | Default-route interface, gateway, DNS 1/2, sampled live |
| **Throughput** | Live up/down rate (1 s samples, 150-point window), session bytes, interface totals |
| **Signal** | RSRP / RSRQ / RSSI from `status.json` (measured upstream), quality tier and timestamp; the group hides when disconnected instead of showing stale values |
| **Exit** | Public IP and location probed over `ppp0`, with a timestamp |
| **Proxy diagnostics** | System proxy, TUN takeover, proxy core, whether 4G carries default traffic |
| **Actions** | Pause / resume, redial, probe exit IP |
| **Menu bar** | Plain-text status (`4G` / `4G…` / `4G‖` / `4G!`); left click opens the browser, right click can copy the panel address |
| **History** | Event timeline (state changes + an audit trail of actions) |
| **Appearance** | Dark / light / follow-system, remembered in `localStorage` |

SMS, calls and GPS are out of scope — the sidebar keeps those entries, marks them `M4`, and greys them out rather than shipping dead buttons.

---

## Technical route

1. **Plug into the layer below, don't rebuild dialing.** Dialing, the AT channel, default route and DNS belong to the upstream `dji-cellular-dongle-mac`. This project reads its `status.json` and sends actions through its control socket. The OS already does link management well; a rewrite would only add a failure point.
2. **Sampling separate from rendering.** `hubd` samples once per second and aggregates one JSON snapshot; the panel only renders it. Either side can be replaced without touching the other.
3. **Judgment before display.** It does not just say "connected" — it also says where the default route points and whether 4G carries default traffic. That is the answer people actually want.
4. **One SSE stream with a polling fallback.** Changes reach the panel live and reconnect automatically; no CPU-burning polling loop, no WebSocket library.
5. **Presentation in a single file.** `web/index.html` is 1,509 lines with inline CSS and JS — no npm, no build step. `git clone` and run, on any Mac.

---

## Architecture

```text
DJI Cellular Dongle 2       USB 2ca3:4009 / NL668T-GL
        │
        │  AT / PPP
        ▼
dji-cellular-dongle-mac     root helper + pppd
        │
        │  status.json
        ▼
hubd                        Python 3 stdlib · 127.0.0.1:8787
        │
        │  HTTP / SSE
        ▼
web/index.html              single-file panel · inline CSS/JS · no deps

Menu-bar app (AppKit)       reads status.json only; click → default browser
```

- **hubd** samples state, interface counters, routes and DNS once per second, then aggregates one JSON snapshot
- The panel subscribes to `/api/stream` with `EventSource` and reconnects on drop, with a `fetch` polling fallback
- Buttons only send an action name; `hubd` forwards the real `pause / resume / reconnect` to the upstream daemon
- The menu-bar app carries no UI — it reads `status.json` for one status word and hands clicks to the default browser
- **Zero third-party dependencies**: `hubd` is Python standard library only; the panel has no npm and no build step

---

## Interface

A typography-driven design: three grey levels, 1 px dividers, a single accent colour. No glass, no glow, no stacked shadows. All styling is inline in one HTML file with zero external assets.

| Dark | Light |
| --- | --- |
| ![Dark](docs/screens/overview-dark.png) | ![Light](docs/screens/overview-light.png) |

| Network | Signal |
| --- | --- |
| ![Network](docs/screens/network-dark.png) | ![Signal](docs/screens/signal-dark.png) |

<p align="center">
  <img src="docs/screens/mobile-dark.png" width="320" alt="Mobile width" />
</p>

- **Five pages**: Overview / Network / Signal / Log / Settings, hash-routed as `#/overview`
- **Navigation**: everything lives in the page; the panel does not intercept browser shortcuts (reload stays `⌘R`, zoom stays `⌘+` / `⌘-`)
- **Accessibility**: `prefers-reduced-motion` degrades to pure fades, `prefers-contrast: more` strengthens borders and secondary text, global `:focus-visible` ring
- **Narrow screens**: at ≤ 980 px the sidebar becomes a drawer, closed by default, dismissed on navigation

---

## Install

**Requirements**: macOS 13+, Python 3.9+ (the system build is fine). The link itself needs [dji-cellular-dongle-mac](https://github.com/henryj-dev/dji-cellular-dongle-mac) installed first (it needs root, once).

### One command

```bash
curl -fsSL https://raw.githubusercontent.com/ColinJasonLee/dji4g-hub/main/install.sh | bash
```

Six steps, each safe to re-run:

1. Checks macOS / Python 3.9+ / curl, and refuses to run under `sudo`
2. Checks whether `dji-cellular-dongle-mac` is installed; only warns if missing
3. Fetches the code into `~/Projects/dji4g-hub` (`git clone` when git exists, source tarball otherwise; an existing directory is reused, never overwritten)
4. Writes the LaunchAgent `io.github.colinjasonlee.dji4g-hub`: starts at login, restarts after a crash
5. Builds the menu-bar app into `~/Applications/DJI 4G Hub.app` when `swiftc` is available
6. Opens the panel

Flags: `--no-app` skips the app, `--no-open` skips the browser.

**Uninstall** (keeps the code, removes autostart):

```bash
~/Projects/dji4g-hub/dji4g-hub uninstall
```

### Manual

```bash
git clone https://github.com/ColinJasonLee/dji4g-hub.git
cd dji4g-hub

./dji4g-hub start     # background, listens on 127.0.0.1:8787
./dji4g-hub open      # open the panel
./dji4g-hub status    # show state
./dji4g-hub logs      # tail the log
./dji4g-hub stop
```

No `sudo`, no password.

**Build the menu-bar app** (optional):

```bash
cd app && ./build.sh
open "$HOME/Applications/DJI 4G Hub.app"
```

---

## API

`hubd` exposes four API endpoints plus a static favicon, all bound to loopback.

| Method | Path | Description |
| --- | --- | --- |
| `GET` | `/` | Serves `web/index.html` |
| `GET` | `/api/status` | One-shot snapshot (JSON) |
| `GET` | `/api/stream` | SSE, `event: tick`, pushed on state change |
| `POST` | `/api/action` | `{"action":"pause"｜"resume"｜"reconnect"｜"probe"}` |

A reserved `usb_reset` action only returns a "needs administrator approval" notice today; the panel does not expose it.

---

## Data sources

| Data | Source |
| --- | --- |
| State / signal | `/var/run/dji-cellular-dongle-mac/status.json` |
| Address / peer / MTU | `ifconfig ppp0` |
| Default route | `netstat -rn -f inet` |
| System proxy | `scutil --proxy` |
| Byte counters | `netstat -ibn` |
| DNS | `scutil --dns` |
| Exit IP | `curl --interface ppp0 https://myip.ipip.net` (Cloudflare fallback for the IP, then geolocation) |
| Carrier | `AT+COPS?` (idle AT window) or exit-IP location |

---

## Security boundaries

Deliberately narrow:

- **No root, no password** (the upstream daemon owns dialing)
- **No USB configuration writes, no firmware flashing, no system network-service edits**
- **Loopback only** on `127.0.0.1`; the panel opens no external port, and apart from the exit-IP probe over `ppp0` it makes no outbound requests. The LAN cannot reach it
- **The only link-breaking actions** are the ones you click: pause and redial
- **No fake fixes in the UI**: real limits such as system proxies not applying over 4G, or DNS poisoning, are stated as they are

---

## Design decisions

- **No embedded window.** The panel belongs in a browser: tabs, bookmarks and devtools already exist, and a hand-drawn window would only be worse. The menu bar keeps one status word that can be read at a glance.
- **Ask "should this move?" before "how does it move?"** Status text and data rows never slide in; only first load and page changes get a 280 ms fade with a 6 px shift.
- **Motion uses only `transform` and `opacity`**, on the compositor; `prefers-reduced-motion` drops the shift and keeps colour and opacity.
- **State through typography, not colour blocks.** The primary status is 44 px, numbers are tabular, supporting text is one level down; colour is reserved for normal / attention / error.
- **Honest beats pretty.** The "waiting for modem" and "no throughput yet" states in the screenshots are real, not staged for a picture.

---

## Layout

```text
dji4g-hub
├── install.sh           one-line installer (curl | bash)
├── dji4g-hub            start/stop plus LaunchAgent install (start / stop / status / open / install / uninstall)
├── hubd                 Python 3 control plane (777 lines, stdlib only)
├── web/index.html       single-file panel (1,509 lines, inline CSS/JS)
├── app/                 menu-bar app (Swift / AppKit, 137 lines, status only)
│   ├── Sources/main.swift
│   ├── Info.plist
│   └── build.sh
├── docs/
│   ├── screens/         screenshots (dark/light, desktop/mobile)
│   └── COMPETITION.md   submission notes: what it is and how to demo it
├── CONTRIBUTORS.md      contributors and upstream credit
└── README.md / README.en.md
```

---

## Roadmap

| Stage | Scope | Status |
| --- | --- | --- |
| M1 | Panel + control script + menu-bar app | Done |
| M2 | Menu-bar status word; click hands off to the default browser, no embedded window | Done |
| M3 | One-line install and autostart (LaunchAgent, uninstallable) | Done |
| M4 | SMS / GPS (needs a brief offline window for AT capability probing) | Planned |

---

## Credits

This project stands on [dji-cellular-dongle-mac](https://github.com/henryj-dev/dji-cellular-dongle-mac) by [@henryj-dev](https://github.com/henryj-dev).

That layer does the hard part: opening the modem's AT/PPP interface from user space, dialing through the system `pppd`, handing the default route and carrier DNS to the whole Mac, reconnecting after drops, and publishing state to `/var/run/dji-cellular-dongle-mac/status.json`. Without it this panel would have nothing to show. Upstream is MIT-licensed; see [CONTRIBUTORS.md](CONTRIBUTORS.md).

---

## AI assistance

The code, documentation, interface and preview page were produced with the assistance of an AI agent (Doubao). Requirements, trade-offs, verification and the final commits are the author's responsibility.

The agent has no GitHub account, cannot accept a repository invitation, and cannot be listed in `Co-authored-by` (which requires a real name and email). It is credited in words only, here and in [CONTRIBUTORS.md](CONTRIBUTORS.md), with no account and no repository permissions.

---

## License

[MIT](LICENSE) © 2026 ColinJasonLee

Not affiliated with DJI. A personal study of a publicly available USB device.
