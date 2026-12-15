import AppKit
import WebKit

final class LoginWindow: NSObject, NSWindowDelegate, WKUIDelegate, WKNavigationDelegate {
    private let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 520, height: 720),
        styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
    private let webView: WKWebView
    private var popups: [NSWindow] = []
    private var continuation: CheckedContinuation<String, any Error>?
    private var polling: Task<Void, Never>?

    override init() {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init()
        window.title = "Sign in to Plaud"
        window.isReleasedWhenClosed = false
        window.contentView = webView
        window.delegate = self
        webView.uiDelegate = self
        webView.navigationDelegate = self
    }

    func signIn() async throws -> String {
        guard let address = URL(string: "https://web.plaud.ai/") else {
            throw BridgeError.signInCancelled
        }
        NSApp.setActivationPolicy(.regular)
        NSApp.mainMenu = Self.editMenu()
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
        webView.load(URLRequest(url: address))
        defer { close() }
        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            polling = Task { [weak self] in
                while !Task.isCancelled {
                    await self?.checkCookies()
                    try? await Task.sleep(for: .seconds(1.5))
                }
            }
        }
    }

    func windowWillClose(_ notification: Notification) {
        guard let closing = notification.object as? NSWindow else { return }
        popups.removeAll { $0 === closing }
        if closing === window { finish(.failure(BridgeError.signInCancelled)) }
    }

    func webView(
        _ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        let child = WKWebView(frame: .zero, configuration: configuration)
        child.uiDelegate = self
        child.navigationDelegate = self
        let popup = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 640),
            styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        popup.isReleasedWhenClosed = false
        popup.title = "Sign in to Plaud"
        popup.contentView = child
        popup.delegate = self
        popup.center()
        popup.makeKeyAndOrderFront(nil)
        popups.append(popup)
        return child
    }

    func webView(
        _ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction
    ) async -> WKNavigationActionPolicy {
        guard navigationAction.targetFrame?.isMainFrame != false else { return .allow }
        let address = navigationAction.request.url
        return address?.scheme == "https" || address?.absoluteString == "about:blank"
            ? .allow : .cancel
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation?) {
        webView.window?.title = "Sign in to Plaud (\(webView.url?.host() ?? "unknown address"))"
    }

    func webViewDidClose(_ webView: WKWebView) {
        popups.first { $0.contentView === webView }?.close()
    }

    private func checkCookies() async {
        let cookies = await webView.configuration.websiteDataStore.httpCookieStore.allCookies()
        let access = cookies.first {
            $0.name == "pld_ut" && !$0.value.isEmpty
                && ($0.domain == "plaud.ai" || $0.domain.hasSuffix(".plaud.ai"))
        }
        if let access { finish(.success(access.value)) }
    }

    private func finish(_ result: Result<String, any Error>) {
        polling?.cancel()
        continuation?.resume(with: result)
        continuation = nil
    }

    private func close() {
        webView.stopLoading()
        for popup in popups { popup.close() }
        window.delegate = nil
        window.close()
        NSApp.setActivationPolicy(.accessory)
    }

    private static func editMenu() -> NSMenu {
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(
            withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let main = NSMenu()
        main.addItem(NSMenuItem())
        main.addItem(withTitle: "Edit", action: nil, keyEquivalent: "").submenu = edit
        return main
    }
}
