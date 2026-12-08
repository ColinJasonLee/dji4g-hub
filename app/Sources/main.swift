// DJI 4G Hub · 菜单栏 + 独立面板窗口
// 界面完全复用本地面板（http://127.0.0.1:8787），本程序只负责：
//   1. 菜单栏显示链路状态（纯文字 4G / 4G… / 4G‖ / 4G!）
//   2. 点一下打开或收起面板窗口（WKWebView）
//   3. 右键菜单：打开 / 刷新 / 浏览器打开 / 退出
import AppKit
import WebKit

@MainActor
final class ThemeBridge: NSObject, WKScriptMessageHandler {
    weak var window: NSWindow?
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let raw = message.body as? String else { return }
        var mode = "auto", resolved = "dark"
        if let data = raw.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            mode = obj["mode"] as? String ?? "auto"
            resolved = obj["resolved"] as? String ?? "dark"
        } else {
            resolved = raw // 兼容旧格式
        }
        // auto 时交还给系统（window.appearance = nil），系统切换深浅时 WKWebView 才会收到 prefers-color-scheme 变化
        if mode == "auto" {
            window?.appearance = nil
        } else {
            window?.appearance = NSAppearance(named: resolved == "dark" ? .darkAqua : .aqua)
        }
    }
}

@MainActor
final class UIBridge: NSObject, WKScriptMessageHandler {
    weak var delegate: AppDelegate?
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let raw = message.body as? String,
              let data = raw.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        if let visible = obj["sidebar"] as? Bool {
            delegate?.syncSidebarMenu(visible: visible)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let statusPath = "/var/run/dji-cellular-dongle-mac/status.json"
    private let panelURL = URL(string: "http://127.0.0.1:8787/")!

    private var statusItem: NSStatusItem!
    private var window: NSWindow?
    private var webView: WKWebView?
    private var timer: Timer?
    private var themeBridge: ThemeBridge?
    private var sidebarItem: NSMenuItem?
    private var sidebarVisible = true

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.title = "4G"
            button.font = NSFont.systemFont(ofSize: 11, weight: .semibold)
            button.target = self
            button.action = #selector(handleClick(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.toolTip = "DJI 4G Hub · 点击打开面板"
        }

        buildMainMenu()
        refreshTitle()

        let t = Timer(timeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshTitle() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showWindow()
        return true
    }

    // MARK: - 菜单（HIG：桌面 App 要有菜单栏，设置走 ⌘,，边栏开关走“显示”菜单）

    private func buildMainMenu() {
        let main = NSMenu()

        let appItem = NSMenuItem()
        main.addItem(appItem)
        let appMenu = NSMenu(title: "DJI 4G Hub")
        appMenu.addItem(withTitle: "关于 DJI 4G Hub", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        let settings = NSMenuItem(title: "设置…", action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        appMenu.addItem(settings)
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "隐藏 DJI 4G Hub", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(.separator())
        let quit = NSMenuItem(title: "退出 DJI 4G Hub", action: #selector(quitApp), keyEquivalent: "q")
        quit.target = self
        appMenu.addItem(quit)
        appItem.submenu = appMenu

        let viewItem = NSMenuItem()
        main.addItem(viewItem)
        let viewMenu = NSMenu(title: "显示")
        let sidebar = NSMenuItem(title: "隐藏边栏", action: #selector(toggleSidebarNative), keyEquivalent: "s")
        sidebar.keyEquivalentModifierMask = [.command, .option]
        sidebar.target = self
        sidebar.state = .on
        viewMenu.addItem(sidebar)
        sidebarItem = sidebar
        let reload = NSMenuItem(title: "重新载入面板", action: #selector(reloadPanel), keyEquivalent: "r")
        reload.target = self
        viewMenu.addItem(reload)
        viewMenu.addItem(.separator())
        let home = NSMenuItem(title: "回到概览", action: #selector(goOverview), keyEquivalent: "1")
        home.target = self
        viewMenu.addItem(home)
        let browser = NSMenuItem(title: "在浏览器中打开", action: #selector(openInBrowser), keyEquivalent: "")
        browser.target = self
        viewMenu.addItem(browser)
        viewItem.submenu = viewMenu

        let windowItem = NSMenuItem()
        main.addItem(windowItem)
        let windowMenu = NSMenu(title: "窗口")
        windowMenu.addItem(withTitle: "最小化", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowItem.submenu = windowMenu
        NSApp.windowsMenu = windowMenu

        NSApp.mainMenu = main
    }

    @objc private func openSettings() {
        showWindow()
        webView?.evaluateJavaScript("location.hash = '#/settings'")
    }

    @objc private func goOverview() {
        showWindow()
        webView?.evaluateJavaScript("location.hash = '#/overview'")
    }

    @objc private func toggleSidebarNative() {
        webView?.evaluateJavaScript("window.__toggleSidebar && window.__toggleSidebar()")
    }

    func syncSidebarMenu(visible: Bool) {
        sidebarVisible = visible
        sidebarItem?.title = visible ? "隐藏边栏" : "显示边栏"
        sidebarItem?.state = visible ? .on : .off
    }

    // MARK: - 状态

    private func refreshTitle() {
        guard let button = statusItem.button else { return }
        button.image = nil
        button.title = currentTitle()
        button.font = NSFont.systemFont(ofSize: 11, weight: .semibold)
    }

    private func currentTitle() -> String {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: statusPath)),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return "4G?"
        }
        if let paused = obj["paused"] as? Bool, paused { return "4G‖" }
        switch obj["state"] as? String {
        case "connected": return "4G"
        case "connecting", "waiting", "retry_wait", "stopping", "pausing": return "4G…"
        case "paused": return "4G‖"
        case "replug_required", "blocked", "error": return "4G!"
        default: return "4G?"
        }
    }

    // MARK: - 交互

    @objc private func handleClick(_ sender: Any?) {
        if NSApp.currentEvent?.type == .rightMouseUp {
            showMenu()
        } else {
            toggleWindow()
        }
    }

    private func showMenu() {
        guard let button = statusItem.button else { return }
        let menu = NSMenu()
        let open = NSMenuItem(title: "打开面板", action: #selector(toggleWindow), keyEquivalent: "")
        let reload = NSMenuItem(title: "刷新", action: #selector(reloadPanel), keyEquivalent: "r")
        let browser = NSMenuItem(title: "在浏览器中打开", action: #selector(openInBrowser), keyEquivalent: "")
        let quit = NSMenuItem(title: "退出", action: #selector(quitApp), keyEquivalent: "q")
        [open, reload, browser, quit].forEach { $0.target = self }
        menu.addItem(open)
        menu.addItem(reload)
        menu.addItem(browser)
        menu.addItem(NSMenuItem.separator())
        menu.addItem(quit)
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 4), in: button)
    }

    @objc private func toggleWindow() {
        // 只有“当前就在前台且是焦点窗口”时才收起；否则一律带到前面，
        // 避免窗口被别的 App 盖住时点一下反而消失。
        if let w = window, w.isVisible, NSApp.isActive, w.isKeyWindow {
            w.orderOut(nil)
            return
        }
        showWindow()
    }

    private func showWindow() {
        if window == nil { buildWindow() }
        guard let w = window else { return }
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
    }

    private func buildWindow() {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.preferences.isElementFullscreenEnabled = true

        let bridge = ThemeBridge()
        config.userContentController.add(bridge, name: "theme")
        themeBridge = bridge

        let ui = UIBridge()
        ui.delegate = self
        config.userContentController.add(ui, name: "ui")

        let web = WKWebView(frame: .zero, configuration: config)
        web.underPageBackgroundColor = .windowBackgroundColor
        web.allowsBackForwardNavigationGestures = false

        let w = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1180, height: 820),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        w.title = "DJI 4G Hub"
        w.minSize = NSSize(width: 920, height: 620)
        w.appearance = nil
        w.contentView = web
        w.isReleasedWhenClosed = false
        w.delegate = self
        w.center()
        w.setFrameAutosaveName("DJI4GHubWindow")
        w.tabbingMode = .disallowed   // 单窗口工具，不需要"显示标签页栏"

        bridge.window = w
        window = w
        webView = web
        loadPanel()
    }

    private func loadPanel() {
        let url = URL(string: "http://127.0.0.1:8787/index.html?t=\(Int(Date().timeIntervalSince1970))") ?? panelURL
        let req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 6)
        webView?.load(req)
    }

    @objc private func reloadPanel() {
        if window == nil { buildWindow() } else { webView?.reload() }
    }

    @objc private func openInBrowser() {
        NSWorkspace.shared.open(panelURL)
    }

    @objc private func quitApp() {
        NSApplication.shared.terminate(nil)
    }

    func windowWillClose(_ notification: Notification) {
        // 关闭只隐藏，保留 WebView 状态，下次秒开
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
