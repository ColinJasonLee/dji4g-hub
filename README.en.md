# DJI 4G Hub

[简体中文](README.md) · **English**

![platform](https://img.shields.io/badge/platform-macOS%2013%2B-000000?logo=apple&logoColor=white)
![python](https://img.shields.io/badge/Python-3.9%20stdlib-3776AB?logo=python&logoColor=white)
![dependencies](https://img.shields.io/badge/dependencies-0-2ea44f)
![license](https://img.shields.io/badge/license-MIT-blue)
![stage](https://img.shields.io/badge/stage-M1-orange)

> One screen for everything happening on a 4G link.

Plug in a **DJI Cellular Dongle 2** (`2ca3:4009` · Fibocom NL668T-GL) and macOS System Settings → Network stays exactly as it was. The modem runs a user-space `pppd` session and hands you `ppp0` — an interface that cannot be enumerated, so the OS never creates a visible network service for it, and `networksetup` cannot create one either.

The modem was recognized. The system simply has no UI for it.

**DJI 4G Hub is that UI**: device detection, dial state, local/peer addresses, default route, DNS, signal quality, live throughput, and public exit IP — all in a local panel bound to `127.0.0.1`, plus a menu-bar app that keeps it one click away.

![Overview · dark](docs/screens/overview-dark.png)

---

## What it solves

| Pain | Reality | What this project does |
| --- | --- | --- |
| The link is invisible | `ppp0` never shows up in System Settings | Translates `ifconfig` / `route` / `netstat` into readable state |
| No idea whether traffic uses 4G | Proxies and TUN steal the default route | The overview names the default-route interface and whether 4G actually carries it |
| No idea how good the signal is | The AT port is only free around dial time | Measures RSRP / RSRQ / RSSI after connect, with a plain-language scale |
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
| **Signal** | RSRP / RSRQ / RSSI measured at connect, quality tier, timestamp; the whole group hides when disconnected instead of showing stale values |
| **Exit** | Public IP and location probed over `ppp0`, with a timestamp |
| **Proxy diagnostics** | System proxy, TUN takeover, proxy core, whether 4G carries default traffic |
| **Actions** | Pause / resume, redial, probe exit IP |
| **History** | Event timeline (state changes + an audit trail of actions) |
| **Appearance** | Dark / light / follow-system, remembered in `localStorage` |

SMS, calls and GPS are out of scope — the sidebar keeps those entries, marks them `M4`, and greys them out rather than shipping dead buttons.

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
  <img src="docs/screens/mobile-dark.png" width="320" alt="Phone width" />
</p>

- **Five pages**: Overview / Network / Signal / Logs / Settings, hash-routed as `#/overview`
- **Keyboard**: `⌘,` settings · `⌘⌥S` hide sidebar · `⌘R` reload · `⌘1` back to overview
- **Accessibility**: `prefers-reduced-motion` drops to opacity-only transitions, `prefers-contrast: more` strengthens borders and secondary text, global `:focus-visible` ring
- **Narrow screens**: at ≤ 980 px the sidebar becomes a drawer, closed by default, dismissed on navigation

---

## Architecture

```text
┌──────────────────────┐
│ DJI Cellular Dongle 2│  USB 2ca3:4009 / NL668T-GL
└──────────┬───────────┘
           │ AT / PPP
┌──────────▼───────────────┐        ┌────────────────────────────┐
│ dji-cellular-dongle-mac  │        │ Menu-bar app (Swift/AppKit)│
│  root helper + pppd      │        │  NSStatusItem + WKWebView  │
│  → /var/run/…/status.json│        └────────────▲───────────────┘
└──────────┬───────────────┘                     │ same HTML
           │ status.json                          │
┌──────────▼───────────────┐   HTTP/SSE   ┌──────┴─────────────────┐
│ hubd (Python 3 stdlib)   │─────────────▶│ web/index.html panel   │
│ sample + aggregate + act │  127.0.0.1   │ inline CSS/JS, no deps │
└──────────────────────────┘   :8787      └────────────────────────┘
```

- **hubd** samples state, interface counters, routing and DNS once per second and folds them into one JSON snapshot
- The panel subscribes to `/api/stream` via `EventSource` and reconnects automatically, with `fetch` polling as a fallback
- Buttons only send an action name; `pause / resume / reconnect` are forwarded by `hubd` to the underlying daemon
- **No third-party dependencies**: `hubd` is pure Python stdlib; the panel has no npm, no build step

---

## Quick start

**Requirements**: macOS 13+, Python 3.9+ (the system one is fine), and `dji-cellular-dongle-mac` installed.

```bash
git clone https://github.com/ColinJasonLee/dji4g-hub.git
cd dji4g-hub

./dji4g-hub start     # daemonize on 127.0.0.1:8787
./dji4g-hub open      # open the panel
./dji4g-hub status
./dji4g-hub logs
./dji4g-hub stop
```

No `sudo`, no password.

**Build the menu-bar app** (optional):

```bash
cd app && ./build.sh
open "DJI 4G Hub.app"
```

---

## API

`hubd` exposes four endpoints, all bound to loopback.

| Method | Path | Description |
| --- | --- | --- |
| `GET` | `/` | Serves `web/index.html` |
| `GET` | `/api/status` | One-shot snapshot (JSON) |
| `GET` | `/api/stream` | SSE, `event: tick`, pushed when state changes |
| `POST` | `/api/action` | `{"action":"pause"｜"resume"｜"reconnect"｜"probe"}` |

---

## Data sources

| Data | Source |
| --- | --- |
| State / signal | `/var/run/dji-cellular-dongle-mac/status.json` |
| Address / peer / MTU | `ifconfig ppp0` |
| Default route | `route -n get default` |
| Byte counters | `netstat -ibn` |
| DNS | `scutil --dns` |
| Exit IP | `curl --interface ppp0 https://myip.ipip.net` |
| Carrier | `AT+COPS?` (idle window) or the exit IP's location |

---

## Safety boundaries

Deliberately narrow:

- **No root, no password**
- **No USB configuration writes, no firmware flashing, no system network changes**
- **Loopback only** — `127.0.0.1`; data never leaves the machine and is unreachable from the LAN
- **The only actions that can interrupt the link** are the ones you click: pause and redial
- **No pretending in the UI**: real limitations (system proxy doesn't apply to 4G, DNS poisoning) are stated plainly instead of drawing a fake "fixed" badge

---

## Design decisions

- **Decide whether to animate before deciding how**. Status text and data rows never slide; only first paint and page switches get a 280 ms opacity + 6 px rise.
- **Motion uses `transform` and `opacity` only**, so it runs on the compositor; `prefers-reduced-motion` removes the movement and keeps the fade.
- **State lives in typography, not colour blocks**. 44 px primary state, tabular figures for data, one step down for supporting text; colour is reserved for normal / attention / error.
- **Honest beats pretty**. The "waiting for module" and "no samples yet" states in these screenshots are real, not staged data.

---

## Layout

```text
dji4g-hub
├── dji4g-hub            control script (start / stop / status / open / logs)
├── hubd                 Python 3 control plane (777 lines, stdlib only)
├── web/index.html       single-file panel (1514 lines, inline CSS/JS)
├── app/                 menu-bar app (Swift + WKWebView, 290 lines)
│   ├── Sources/main.swift
│   ├── Info.plist
│   └── build.sh
├── docs/
│   ├── screens/         UI screenshots (dark/light, desktop/phone)
│   └── COMPETITION.md   submission notes and demo script
└── README.md / README.en.md
```

---

## Roadmap

| Stage | Scope | Status |
| --- | --- | --- |
| M1 | Panel + control script + menu-bar app | Done |
| M2 | Lives in the menu bar, no browser needed | Done |
| M3 | Launch at login (LaunchAgent); module reset needs one system approval | In progress |
| M4 | SMS / GPS (requires a brief offline window for AT capability probing) | Planned |

---

## License

[MIT](LICENSE) © 2026 ColinJasonLee

Not affiliated with DJI. A personal research and visualization project around a publicly available USB device.
