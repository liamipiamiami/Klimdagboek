import SwiftUI
import UIKit

/// Menubalk onderaan als echte UITabBar, met een tik bij het aanraken en bij elke knop waar je overheen veegt.
struct SysteemBalk: UIViewRepresentable {
    let knoppen: [NativeKnop]
    let tik: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UITabBar {
        let balk = UITabBar()
        balk.delegate = context.coordinator
        balk.overrideUserInterfaceStyle = .dark
        balk.tintColor = .white
        balk.unselectedItemTintColor = .white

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
        context.coordinator.knoppen = knoppen
        context.coordinator.tik = tik

        if balk.items?.map({ $0.accessibilityIdentifier ?? "" }) != knoppen.map(\.id) {
            let items = knoppen.enumerated().map { i, knop -> UITabBarItem in
                let item = UITabBarItem(title: knop.label, image: nil, tag: i)
                item.accessibilityIdentifier = knop.id
                return item
            }
            balk.setItems(items, animated: false)
        }
        for (item, knop) in zip(balk.items ?? [], knoppen) {
            let (gewoon, gekozen) = Self.iconen(knop.icoon)
            item.title = knop.label
            item.image = UIImage(systemName: gewoon)
            item.selectedImage = UIImage(systemName: gekozen) ?? UIImage(systemName: gewoon)
            item.isEnabled = !knop.uitgeschakeld
        }
        context.coordinator.markeer(balk)
    }

    /// Lijn-icoon als de knop niet gekozen is, gevuld als hij wel gekozen is. De workoutbediening blijft gevuld.
    private static func iconen(_ naam: String) -> (String, String) {
        switch naam {
        case "plus": return ("plus.circle", "plus.circle.fill")
        case "dumbbell.fill": return ("dumbbell", "dumbbell.fill")
        default: return (naam, naam)
        }
    }

    final class Coordinator: NSObject, UITabBarDelegate, UIGestureRecognizerDelegate {
        var knoppen: [NativeKnop] = []
        var tik: (String) -> Void = { _ in }
        private var onder: Int?
        private let klap = UIImpactFeedbackGenerator(style: .light)
        private let schuif = UISelectionFeedbackGenerator()

        func markeer(_ balk: UITabBar) {
            let i = knoppen.firstIndex(where: { $0.actief })
            balk.selectedItem = i.flatMap { balk.items?[$0] }
        }

        func tabBar(_ tabBar: UITabBar, didSelect item: UITabBarItem) {
            guard knoppen.indices.contains(item.tag) else { return }
            tik(knoppen[item.tag].id)
            // een actie (Pauze, Volgende) is geen tabblad: zet de markering daarna terug
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self, weak tabBar] in
                if let tabBar { self?.markeer(tabBar) }
            }
        }

        @objc func voel(_ gebaar: UILongPressGestureRecognizer) {
            guard let balk = gebaar.view, !knoppen.isEmpty else { return }
            let rand: CGFloat = 21  // de glazen capsule staat op iOS 26 iets van de schermrand af
            let deel = (gebaar.location(in: balk).x - rand) / max(balk.bounds.width - 2 * rand, 1)
            let i = min(max(Int(deel * CGFloat(knoppen.count)), 0), knoppen.count - 1)
            switch gebaar.state {
            case .began:
                onder = i
                klap.impactOccurred()
                schuif.prepare()
            case .changed where i != onder:
                onder = i
                schuif.selectionChanged()
                schuif.prepare()
            case .ended, .cancelled, .failed:
                onder = nil
            default:
                break
            }
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }
}
