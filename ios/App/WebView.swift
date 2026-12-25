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
        configuratie.websiteDataStore = .default()  // cache en inlog blijven bewaard tussen starts
        configuratie.allowsInlineMediaPlayback = true
        configuratie.mediaTypesRequiringUserActionForPlayback = []

        let inhoud = WKUserContentController()
        inhoud.add(WeakScriptHandler(context.coordinator), name: "kd")
        // zo weet de website dat hij in de app draait
        inhoud.addUserScript(WKUserScript(source: "window.kdApp = true;", injectionTime: .atDocumentStart, forMainFrameOnly: true))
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
            let veilig = id.filter { $0.isLetter || $0.isNumber || $0 == ":" || $0 == "-" || $0 == "_" }
            web?.evaluateJavaScript("window.kdNativeTap && window.kdNativeTap('\(veilig)')", completionHandler: nil)
        }
        HartslagManager.shared.meld = { [weak web] json in
            web?.evaluateJavaScript("window.kdHartslag && window.kdHartslag(\(json))", completionHandler: nil)
        }
        web.load(URLRequest(url: url))
        return web
    }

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
                NativeBalk.shared.zet(body["knoppen"] as? [[String: Any]] ?? [])
                return
            }
            if body["kind"] as? String == "hartslag" {
                HartslagManager.shared.handle(body)
                return
            }
            if body["kind"] as? String == "sessie" { LiveActivityManager.shared.handle(body) }  // alleen de sessietimer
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
            boven.present(alert, animated: false)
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
