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
        web.isOpaque = true
        web.backgroundColor = .black
        web.scrollView.backgroundColor = .black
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
        DataStand.shared.verstuur = { [weak web] tekst in
            web?.callAsyncJavaScript("if (window.kdCoachVraag) { window.kdCoachVraag(tekst); } else if (window.kdData) { window.kdData(tekst); } else { throw 0; }", arguments: ["tekst": tekst],
                                     in: nil, in: .page) { resultaat in
                if case .failure = resultaat { DataStand.shared.klaar(ok: false, tekst: "Versturen lukte niet: \(tekst)") }
            }
        }
        DataStand.shared.naarCoach = { [weak web] in
            web?.evaluateJavaScript("window.kdNativeTap && window.kdNativeTap('coach')", completionHandler: nil)
        }
        context.coordinator.web = web
        LiveActivityManager.shared.merk = { [weak coordinator = context.coordinator] in coordinator?.stuurMerken() }
        NotificationCenter.default.addObserver(context.coordinator, selector: #selector(Coordinator.stuurMerken),
                                               name: UIApplication.didBecomeActiveNotification, object: nil)
        web.load(URLRequest(url: url))
        return web
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
        private let basis: URL
        private let fout: Binding<String?>
        weak var web: WKWebView?
        private let glas = GlasKnoppen()

        /// Onderdelen uit de Live Activity doorgeven; pas uit de wachtrij als de pagina ze heeft aangenomen.
        @objc func stuurMerken() {
            let wachtrij = UserDefaults.standard.array(forKey: LiveActivityManager.merkSleutel) ?? []
            guard !wachtrij.isEmpty, let data = try? JSONSerialization.data(withJSONObject: wachtrij),
                  let json = String(data: data, encoding: .utf8) else { return }
            web?.evaluateJavaScript("window.kdMerken ? window.kdMerken(\(json)) : false") { antwoord, _ in
                guard antwoord as? Bool == true else { return }
                let nu = UserDefaults.standard.array(forKey: LiveActivityManager.merkSleutel) ?? []
                UserDefaults.standard.set(Array(nu.dropFirst(wachtrij.count)), forKey: LiveActivityManager.merkSleutel)
            }
        }

        init(url: URL, fout: Binding<String?>) {
            self.basis = url
            self.fout = fout
        }

        // MARK: berichten van de website (Live Activities)

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any] else { return }
            if body["kind"] as? String == "haptic" {
                Haptiek.tril(body["soort"] as? String ?? "licht")
                return
            }
            if body["kind"] as? String == "popup" {
                NativeBalk.shared.zetPopup(body["popup"] as? [String: Any])
                return
            }
            if body["kind"] as? String == "data" {
                DataStand.shared.klaar(ok: body["ok"] as? Bool ?? false, tekst: body["melding"] as? String ?? "")
                return
            }
            if body["kind"] as? String == "scroll" {
                NativeBalk.shared.zetCompact(body["compact"] as? Bool ?? false)
                return
            }
            if body["kind"] as? String == "ui" {
                DataStand.shared.aan = body["data"] as? Bool ?? false
                DataStand.shared.breed = body["breed"] as? Bool ?? false
                DataStand.shared.coach = !(body["coach"] as? String ?? "").isEmpty
                DataStand.shared.ai = body["ai"] as? Bool ?? false
                if let hex = body["accent"] as? String, hex.hasPrefix("#"), hex.count == 7,
                   let rgb = Int(hex.dropFirst(), radix: 16) {
                    DataStand.shared.kleur = Color(red: Double(rgb >> 16) / 255, green: Double((rgb >> 8) & 255) / 255,
                                                   blue: Double(rgb & 255) / 255)
                }
                NativeBalk.shared.zet(body["knoppen"] as? [[String: Any]] ?? [])
                NativeBalk.shared.zetTop(body["top"] as? [[String: Any]] ?? [])
                let donker = body["donker"] as? Bool ?? true
                DataStand.shared.donker = donker
                if let web {
                    let achtergrond: UIColor = donker ? .black : UIColor(red: 248 / 255, green: 241 / 255, blue: 227 / 255, alpha: 1)
                    web.backgroundColor = achtergrond
                    web.scrollView.backgroundColor = achtergrond
                    let knoppen = (body["glas"] as? [[String: Any]] ?? []).compactMap { d -> NativeGlasKnop? in
                        func num(_ key: String) -> Double? { (d[key] as? NSNumber)?.doubleValue }
                        guard let id = d["id"] as? String, let label = d["label"] as? String,
                              let x = num("x"), let y = num("y"), let w = num("w"), let h = num("h") else { return nil }
                        return NativeGlasKnop(id: id, label: label, frame: CGRect(x: x, y: y, width: w, height: h),
                                              primary: d["primary"] as? Bool ?? false,
                                              vast: d["vast"] as? Bool ?? false, icoon: d["icoon"] as? String, aan: d["aan"] as? Bool)
                    }
                    glas.zet(knoppen, kleur: DataStand.shared.kleur, in: web)
                }
                return
            }
            if body["kind"] as? String == "hartslag" {
                HartslagManager.shared.handle(body)
                return
            }
            if body["kind"] as? String == "sessie" { LiveActivityManager.shared.handle(body); WidgetStand.sessie(body) }  // alleen de sessietimer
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

        func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
            glas.wis()  // knoppen van de vorige pagina
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            if fout.wrappedValue != nil { fout.wrappedValue = nil }
            if webView.url?.path == "/login" { DataStand.shared.aan = false }
            stuurMerken()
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

/// Trillingen op verzoek van de website.
enum Haptiek {
    static func tril(_ soort: String) {
        switch soort {
        case "keuze": UISelectionFeedbackGenerator().selectionChanged()
        case "succes": UINotificationFeedbackGenerator().notificationOccurred(.success)
        case "waarschuwing": UINotificationFeedbackGenerator().notificationOccurred(.warning)
        case "zwaar": UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        default: UIImpactFeedbackGenerator(style: .light).impactOccurred()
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
