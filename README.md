# DJI 4G Hub

**简体中文** · [English](README.en.md)

![platform](https://img.shields.io/badge/platform-macOS%2013%2B-000000?logo=apple&logoColor=white)
![python](https://img.shields.io/badge/Python-3.9%20stdlib-3776AB?logo=python&logoColor=white)
![dependencies](https://img.shields.io/badge/dependencies-0-2ea44f)
![license](https://img.shields.io/badge/license-MIT-blue)
![stage](https://img.shields.io/badge/stage-M1-orange)

> 把一条 4G 链路的全部状态，收进一块界面。

插上 **DJI Cellular Dongle 2**（`2ca3:4009` · Fibocom NL668T-GL）之后，macOS 的「系统设置 → 网络」里不会多出任何东西。模块走的是用户态 `pppd` 建立的点对点会话，拿到的是 `ppp0` —— 一个不可枚举的接口，系统不为它生成可见的网络服务条目，`networksetup` 也建不出来。

这不是模块没被识别。只是系统没有给它准备界面。

**DJI 4G Hub 补上这块界面**：模块识别、拨号状态、本端/对端地址、默认路由、DNS、信号质量、实时速率、出口 IP，全部集中在一个只监听 `127.0.0.1` 的本地面板里，外加一个常驻菜单栏的 App。

![概览页 · 深色](docs/screens/overview-dark.png)

---

## 它解决什么问题

| 痛点 | 现实 | 这个项目做的事 |
| --- | --- | --- |
| 看不见链路 | `ppp0` 不出现在系统网络设置里 | 把 `ifconfig` / `route` / `netstat` 的结果翻译成能读的状态 |
| 不知道流量走没走 4G | 系统代理、TUN 会抢默认路由 | 概览页直接标出「默认路由接口」与「4G 是否承载默认流量」 |
| 不知道信号好坏 | 模块只在拨号窗口能读 AT 口 | 连接后测量 RSRP / RSRQ / RSSI，并给出分级解释 |
| 不知道到底跑了多少 | 没有计数器 | 2.5 分钟速率曲线 + 本次会话 + 接口累计，三个口径分开算 |
| 断线后不知道发生过什么 | 没有日志 | 事件时间线记录状态变化与每一次操作 |

---

## 功能（M1）

只做「上网」这一件事，把它做透。

| 模块 | 能力 |
| --- | --- |
| **链路** | 状态机（等待模块 / 连接中 / 已连接 / 已暂停 / 链路异常）、连接时长、`ppp0` 本端与对端地址、MTU |
| **模块识别** | `ioreg` 读 `2ca3:4009`，插上 5 秒内出现在「网络」页，不等拨号 |
| **路由** | 默认路由接口、网关、DNS 1/2，实时反映系统状态 |
| **流量** | 实时上下行速率（1 s 采样、150 点窗口）、本次会话收发字节、接口累计字节 |
| **信号** | 连接时测得的 RSRP / RSRQ / RSSI、信号等级、测量时间；未连接时整组隐藏，不显示旧值 |
| **出口** | 走 `ppp0` 检测公网 IP 与归属地，带时间戳 |
| **代理诊断** | 系统代理、TUN 接管、代理核心、4G 是否承载默认流量 |
| **操作** | 暂停 / 恢复、重新拨号、检测出口 IP |
| **记录** | 事件时间线（状态变化 + 操作审计） |
| **外观** | 深色 / 浅色 / 跟随系统三档，`localStorage` 记忆 |

不做短信、通话、GPS —— 侧栏保留入口并标 `M4` 置灰，不用假按钮骗点击。

---

## 界面

一套排版驱动的设计：三层灰阶、1 px 细线分区、单一强调色，不用玻璃、不用光晕、不堆投影。全部样式内联在一个 HTML 文件里，零外部资源。

| 深色 | 浅色 |
| --- | --- |
| ![深色](docs/screens/overview-dark.png) | ![浅色](docs/screens/overview-light.png) |

| 网络 | 信号 |
| --- | --- |
| ![网络](docs/screens/network-dark.png) | ![信号](docs/screens/signal-dark.png) |

<p align="center">
  <img src="docs/screens/mobile-dark.png" width="320" alt="手机宽度" />
</p>

- **5 个页面**：概览 / 网络 / 信号 / 日志 / 设置，`#/overview` 形式的哈希路由
- **键盘**：`⌘,` 设置 · `⌘⌥S` 隐藏边栏 · `⌘R` 重新载入 · `⌘1` 回到概览
- **无障碍**：`prefers-reduced-motion` 降级为纯透明度过渡、`prefers-contrast: more` 加强描边与次级文字、全局 `:focus-visible` 焦点环
- **窄屏**：≤ 980 px 时侧栏变成抽屉，默认收起，点导航自动关闭

---

## 架构

```text
┌──────────────────────┐
│ DJI Cellular Dongle 2│  USB 2ca3:4009 / NL668T-GL
└──────────┬───────────┘
           │ AT / PPP
┌──────────▼───────────────┐        ┌────────────────────────────┐
│ dji-cellular-dongle-mac  │        │ 菜单栏 App (Swift/AppKit)  │
│  root helper + pppd      │        │  NSStatusItem + WKWebView  │
│  → /var/run/…/status.json│        └────────────▲───────────────┘
└──────────┬───────────────┘                     │ 同一份 HTML
           │ status.json                          │
┌──────────▼───────────────┐   HTTP/SSE   ┌──────┴─────────────────┐
│ hubd（Python 3 标准库）   │─────────────▶│ web/index.html 单页面板 │
│ 采样 + 聚合 + 动作转发    │  127.0.0.1   │ 内联 CSS/JS，零依赖     │
└──────────────────────────┘   :8787      └────────────────────────┘
```

- **hubd** 每秒钟采样一次状态、接口计数、路由与 DNS，聚合成一个 JSON 快照
- 面板通过 `EventSource` 订阅 `/api/stream`，断线自动重连；同时保留 `fetch` 轮询兜底
- 面板里的按钮只发动作名，真正的 `pause / resume / reconnect` 由 `hubd` 转发给底层守护进程
- **没有第三方依赖**：`hubd` 只用 Python 标准库，面板没有 npm、没有构建步骤

---

## 快速开始

**要求**：macOS 13+、Python 3.9+（系统自带即可）、已安装 `dji-cellular-dongle-mac` 守护进程。

```bash
git clone https://github.com/ColinJasonLee/dji4g-hub.git
cd dji4g-hub

./dji4g-hub start     # 后台启动，监听 127.0.0.1:8787
./dji4g-hub open      # 打开面板
./dji4g-hub status    # 看状态
./dji4g-hub logs      # 看日志
./dji4g-hub stop
```

不需要 `sudo`，不需要密码。

**构建菜单栏 App**（可选）：

```bash
cd app && ./build.sh
open "DJI 4G Hub.app"
```

---

## 接口

`hubd` 只暴露四个端点，全部绑定在回环地址。

| 方法 | 路径 | 说明 |
| --- | --- | --- |
| `GET` | `/` | 返回 `web/index.html` |
| `GET` | `/api/status` | 一次性快照（JSON） |
| `GET` | `/api/stream` | SSE，`event: tick`，状态变化时推送 |
| `POST` | `/api/action` | `{"action":"pause"｜"resume"｜"reconnect"｜"probe"}` |

---

## 数据来源

| 数据 | 来源 |
| --- | --- |
| 状态 / 信号 | `/var/run/dji-cellular-dongle-mac/status.json` |
| 地址 / 对端 / MTU | `ifconfig ppp0` |
| 默认路由 | `route -n get default` |
| 字节计数 | `netstat -ibn` |
| DNS | `scutil --dns` |
| 出口 IP | `curl --interface ppp0 https://myip.ipip.net` |
| 运营商 | `AT+COPS?`（模块空闲窗口）或出口 IP 归属地 |

---

## 安全边界

这个项目刻意做得很窄：

- **不申请 root，不需要密码**
- **不写 USB 配置、不刷固件、不改系统网络服务**
- **只监听 `127.0.0.1`**，数据不出本机，局域网也访问不到
- **唯一会中断链路的操作**，是你亲手点的「暂停」和「重新拨号」
- **不在 UI 里假装解决问题**：4G 下系统代理不生效、DNS 污染这些真实存在的限制，面板如实说明，不画一个假的「已修复」

---

## 设计取舍

- **先回答「该不该动」，再决定怎么动**。状态文字、数据行不做位移入场；只有页面首次加载与切换有 280 ms 的透明度 + 6 px 位移。
- **动效只用 `transform` 与 `opacity`**，跑在合成层；`prefers-reduced-motion` 时直接省掉位移，只留颜色与透明度。
- **状态靠排版，不靠色块**。主状态 44 px、数据用等宽数字、说明文字降一级；颜色只留给「正常 / 注意 / 异常」三种语义。
- **诚实优先于好看**。截图里的「等待模块」「暂无速率数据」都是真实空态，没有为了出图去造数据。

---

## 目录结构

```text
dji4g-hub
├── dji4g-hub            启停脚本（start / stop / status / open / logs）
├── hubd                 Python 3 控制面（777 行，标准库，无依赖）
├── web/index.html       单页面板（1514 行，内联 CSS/JS）
├── app/                 菜单栏 App（Swift + WKWebView，290 行）
│   ├── Sources/main.swift
│   ├── Info.plist
│   └── build.sh
├── docs/
│   ├── screens/         界面截图（深/浅、桌面/手机）
│   └── COMPETITION.md   参赛材料：作品说明与演示脚本
└── README.md / README.en.md
```

---

## 路线图

| 阶段 | 内容 | 状态 |
| --- | --- | --- |
| M1 | 面板 + 启停脚本 + 菜单栏 App | 已完成 |
| M2 | 装进菜单栏，不开浏览器也能用 | 已完成 |
| M3 | 开机自启（LaunchAgent）；模块重置需一次系统授权 | 进行中 |
| M4 | 短信 / 定位（需短暂断网做 AT 能力探测） | 计划中 |

---

## 许可

[MIT](LICENSE) © 2026 ColinJasonLee

本项目与 DJI 无关联，仅为个人对公开 USB 设备的研究与可视化实践。
