import SwiftUI
import UIKit
import WebKit

/// Laadt de website. Alles wat de site zelf doet (inloggen, camera, timers) werkt gewoon door.
struct WebView: UIViewRepresentable {
    let url: URL
    @Binding var fout: String?

    func makeCoordinator() -> Coordinator {
        Coordinator(url: url, fout: $fout)
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuratie = WKWebViewConfiguration()
        configuratie.allowsInlineMediaPlayback = true
        configuratie.mediaTypesRequiringUserActionForPlayback = []

        let inhoud = WKUserContentController()
        inhoud.add(WeakScriptHandler(context.coordinator), name: "kd")
        // zo weet de website dat hij in de app draait
        inhoud.addUserScript(WKUserScript(
            source: "window.kdApp = true; (function(){ const mark = () => document.documentElement && document.documentElement.classList.add(\'kd-native\'); if (document.documentElement) mark(); else document.addEventListener(\'DOMContentLoaded\', mark, { once: true }); })();",
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        ))
        inhoud.addUserScript(WKUserScript(
            source: Self.liquidGlassCSS,
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: true
        ))
        configuratie.userContentController = inhoud

        let web = WKWebView(frame: .zero, configuration: configuratie)
        web.navigationDelegate = context.coordinator
        web.uiDelegate = context.coordinator
        web.allowsBackForwardNavigationGestures = true
        // de site houdt zelf rekening met de notch en de balk onderaan (safe-area)
        web.scrollView.contentInsetAdjustmentBehavior = .never
        let donker = UIColor(red: 8 / 255, green: 7 / 255, blue: 11 / 255, alpha: 1)
        web.isOpaque = false
        web.backgroundColor = donker
        web.scrollView.backgroundColor = donker
        if #available(iOS 16.4, *) {
            web.isInspectable = true
        }
        NativeBalk.shared.tik = { [weak web] id in
            let veilig = id.filter { $0.isLetter || $0.isNumber || $0 == ":" }
            web?.evaluateJavaScript("window.kdNativeTap && window.kdNativeTap('\(veilig)')", completionHandler: nil)
        }
        web.load(URLRequest(url: url))
        return web
    }


    /// Kleine native-only laag: houdt de Flask-site intact en geeft zwevende bediening
    /// de iOS Liquid Glass-behandeling. Blur blijft beperkt tot enkele overlays.
    private static let liquidGlassCSS = """
    (() => {
      window.kdApp = true;
      const markNative = () => document.documentElement && document.documentElement.classList.add("kd-native");
      markNative();
      const css = `
        html.kd-native {
          color-scheme: dark;
          -webkit-text-size-adjust: 100%;
          text-size-adjust: 100%;
          overscroll-behavior-y: none;
          --kd-glass: rgba(34, 32, 43, .64);
          --kd-glass-edge: rgba(255,255,255,.22);
          --kd-glass-highlight: rgba(255,255,255,.16);
          --kd-glass-shadow: 0 12px 34px rgba(0,0,0,.28);
        }
        html.kd-native[data-mode="licht"] {
          color-scheme: light;
          --kd-glass: rgba(248,247,252,.72);
          --kd-glass-edge: rgba(255,255,255,.78);
          --kd-glass-highlight: rgba(255,255,255,.72);
          --kd-glass-shadow: 0 12px 34px rgba(40,30,70,.14);
        }
        html.kd-native body { -webkit-tap-highlight-color: transparent; }
        html.kd-native .fab,
        html.kd-native .pill,
        html.kd-native .menu summary,
        html.kd-native .menu>div,
        html.kd-native .paneel .kaart,
        html.kd-native .kies,
        html.kd-native .wo-tabs,
        html.kd-native .wo-bar .knoppen {
          background: var(--kd-glass);
          border: 1px solid var(--kd-glass-edge);
          box-shadow: var(--kd-glass-shadow), inset 0 1px 0 var(--kd-glass-highlight);
          -webkit-backdrop-filter: blur(24px) saturate(180%);
          backdrop-filter: blur(24px) saturate(180%);
          background-clip: padding-box;
        }
        html.kd-native .fab { border-radius: 22px; }
        html.kd-native .menu summary { border-radius: 50%; }
        html.kd-native .day,
        html.kd-native .card,
        html.kd-native .group,
        html.kd-native .rt-kaart,
        html.kd-native .rt-set,
        html.kd-native .ex,
        html.kd-native .bubble,
        html.kd-native .tabs a,
        html.kd-native .steps,
        html.kd-native .coach-tabs {
          border: 1px solid var(--kd-glass-edge);
          box-shadow: inset 0 1px 0 var(--kd-glass-highlight);
          background-image: linear-gradient(145deg, rgba(255,255,255,.055), transparent 58%);
        }
        html.kd-native input,
        html.kd-native select,
        html.kd-native textarea {
          border: 1px solid var(--kd-glass-edge);
          background-color: color-mix(in srgb, var(--field) 78%, transparent);
          border-radius: 14px;
        }
        html.kd-native button,
        html.kd-native a,
        html.kd-native summary { touch-action: manipulation; }
        html.kd-native button:active,
        html.kd-native .fab:active,
        html.kd-native .day:active {
          transform: scale(.97);
          transition: transform 110ms ease-out;
        }
        html.kd-native .sheet,
        html.kd-native .top,
        html.kd-native .composer {
          background-color: color-mix(in srgb, var(--bg) 88%, transparent);
        }
        @supports (padding: env(safe-area-inset-bottom)) {
          html.kd-native body { padding-bottom: env(safe-area-inset-bottom); }
        }
        @media (prefers-reduced-transparency: reduce) {
          html.kd-native .fab,
          html.kd-native .pill,
          html.kd-native .menu summary,
          html.kd-native .menu>div,
          html.kd-native .paneel .kaart,
          html.kd-native .kies,
          html.kd-native .wo-tabs,
          html.kd-native .wo-bar .knoppen {
            -webkit-backdrop-filter: none;
            backdrop-filter: none;
            background: var(--solid);
          }
        }
        @media (prefers-reduced-motion: reduce) {
          html.kd-native *, html.kd-native *::before, html.kd-native *::after {
            scroll-behavior: auto !important;
            transition-duration: .01ms !important;
            animation-duration: .01ms !important;
          }
        }
      `;
      const add = () => {
        markNative();
        if (document.getElementById('kd-liquid-glass')) return;
        const style = document.createElement('style');
        style.id = 'kd-liquid-glass';
        style.textContent = css;
        (document.head || document.documentElement).appendChild(style);
      };
      add();
    })();
    """
    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
        private let basis: URL
        private let fout: Binding<String?>

        init(url: URL, fout: Binding<String?>) {
            self.basis = url
            self.fout = fout
        }

        // MARK: berichten van de website (Live Activities)

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any] else { return }
            if body["kind"] as? String == "popup" {
                NativeBalk.shared.zetPopup(body["popup"] as? [String: Any])
                return
            }
            if body["kind"] as? String == "ui" {
                NativeBalk.shared.zet(body["knoppen"] as? [[String: Any]] ?? [], timer: body["timer"] as? String ?? "")
                return
            }
            LiveActivityManager.shared.handle(body)
        }

        // MARK: navigatie

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            if let doel = navigationAction.request.url, navigationAction.navigationType == .linkActivated {
                let schema = doel.scheme?.lowercased() ?? ""
                let web = schema == "http" || schema == "https"
                if !web || doel.host != basis.host {
                    UIApplication.shared.open(doel)
                    decisionHandler(.cancel)
                    return
                }
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            if fout.wrappedValue != nil { fout.wrappedValue = nil }
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            meld(error)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            meld(error)
        }

        private func meld(_ error: Error) {
            let nsError = error as NSError
            if nsError.code == NSURLErrorCancelled { return }
            fout.wrappedValue = nsError.localizedDescription
        }

        // links die een nieuw venster willen: in dezelfde weergave openen
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if navigationAction.targetFrame == nil, let doel = navigationAction.request.url {
                if doel.host == basis.host {
                    webView.load(navigationAction.request)
                } else {
                    UIApplication.shared.open(doel)
                }
            }
            return nil
        }

        // MARK: alert, confirm en prompt van de website (de site gebruikt confirm())

        func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                     initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
            toon(bericht: message, annuleerbaar: false, invoer: nil) { _, _ in completionHandler() }
        }

        func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                     initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
            toon(bericht: message, annuleerbaar: true, invoer: nil) { ok, _ in completionHandler(ok) }
        }

        func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String,
                     defaultText: String?, initiatedByFrame frame: WKFrameInfo,
                     completionHandler: @escaping (String?) -> Void) {
            toon(bericht: prompt, annuleerbaar: true, invoer: defaultText ?? "") { ok, tekst in
                completionHandler(ok ? tekst : nil)
            }
        }

        private func toon(bericht: String, annuleerbaar: Bool, invoer: String?,
                          klaar: @escaping (Bool, String) -> Void) {
            let alert = UIAlertController(title: nil, message: bericht, preferredStyle: .alert)
            if let invoer = invoer {
                alert.addTextField { $0.text = invoer }
            }
            alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in
                klaar(true, alert.textFields?.first?.text ?? "")
            })
            if annuleerbaar {
                alert.addAction(UIAlertAction(title: "Annuleer", style: .cancel) { _ in klaar(false, "") })
            }
            guard let boven = Coordinator.bovenste() else {
                klaar(false, "")
                return
            }
            boven.present(alert, animated: true)
        }

        private static func bovenste() -> UIViewController? {
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            var controller = scenes.flatMap { $0.windows }.first { $0.isKeyWindow }?.rootViewController
            while let volgende = controller?.presentedViewController {
                controller = volgende
            }
            return controller
        }
    }
}

/// Houdt de coordinator los van de scriptcontroller, zodat die niet in leven blijft.
final class WeakScriptHandler: NSObject, WKScriptMessageHandler {
    private weak var doel: WKScriptMessageHandler?

    init(_ doel: WKScriptMessageHandler) {
        self.doel = doel
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        doel?.userContentController(controller, didReceive: message)
    }
}
