# DJI 4G Hub

**简体中文** · [English](README.en.md)

![platform](https://img.shields.io/badge/platform-macOS%2013%2B-000000?logo=apple&logoColor=white)
![python](https://img.shields.io/badge/Python-3.9%20stdlib-3776AB?logo=python&logoColor=white)
![dependencies](https://img.shields.io/badge/dependencies-0-2ea44f)
![contributors](https://img.shields.io/badge/contributors-2-6f42c1)
![license](https://img.shields.io/badge/license-MIT-blue)

> 把一条 4G 链路的全部状态，收进一块界面。

插上 **DJI Cellular Dongle 2**（`2ca3:4009` · Fibocom NL668T-GL）之后，macOS 的「系统设置 → 网络」里不会多出任何东西。模块走的是用户态 `pppd` 建立的点对点会话，拿到的是 `ppp0` —— 一个不可枚举的接口，系统不为它生成可见的网络服务条目，`networksetup` 也建不出来。

这不是模块没被识别。只是系统没有给它准备界面。

**DJI 4G Hub 补上这块界面**：模块识别、拨号状态、本端/对端地址、默认路由、DNS、信号质量、实时速率、出口 IP，全部集中在一个只监听 `127.0.0.1` 的本地面板里。菜单栏只留一个状态字（`4G` / `4G…` / `4G‖` / `4G!`），点一下就用你的默认浏览器打开面板——不内嵌窗口。

![概览页 · 深色](docs/screens/overview-dark.png)

一行安装：

```bash
curl -fsSL https://raw.githubusercontent.com/ColinJasonLee/dji4g-hub/main/install.sh | bash
```

---

## 它解决什么问题

| 痛点 | 现实 | 这个项目做的事 |
| --- | --- | --- |
| 看不见链路 | `ppp0` 不出现在系统网络设置里 | 把 `ifconfig` / `route` / `netstat` 的结果翻译成能读的状态 |
| 不知道流量走没走 4G | 系统代理、TUN 会抢默认路由 | 概览页直接标出「默认路由接口」与「4G 是否承载默认流量」 |
| 不知道信号好坏 | 系统只告诉你「有没有网」，不给 dBm | 展示上游测得的 RSRP / RSRQ / RSSI，翻译成「很好 / 一般 / 弱」 |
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
| **信号** | 展示上游写入 `status.json` 的 RSRP / RSRQ / RSSI、信号等级与测量时间；未连接时整组隐藏，不显示旧值 |
| **出口** | 走 `ppp0` 检测公网 IP 与归属地，带时间戳 |
| **代理诊断** | 系统代理、TUN 接管、代理核心、4G 是否承载默认流量 |
| **操作** | 暂停 / 恢复、重新拨号、检测出口 IP |
| **菜单栏** | 纯文字状态（`4G` / `4G…` / `4G‖` / `4G!`），左键打开浏览器，右键菜单可复制面板地址 |
| **记录** | 事件时间线（状态变化 + 操作审计） |
| **外观** | 深色 / 浅色 / 跟随系统三档，`localStorage` 记忆 |

不做短信、通话、GPS —— 侧栏保留入口并标 `M4` 置灰，不用假按钮骗点击。

---

## 技术路线

1. **接住底层，不重写拨号**。拨号、AT 通道、默认路由与 DNS 交给上游的 `dji-cellular-dongle-mac`；本项目只读它的 `status.json`，再调用它的控制口发动作。链路这件事，系统已经做对了，重做只会多一处失败点。
2. **采样与呈现分离**。`hubd` 每秒采一次，聚合成一个 JSON 快照；面板只负责渲染。采样逻辑与界面可以各自替换，互不牵制。
3. **判断先于展示**。不只说「已连接」，同时说「默认路由落在哪」「4G 有没有承载默认流量」——后者才是用户真正要的答案。
4. **一条 SSE 推送 + 轮询兜底**。状态变化实时到面板，断线自动重连；不用轮询把 CPU 烧起来，也不依赖 WebSocket 库。
5. **呈现收在一只文件里**。1 509 行的 `web/index.html`，内联 CSS 与 JS，没有 npm、没有构建步骤；换台机器 `git clone` 就能跑。

---

## 架构

```text
DJI Cellular Dongle 2       USB 2ca3:4009 / NL668T-GL
        │
        │  AT / PPP
        ▼
dji-cellular-dongle-mac     root helper + pppd
        │
        │  status.json
        ▼
hubd                        Python 3 标准库 · 127.0.0.1:8787
        │
        │  HTTP / SSE
        ▼
web/index.html              单页面板 · 内联 CSS/JS · 零依赖

菜单栏 App (AppKit)          只读 status.json；点击 → 默认浏览器
```

- **hubd** 每秒钟采样一次状态、接口计数、路由与 DNS，聚合成一个 JSON 快照
- 面板通过 `EventSource` 订阅 `/api/stream`，断线自动重连；同时保留 `fetch` 轮询兜底
- 面板里的按钮只发动作名，真正的 `pause / resume / reconnect` 由 `hubd` 转发给底层守护进程
- 菜单栏 App 不承载界面，只读 `status.json` 改一个状态字；点击时交给系统默认浏览器
- **没有第三方依赖**：`hubd` 只用 Python 标准库，面板没有 npm、没有构建步骤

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
- **导航**：全部用页面内的导航与按钮；面板不拦截浏览器快捷键（刷新仍是 `⌘R`，缩放仍是 `⌘+` / `⌘-`）
- **无障碍**：`prefers-reduced-motion` 降级为纯透明度过渡、`prefers-contrast: more` 加强描边与次级文字、全局 `:focus-visible` 焦点环
- **窄屏**：≤ 980 px 时侧栏变成抽屉，默认收起，点导航自动关闭

---

## 安装

**要求**：macOS 13+、Python 3.9+（系统自带即可）。底层链路需要先装好 [dji-cellular-dongle-mac](https://github.com/henryj-dev/dji-cellular-dongle-mac)（需要 root，装一次即可）。

### 一行命令

```bash
curl -fsSL https://raw.githubusercontent.com/ColinJasonLee/dji4g-hub/main/install.sh | bash
```

它做六件事，每一步都可以单独重来：

1. 检查 macOS / Python 3.9+ / curl，拒绝用 `sudo` 运行
2. 检查 `dji-cellular-dongle-mac` 是否已装；没装只提示，不中断
3. 把代码取到 `~/Projects/dji4g-hub`（有 `git` 用 `git clone`，没有就下源码包；目录已存在则直接复用，不覆盖）
4. 写入 LaunchAgent `io.github.colinjasonlee.dji4g-hub`：登录即启动、异常退出自动拉起
5. 有 `swiftc` 就顺手编译菜单栏 App 到 `~/Applications/DJI 4G Hub.app`
6. 打开面板

参数：`--no-app` 跳过 App，`--no-open` 不自动开浏览器。

**卸载**（保留代码，只去掉开机自启）：

```bash
~/Projects/dji4g-hub/dji4g-hub uninstall
```

### 手动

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
open "$HOME/Applications/DJI 4G Hub.app"
```

---

## 接口

`hubd` 只暴露四个接口（外加一个静态 favicon），全部绑定在回环地址。

| 方法 | 路径 | 说明 |
| --- | --- | --- |
| `GET` | `/` | 返回 `web/index.html` |
| `GET` | `/api/status` | 一次性快照（JSON） |
| `GET` | `/api/stream` | SSE，`event: tick`，状态变化时推送 |
| `POST` | `/api/action` | `{"action":"pause"｜"resume"｜"reconnect"｜"probe"}` |

另有预留的 `usb_reset`，当前只返回「需要管理员授权」的提示，面板不暴露这个入口。

---

## 数据来源

| 数据 | 来源 |
| --- | --- |
| 状态 / 信号 | `/var/run/dji-cellular-dongle-mac/status.json` |
| 地址 / 对端 / MTU | `ifconfig ppp0` |
| 默认路由 | `netstat -rn -f inet` |
| 系统代理 | `scutil --proxy` |
| 字节计数 | `netstat -ibn` |
| DNS | `scutil --dns` |
| 出口 IP | `curl --interface ppp0 https://myip.ipip.net`（失败时用 Cloudflare 取 IP，再补归属地） |
| 运营商 | `AT+COPS?`（模块空闲窗口）或出口 IP 归属地 |

---

## 安全边界

这个项目刻意做得很窄：

- **不申请 root，不需要密码**（底层拨号由上游守护进程负责）
- **不写 USB 配置、不刷固件、不改系统网络服务**
- **只监听 `127.0.0.1`**：面板不对外开端口；除经 `ppp0` 查出口 IP 外不发外部请求，局域网访问不到
- **唯一会中断链路的操作**，是你亲手点的「暂停」和「重新拨号」
- **不在 UI 里假装解决问题**：4G 下系统代理不生效、DNS 污染这些真实存在的限制，面板如实说明，不画一个假的「已修复」

---

## 设计取舍

- **不内嵌窗口**。面板交给浏览器：标签页、书签、开发者工具都是现成的，自己画一个窗口只会更差。菜单栏只保留一个能一眼看懂的状态字。
- **先回答「该不该动」，再决定怎么动**。状态文字、数据行不做位移入场；只有页面首次加载与切换有 280 ms 的透明度 + 6 px 位移。
- **动效只用 `transform` 与 `opacity`**，跑在合成层；`prefers-reduced-motion` 时直接省掉位移，只留颜色与透明度。
- **状态靠排版，不靠色块**。主状态 44 px、数据用等宽数字、说明文字降一级；颜色只留给「正常 / 注意 / 异常」三种语义。
- **诚实优先于好看**。截图里的「等待模块」「暂无速率数据」都是真实空态，没有为了出图去造数据。

---

## 目录结构

```text
dji4g-hub
├── install.sh           一键安装（curl | bash）
├── dji4g-hub            启停与 LaunchAgent 安装（start / stop / status / open / install / uninstall）
├── hubd                 Python 3 控制面（777 行，标准库，无依赖）
├── web/index.html       单页面板（1 509 行，内联 CSS/JS）
├── app/                 菜单栏 App（Swift / AppKit，137 行，只显示状态）
│   ├── Sources/main.swift
│   ├── Info.plist
│   └── build.sh
├── docs/
│   ├── screens/         界面截图（深/浅、桌面/手机）
│   └── COMPETITION.md   参赛材料：作品说明与演示脚本
├── CONTRIBUTORS.md      贡献者与上游致谢
└── README.md / README.en.md
```

---

## 路线图

| 阶段 | 内容 | 状态 |
| --- | --- | --- |
| M1 | 面板 + 启停脚本 + 菜单栏 App | 已完成 |
| M2 | 菜单栏状态字；点击交给默认浏览器，去掉内嵌窗口 | 已完成 |
| M3 | 一键安装与开机自启（LaunchAgent，可卸载） | 已完成 |
| M4 | 短信 / 定位（需短暂断网做 AT 能力探测） | 计划中 |

---

## 致谢

这个项目站在 [@henryj-dev](https://github.com/henryj-dev) 的 [dji-cellular-dongle-mac](https://github.com/henryj-dev/dji-cellular-dongle-mac) 上。

那一层做的是最难的活：从用户态打开模块的 AT/PPP 接口、调用系统 `pppd` 拨号、把默认路由与运营商 DNS 交给整机、断线自动重连，并把状态写进 `/var/run/dji-cellular-dongle-mac/status.json`。没有它，这个面板没有东西可显示。上游以 MIT 发布，贡献者名单见 [CONTRIBUTORS.md](CONTRIBUTORS.md)。

---

## AI 辅助声明

本项目的代码、文档、界面与预览页在 AI 助手「豆包」的辅助下完成；需求、取舍、验证与最终提交由作者负责。

AI 没有 GitHub 账号，不能接受仓库邀请，也不能写进 `Co-authored-by`（那需要真实的姓名与邮箱）。因此它只以文字记名，出现在这里与 [CONTRIBUTORS.md](CONTRIBUTORS.md)，不冒充账号、不持有仓库权限。

---

## 许可

[MIT](LICENSE) © 2026 ColinJasonLee

本项目与 DJI 无关联，仅为个人对公开 USB 设备的研究与可视化实践。
