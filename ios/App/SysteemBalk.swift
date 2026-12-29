import SwiftUI
import UIKit

/// Menubalk onderaan als echte UITabBar, met een tik bij het aanraken en bij elke knop waar je overheen veegt.
struct SysteemBalk: UIViewRepresentable {
    let knoppen: [NativeKnop]
    let compact: Bool
    let accent: Color
    let tik: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UITabBar {
        let balk = UITabBar()
        balk.delegate = context.coordinator
        balk.overrideUserInterfaceStyle = .dark
        balk.tintColor = UIColor(accent)
        balk.unselectedItemTintColor = UIColor.white.withAlphaComponent(0.55)

        // alleen voor het gevoel: kijkt mee met de vinger zonder de eigen gebaren van de balk te storen
        let gevoel = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.voel(_:)))
        gevoel.minimumPressDuration = 0
        gevoel.allowableMovement = .greatestFiniteMagnitude
        gevoel.cancelsTouchesInView = false
        gevoel.delaysTouchesEnded = false
        gevoel.delegate = context.coordinator
        balk.addGestureRecognizer(gevoel)
        return balk
    }

    func updateUIView(_ balk: UITabBar, context: Context) {
        context.coordinator.tik = tik
        // SwiftUI komt hier ook bij elke tik van de sessieklok: zonder wijziging niets opnieuw zetten
        let zelfde = context.coordinator.knoppen == knoppen && context.coordinator.compact == compact
        context.coordinator.knoppen = knoppen
        context.coordinator.compact = compact
        balk.tintColor = UIColor(accent)
        balk.unselectedItemTintColor = UIColor.white.withAlphaComponent(0.55)
        guard !zelfde else { return }

        if balk.items?.map({ $0.accessibilityIdentifier ?? "" }) != knoppen.map(\.id) {
            let items = knoppen.enumerated().map { i, knop -> UITabBarItem in
                let item = UITabBarItem(title: knop.label, image: nil, tag: i)
                item.accessibilityIdentifier = knop.id
                return item
            }
            balk.setItems(items, animated: false)
            context.coordinator.gewenst = nil
        }
        for (item, knop) in zip(balk.items ?? [], knoppen) {
            let (gewoon, gekozen) = Self.iconen(knop.icoon)
            item.title = compact ? nil : knop.label
            item.image = UIImage(systemName: gewoon)
            item.selectedImage = UIImage(systemName: gekozen) ?? UIImage(systemName: gewoon)
            item.isEnabled = !knop.uitgeschakeld
        }
        context.coordinator.markeer(balk)
    }

    /// Lijn-icoon als de knop niet gekozen is, gevuld als hij wel gekozen is. De workoutbediening blijft gevuld.
    private static func iconen(_ naam: String) -> (String, String) {
        switch naam {
        case "stopwatch": return ("stopwatch", "stopwatch.fill")
        case "heart": return ("heart", "heart.fill")
        case "person.crop.circle": return ("person.crop.circle", "person.crop.circle.fill")
        default: return (naam, naam)
        }
    }

    final class Coordinator: NSObject, UITabBarDelegate, UIGestureRecognizerDelegate {
        var knoppen: [NativeKnop] = []
        var compact = false
        var tik: (String) -> Void = { _ in }
        private var onder: Int?
        /// Het aangetikte tabblad, zolang de nieuwe pagina nog laadt.
        var gewenst: String?
        private var opgeven: DispatchWorkItem?
        private var vinger = false
        private let klap = UIImpactFeedbackGenerator(style: .light)
        private let schuif = UISelectionFeedbackGenerator()

        func markeer(_ balk: UITabBar) {
            if vinger { return }  // tijdens aanraken en vegen is de markering van de balk zelf
            if let gewenst {
                // de oude pagina meldt nog het oude tabblad: niet terugspringen
                guard knoppen.first(where: { $0.actief })?.id == gewenst else { return }
                self.gewenst = nil
                opgeven?.cancel()
            }
            let i = knoppen.firstIndex(where: { $0.actief })
            let item = i.flatMap { balk.items?[$0] }
            if balk.selectedItem !== item { balk.selectedItem = item }
        }

        func tabBar(_ tabBar: UITabBar, didSelect item: UITabBarItem) {
            guard knoppen.indices.contains(item.tag) else { return }
            let id = knoppen[item.tag].id
            opgeven?.cancel()
            // een actie (Pauze, Volgende) is geen tabblad: de markering gaat er snel weer af
            let tabblad = ["vandaag", "agenda", "gezondheid", "account"].contains(id)
            gewenst = tabblad ? id : nil
            let werk = DispatchWorkItem { [weak self, weak tabBar] in
                self?.gewenst = nil
                if let tabBar { self?.markeer(tabBar) }
            }
            opgeven = werk
            // tabblad: pas na 6 s opgeven, als de pagina niet geladen is
            DispatchQueue.main.asyncAfter(deadline: .now() + (tabblad ? 6 : 0.25), execute: werk)
            tik(id)
        }

        @objc func voel(_ gebaar: UILongPressGestureRecognizer) {
            guard let balk = gebaar.view, !knoppen.isEmpty else { return }
            let rand: CGFloat = 21  // de glazen capsule staat op iOS 26 iets van de schermrand af
            let deel = (gebaar.location(in: balk).x - rand) / max(balk.bounds.width - 2 * rand, 1)
            let i = min(max(Int(deel * CGFloat(knoppen.count)), 0), knoppen.count - 1)
            switch gebaar.state {
            case .began:
                vinger = true
                onder = i
                klap.impactOccurred()
                schuif.prepare()
            case .changed where i != onder:
                onder = i
                schuif.selectionChanged()
                schuif.prepare()
            case .ended, .cancelled, .failed:
                onder = nil
                vinger = false
                // even wachten: didSelect kan na het loslaten komen
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self, weak balk] in
                    if let balk = balk as? UITabBar { self?.markeer(balk) }
                }
            default:
                break
            }
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }
}
