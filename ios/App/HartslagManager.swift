import CoreBluetooth
import Foundation

/// Live hartslag via het standaard Bluetooth-hartslagprofiel (Fitbit Air met "Hartslag delen", borstbanden, ...).
/// De website bedient dit via { kind: "hartslag", actie: "sessie" | "zoek" | "kies" | "stop" | "wis" }
/// en krijgt de stand terug in window.kdHartslag(...). Alles loopt op de hoofdthread.
final class HartslagManager: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    static let shared = HartslagManager()

    var meld: (String) -> Void = { _ in }

    private let dienst = CBUUID(string: "180D")
    private let meting = CBUUID(string: "2A37")
    private let sleutel = "hartslagband"

    private var central: CBCentralManager?
    private var band: CBPeripheral?
    private var gevonden: [UUID: CBPeripheral] = [:]
    private var zoekt = false
    private var sessieStart: Date?
    private var metingen: [(tijd: Date, bpm: Int)] = []
    private var gemeld = Date.distantPast

    private var bewaard: UUID? {
        UserDefaults.standard.string(forKey: sleutel).flatMap(UUID.init(uuidString:))
    }

    func handle(_ body: [String: Any]) {
        switch body["actie"] as? String {
        case "sessie":
            let ms = (body["start"] as? NSNumber)?.doubleValue ?? 0
            sessieStart = ms > 0 ? Date(timeIntervalSince1970: ms / 1000) : nil
            // pas Bluetooth aanzetten (en om toestemming vragen) als er al eens een band gekozen is
            if bewaard != nil { start() }
        case "zoek":
            zoekt = true
            gevonden = [:]
            start()
        case "kies":
            guard let tekst = body["id"] as? String, let id = UUID(uuidString: tekst), let gekozen = gevonden[id] else { return }
            zoekt = false
            central?.stopScan()
            UserDefaults.standard.set(id.uuidString, forKey: sleutel)
            verbind(gekozen)
        case "stop":
            zoekt = false
            central?.stopScan()
        case "wis":
            UserDefaults.standard.removeObject(forKey: sleutel)
            if let band { central?.cancelPeripheralConnection(band) }
            band = nil
            metingen = []
        default:
            return
        }
        stuur(altijd: true)
    }

    private func start() {
        if let central {
            werkBij(central)
        } else {
            central = CBCentralManager(delegate: self, queue: .main)
        }
    }

    private func werkBij(_ central: CBCentralManager) {
        guard central.state == .poweredOn else { return }
        if zoekt {
            // een band die al met de iPhone verbonden is, adverteert niet meer
            for p in central.retrieveConnectedPeripherals(withServices: [dienst]) { gevonden[p.identifier] = p }
            central.scanForPeripherals(withServices: [dienst])
        } else if let bewaard, band?.state != .connected, band?.state != .connecting,
                  let p = central.retrievePeripherals(withIdentifiers: [bewaard]).first {
            verbind(p)
        }
    }

    private func verbind(_ p: CBPeripheral) {
        if let band, band.identifier != p.identifier { central?.cancelPeripheralConnection(band) }
        band = p
        p.delegate = self
        // zonder tijdslimiet: iOS verbindt zodra de band weer in de buurt is
        central?.connect(p)
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        werkBij(central)
        stuur(altijd: true)
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard gevonden[peripheral.identifier] == nil else { return }
        gevonden[peripheral.identifier] = peripheral
        stuur(altijd: true)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        peripheral.discoverServices([dienst])
        stuur(altijd: true)
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        LiveActivityManager.shared.hartslag(nil)
        if peripheral.identifier == bewaard { central.connect(peripheral) }
        stuur(altijd: true)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        for s in peripheral.services ?? [] where s.uuid == dienst {
            peripheral.discoverCharacteristics([meting], for: s)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        for c in service.characteristics ?? [] where c.uuid == meting {
            peripheral.setNotifyValue(true, for: c)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard let data = characteristic.value.map({ [UInt8]($0) }), data.count >= 2 else { return }
        // bit 0 van de vlaggen: hartslag als 16 bits in plaats van 8
        let breed = data[0] & 1 == 1
        if breed && data.count < 3 { return }
        let bpm = breed ? Int(data[1]) | Int(data[2]) << 8 : Int(data[1])
        guard bpm > 0 else { return }
        let nu = Date()
        metingen.append((nu, bpm))
        LiveActivityManager.shared.hartslag(bpm)
        if let begin = sessieStart { WidgetStand.hartslag(bpm, verloop: verloop(vanaf: begin)) }
        if let eerste = metingen.first, nu.timeIntervalSince(eerste.tijd) > 6.5 * 3600 {
            metingen.removeAll { nu.timeIntervalSince($0.tijd) > 6 * 3600 }
        }
        stuur(altijd: false)
    }

    /// Gemiddelde hartslag in 40 gelijke stukjes sinds `begin` (0 = geen meting), klein genoeg voor de Live Activity.
    func verloop(vanaf begin: Date) -> [Int] {
        let vakken = 40
        let duur = max(Date().timeIntervalSince(begin), 60)
        var som = [Int](repeating: 0, count: vakken)
        var aantal = [Int](repeating: 0, count: vakken)
        for m in metingen where m.tijd >= begin {
            let i = min(vakken - 1, Int(m.tijd.timeIntervalSince(begin) / duur * Double(vakken)))
            som[i] += m.bpm
            aantal[i] += 1
        }
        if aantal.allSatisfy({ $0 == 0 }) { return [] }
        return (0..<vakken).map { aantal[$0] > 0 ? som[$0] / aantal[$0] : 0 }
    }

    private var status: String {
        if let state = central?.state, state == .poweredOff || state == .unauthorized || state == .unsupported {
            return "geenbluetooth"
        }
        if zoekt { return "zoeken" }
        if band?.state == .connected { return "verbonden" }
        return bewaard == nil ? "uit" : "verbinden"
    }

    /// Stuurt de stand naar de pagina: huidige hartslag, gemiddelde en laagste/hoogste per stukje van de sessie.
    private func stuur(altijd: Bool) {
        let nu = Date()
        if !altijd && nu.timeIntervalSince(gemeld) < 2 { return }
        gemeld = nu
        var punten: [Any] = []
        var gemiddeld = 0
        if let begin = sessieStart {
            let vakken = 120
            let duur = max(nu.timeIntervalSince(begin), Double(vakken))
            var laag = [Int?](repeating: nil, count: vakken)
            var hoog = [Int?](repeating: nil, count: vakken)
            var som = 0, aantal = 0
            for m in metingen where m.tijd >= begin {
                let i = min(vakken - 1, Int(m.tijd.timeIntervalSince(begin) / duur * Double(vakken)))
                laag[i] = min(laag[i] ?? m.bpm, m.bpm)
                hoog[i] = max(hoog[i] ?? m.bpm, m.bpm)
                som += m.bpm
                aantal += 1
            }
            if aantal > 0 { gemiddeld = som / aantal }
            punten = (0..<vakken).map { i -> Any in
                if let l = laag[i], let h = hoog[i] { return [l, h] }
                return NSNull()
            }
        }
        var bericht: [String: Any] = [
            "status": status,
            "naam": band?.name ?? "",
            "punten": punten,
            "gemiddeld": gemiddeld,
            "apparaten": gevonden.values
                .map { ["id": $0.identifier.uuidString, "naam": $0.name ?? "Onbekende band"] }
                .sorted { $0["naam"]! < $1["naam"]! },
        ]
        if let laatste = metingen.last, nu.timeIntervalSince(laatste.tijd) < 10 { bericht["bpm"] = laatste.bpm }
        guard let json = try? JSONSerialization.data(withJSONObject: bericht),
              let tekst = String(data: json, encoding: .utf8) else { return }
        meld(tekst)
    }
}
