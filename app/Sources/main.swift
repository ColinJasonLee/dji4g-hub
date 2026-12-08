// DJI 4G Hub · 菜单栏状态灯
// 只做两件事：
//   1. 在菜单栏显示链路状态（4G / 4G… / 4G‖ / 4G!）
//   2. 点一下用默认浏览器打开本地面板（http://127.0.0.1:8787）
// 面板不再内嵌窗口：浏览器有标签页、书签、开发者工具，比一个自制窗口更好用。
import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let statusPath = "/var/run/dji-cellular-dongle-mac/status.json"
    private let panelURL = URL(string: "http://127.0.0.1:8787/")!

    private var statusItem: NSStatusItem!
    private var timer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.title = "4G"
            button.font = NSFont.systemFont(ofSize: 11, weight: .semibold)
            button.target = self
            button.action = #selector(handleClick(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.toolTip = "DJI 4G Hub · 点击在浏览器中打开面板"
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
        openPanel()
        return true
    }

    // MARK: - 菜单

    private func buildMainMenu() {
        let main = NSMenu()

        let appItem = NSMenuItem()
        main.addItem(appItem)
        let appMenu = NSMenu(title: "DJI 4G Hub")
        appMenu.addItem(withTitle: "关于 DJI 4G Hub", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        let open = NSMenuItem(title: "打开面板", action: #selector(openPanel), keyEquivalent: "o")
        open.target = self
        appMenu.addItem(open)
        let copy = NSMenuItem(title: "复制面板地址", action: #selector(copyPanelAddress), keyEquivalent: "")
        copy.target = self
        appMenu.addItem(copy)
        appMenu.addItem(.separator())
        let quit = NSMenuItem(title: "退出 DJI 4G Hub", action: #selector(quitApp), keyEquivalent: "q")
        quit.target = self
        appMenu.addItem(quit)
        appItem.submenu = appMenu

        NSApp.mainMenu = main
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
            openPanel()
        }
    }

    private func showMenu() {
        guard let button = statusItem.button else { return }
        let menu = NSMenu()
        let open = NSMenuItem(title: "打开面板", action: #selector(openPanel), keyEquivalent: "")
        let copy = NSMenuItem(title: "复制面板地址", action: #selector(copyPanelAddress), keyEquivalent: "")
        let about = NSMenuItem(title: "关于", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        let quit = NSMenuItem(title: "退出", action: #selector(quitApp), keyEquivalent: "q")
        [open, copy].forEach { $0.target = self }
        quit.target = self
        menu.addItem(open)
        menu.addItem(copy)
        menu.addItem(NSMenuItem.separator())
        menu.addItem(about)
        menu.addItem(quit)
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 4), in: button)
    }

    @objc private func openPanel() {
        NSWorkspace.shared.open(panelURL)
    }

    @objc private func copyPanelAddress() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(panelURL.absoluteString, forType: .string)
    }

    @objc private func quitApp() {
        NSApplication.shared.terminate(nil)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
