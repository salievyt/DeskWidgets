import AppKit
import WebKit

/// Simple per-widget key/value storage backed by UserDefaults.
enum WidgetStorage {
    private static func key(_ scope: String) -> String { "storage.\(scope)" }

    static func get(_ scope: String, _ k: String) -> String? {
        (UserDefaults.standard.dictionary(forKey: key(scope)) as? [String: String])?[k]
    }

    static func set(_ scope: String, _ k: String, _ v: String?) {
        var d = (UserDefaults.standard.dictionary(forKey: key(scope)) as? [String: String]) ?? [:]
        d[k] = v
        UserDefaults.standard.set(d, forKey: key(scope))
    }

    static func clear(_ scope: String) {
        UserDefaults.standard.removeObject(forKey: key(scope))
    }
}

/// Handles `window.webkit.messageHandlers.desk.postMessage(...)` calls with replies (Promises in JS).
final class BridgeHandler: NSObject, WKScriptMessageHandlerWithReply {
    let scope: String
    init(scope: String) { self.scope = scope }

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage,
                               replyHandler: @escaping @MainActor @Sendable (Any?, String?) -> Void) {
        guard let body = message.body as? [String: Any], let cmd = body["cmd"] as? String else {
            replyHandler(nil, "Неверное сообщение"); return
        }
        switch cmd {
        case "system":
            replyHandler(SystemMonitor.shared.snapshot(), nil)
        case "storage.get":
            let v = WidgetStorage.get(scope, body["key"] as? String ?? "")
            replyHandler(v ?? NSNull(), nil)
        case "storage.set":
            WidgetStorage.set(scope, body["key"] as? String ?? "", body["value"] as? String)
            replyHandler(true, nil)
        case "open":
            if let s = body["url"] as? String, let url = URL(string: s) { NSWorkspace.shared.open(url) }
            replyHandler(true, nil)
        default:
            replyHandler(nil, "Неизвестная команда: \(cmd)")
        }
    }
}

final class WidgetNavDelegate: NSObject, WKNavigationDelegate, WKUIDelegate {
    static let shared = WidgetNavDelegate()

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
        if navigationAction.navigationType == .linkActivated, let url = navigationAction.request.url {
            NSWorkspace.shared.open(url)
            decisionHandler(.cancel)
        } else {
            decisionHandler(.allow)
        }
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url { NSWorkspace.shared.open(url) }
        return nil
    }
}

final class WidgetWebView: WKWebView {
    weak var controller: DesktopWidgetController?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) {
        guard let controller else { return }
        let inspect = menu.items.filter { $0.identifier?.rawValue.contains("Inspect") == true }
        menu.removeAllItems()
        controller.populate(menu)
        if !inspect.isEmpty {
            menu.addItem(.separator())
            inspect.forEach { menu.addItem($0) }
        }
    }
}

enum WidgetWeb {
    static func json(_ settings: [String: JSONValue]) -> String {
        let dict = settings.mapValues { $0.any }
        guard let data = try? JSONSerialization.data(withJSONObject: dict),
              let s = String(data: data, encoding: .utf8) else { return "{}" }
        return s
    }

    static func bridgeScript(scope: String, settings: [String: JSONValue]) -> String {
        #"""
        (() => {
          const listeners = new Set();
          let settings = \#(json(settings));
          window.__deskSettings = (v) => { settings = v || {}; listeners.forEach((cb) => { try { cb(settings); } catch (e) { console.error(e); } }); };
          const post = (cmd, args = {}) => window.webkit.messageHandlers.desk.postMessage(Object.assign({ cmd }, args));
          window.desk = {
            instanceId: "\#(scope)",
            get settings() { return settings; },
            onSettings(cb) { if (typeof cb === 'function') listeners.add(cb); },
            system: () => post('system'),
            storage: {
              async get(key, fallback = null) {
                const v = await post('storage.get', { key: String(key) });
                if (v === null || v === undefined) return fallback;
                try { return JSON.parse(v); } catch { return fallback; }
              },
              set: (key, value) => post('storage.set', { key: String(key), value: JSON.stringify(value) }),
              remove: (key) => post('storage.set', { key: String(key) }),
            },
            open: (url) => post('open', { url: String(url) }),
          };
          const style = document.createElement('style');
          style.textContent = ':where(html){background:transparent} :where(body){margin:0}';
          document.documentElement.appendChild(style);
        })();
        """#
    }

    @MainActor
    static func make(scope: String, settings: [String: JSONValue] = [:]) -> WidgetWebView {
        let config = WKWebViewConfiguration()
        let ucc = WKUserContentController()
        ucc.addScriptMessageHandler(BridgeHandler(scope: scope), contentWorld: .page, name: "desk")
        ucc.addUserScript(WKUserScript(source: bridgeScript(scope: scope, settings: settings),
                                       injectionTime: .atDocumentStart, forMainFrameOnly: true))
        config.userContentController = ucc
        config.preferences.setValue(true, forKey: "developerExtrasEnabled")
        config.mediaTypesRequiringUserActionForPlayback = []
        let wv = WidgetWebView(frame: .zero, configuration: config)
        wv.setValue(false, forKey: "drawsBackground")
        wv.underPageBackgroundColor = .clear
        wv.isInspectable = true
        wv.navigationDelegate = WidgetNavDelegate.shared
        wv.uiDelegate = WidgetNavDelegate.shared
        return wv
    }

    @MainActor
    static func load(_ wv: WKWebView, html: String, folder: URL?) {
        wv.loadHTMLString(html, baseURL: folder ?? URL(string: "about:blank"))
    }

    @MainActor
    static func push(_ wv: WKWebView, settings: [String: JSONValue]) {
        wv.evaluateJavaScript("window.__deskSettings && window.__deskSettings(\(json(settings)))")
    }

    @MainActor
    static func teardown(_ wv: WKWebView) {
        wv.stopLoading()
        wv.configuration.userContentController.removeAllScriptMessageHandlers()
        wv.loadHTMLString("", baseURL: nil)
    }
}
