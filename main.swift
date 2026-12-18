// Flimmerkiste – kleines Fenster für Live-TV über tvheadend
// Wiedergabe mit VLCKit, Senderliste und Programminfo kommen vom eigenen tvheadend-Server
import Cocoa
import Network
import Security
import MediaPlayer
import UserNotifications

// tvheadend-Server (einstellbar über „Flimmerkiste → Server einstellen …“ bzw. ⌘,)
var server: String {
    let s = UserDefaults.standard.string(forKey: "server") ?? ""
    return s.hasSuffix("/") ? String(s.dropLast()) : s
}
var benutzer: String { UserDefaults.standard.string(forKey: "benutzer") ?? "" }

// Passwort liegt im Schlüsselbund, nicht in den Einstellungen
enum Schluesselbund {
    static let dienst = "Flimmerkiste-tvheadend"
    static var basis: [String: Any] { [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: dienst] }
    static func lesen() -> String {
        var q = basis
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var r: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &r) == errSecSuccess, let d = r as? Data else { return "" }
        return String(data: d, encoding: .utf8) ?? ""
    }
    static func schreiben(_ pw: String) {
        SecItemDelete(basis as CFDictionary)
        guard !pw.isEmpty else { return }
        var a = basis
        a[kSecValueData as String] = Data(pw.utf8)
        SecItemAdd(a as CFDictionary, nil)
    }
}

// Anmeldung bei tvheadend (Basic oder Digest, je nach Server)
func beantworte(_ challenge: URLAuthenticationChallenge,
                _ fertig: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
    let m = challenge.protectionSpace.authenticationMethod
    guard m == NSURLAuthenticationMethodHTTPBasic || m == NSURLAuthenticationMethodHTTPDigest else {
        fertig(.performDefaultHandling, nil); return
    }
    guard !benutzer.isEmpty, challenge.previousFailureCount == 0 else { fertig(.cancelAuthenticationChallenge, nil); return }
    // Zugangsdaten nur an den eingestellten tvheadend-Server geben – nie an fremde Server
    // (z. B. wenn ein Senderlogo auf eine andere Adresse zeigt oder umgeleitet wird)
    guard let eigen = URLComponents(string: server), let host = eigen.host,
          challenge.protectionSpace.host.lowercased() == host.lowercased(),
          challenge.protectionSpace.port == (eigen.port ?? (eigen.scheme == "https" ? 443 : 80)) else {
        fertig(.cancelAuthenticationChallenge, nil); return
    }
    // .none: geänderte Zugangsdaten gelten sofort, nicht erst nach einem Neustart
    fertig(.useCredential, URLCredential(user: benutzer, password: Schluesselbund.lesen(), persistence: .none))
}
final class Anmeldung: NSObject, URLSessionTaskDelegate {
    func urlSession(_ s: URLSession, task: URLSessionTask, didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        beantworte(challenge, completionHandler)
    }
}
let netz = URLSession(configuration: .ephemeral, delegate: Anmeldung(), delegateQueue: nil)

struct Sender {
    let id: String
    let name: String        // Anzeige in der Leiste
    let tvhName: String     // Kanalname in tvheadend (für das EPG)
    let kanalID: String     // channelid aus der Playlist
    let taste: String
    var logo: String = ""      // Adresse des Senderlogos (aus der Playlist)
    var url: URL {
        URL(string: "\(server)/stream/channelid/\(kanalID)?profile=pass") ?? URL(string: "http://127.0.0.1/")!
    }
    // für VLC direkt (ohne Puffer) mit Zugangsdaten in der Adresse
    var urlMitAnmeldung: URL {
        guard !benutzer.isEmpty, var c = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
        c.user = benutzer
        c.password = Schluesselbund.lesen()
        return c.url ?? url
    }
    static let leer = Sender(id: "", name: "", tvhName: "", kanalID: "", taste: "")
}

// MARK: - Sprache
// Deutsch ist im Code eingebaut. Alle anderen Sprachen liegen als JSON-Dateien im Ordner „Sprachen“
// (Schlüssel = deutscher Text, Wert = Übersetzung). Fehlt ein Text, wird Englisch genommen, sonst Deutsch.
let verfuegbareSprachen = ["de", "en", "fr", "nl", "it", "es", "pl"]
let sprache: String = {
    for l in Locale.preferredLanguages {
        let code = String(l.prefix(2)).lowercased()
        if verfuegbareSprachen.contains(code) { return code }
    }
    return "en"
}()
let englisch = sprache != "de"            // für Datumsformate: alles außer Deutsch
let gebietsschema = Locale(identifier: sprache)
func ladeSprache(_ code: String) -> [String: String] {
    guard code != "de",
          let url = Bundle.main.url(forResource: code, withExtension: "json", subdirectory: "Sprachen"),
          let daten = try? Data(contentsOf: url),
          let d = try? JSONSerialization.jsonObject(with: daten) as? [String: String] else { return [:] }
    return d
}
let uebersetzung = ladeSprache(sprache)
let ersatzEnglisch: [String: String] = sprache == "de" || sprache == "en" ? [:] : ladeSprache("en")
func L(_ text: String) -> String {
    guard sprache != "de" else { return text }
    return uebersetzung[text] ?? ersatzEnglisch[text] ?? text
}
func LF(_ format: String, _ werte: CVarArg...) -> String { String(format: L(format), locale: gebietsschema, arguments: werte) }

// Favoriten oben: beim ersten Start die ersten vier Sender des Servers,
// danach änderbar über „Sender → Favoriten bearbeiten …“
let maxFavoriten = 6

// Kurzname für die Senderleiste: „ZDF HD“ → „ZDF“
func kurzname(_ n: String) -> String {
    var k = n.trimmingCharacters(in: .whitespaces)
    for endung in [" HD", " UHD", " SD"] where k.hasSuffix(endung) { k = String(k.dropLast(endung.count)) }
    return k.isEmpty ? n : k
}

// Für „Über Flimmerkiste“ – nach dem Hochladen die echte Adresse eintragen
let githubURL = "https://github.com/pr0xyzer/flimmerkiste"
let autorMail = "mail@mara-schaefer.com"
let spendenURL = "https://paypal.me/svenschaefer1979"

extension NSToolbarItem.Identifier {
    static let senderWahl = NSToolbarItem.Identifier("senderWahl")
    static let lautstaerke = NSToolbarItem.Identifier("lautstaerke")
    static let weitere = NSToolbarItem.Identifier("weitere")
    static let vordergrund = NSToolbarItem.Identifier("vordergrund")
    static let bildInBild = NSToolbarItem.Identifier("bildInBild")
    static let wachHalten = NSToolbarItem.Identifier("wachHalten")
}

// MARK: - Puffer: nimmt den Sender auf dem Mac mit (die letzten 30 Minuten)
// und gibt ihn über einen kleinen lokalen Webserver an VLC weiter – ab jeder beliebigen Stelle.
final class Puffer: NSObject, URLSessionDataDelegate {
    struct Segment { let url: URL; let start: Int64; var laenge: Int64; let zeit: Date; var ende: Date }

    let fenster: TimeInterval = 30 * 60      // so weit kann man zurückspulen
    let segDauer: TimeInterval = 5
    let q = DispatchQueue(label: "flimmerkiste.puffer")
    let ordner = FileManager.default.temporaryDirectory.appendingPathComponent("Flimmerkiste-Puffer")
    var segmente: [Segment] = []
    var schreib: FileHandle?
    var session: URLSession!
    var task: URLSessionDataTask?
    var quelle: URL?
    var generation = 0
    var listener: NWListener?
    var port: UInt16 = 0
    var aktiv: NWConnection?
    var lesePos: Int64 = 0
    // Zufälliger Schlüssel: nur VLC in dieser App kennt ihn – andere Programme auf dem Mac
    // können über den lokalen Server nicht mitschauen
    let schluessel = UUID().uuidString

    override init() {
        super.init()
        let oq = OperationQueue()
        oq.underlyingQueue = q
        oq.maxConcurrentOperationCount = 1
        let conf = URLSessionConfiguration.default
        conf.timeoutIntervalForRequest = 20
        conf.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: conf, delegate: self, delegateQueue: oq)
        starteServer()
    }

    // MARK: Aufnahme
    func starte(_ url: URL) {
        q.sync {
            task?.cancel(); task = nil
            try? schreib?.close(); schreib = nil
            aktiv?.cancel(); aktiv = nil
            generation += 1
            try? FileManager.default.removeItem(at: ordner)
            try? FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
            segmente = []; lesePos = 0; quelle = url
            verbinde()
        }
    }
    func stoppe() {
        q.sync {
            task?.cancel(); task = nil
            try? schreib?.close(); schreib = nil
            aktiv?.cancel(); aktiv = nil
            try? FileManager.default.removeItem(at: ordner)
        }
    }
    private func verbinde() {
        guard let u = quelle else { return }
        let t = session.dataTask(with: u)
        task = t
        t.resume()
    }
    private var kopf: Int64 { segmente.last.map { $0.start + $0.laenge } ?? 0 }

    func urlSession(_ s: URLSession, task: URLSessionTask, didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        beantworte(challenge, completionHandler)
    }
    func urlSession(_ s: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        // Fehlerseiten (z. B. falsches Passwort) nicht als Video aufnehmen
        let code = (response as? HTTPURLResponse)?.statusCode ?? 200
        completionHandler(code == 200 ? .allow : .cancel)
    }
    func urlSession(_ s: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard dataTask === task else { return }
        let jetzt = Date()
        if segmente.isEmpty || jetzt.timeIntervalSince(segmente[segmente.count - 1].zeit) >= segDauer {
            try? schreib?.close()
            let url = ordner.appendingPathComponent("\(generation)-\(kopf).ts")
            FileManager.default.createFile(atPath: url.path, contents: nil)
            schreib = try? FileHandle(forWritingTo: url)
            segmente.append(Segment(url: url, start: kopf, laenge: 0, zeit: jetzt, ende: jetzt))
        }
        schreib?.write(data)
        segmente[segmente.count - 1].laenge += Int64(data.count)
        segmente[segmente.count - 1].ende = jetzt
        // Altes wegwerfen
        while segmente.count > 2, jetzt.timeIntervalSince(segmente[0].ende) > fenster {
            try? FileManager.default.removeItem(at: segmente[0].url)
            segmente.removeFirst()
        }
    }
    func urlSession(_ s: URLSession, task t: URLSessionTask, didCompleteWithError error: Error?) {
        guard t === task else { return }
        task = nil
        let gen = generation
        // Verbindung zu tvheadend weg → nach 3 s neu, der Puffer bleibt erhalten
        q.asyncAfter(deadline: .now() + 3) { [weak self] in
            guard let self = self, gen == self.generation, self.task == nil else { return }
            self.verbinde()
        }
    }

    // MARK: Zeit ↔ Position
    private func zeit(zu pos: Int64) -> Date? {
        guard let s = segmente.last(where: { $0.start <= pos }) ?? segmente.first else { return nil }
        let anteil = s.laenge > 0 ? min(1, max(0, Double(pos - s.start) / Double(s.laenge))) : 0
        return s.zeit.addingTimeInterval(s.ende.timeIntervalSince(s.zeit) * anteil)
    }
    private func position(zu zeit: Date) -> Int64 {
        guard let s = segmente.last(where: { $0.zeit <= zeit }) ?? segmente.first else { return 0 }
        let dauer = s.ende.timeIntervalSince(s.zeit)
        let anteil = dauer > 0 ? min(1, max(0, zeit.timeIntervalSince(s.zeit) / dauer)) : 0
        let p = s.start + Int64(Double(s.laenge) * anteil)
        return p - p % 188                          // an TS-Paketgrenze ausrichten
    }

    /// Versatz zu live und Länge des Puffers in Sekunden
    func status() -> (versatz: Double, puffer: Double) {
        q.sync {
            guard let erstes = segmente.first, let letztes = segmente.last,
                  let spiel = zeit(zu: lesePos) else { return (0, 0) }
            return (max(0, letztes.ende.timeIntervalSince(spiel)), letztes.ende.timeIntervalSince(erstes.zeit))
        }
    }
    /// Adresse für VLC: `sekundenZurueck` vor live (0 = live), oder relativ zur aktuellen Stelle
    func adresse(sekundenZurueck: Double) -> URL {
        q.sync {
            let ende = segmente.last?.ende ?? Date()
            let p = segmente.isEmpty ? 0 : position(zu: ende.addingTimeInterval(-max(1.5, sekundenZurueck)))
            return URL(string: "http://127.0.0.1:\(port)/tv.ts?g=\(generation)&p=\(p)&k=\(schluessel)")!
        }
    }

    // MARK: Lokaler Webserver für VLC
    private func starteServer() {
        let par = NWParameters.tcp
        par.requiredLocalEndpoint = NWEndpoint.hostPort(host: .ipv4(.loopback), port: .any)
        guard let l = try? NWListener(using: par) else { return }
        let bereit = DispatchSemaphore(value: 0)
        l.stateUpdateHandler = { [weak self] st in
            if case .ready = st { self?.port = l.port?.rawValue ?? 0; bereit.signal() }
        }
        l.newConnectionHandler = { [weak self] c in self?.neueVerbindung(c) }
        l.start(queue: q)
        listener = l
        _ = bereit.wait(timeout: .now() + 3)
    }
    private func neueVerbindung(_ c: NWConnection) {
        c.start(queue: q)
        c.receive(minimumIncompleteLength: 1, maximumLength: 16384) { [weak self] data, _, _, _ in
            guard let self = self, let data = data, let anfrage = String(data: data, encoding: .utf8) else { c.cancel(); return }
            let pfad = anfrage.components(separatedBy: "\r\n").first?.split(separator: " ").dropFirst().first.map(String.init) ?? ""
            var gen = -1, pos: Int64 = 0, k = ""
            for it in URLComponents(string: pfad)?.queryItems ?? [] {
                if it.name == "g" { gen = Int(it.value ?? "") ?? -1 }
                if it.name == "p" { pos = Int64(it.value ?? "") ?? 0 }
                if it.name == "k" { k = it.value ?? "" }
            }
            guard k == self.schluessel, gen == self.generation, pos >= 0 else { c.cancel(); return }
            self.aktiv?.cancel()
            self.aktiv = c
            self.lesePos = pos
            let kopf = "HTTP/1.1 200 OK\r\nContent-Type: video/mp2t\r\nCache-Control: no-cache\r\nConnection: close\r\n\r\n"
            c.send(content: kopf.data(using: .utf8), completion: .contentProcessed { _ in })
            self.sende(c, gen: gen, pos: pos)
        }
    }
    private func lies(ab pos: Int64, max n: Int) -> Data? {
        guard let s = segmente.last(where: { $0.start <= pos }), pos < s.start + s.laenge,
              let fh = try? FileHandle(forReadingFrom: s.url) else { return nil }
        defer { try? fh.close() }
        fh.seek(toFileOffset: UInt64(pos - s.start))
        return fh.readData(ofLength: min(n, Int(s.start + s.laenge - pos)))
    }
    private func sende(_ c: NWConnection, gen: Int, pos: Int64) {
        guard gen == generation, c === aktiv else { c.cancel(); return }
        switch c.state {
        case .cancelled, .failed:
            if c === aktiv { aktiv = nil }
            return
        default: break
        }
        var p = pos
        if let erstes = segmente.first, p < erstes.start { p = erstes.start }
        if let d = lies(ab: p, max: 128 * 1024), !d.isEmpty {
            c.send(content: d, completion: .contentProcessed { [weak self] fehler in
                guard let self = self else { return }
                if fehler != nil { if c === self.aktiv { self.aktiv = nil }; c.cancel(); return }
                if c === self.aktiv { self.lesePos = p + Int64(d.count) }
                self.sende(c, gen: gen, pos: p + Int64(d.count))
            })
        } else {
            q.asyncAfter(deadline: .now() + 0.05) { [weak self] in self?.sende(c, gen: gen, pos: p) }
        }
    }
}

// MARK: - Anfragen an tvheadend, die etwas ändern (Aufnahme anlegen, löschen …)
func tvhPost(_ pfad: String, _ werte: [String: String], fertig: @escaping (Bool) -> Void) {
    tvhPostAntwort(pfad, werte) { ok, _ in fertig(ok) }
}
// wie tvhPost, liefert zusätzlich die Antwort von tvheadend (als Text)
var offeneAnfragen = 0     // nur auf dem Hauptthread ändern
func tvhPostAntwort(_ pfad: String, _ werte: [String: String], fertig: @escaping (Bool, String) -> Void) {
    guard let url = URL(string: "\(server)/\(pfad)") else { fertig(false, ""); return }
    var r = URLRequest(url: url)
    r.httpMethod = "POST"
    r.setValue("application/x-www-form-urlencoded; charset=utf-8", forHTTPHeaderField: "Content-Type")
    var c = URLComponents()
    c.queryItems = werte.map { URLQueryItem(name: $0.key, value: $0.value) }
    r.httpBody = (c.percentEncodedQuery ?? "").replacingOccurrences(of: "+", with: "%2B").data(using: .utf8)
    offeneAnfragen += 1
    netz.dataTask(with: r) { data, antwort, _ in
        let ok = ((antwort as? HTTPURLResponse)?.statusCode ?? 0) == 200
        let text = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
        DispatchQueue.main.async { offeneAnfragen -= 1; fertig(ok, text) }
    }.resume()
}
func frage(_ titel: String, _ text: String, ja: String, in fenster: NSWindow?, fertig: @escaping () -> Void) {
    let a = NSAlert()
    a.messageText = titel
    a.informativeText = text
    a.alertStyle = .warning
    a.addButton(withTitle: ja)
    a.addButton(withTitle: L("Abbrechen"))
    if let f = fenster, f.isVisible {
        a.beginSheetModal(for: f) { if $0 == .alertFirstButtonReturn { fertig() } }
    } else if a.runModal() == .alertFirstButtonReturn { fertig() }
}

// MARK: - Programmführer (EPG) mit Aufnahme-Funktion
final class Programm: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    struct Sendung {
        let id: Int
        let titel: String
        let untertitel: String
        let text: String
        let start: Double
        let ende: Double
        let dvrUuid: String
        let dvrStatus: String
        var kanal: String = ""                // Sendername (wichtig für die Suche über alle Sender)
        var laeuft: Bool { let j = Date().timeIntervalSince1970; return start <= j && j < ende }
        var vorbei: Bool { Date().timeIntervalSince1970 >= ende }
    }
    weak var app: AppDelegate?
    var fenster: NSPanel!
    let kanalWahl = NSPopUpButton(frame: .zero, pullsDown: false)
    let tagWahl = NSSegmentedControl()
    let tabelle = NSTableView()
    let info = NSTextField(wrappingLabelWithString: "")
    let status = NSTextField(labelWithString: "")
    var einschaltenKnopf: NSButton!
    var aufnehmenKnopf: NSButton!
    var serieKnopf: NSButton!
    var erinnernKnopf: NSButton!
    let suchFeld = NSSearchField()
    var suchModus = false
    var kanaele: [Sender] = []
    var alle: [Sendung] = []
    var tag: [Sendung] = []

    init(app: AppDelegate) {
        self.app = app
        super.init()
        baue()
    }

    func baue() {
        let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 780, height: 520),
                        styleMask: [.titled, .closable, .resizable, .utilityWindow], backing: .buffered, defer: false)
        p.title = L("Programm")
        p.isFloatingPanel = true
        p.hidesOnDeactivate = false
        p.setFrameAutosaveName("FlimmerkisteProgramm")
        p.minSize = NSSize(width: 620, height: 360)

        suchFeld.placeholderString = L("Im Programm suchen")
        suchFeld.sendsSearchStringImmediately = false
        suchFeld.sendsWholeSearchString = true
        suchFeld.target = self
        suchFeld.action = #selector(suchen)
        suchFeld.translatesAutoresizingMaskIntoConstraints = false

        kanalWahl.target = self
        kanalWahl.action = #selector(kanalGewaehlt)
        kanalWahl.translatesAutoresizingMaskIntoConstraints = false

        let df = DateFormatter()
        df.locale = gebietsschema
        df.dateFormat = englisch ? "EEE d" : "EE dd."
        tagWahl.segmentCount = 7
        for i in 0..<7 {
            let d = Calendar.current.date(byAdding: .day, value: i, to: Date())!
            tagWahl.setLabel(i == 0 ? L("Heute") : (i == 1 ? L("Morgen") : df.string(from: d)), forSegment: i)
        }
        tagWahl.selectedSegment = 0
        tagWahl.target = self
        tagWahl.action = #selector(tagGewaehlt)
        tagWahl.controlSize = .small
        tagWahl.translatesAutoresizingMaskIntoConstraints = false

        tabelle.usesAlternatingRowBackgroundColors = true
        tabelle.style = .inset
        tabelle.rowHeight = 22
        for (id, titel, breite) in [("zeit", L("Zeit"), 95.0), ("titel", L("Sendung"), 440.0), ("rec", "", 80.0)] {
            let s = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(id))
            s.title = titel
            s.width = CGFloat(breite)
            tabelle.addTableColumn(s)
        }
        tabelle.dataSource = self
        tabelle.delegate = self
        tabelle.target = self
        tabelle.doubleAction = #selector(einschalten)
        let scroll = NSScrollView()
        scroll.documentView = tabelle
        scroll.hasVerticalScroller = true
        scroll.translatesAutoresizingMaskIntoConstraints = false

        info.font = NSFont.systemFont(ofSize: 12)
        info.textColor = .secondaryLabelColor
        info.maximumNumberOfLines = 4
        info.lineBreakMode = .byTruncatingTail
        info.translatesAutoresizingMaskIntoConstraints = false
        info.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        status.font = NSFont.systemFont(ofSize: 11)
        status.textColor = .secondaryLabelColor
        status.translatesAutoresizingMaskIntoConstraints = false

        einschaltenKnopf = NSButton(title: L("Einschalten"), target: self, action: #selector(einschalten))
        aufnehmenKnopf = NSButton(title: L("Aufnehmen"), target: self, action: #selector(aufnehmen))
        serieKnopf = NSButton(title: L("Serie aufnehmen"), target: self, action: #selector(serie))
        erinnernKnopf = NSButton(title: L("Erinnern"), target: self, action: #selector(erinnern))
        aufnehmenKnopf.keyEquivalent = "r"
        aufnehmenKnopf.keyEquivalentModifierMask = [.command]
        let knoepfe = NSStackView(views: [erinnernKnopf, einschaltenKnopf, serieKnopf, aufnehmenKnopf])
        knoepfe.spacing = 8
        knoepfe.translatesAutoresizingMaskIntoConstraints = false

        let v = NSView()
        for x in [kanalWahl, tagWahl, suchFeld, scroll, info, status, knoepfe] as [NSView] { v.addSubview(x) }
        NSLayoutConstraint.activate([
            kanalWahl.topAnchor.constraint(equalTo: v.topAnchor, constant: 10),
            kanalWahl.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: 12),
            kanalWahl.widthAnchor.constraint(equalToConstant: 190),
            tagWahl.centerYAnchor.constraint(equalTo: kanalWahl.centerYAnchor),
            tagWahl.leadingAnchor.constraint(equalTo: kanalWahl.trailingAnchor, constant: 12),
            suchFeld.centerYAnchor.constraint(equalTo: kanalWahl.centerYAnchor),
            suchFeld.trailingAnchor.constraint(equalTo: v.trailingAnchor, constant: -12),
            suchFeld.leadingAnchor.constraint(greaterThanOrEqualTo: tagWahl.trailingAnchor, constant: 12),
            suchFeld.widthAnchor.constraint(greaterThanOrEqualToConstant: 140),
            suchFeld.widthAnchor.constraint(lessThanOrEqualToConstant: 220),
            scroll.topAnchor.constraint(equalTo: kanalWahl.bottomAnchor, constant: 10),
            scroll.leadingAnchor.constraint(equalTo: v.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: v.trailingAnchor),
            info.topAnchor.constraint(equalTo: scroll.bottomAnchor, constant: 8),
            info.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: 14),
            info.trailingAnchor.constraint(equalTo: v.trailingAnchor, constant: -14),
            info.heightAnchor.constraint(equalToConstant: 64),
            knoepfe.topAnchor.constraint(equalTo: info.bottomAnchor, constant: 8),
            knoepfe.trailingAnchor.constraint(equalTo: v.trailingAnchor, constant: -12),
            knoepfe.bottomAnchor.constraint(equalTo: v.bottomAnchor, constant: -12),
            status.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: 14),
            status.centerYAnchor.constraint(equalTo: knoepfe.centerYAnchor),
            status.trailingAnchor.constraint(lessThanOrEqualTo: knoepfe.leadingAnchor, constant: -8),
        ])
        p.contentView = v
        p.center()
        fenster = p
        aktualisiereKnoepfe()
    }

    func zeige(kanal: Sender?) {
        guard let app = app else { return }
        kanaele = app.alleSender
        kanalWahl.removeAllItems()
        for (i, k) in kanaele.enumerated() {
            let item = NSMenuItem(title: k.tvhName, action: nil, keyEquivalent: "")
            item.image = app.logo(k.kanalID, hoehe: 16)
            item.representedObject = k.kanalID
            kanalWahl.menu?.addItem(item)
            if i == app.favoriten.count - 1 && i < kanaele.count - 1 { kanalWahl.menu?.addItem(.separator()) }
        }
        if let k = kanal, let item = kanalWahl.itemArray.first(where: { $0.representedObject as? String == k.kanalID }) {
            kanalWahl.select(item)
        }
        fenster.makeKeyAndOrderFront(nil)
        lade()
    }
    var kanal: Sender? {
        guard let id = kanalWahl.selectedItem?.representedObject as? String else { return nil }
        return kanaele.first { $0.kanalID == id }
    }
    @objc func kanalGewaehlt() { sucheBeenden(); lade() }
    @objc func tagGewaehlt() {
        if suchModus { sucheBeenden(); lade() } else { filtereTag(scrollen: true) }
    }
    func sucheBeenden() { suchFeld.stringValue = ""; suchModus = false }
    func neuLaden() { if suchModus { suchen() } else { lade() } }

    // Suche über alle Sender und Tage
    @objc func suchen() {
        let begriff = suchFeld.stringValue.trimmingCharacters(in: .whitespaces)
        guard !begriff.isEmpty else { suchModus = false; lade(); return }
        guard var c = URLComponents(string: "\(server)/api/epg/events/grid") else { return }
        // tvheadend deutet den Suchbegriff als regulären Ausdruck – Sonderzeichen wie ( ? + wörtlich nehmen
        c.queryItems = [URLQueryItem(name: "title", value: NSRegularExpression.escapedPattern(for: begriff)),
                        URLQueryItem(name: "limit", value: "500")]
        c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")   // „+“ wörtlich (z. B. ANIXE+)
        guard let url = c.url else { return }
        suchModus = true
        status.stringValue = L("Suche …")
        netz.dataTask(with: url) { [weak self] data, _, _ in
            let jetzt = Date().timeIntervalSince1970
            let liste = (self?.sendungen(aus: data) ?? []).filter { $0.ende > jetzt }.sorted { $0.start < $1.start }
            DispatchQueue.main.async {
                guard let self = self, self.suchModus, self.suchFeld.stringValue.trimmingCharacters(in: .whitespaces) == begriff else { return }
                self.tag = liste
                self.tabelle.reloadData()
                self.status.stringValue = liste.isEmpty ? L("Keine Treffer.") : LF("%ld Treffer", liste.count)
                if !liste.isEmpty { self.tabelle.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false); self.tabelle.scrollRowToVisible(0) }
                self.aktualisiereKnoepfe()
            }
        }.resume()
    }
    func sendungen(aus data: Data?) -> [Sendung] {
        let json = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        return ((json?["entries"] as? [[String: Any]]) ?? []).compactMap { e in
            guard let id = (e["eventId"] as? NSNumber)?.intValue else { return nil }
            func txt(_ k: String) -> String { (e[k] as? String) ?? "" }
            func zahl(_ k: String) -> Double { (e[k] as? NSNumber)?.doubleValue ?? 0 }
            let beschreibung = txt("description").isEmpty ? txt("summary") : txt("description")
            return Sendung(id: id, titel: txt("title"), untertitel: txt("subtitle"), text: beschreibung,
                           start: zahl("start"), ende: zahl("stop"), dvrUuid: txt("dvrUuid"), dvrStatus: txt("dvrState"),
                           kanal: txt("channelName"))
        }
    }

    func lade() {
        guard let k = kanal, var c = URLComponents(string: "\(server)/api/epg/events/grid") else { return }
        c.queryItems = [URLQueryItem(name: "channel", value: k.tvhName), URLQueryItem(name: "limit", value: "1500")]
        c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")   // „+“ wörtlich (z. B. ANIXE+)
        guard let url = c.url else { return }
        status.stringValue = L("Lade Programm …")
        netz.dataTask(with: url) { [weak self] data, antwort, _ in
            let code = (antwort as? HTTPURLResponse)?.statusCode ?? 0
            let liste = (self?.sendungen(aus: data) ?? []).sorted { $0.start < $1.start }
            DispatchQueue.main.async {
                guard let self = self, !self.suchModus, self.kanal?.kanalID == k.kanalID else { return }
                self.alle = liste
                self.filtereTag(scrollen: true)
                if code != 200 { self.status.stringValue = L("Programm konnte nicht geladen werden.") }
            }
        }.resume()
    }
    func filtereTag(scrollen: Bool) {
        let ausgewaehlt = tabelle.selectedRow >= 0 && tabelle.selectedRow < tag.count ? tag[tabelle.selectedRow].id : nil
        let beginn = Calendar.current.date(byAdding: .day, value: max(0, tagWahl.selectedSegment),
                                           to: Calendar.current.startOfDay(for: Date()))!.timeIntervalSince1970
        let ende = beginn + 24 * 3600
        tag = alle.filter { $0.ende > beginn && $0.start < ende }
        tabelle.reloadData()
        status.stringValue = tag.isEmpty ? L("Keine Sendungen für diesen Tag im EPG.") : LF("%ld Sendungen", tag.count)
        var zeile = tag.firstIndex { $0.id == ausgewaehlt }
        if zeile == nil && scrollen { zeile = tag.firstIndex { !$0.vorbei } ?? (tag.isEmpty ? nil : 0) }
        if let z = zeile {
            tabelle.selectRowIndexes(IndexSet(integer: z), byExtendingSelection: false)
            if scrollen { tabelle.scrollRowToVisible(min(tag.count - 1, z + 6)); tabelle.scrollRowToVisible(z) }
        }
        aktualisiereKnoepfe()
    }

    // Tabelle
    func numberOfRows(in tableView: NSTableView) -> Int { tag.count }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard let id = tableColumn?.identifier, row < tag.count else { return nil }
        let s = tag[row]
        let f = (tableView.makeView(withIdentifier: id, owner: self) as? NSTextField) ?? {
            let t = NSTextField(labelWithString: "")
            t.identifier = id
            t.lineBreakMode = .byTruncatingTail
            return t
        }()
        let df = DateFormatter(); df.dateFormat = "HH:mm"
        f.font = NSFont.systemFont(ofSize: 12, weight: s.laeuft ? .semibold : .regular)
        f.textColor = s.vorbei ? .tertiaryLabelColor : .labelColor
        switch id.rawValue {
        case "zeit":
            f.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: s.laeuft ? .semibold : .regular)
            if suchModus {
                let tf = DateFormatter(); tf.locale = gebietsschema; tf.dateFormat = englisch ? "EEE d MMM HH:mm" : "EE dd.MM. HH:mm"
                f.stringValue = tf.string(from: Date(timeIntervalSince1970: s.start))
            } else {
                f.stringValue = "\(df.string(from: Date(timeIntervalSince1970: s.start)))–\(df.string(from: Date(timeIntervalSince1970: s.ende)))"
            }
        case "titel":
            f.stringValue = s.untertitel.isEmpty ? s.titel : "\(s.titel) – \(s.untertitel)"
            if suchModus && !s.kanal.isEmpty { f.stringValue += "  ·  " + kurzname(s.kanal) }
            f.toolTip = f.stringValue
        default:
            if s.dvrStatus == "recording" { f.stringValue = L("● nimmt auf"); f.textColor = .systemRed }
            else if !s.dvrUuid.isEmpty && s.dvrStatus != "completed" { f.stringValue = L("● geplant"); f.textColor = .systemRed }
            else if s.dvrStatus == "completed" { f.stringValue = L("✓ aufgen."); f.textColor = .secondaryLabelColor }
            else if app?.hatErinnerung(s.id) == true { f.stringValue = L("🔔 Erinnerung"); f.textColor = .systemOrange }
            else if s.laeuft { f.stringValue = L("läuft"); f.textColor = .controlAccentColor }
            else { f.stringValue = "" }
        }
        return f
    }
    func tableViewSelectionDidChange(_ notification: Notification) { aktualisiereKnoepfe() }

    var gewaehlt: Sendung? {
        let r = tabelle.selectedRow
        return r >= 0 && r < tag.count ? tag[r] : nil
    }
    func aktualisiereKnoepfe() {
        guard let s = gewaehlt else {
            info.stringValue = ""
            einschaltenKnopf.isEnabled = kanal != nil
            aufnehmenKnopf.isEnabled = false
            serieKnopf.isEnabled = false
            erinnernKnopf.isEnabled = false
            return
        }
        let df = DateFormatter(); df.locale = gebietsschema; df.dateFormat = englisch ? "EEEE d MMM, HH:mm" : "EEEE, dd.MM., HH:mm"
        var kopf = df.string(from: Date(timeIntervalSince1970: s.start)) + L(" Uhr") + " · \(Int(((s.ende - s.start) / 60).rounded())) min"
        if !s.untertitel.isEmpty { kopf = s.untertitel + "\n" + kopf }
        info.stringValue = s.text.isEmpty ? kopf : kopf + "\n" + s.text
        einschaltenKnopf.isEnabled = true
        let geplant = !s.dvrUuid.isEmpty && s.dvrStatus != "completed"
        if s.dvrStatus == "recording" { aufnehmenKnopf.title = L("Aufnahme beenden") }
        else if geplant { aufnehmenKnopf.title = L("Aufnahme löschen") }
        else { aufnehmenKnopf.title = L("Aufnehmen") }
        aufnehmenKnopf.isEnabled = geplant || (!s.vorbei && s.dvrStatus != "completed")
        serieKnopf.isEnabled = !s.vorbei
        erinnernKnopf.title = app?.hatErinnerung(s.id) == true ? L("Erinnerung entfernen") : L("Erinnern")
        erinnernKnopf.isEnabled = !s.laeuft && !s.vorbei
    }

    // Aktionen
    @objc func einschalten() {
        var ziel = kanal
        if suchModus, let s = gewaehlt, let k = kanaele.first(where: { $0.tvhName == s.kanal }) { ziel = k }
        guard let k = ziel else { return }
        app?.spiele(k)
        app?.window.makeKeyAndOrderFront(nil)
    }
    @objc func aufnehmen() {
        guard let s = gewaehlt else { return }
        if s.dvrStatus == "recording" {
            frage(L("Aufnahme beenden?"), LF("„%@“ wird jetzt gestoppt. Was bisher aufgenommen wurde, bleibt erhalten.", s.titel),
                  ja: L("Beenden"), in: fenster) { [weak self] in
                tvhPost("api/dvr/entry/stop", ["uuid": s.dvrUuid]) { self?.nachAktion($0, L("Aufnahme beendet")) }
            }
        } else if !s.dvrUuid.isEmpty {
            frage(L("Geplante Aufnahme löschen?"), LF("„%@“ wird nicht aufgenommen.", s.titel), ja: L("Löschen"), in: fenster) { [weak self] in
                tvhPost("api/idnode/delete", ["uuid": s.dvrUuid]) { self?.nachAktion($0, L("Aufnahme gelöscht")) }
            }
        } else {
            // config_uuid leer = Standard-Aufnahmeprofil von tvheadend (ohne das Feld legt tvheadend nichts an)
            tvhPostAntwort("api/dvr/entry/create_by_event", ["event_id": String(s.id), "config_uuid": ""]) { [weak self] ok, text in
                guard let self = self else { return }
                if ok && text.contains("uuid") {
                    self.nachAktion(true, LF("Aufnahme geplant: %@", s.titel))
                } else {
                    self.nachAktion(false, "")
                    self.status.stringValue = L("tvheadend hat keine Aufnahme angelegt") + (text.isEmpty ? "." : LF(" (Antwort: %@)", String(text.prefix(80))))
                }
            }
        }
    }
    @objc func serie() {
        guard let s = gewaehlt else { return }
        frage(L("Serie aufnehmen?"), LF("tvheadend nimmt ab jetzt jede Folge von „%@“ auf diesem Sender auf. Verwalten lässt sich das in der tvheadend-Weboberfläche unter Videorekorder → Zeitgesteuerte Aufnahmen.", s.titel),
              ja: L("Serie aufnehmen"), in: fenster) { [weak self] in
            tvhPost("api/dvr/autorec/create_by_series", ["event_id": String(s.id), "config_uuid": ""]) { self?.nachAktion($0, LF("Serienaufnahme angelegt: %@", s.titel)) }
        }
    }
    @objc func erinnern() {
        guard let s = gewaehlt, let app = app else { return }
        let sendername = suchModus ? s.kanal : (kanal?.tvhName ?? s.kanal)
        app.erinnerungUmschalten(id: s.id, titel: s.titel, kanal: sendername, start: s.start) { [weak self] meldung in
            self?.status.stringValue = meldung
            self?.tabelle.reloadData()
            self?.aktualisiereKnoepfe()
        }
    }
    func nachAktion(_ ok: Bool, _ meldung: String) {
        status.stringValue = ok ? meldung : L("Das hat nicht geklappt – fehlt dem tvheadend-Benutzer das Aufnahme-Recht?")
        // tvheadend braucht einen Moment, bis die Änderung im EPG steht
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.neuLaden() }
        app?.aufnahmenNeuLaden()
    }
}

// Durchsichtige Fläche über dem Bild im Bild-in-Bild-Modus: Ziehen verschiebt das Fenster,
// Doppelklick holt das große Fenster zurück, Scrollen ändert die Lautstärke
final class ZiehFlaeche: NSView {
    var doppelklick: (() -> Void)?
    var scrollen: ((CGFloat) -> Void)?
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 { doppelklick?() } else { window?.performDrag(with: event) }
    }
    override func scrollWheel(with event: NSEvent) { scrollen?(event.scrollingDeltaY) }
}

// Eine fertige Aufnahme aus tvheadend
struct Aufnahme {
    let uuid: String
    let titel: String
    let untertitel: String
    let sender: String
    let start: Double
    let ende: Double
    var status: String = ""               // tvheadend: scheduled, recording, completed …
    var tvhPosition: Double = 0           // tvheadend „playposition“ in Sekunden (nutzt auch Kodi)
    var tvhAnzahl: Int = 0                // tvheadend „playcount“: wie oft zu Ende geschaut
    var dauer: Double { max(0, ende - start) }
    var url: URL? { URL(string: "\(server)/dvrfile/\(uuid)") }
    var urlMitAnmeldung: URL? {
        guard let u = url else { return nil }
        guard !benutzer.isEmpty, var c = URLComponents(url: u, resolvingAgainstBaseURL: false) else { return u }
        c.user = benutzer
        c.password = Schluesselbund.lesen()
        return c.url ?? u
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSToolbarDelegate, NSWindowDelegate, VLCMediaPlayerDelegate,
                         NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate, NSMenuDelegate,
                         UNUserNotificationCenterDelegate {
    var window: NSWindow!
    // Bild-in-Bild
    var miniModus = false
    var vorMini: (rahmen: NSRect, senderleiste: Bool)?
    let ziehFlaeche = ZiehFlaeche()
    let pipKnopf = NSButton(title: "", target: nil, action: nil)
    var miniItem: NSMenuItem!
    var aufnahmenTimer: Timer?
    // Senderlogos, Tonspuren, Medientasten, Wachhalten
    var logos: [String: NSImage] = [:]       // kanalID → Logo
    var logosLaden: Set<String> = []
    var logoUpdateGeplant = false
    let spurKnopf = NSButton(title: "", target: nil, action: nil)
    let tonspurMenue = NSMenu(title: "")
    let untertitelMenue = NSMenu(title: "")
    var logosItem: NSMenuItem!
    var wachToken: NSObjectProtocol?
    var fortsetzenBei: Double?                // Sekunden, ab denen eine Aufnahme weiterläuft
    var standTakt = 0
    var gewaehlteTonspur: String?             // gilt bis zum nächsten Senderwechsel
    var gewaehlteUntertitel: String?
    let wachKnopf = NSButton(title: "", target: nil, action: nil)
    var wachItem: NSMenuItem!
    let videoView = NSView()
    let player = VLCMediaPlayer()
    var segment: NSSegmentedControl?
    var weitereMenue: NSPopUpButton?
    var kanaele: [Sender] = []
    // Aufnahmen
    var aufnahme: Aufnahme?               // gesetzt, solange eine Aufnahme läuft
    var aufnahmeMedia: VLCMedia?
    var aufnahmen: [Aufnahme] = []
    var aufnahmenGefiltert: [Aufnahme] = []
    var aufnahmenFenster: NSPanel?
    var aufnahmenTabelle: NSTableView?
    var aufnahmenSuche: NSSearchField?
    var aufnahmenStatus: NSTextField?
    var aufnahmenArt: NSSegmentedControl?
    var aufnahmenAbspielen: NSButton?
    lazy var programm = Programm(app: self)
    var startAusstehend = false           // alle Kanäle aus der tvheadend-Playlist
    var senderMenu = NSMenu(title: L("Sender"))
    var favoriten: [Sender] {
        get {
            guard let arr = defaults.array(forKey: "favoriten") as? [[String: String]] else { return [] }
            return arr.compactMap { d in
                guard let k = d["kanal"], let n = d["name"] else { return nil }
                let tvh = d["tvh"] ?? n
                return Sender(id: "k" + k, name: n == tvh ? kurzname(n) : n, tvhName: tvh, kanalID: k, taste: "")
            }
        }
        set {
            defaults.set(newValue.map { ["kanal": $0.kanalID, "name": $0.name, "tvh": $0.tvhName] }, forKey: "favoriten")
        }
    }
    var weitereSender: [Sender] {
        let f = Set(favoriten.map { $0.kanalID })
        return kanaele.filter { !f.contains($0.kanalID) }
    }
    var alleSender: [Sender] { favoriten + weitereSender }
    let jetztLabel = NSTextField(labelWithString: "")
    let zeitLabel = NSTextField(labelWithString: "")
    let spur = NSView()
    let fuellung = NSView()
    var fuellBreite: NSLayoutConstraint?
    var zeitText = ""
    var danachText = ""
    let infoLeiste = NSVisualEffectView()
    let leisteH: CGFloat = 42
    // Timeshift: wie weit wir hinter live sind
    let liveKnopf = NSButton(title: "", target: nil, action: nil)
    let pauseKnopf = NSButton(title: "", target: nil, action: nil)
    let obenKnopf = NSButton(title: "", target: nil, action: nil)
    let puffer = Puffer()
    let liveGrenze: Double = 4        // bis zu 4 s Versatz gilt als live
    var pausiert = false
    var aufholen = false
    var tsTimer: Timer?
    var pauseItem: NSMenuItem!
    var aufholItem: NSMenuItem!
    var videoUnten: NSLayoutConstraint?
    var videoUntenOhneLeiste: NSLayoutConstraint?
    var infoItem: NSMenuItem!
    var sendungStart: Double = 0
    var sendungEnde: Double = 0
    var regler: NSSlider?
    var tonKnopf: NSButton?
    var stummItem: NSMenuItem!
    var stumm = false
    var vordergrundItem: NSMenuItem!
    var senderItems: [NSMenuItem] = []
    var epgTimer: Timer?
    var neuVersuchGeplant = false
    let defaults = UserDefaults.standard

    var sender: Sender {
        get {
            if let k = defaults.string(forKey: "senderKanal") {
                if let s = alleSender.first(where: { $0.kanalID == k }) { return s }
                // zuletzt gesehener Sender, auch bevor die Playlist geladen ist
                let name = defaults.string(forKey: "senderName") ?? L("Sender")
                return Sender(id: "k" + k, name: name, tvhName: name, kanalID: k, taste: "")
            }
            return favoriten.first ?? kanaele.first ?? Sender.leer
        }
        set {
            defaults.set(newValue.id, forKey: "sender")
            defaults.set(newValue.tvhName, forKey: "senderName")
            defaults.set(newValue.kanalID, forKey: "senderKanal")
        }
    }
    // Lautstärke 0–150 (100 = normal), wird gespeichert
    var lautstaerke: Int {
        get { defaults.object(forKey: "lautstaerke") == nil ? 100 : defaults.integer(forKey: "lautstaerke") }
        set { defaults.set(max(0, min(150, newValue)), forKey: "lautstaerke") }
    }
    var infoAn: Bool {
        get { defaults.object(forKey: "infoAn") == nil ? true : defaults.bool(forKey: "infoAn") }
        set { defaults.set(newValue, forKey: "infoAn") }
    }
    var immerOben: Bool {
        get { defaults.bool(forKey: "immerOben") }
        set { defaults.set(newValue, forKey: "immerOben") }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        videoView.wantsLayer = true
        videoView.layer?.backgroundColor = NSColor.black.cgColor
        player.drawable = videoView
        player.delegate = self

        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 800, height: 450),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered, defer: false)
        window.title = "Flimmerkiste"
        window.contentView = baueInhalt()
        window.backgroundColor = .black
        window.minSize = NSSize(width: 320, height: 180)
        window.delegate = self
        window.center()
        window.setFrameAutosaveName("FlimmerkisteFenster")
        window.collectionBehavior = [.fullScreenPrimary]

        let toolbar = NSToolbar(identifier: "FlimmerkisteLeiste")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        toolbar.allowsUserCustomization = false
        window.toolbar = toolbar
        if #available(macOS 11.0, *) { window.toolbarStyle = .unifiedCompact }
        window.titleVisibility = .hidden

        baueMenue()
        richteMedientastenEin()
        UNUserNotificationCenter.current().delegate = self
        // Nach dem Ruhezustand ist die Verbindung zu tvheadend weg – live sauber neu starten
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self = self, !server.isEmpty else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                if self.aufnahme == nil { self.spiele(self.sender) }
                self.ladePlaylist()
            }
        }
        raeumeErinnerungenAuf()
        aufnahmenTimer = Timer.scheduledTimer(withTimeInterval: 180, repeats: true) { [weak self] _ in self?.pruefeFertigeAufnahmen() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in self?.pruefeFertigeAufnahmen() }
        setzeVordergrund(immerOben)
        if server.isEmpty {
            // erster Start: nach dem Server fragen
            zeige(L("Kein tvheadend-Server eingestellt – ⌘, drücken"))
            DispatchQueue.main.async { self.serverEinstellen() }
        } else {
            ladePlaylist()
            spiele(sender)
        }

        // Leertaste und Pfeiltasten direkt abfangen
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self = self, e.window === self.window else { return e }
            let mods = e.modifierFlags.intersection([.command, .option, .control, .shift])
            let shift = mods == .shift
            guard mods.isEmpty || shift else { return e }
            switch e.keyCode {
            case 49 where !shift: self.pauseWeiter()                  // Leertaste
            case 123: shift ? self.zurueck60() : self.zurueck10()    // ←  (⇧ = 1 min)
            case 124: shift ? self.vor60() : self.vor10()            // →  (⇧ = 1 min)
            default: return e
            }
            return nil
        }
        tsTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.tsTakt() }
        epgTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            // Sendung vorbei → neu holen, sonst nur Fortschritt aktualisieren
            if Date().timeIntervalSince1970 >= self.sendungEnde { self.ladeEPG() } else { self.zeigeFortschritt() }
        }

        window.makeKeyAndOrderFront(nil)
        // höchstens einmal am Tag still nach einer neuen Version schauen
        let letzte = defaults.double(forKey: "updateGeprueft")
        if Date().timeIntervalSince1970 - letzte > 24 * 3600 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in self?.pruefeUpdate(stumm: true) }
        }
        NSApp.activate(ignoringOtherApps: true)
        window.contentView?.layoutSubtreeIfNeeded()
        passeFensterAn(animiert: false)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ notification: Notification) {
        // Beim Beenden im Bild-in-Bild die große Fenstergröße merken, nicht die kleine
        if miniModus, let r = vorMini?.rahmen { window.setFrame(r, display: false) }
        if aufnahme != nil { merkeStand(endgueltig: true) }
        player.stop(); puffer.stoppe(); aktualisiereWachhalten(aus: true)
        // Gesehen-Stand noch an tvheadend schicken, bevor die App weg ist (höchstens 2 s warten)
        let bis = Date().addingTimeInterval(2)
        while offeneAnfragen > 0 && Date() < bis { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
    }

    // MARK: Wiedergabe
    func spiele(_ s: Sender) {
        guard !s.kanalID.isEmpty, !server.isEmpty else {
            player.stop()
            zeige(server.isEmpty ? L("Kein tvheadend-Server eingestellt – ⌘, drücken") : L("Keine Sender gefunden"))
            return
        }
        if aufnahme != nil { merkeStand(endgueltig: true) }
        sender = s
        aufnahme = nil
        gewaehlteTonspur = nil; gewaehlteUntertitel = nil
        player.stop()
        puffer.starte(s.url)
        spieleAb(sekundenZurueck: 0)

        for item in senderItems { item.state = (item.representedObject as? String == s.id) ? .on : .off }
        markiereAuswahl()
        window.title = "\(s.name) live"
        zeige("")
        sendungEnde = 0
        ladeEPG()
    }
    func spieleAb(sekundenZurueck: Double) {
        player.stop()
        // Falls der lokale Puffer-Server nicht läuft, direkt von tvheadend abspielen
        let quelle = puffer.port == 0 ? sender.urlMitAnmeldung : puffer.adresse(sekundenZurueck: sekundenZurueck)
        let media = VLCMedia(url: quelle)
        media.addOption(":network-caching=800")
        media.addOption(":deinterlace=1")
        media.addOption(":deinterlace-mode=yadif")
        player.media = media
        player.rate = 1
        aufholen = false
        pausiert = false
        player.play()
        zeigeVersatz()
    }

    // Bricht die Wiedergabe ab, an derselben Stelle neu ansetzen
    func mediaPlayerStateChanged(_ aNotification: Notification) {
        let st = player.state
        if st == .playing || st == .buffering { wendeLautstaerkeAn() }
        if st == .playing {
            // Spuren sind erst kurz nach dem Start bekannt
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.stelleSpurenWiederHer() }
        }
        aktualisiereWachhalten()
        aktualisiereNowPlaying()
        if aufnahme != nil {
            if st == .playing, let p = fortsetzenBei {
                // dort weitermachen, wo man aufgehört hat
                fortsetzenBei = nil
                let gesamt = gesamtLaenge()
                if gesamt > 0 {
                    player.position = Float(p / gesamt)
                    zeigeHinweisText(LF("Fortgesetzt bei %@", dauerText(p)))
                }
            }
            if st == .ended { pausiert = true; zeigeVersatz(); merkeStand(endgueltig: true, zuEnde: true) }
            if st == .error { zeige(L("⚠︎ Aufnahme lässt sich nicht abspielen")) }
            return
        }
        if st == .error || st == .ended {
            guard !neuVersuchGeplant else { return }
            neuVersuchGeplant = true
            let zurueck = puffer.status().versatz
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                guard let self = self else { return }
                self.neuVersuchGeplant = false
                self.spieleAb(sekundenZurueck: zurueck)
            }
        }
    }

    // MARK: Timeshift (Puffer auf dem Mac)
    @objc func pauseWeiter() {
        if pausiert { player.play() } else { aufholen = false; player.rate = 1; player.pause() }
        pausiert.toggle()
        zeigeVersatz()
        aktualisiereNowPlaying()
        aktualisiereWachhalten()
    }
    @objc func zuLive() {
        if aufnahme != nil { spiele(sender); aufnahmeMedia = nil; return }
        spieleAb(sekundenZurueck: 0)
    }
    @objc func aufholenUmschalten() {
        if aufnahme != nil {                     // bei Aufnahmen: einfach schneller abspielen
            aufholen.toggle()
            player.rate = aufholen ? 1.5 : 1
            zeigeVersatz()
            return
        }
        guard !pausiert, puffer.status().versatz > liveGrenze else { return }
        aufholen.toggle()
        player.rate = aufholen ? 1.5 : 1
        zeigeVersatz()
    }
    func springe(_ sekunden: Double) {
        if aufnahme != nil {
            if sekunden > 0 { player.jumpForward(Int32(sekunden)) } else { player.jumpBackward(Int32(-sekunden)) }
            zeigeVersatz()
            return
        }
        let st = puffer.status()
        let ziel = min(st.puffer, max(0, st.versatz - sekunden))
        if ziel < liveGrenze { zuLive() } else { spieleAb(sekundenZurueck: ziel) }
    }
    @objc func zurueck10() { springe(-10) }
    @objc func vor10() { springe(10) }
    @objc func zurueck60() { springe(-60) }
    @objc func vor60() { springe(60) }
    func tsTakt() {
        if aufnahme != nil {
            zeigeVersatz(); zeigeFortschritt()
            standTakt += 1
            if standTakt % 10 == 0 { merkeStand(endgueltig: false) }   // alle 10 s lokal merken
            return
        }
        if aufholen && puffer.status().versatz <= liveGrenze { aufholen = false; player.rate = 1 }
        zeigeVersatz()
    }
    func zeigeVersatz() {
        let st = puffer.status()
        let attr: [NSAttributedString.Key: Any]
        let text: String
        if aufnahme != nil {
            text = (pausiert ? "⏸" : (aufholen ? "⏩" : "▶︎")) + L(" AUFNAHME")
            attr = [.foregroundColor: NSColor.systemOrange, .font: NSFont.boldSystemFont(ofSize: 10)]
        } else if st.versatz <= liveGrenze && !pausiert {
            text = "● LIVE"
            attr = [.foregroundColor: NSColor.systemRed, .font: NSFont.boldSystemFont(ofSize: 10)]
        } else {
            let sek = Int(st.versatz.rounded())
            let zeit = String(format: "−%d:%02d", sek / 60, sek % 60)
            let zeichen = pausiert ? "⏸" : (aufholen ? "⏩" : "↺")
            text = "\(zeichen) \(zeit)  LIVE"
            attr = [.foregroundColor: NSColor.secondaryLabelColor, .font: NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .semibold)]
        }
        liveKnopf.attributedTitle = NSAttributedString(string: text, attributes: attr)
        pauseKnopf.image = NSImage(systemSymbolName: pausiert ? "play.fill" : "pause.fill",
                                   accessibilityDescription: pausiert ? L("Weiter") : L("Pause"))
        pauseKnopf.toolTip = pausiert ? L("Weiter (Leertaste)") : L("Pause (Leertaste)")
        let min = Int(st.puffer / 60)
        liveKnopf.toolTip = aufnahme != nil ? L("Zurück zum Live-Fernsehen (⌘L)") : LF("Zurück zu live (⌘L) – Puffer: %ld min", min)
        pauseItem?.title = pausiert ? L("Weiter  (Leertaste)") : L("Pause  (Leertaste)")
        aufholItem?.state = aufholen ? .on : .off
    }

    // MARK: Senderlogos
    var logosAn: Bool {
        get { defaults.object(forKey: "logosAn") == nil ? true : defaults.bool(forKey: "logosAn") }
        set { defaults.set(newValue, forKey: "logosAn") }
    }
    @objc func umschaltenLogos() {
        logosAn.toggle()
        logosItem.state = logosAn ? .on : .off
        baueSegmente()
    }
    func ladeLogos() {
        for k in kanaele where !k.logo.isEmpty && logos[k.kanalID] == nil && !logosLaden.contains(k.kanalID) {
            guard let u = URL(string: k.logo) else { continue }
            logosLaden.insert(k.kanalID)
            netz.dataTask(with: u) { [weak self] data, _, _ in
                guard let data = data, let bild = NSImage(data: data), bild.size.height > 0 else {
                    DispatchQueue.main.async { self?.logosLaden.remove(k.kanalID) }   // beim nächsten Laden noch mal versuchen
                    return
                }
                DispatchQueue.main.async {
                    self?.logos[k.kanalID] = bild
                    self?.logoUpdatePlanen()
                }
            }.resume()
        }
    }
    // viele Logos kommen fast gleichzeitig – Leiste und Menüs nur einmal neu aufbauen
    func logoUpdatePlanen() {
        guard !logoUpdateGeplant else { return }
        logoUpdateGeplant = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            guard let self = self else { return }
            self.logoUpdateGeplant = false
            self.baueSegmente()
            self.fuelleWeitere()
            self.aktualisiereNowPlaying()
        }
    }
    func logo(_ kanalID: String, hoehe: CGFloat) -> NSImage? {
        // Favoriten aus den Einstellungen kennen ihr Logo nicht – über die Kanal-ID nachschlagen
        guard let original = logos[kanalID], original.size.height > 0, let kopie = original.copy() as? NSImage else { return nil }
        let breite = min(hoehe * 4, original.size.width * hoehe / original.size.height)
        kopie.size = NSSize(width: breite, height: hoehe)
        return kopie
    }

    // MARK: Tonspur und Untertitel
    func spuren(ton: Bool) -> [(Int32, String)] {
        let namen = ((ton ? player.audioTrackNames : player.videoSubTitlesNames) as? [String]) ?? []
        let nummern = ((ton ? player.audioTrackIndexes : player.videoSubTitlesIndexes) as? [NSNumber]) ?? []
        return zip(nummern, namen).map { (nr, name) in (Int32(nr.intValue), nr.intValue < 0 ? L("Aus") : name) }
    }
    func fuelleSpuren(_ menue: NSMenu, ton: Bool) {
        let aktuell = ton ? player.currentAudioTrackIndex : player.currentVideoSubTitleIndex
        let liste = spuren(ton: ton)
        if liste.isEmpty {
            let leer = NSMenuItem(title: L("Keine vorhanden"), action: nil, keyEquivalent: "")
            leer.isEnabled = false
            menue.addItem(leer)
        }
        for (nummer, name) in liste {
            let item = NSMenuItem(title: name, action: ton ? #selector(tonspurGewaehlt(_:)) : #selector(untertitelGewaehlt(_:)), keyEquivalent: "")
            item.target = self
            item.tag = Int(nummer)
            item.state = nummer == aktuell ? .on : .off
            menue.addItem(item)
        }
    }
    func menuNeedsUpdate(_ menu: NSMenu) {
        if menu === tonspurMenue || menu === untertitelMenue {
            menu.removeAllItems()
            fuelleSpuren(menu, ton: menu === tonspurMenue)
        }
    }
    @objc func spurMenueZeigen() {
        let m = NSMenu()
        let t = NSMenuItem(title: L("Tonspur"), action: nil, keyEquivalent: ""); t.isEnabled = false
        m.addItem(t)
        fuelleSpuren(m, ton: true)
        m.addItem(.separator())
        let u = NSMenuItem(title: L("Untertitel"), action: nil, keyEquivalent: ""); u.isEnabled = false
        m.addItem(u)
        fuelleSpuren(m, ton: false)
        m.popUp(positioning: nil, at: NSPoint(x: 0, y: spurKnopf.bounds.height + 4), in: spurKnopf)
    }
    @objc func tonspurGewaehlt(_ item: NSMenuItem) {
        player.currentAudioTrackIndex = Int32(item.tag)
        gewaehlteTonspur = item.title
    }
    @objc func untertitelGewaehlt(_ item: NSMenuItem) {
        player.currentVideoSubTitleIndex = Int32(item.tag)
        gewaehlteUntertitel = item.title
    }
    // Nach einem Sprung im Timeshift startet VLC neu – die gewählten Spuren (gleicher Name) wieder einstellen
    func stelleSpurenWiederHer() {
        if let name = gewaehlteTonspur, let t = spuren(ton: true).first(where: { $0.1 == name }),
           player.currentAudioTrackIndex != t.0 {
            player.currentAudioTrackIndex = t.0
        }
        if let name = gewaehlteUntertitel, let t = spuren(ton: false).first(where: { $0.1 == name }),
           player.currentVideoSubTitleIndex != t.0 {
            player.currentVideoSubTitleIndex = t.0
        }
    }

    // MARK: Medientasten und Kontrollzentrum
    func richteMedientastenEin() {
        let c = MPRemoteCommandCenter.shared()
        c.togglePlayPauseCommand.addTarget { [weak self] _ in self?.pauseWeiter(); return .success }
        c.playCommand.addTarget { [weak self] _ in
            if self?.pausiert == true { self?.pauseWeiter() }
            return .success
        }
        c.pauseCommand.addTarget { [weak self] _ in
            if self?.pausiert == false { self?.pauseWeiter() }
            return .success
        }
        c.nextTrackCommand.addTarget { [weak self] _ in self?.naechsterSender(); return .success }
        c.previousTrackCommand.addTarget { [weak self] _ in self?.vorigerSender(); return .success }
        c.skipForwardCommand.preferredIntervals = [10]
        c.skipForwardCommand.addTarget { [weak self] _ in self?.vor10(); return .success }
        c.skipBackwardCommand.preferredIntervals = [10]
        c.skipBackwardCommand.addTarget { [weak self] _ in self?.zurueck10(); return .success }
    }
    func aktualisiereNowPlaying() {
        let titel = jetztLabel.stringValue
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: titel.isEmpty ? (aufnahme?.titel ?? sender.name) : titel,
            MPMediaItemPropertyArtist: aufnahme?.sender ?? sender.name,
            MPNowPlayingInfoPropertyIsLiveStream: aufnahme == nil,
            MPNowPlayingInfoPropertyPlaybackRate: pausiert ? 0.0 : Double(player.rate),
        ]
        if aufnahme == nil, let bild = logo(sender.kanalID, hoehe: 256) {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: bild.size) { _ in bild }
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        MPNowPlayingInfoCenter.default().playbackState = pausiert ? .paused : .playing
    }

    // MARK: Bildschirm wach halten, solange etwas läuft
    var wachHalten: Bool {
        get { defaults.object(forKey: "wachHalten") == nil ? true : defaults.bool(forKey: "wachHalten") }
        set { defaults.set(newValue, forKey: "wachHalten") }
    }
    @objc func umschaltenWachHalten() {
        wachHalten.toggle()
        zeigeWachHalten()
        aktualisiereWachhalten()
    }
    func zeigeWachHalten() {
        wachKnopf.image = NSImage(systemSymbolName: wachHalten ? "cup.and.saucer.fill" : "cup.and.saucer",
                                  accessibilityDescription: L("Bildschirm wach halten"))
        wachKnopf.contentTintColor = wachHalten ? .controlAccentColor : .secondaryLabelColor
        wachKnopf.toolTip = wachHalten ? L("Bildschirm wach halten: an") : L("Bildschirm wach halten: aus")
        wachItem?.state = wachHalten ? .on : .off
    }
    func aktualisiereWachhalten(aus: Bool = false) {
        let st = player.state
        let laeuft = !aus && wachHalten && !pausiert && (st == .playing || st == .buffering || st == .opening)
        if laeuft && wachToken == nil {
            wachToken = ProcessInfo.processInfo.beginActivity(options: [.idleDisplaySleepDisabled, .userInitiated],
                                                              reason: "Flimmerkiste zeigt Fernsehen")
        } else if !laeuft, let t = wachToken {
            ProcessInfo.processInfo.endActivity(t)
            wachToken = nil
        }
    }

    // MARK: Lautstärke
    func wendeLautstaerkeAn() {
        player.audio?.volume = Int32(stumm ? 0 : lautstaerke)
        regler?.integerValue = lautstaerke
        let symbol: String
        if stumm || lautstaerke == 0 { symbol = "speaker.slash.fill" }
        else if lautstaerke < 50 { symbol = "speaker.wave.1.fill" }
        else if lautstaerke < 100 { symbol = "speaker.wave.2.fill" }
        else { symbol = "speaker.wave.3.fill" }
        tonKnopf?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: L("Ton"))
        stummItem?.state = stumm ? .on : .off
    }
    @objc func reglerBewegt(_ r: NSSlider) {
        lautstaerke = r.integerValue
        stumm = false
        wendeLautstaerkeAn()
    }
    @objc func stummSchalten() { stumm.toggle(); wendeLautstaerkeAn() }
    @objc func lauter() { lautstaerke += 10; stumm = false; wendeLautstaerkeAn() }
    @objc func leiser() { lautstaerke -= 10; wendeLautstaerkeAn() }

    // MARK: Was läuft gerade (tvheadend-EPG)
    func ladeEPG() {
        guard aufnahme == nil else { return }
        let s = sender
        guard var c = URLComponents(string: "\(server)/api/epg/events/grid") else { return }
        c.queryItems = [URLQueryItem(name: "channel", value: s.tvhName), URLQueryItem(name: "limit", value: "3")]
        c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")   // „+“ wörtlich (z. B. ANIXE+)
        guard let url = c.url else { return }
        netz.dataTask(with: url) { [weak self] data, _, _ in
            guard let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let eintraege = json["entries"] as? [[String: Any]] else { return }
            let jetzt = Date().timeIntervalSince1970
            let aktuell = eintraege.first {
                let start = ($0["start"] as? NSNumber)?.doubleValue ?? 0
                let ende = ($0["stop"] as? NSNumber)?.doubleValue ?? 0
                return start <= jetzt && jetzt < ende
            } ?? eintraege.first
            guard let e = aktuell, let titel = e["title"] as? String else { return }
            let start = (e["start"] as? NSNumber)?.doubleValue ?? 0
            let ende = (e["stop"] as? NSNumber)?.doubleValue ?? 0
            let f = DateFormatter(); f.dateFormat = "HH:mm"
            var danach = ""
            let zeit = start > 0 && ende > 0
                ? "\(f.string(from: Date(timeIntervalSince1970: start)))–\(f.string(from: Date(timeIntervalSince1970: ende)))" : ""
            // was danach kommt
            if let i = eintraege.firstIndex(where: { ($0["start"] as? NSNumber)?.doubleValue == start }),
               i + 1 < eintraege.count, let naechste = eintraege[i + 1]["title"] as? String {
                danach = naechste
            }
            DispatchQueue.main.async {
                guard let self = self, self.sender.id == s.id, self.aufnahme == nil else { return }
                self.sendungStart = start
                self.sendungEnde = ende
                self.zeige(titel, zeit: zeit, danach: danach, tip: (e["subtitle"] as? String) ?? titel)
            }
        }.resume()
    }

    func zeige(_ text: String, zeit: String = "", danach: String = "", tip: String? = nil) {
        jetztLabel.stringValue = text
        jetztLabel.toolTip = tip ?? text
        zeitText = zeit
        danachText = danach
        zeigeFortschritt()
        aktualisiereNowPlaying()
    }
    func zeigeFortschritt() {
        if let a = aufnahme {
            // Aufnahme: Position / Gesamtlänge
            let laenge = Double(aufnahmeMedia?.length.intValue ?? 0) / 1000
            let gesamt = laenge > 0 ? laenge : a.dauer
            let pos = Double(player.position) * gesamt
            fuellBreite?.constant = gesamt > 0 ? (infoLeiste.bounds.width * CGFloat(max(0, min(1, pos / gesamt)))).rounded() : 0
            let f = DateFormatter(); f.locale = gebietsschema; f.dateStyle = .short; f.timeStyle = .short
            var teile = [a.sender, f.string(from: Date(timeIntervalSince1970: a.start)), "\(dauerText(pos)) / \(dauerText(gesamt))"]
            if !a.untertitel.isEmpty { teile.insert(a.untertitel, at: 0) }
            zeitLabel.stringValue = teile.filter { !$0.isEmpty }.joined(separator: "  ·  ")
            return
        }
        let jetzt = Date().timeIntervalSince1970
        var teile: [String] = []
        if !zeitText.isEmpty { teile.append(zeitText) }
        if sendungEnde > sendungStart, sendungStart > 0 {
            let f = max(0, min(1, (jetzt - sendungStart) / (sendungEnde - sendungStart)))
            fuellBreite?.constant = (infoLeiste.bounds.width * f).rounded()
            let rest = Int(((sendungEnde - jetzt) / 60).rounded(.up))
            if rest > 0 { teile.append(LF("noch %ld min", rest)) }
        } else {
            fuellBreite?.constant = 0
        }
        if !danachText.isEmpty { teile.append(L("danach: ") + danachText) }
        zeitLabel.stringValue = teile.joined(separator: "  ·  ")
    }
    func windowDidResize(_ notification: Notification) { zeigeFortschritt() }
    func dauerText(_ s: Double) -> String {
        let t = Int(max(0, s))
        return t >= 3600 ? String(format: "%d:%02d:%02d", t / 3600, t / 60 % 60, t % 60) : String(format: "%d:%02d", t / 60, t % 60)
    }

    // MARK: Aufnahmen aus tvheadend
    @objc func aufnahmenZeigen() {
        if aufnahmenFenster == nil { baueAufnahmenFenster() }
        aufnahmenFenster?.makeKeyAndOrderFront(nil)
        ladeAufnahmen()
    }
    func baueAufnahmenFenster() {
        let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 620, height: 420),
                        styleMask: [.titled, .closable, .resizable, .utilityWindow], backing: .buffered, defer: false)
        p.title = L("Aufnahmen")
        p.isFloatingPanel = true
        p.hidesOnDeactivate = false
        p.setFrameAutosaveName("FlimmerkisteAufnahmen")
        p.minSize = NSSize(width: 420, height: 240)

        let art = NSSegmentedControl(labels: [L("Fertig"), L("Geplant")], trackingMode: .selectOne,
                                     target: self, action: #selector(ladeAufnahmenKnopf))
        art.selectedSegment = 0
        art.translatesAutoresizingMaskIntoConstraints = false
        let suche = NSSearchField()
        suche.placeholderString = L("Aufnahmen durchsuchen")
        suche.delegate = self
        suche.translatesAutoresizingMaskIntoConstraints = false

        let tabelle = NSTableView()
        tabelle.usesAlternatingRowBackgroundColors = true
        tabelle.style = .inset
        tabelle.rowHeight = 22
        tabelle.allowsMultipleSelection = false
        for (id, titel, breite) in [("stand", "", 46.0), ("titel", L("Titel"), 260.0), ("sender", L("Sender"), 110.0), ("datum", L("Datum"), 110.0), ("dauer", L("Dauer"), 60.0)] {
            let spalte = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(id))
            spalte.title = titel
            spalte.width = CGFloat(breite)
            tabelle.addTableColumn(spalte)
        }
        tabelle.dataSource = self
        tabelle.delegate = self
        tabelle.target = self
        tabelle.doubleAction = #selector(aufnahmeDoppelklick)
        let kontext = NSMenu()
        kontext.addItem(withTitle: L("Als gesehen markieren"), action: #selector(alsGesehen), keyEquivalent: "")
        kontext.addItem(withTitle: L("Als ungesehen markieren"), action: #selector(alsUngesehen), keyEquivalent: "")
        for i in kontext.items { i.target = self }
        tabelle.menu = kontext

        let scroll = NSScrollView()
        scroll.documentView = tabelle
        scroll.hasVerticalScroller = true
        scroll.translatesAutoresizingMaskIntoConstraints = false

        let status = NSTextField(labelWithString: "")
        status.font = NSFont.systemFont(ofSize: 11)
        status.textColor = .secondaryLabelColor
        status.translatesAutoresizingMaskIntoConstraints = false

        let abspielen = NSButton(title: L("Abspielen"), target: self, action: #selector(aufnahmeDoppelklick))
        abspielen.keyEquivalent = "\r"
        abspielen.translatesAutoresizingMaskIntoConstraints = false
        let neu = NSButton(title: L("Löschen …"), target: self, action: #selector(aufnahmeLoeschen))
        neu.translatesAutoresizingMaskIntoConstraints = false

        let v = NSView()
        for x in [art, suche, scroll, status, abspielen, neu] as [NSView] { v.addSubview(x) }
        NSLayoutConstraint.activate([
            art.topAnchor.constraint(equalTo: v.topAnchor, constant: 10),
            art.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: 12),
            suche.centerYAnchor.constraint(equalTo: art.centerYAnchor),
            suche.leadingAnchor.constraint(equalTo: art.trailingAnchor, constant: 10),
            suche.trailingAnchor.constraint(equalTo: v.trailingAnchor, constant: -12),
            scroll.topAnchor.constraint(equalTo: suche.bottomAnchor, constant: 8),
            scroll.leadingAnchor.constraint(equalTo: v.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: v.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: abspielen.topAnchor, constant: -10),
            status.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: 14),
            status.centerYAnchor.constraint(equalTo: abspielen.centerYAnchor),
            neu.trailingAnchor.constraint(equalTo: abspielen.leadingAnchor, constant: -8),
            neu.centerYAnchor.constraint(equalTo: abspielen.centerYAnchor),
            abspielen.trailingAnchor.constraint(equalTo: v.trailingAnchor, constant: -12),
            abspielen.bottomAnchor.constraint(equalTo: v.bottomAnchor, constant: -12),
        ])
        p.contentView = v
        p.center()
        aufnahmenFenster = p
        aufnahmenTabelle = tabelle
        aufnahmenSuche = suche
        aufnahmenStatus = status
        aufnahmenArt = art
        aufnahmenAbspielen = abspielen
    }
    func aufnahmenNeuLaden() { if aufnahmenFenster?.isVisible == true { ladeAufnahmen() } }
    @objc func programmZeigen() { programm.zeige(kanal: aufnahme == nil ? sender : nil) }
    @objc func aufnahmeLoeschen() {
        guard let t = aufnahmenTabelle, t.selectedRow >= 0, t.selectedRow < aufnahmenGefiltert.count else { return }
        let a = aufnahmenGefiltert[t.selectedRow]
        let f = aufnahmenFenster
        let fertig: (Bool) -> Void = { [weak self] ok in
            self?.aufnahmenStatus?.stringValue = ok ? LF("Gelöscht: %@", a.titel) : L("Löschen hat nicht geklappt – fehlt das Aufnahme-Recht?")
            self?.ladeAufnahmen()
        }
        switch a.status {
        case "recording":
            frage(L("Aufnahme beenden?"), LF("„%@“ wird jetzt gestoppt. Was bisher aufgenommen wurde, bleibt erhalten.", a.titel), ja: L("Beenden"), in: f) {
                tvhPost("api/dvr/entry/stop", ["uuid": a.uuid], fertig: fertig)
            }
        case "scheduled", "":
            if aufnahmenArt?.selectedSegment == 1 {
                frage(L("Geplante Aufnahme löschen?"), LF("„%@“ wird nicht aufgenommen.", a.titel), ja: L("Löschen"), in: f) {
                    tvhPost("api/idnode/delete", ["uuid": a.uuid], fertig: fertig)
                }
                return
            }
            fallthrough
        default:
            frage(L("Aufnahme endgültig löschen?"), LF("„%@“ wird auf dem tvheadend-Server gelöscht. Das lässt sich nicht rückgängig machen.", a.titel),
                  ja: L("Löschen"), in: f) {
                tvhPost("api/dvr/entry/remove", ["uuid": a.uuid], fertig: fertig)
            }
        }
    }
    @objc func ladeAufnahmenKnopf() { ladeAufnahmen() }
    func ladeAufnahmen() {
        aufnahmenStatus?.stringValue = L("Lade Aufnahmen …")
        let geplant = aufnahmenArt?.selectedSegment == 1
        aufnahmenAbspielen?.isEnabled = !geplant
        guard let url = URL(string: "\(server)/api/dvr/entry/\(geplant ? "grid_upcoming" : "grid_finished")?limit=2000") else { return }
        netz.dataTask(with: url) { [weak self] data, antwort, _ in
            let code = (antwort as? HTTPURLResponse)?.statusCode ?? 0
            let json = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            let eintraege = (json?["entries"] as? [[String: Any]]) ?? []
            let liste: [Aufnahme] = eintraege.compactMap { e in
                guard let uuid = e["uuid"] as? String else { return nil }
                func txt(_ k: String) -> String { (e[k] as? String) ?? "" }
                func zahl(_ k: String) -> Double { (e[k] as? NSNumber)?.doubleValue ?? 0 }
                let titel = txt("disp_title").isEmpty ? L("(ohne Titel)") : txt("disp_title")
                let unter = txt("disp_subtitle").isEmpty ? txt("disp_extratext") : txt("disp_subtitle")
                let start = zahl("start_real") > 0 ? zahl("start_real") : zahl("start")
                let ende = zahl("stop_real") > 0 ? zahl("stop_real") : zahl("stop")
                return Aufnahme(uuid: uuid, titel: titel, untertitel: unter, sender: txt("channelname"),
                                start: start, ende: ende, status: txt("sched_status"),
                                tvhPosition: zahl("playposition"), tvhAnzahl: Int(zahl("playcount")))
            }.sorted { geplant ? $0.start < $1.start : $0.start > $1.start }
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.aufnahmen = liste
                self.filtereAufnahmen()
                if code != 200 {
                    self.aufnahmenStatus?.stringValue = code == 403 || code == 401
                        ? L("Kein Zugriff – der tvheadend-Benutzer braucht das Recht für Aufnahmen (DVR).")
                        : L("Aufnahmen konnten nicht geladen werden.")
                }
            }
        }.resume()
    }
    func controlTextDidChange(_ obj: Notification) { filtereAufnahmen() }
    func filtereAufnahmen() {
        let such = (aufnahmenSuche?.stringValue ?? "").lowercased()
        aufnahmenGefiltert = such.isEmpty ? aufnahmen : aufnahmen.filter {
            ($0.titel + " " + $0.untertitel + " " + $0.sender).lowercased().contains(such)
        }
        aufnahmenTabelle?.reloadData()
        let n = aufnahmenGefiltert.count
        aufnahmenStatus?.stringValue = n == 1 ? L("1 Aufnahme") : LF("%ld Aufnahmen", n)
    }
    func numberOfRows(in tableView: NSTableView) -> Int { aufnahmenGefiltert.count }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard let spalte = tableColumn, row < aufnahmenGefiltert.count else { return nil }
        let a = aufnahmenGefiltert[row]
        let id = spalte.identifier
        let feld = (tableView.makeView(withIdentifier: id, owner: self) as? NSTextField) ?? {
            let f = NSTextField(labelWithString: "")
            f.identifier = id
            f.lineBreakMode = .byTruncatingTail
            return f
        }()
        let df = DateFormatter(); df.locale = gebietsschema; df.dateStyle = .short; df.timeStyle = .short
        switch id.rawValue {
        case "titel":
            feld.stringValue = (a.status == "recording" ? "● " : "") + (a.untertitel.isEmpty ? a.titel : "\(a.titel) – \(a.untertitel)")
            feld.toolTip = feld.stringValue
        case "sender": feld.stringValue = a.sender
        case "datum": feld.stringValue = df.string(from: Date(timeIntervalSince1970: a.start))
        case "stand":
            let st = stand(a)
            if st.fertig {
                feld.stringValue = "✓"; feld.toolTip = L("Bereits gesehen")
            } else if st.pos > 30, a.dauer > 0 {
                feld.stringValue = "\(min(99, Int(st.pos / a.dauer * 100))) %"
                feld.toolTip = LF("Angefangen: %@ von %@", dauerText(st.pos), dauerText(a.dauer))
            } else {
                feld.stringValue = ""; feld.toolTip = nil
            }
            feld.alignment = .center
            feld.textColor = st.fertig ? .systemGreen : .controlAccentColor
            return feld
        default: feld.stringValue = "\(Int((a.dauer / 60).rounded())) min"
        }
        feld.textColor = id.rawValue == "titel" ? .labelColor : .secondaryLabelColor
        return feld
    }
    @objc func aufnahmeDoppelklick() {
        guard let t = aufnahmenTabelle else { return }
        let row = t.clickedRow >= 0 ? t.clickedRow : t.selectedRow
        guard row >= 0, row < aufnahmenGefiltert.count else { return }
        let a = aufnahmenGefiltert[row]
        // geplante Aufnahmen lassen sich erst abspielen, wenn sie laufen
        if aufnahmenArt?.selectedSegment == 1 && a.status != "recording" { return }
        spieleAufnahme(a)
    }
    func spieleAufnahme(_ a: Aufnahme) {
        if aufnahme != nil { merkeStand(endgueltig: true) }
        let st = stand(a)
        fortsetzenBei = (!st.fertig && st.pos > 30) ? st.pos : nil
        // Wenn der lokale Puffer-Server mit Anmeldung arbeitet, geht VLC mit Zugangsdaten direkt an tvheadend
        guard let u = a.urlMitAnmeldung else { return }
        puffer.stoppe()
        player.stop()
        aufnahme = a
        let media = VLCMedia(url: u)
        media.addOption(":network-caching=1500")
        media.addOption(":deinterlace=1")
        media.addOption(":deinterlace-mode=yadif")
        aufnahmeMedia = media
        player.media = media
        player.rate = 1
        aufholen = false
        pausiert = false
        player.play()
        segment?.selectedSegment = -1
        weitereMenue?.setTitle(L("Weitere"))
        window.title = a.titel + L(" – Aufnahme")
        sendungStart = 0; sendungEnde = 0
        zeige(a.titel, tip: a.untertitel.isEmpty ? a.titel : a.untertitel)
        zeigeVersatz()
        window.makeKeyAndOrderFront(nil)
    }

    // MARK: Gesehen / angefangen (lokal gemerkt und zu tvheadend übertragen, wie bei Kodi)
    var wiedergabeStand: [String: [String: Double]] {
        get { (defaults.dictionary(forKey: "aufnahmeStand") as? [String: [String: Double]]) ?? [:] }
        set { defaults.set(newValue, forKey: "aufnahmeStand") }
    }
    func stand(_ a: Aufnahme) -> (pos: Double, fertig: Bool) {
        if let d = wiedergabeStand[a.uuid] { return (d["pos"] ?? 0, (d["fertig"] ?? 0) > 0) }
        return (a.tvhPosition, a.tvhAnzahl > 0)
    }
    func gesamtLaenge() -> Double {
        let laenge = Double(aufnahmeMedia?.length.intValue ?? 0) / 1000
        return laenge > 0 ? laenge : (aufnahme?.dauer ?? 0)
    }
    func merkeStand(endgueltig: Bool, zuEnde: Bool = false) {
        guard let a = aufnahme else { return }
        let gesamt = gesamtLaenge()
        guard gesamt > 0 else { return }
        let pos = Double(player.position) * gesamt
        let fertig = zuEnde || pos > gesamt * 0.92 || stand(a).fertig && pos < 30
        setzeStand(a, pos: fertig ? 0 : pos, fertig: fertig, anTvheadend: endgueltig)
    }
    func setzeStand(_ a: Aufnahme, pos: Double, fertig: Bool, anTvheadend: Bool) {
        var w = wiedergabeStand
        w[a.uuid] = ["pos": pos, "fertig": fertig ? 1 : 0]
        wiedergabeStand = w
        guard anTvheadend else { return }
        // tvheadend speichert Position und „gesehen“ selbst – so sieht auch Kodi den Stand
        let knoten: [String: Any] = ["uuid": a.uuid, "playposition": Int(pos), "playcount": fertig ? max(1, a.tvhAnzahl) : 0]
        if let daten = try? JSONSerialization.data(withJSONObject: knoten), let json = String(data: daten, encoding: .utf8) {
            tvhPost("api/idnode/save", ["node": json]) { [weak self] _ in self?.aufnahmenNeuLaden() }
        }
    }
    func markierteAufnahme() -> Aufnahme? {
        guard let t = aufnahmenTabelle else { return nil }
        let row = t.clickedRow >= 0 ? t.clickedRow : t.selectedRow
        return row >= 0 && row < aufnahmenGefiltert.count ? aufnahmenGefiltert[row] : nil
    }
    @objc func alsGesehen() {
        guard let a = markierteAufnahme() else { return }
        setzeStand(a, pos: 0, fertig: true, anTvheadend: true)
        aufnahmenTabelle?.reloadData()
    }
    @objc func alsUngesehen() {
        guard let a = markierteAufnahme() else { return }
        setzeStand(a, pos: 0, fertig: false, anTvheadend: true)
        aufnahmenTabelle?.reloadData()
    }
    @objc func aufnahmeVonVorn() {
        guard aufnahme != nil else { return }
        player.position = 0
        if pausiert { pauseWeiter() }
    }
    // kurzer Hinweis in der Infoleiste (z. B. „Fortgesetzt bei 12:34“), danach wieder der Titel
    func zeigeHinweisText(_ text: String) {
        guard let a = aufnahme else { return }
        jetztLabel.stringValue = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
            guard let self = self, self.aufnahme?.uuid == a.uuid else { return }
            self.jetztLabel.stringValue = a.titel
        }
    }

    // MARK: Infoleiste unten
    func baueInhalt() -> NSView {
        infoLeiste.material = .titlebar
        infoLeiste.blendingMode = .withinWindow
        infoLeiste.state = .followsWindowActiveState

        // Zeile 1: LIVE-Anzeige + Sendungstitel, Zeile 2: Zeiten und was danach kommt
        jetztLabel.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        // Klick auf den Sendungstitel öffnet das Programm
        jetztLabel.addGestureRecognizer(NSClickGestureRecognizer(target: self, action: #selector(programmZeigen)))
        jetztLabel.textColor = .labelColor
        zeitLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .regular)
        zeitLabel.textColor = .secondaryLabelColor
        for l in [jetztLabel, zeitLabel] {
            l.lineBreakMode = .byTruncatingTail
            l.translatesAutoresizingMaskIntoConstraints = false
            l.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            infoLeiste.addSubview(l)
        }

        // dünner Sendungsfortschritt ganz oben an der Leiste
        for v in [spur, fuellung] {
            v.wantsLayer = true
            v.translatesAutoresizingMaskIntoConstraints = false
            infoLeiste.addSubview(v)
        }
        spur.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.12).cgColor
        fuellung.layer?.backgroundColor = NSColor.controlAccentColor.cgColor
        let fb = fuellung.widthAnchor.constraint(equalToConstant: 0)
        fuellBreite = fb

        liveKnopf.isBordered = false
        liveKnopf.target = self
        liveKnopf.action = #selector(zuLive)
        liveKnopf.translatesAutoresizingMaskIntoConstraints = false
        liveKnopf.setContentCompressionResistancePriority(.required, for: .horizontal)
        liveKnopf.setContentHuggingPriority(.required, for: .horizontal)
        infoLeiste.addSubview(liveKnopf)

        // Pause-/Weiter-Knopf ganz links
        pauseKnopf.isBordered = false
        pauseKnopf.imagePosition = .imageOnly
        pauseKnopf.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 15, weight: .semibold)
        pauseKnopf.contentTintColor = .labelColor
        pauseKnopf.target = self
        pauseKnopf.action = #selector(pauseWeiter)
        pauseKnopf.translatesAutoresizingMaskIntoConstraints = false
        infoLeiste.addSubview(pauseKnopf)
        zeigeVersatz()

        // Lautstärke rechts
        let knopf = NSButton(image: NSImage(systemSymbolName: "speaker.wave.2.fill", accessibilityDescription: L("Ton"))!,
                             target: self, action: #selector(stummSchalten))
        knopf.isBordered = false
        knopf.toolTip = L("Ton aus/an (⌥⌘M)")
        let r = NSSlider(value: Double(lautstaerke), minValue: 0, maxValue: 150,
                         target: self, action: #selector(reglerBewegt(_:)))
        r.controlSize = .mini
        r.isContinuous = true
        r.toolTip = L("Lautstärke (⌥⌘↑ / ⌥⌘↓)")
        r.widthAnchor.constraint(equalToConstant: 80).isActive = true
        // Stecknadel: immer im Vordergrund (sitzt oben rechts in der Senderleiste)
        obenKnopf.isBordered = false
        obenKnopf.imagePosition = .imageOnly
        obenKnopf.target = self
        obenKnopf.action = #selector(umschaltenVordergrund)
        spurKnopf.isBordered = false
        spurKnopf.image = NSImage(systemSymbolName: "captions.bubble", accessibilityDescription: L("Tonspur und Untertitel"))
        spurKnopf.toolTip = L("Tonspur und Untertitel")
        spurKnopf.target = self
        spurKnopf.action = #selector(spurMenueZeigen)
        pipKnopf.isBordered = false
        pipKnopf.image = NSImage(systemSymbolName: "pip.enter", accessibilityDescription: L("Bild-in-Bild"))
        pipKnopf.toolTip = L("Bild-in-Bild (⌥⌘P)")
        pipKnopf.target = self
        pipKnopf.action = #selector(bildInBild)
        let abstand = NSView()
        abstand.widthAnchor.constraint(equalToConstant: 6).isActive = true
        let tonLeiste = NSStackView(views: [spurKnopf, abstand, knopf, r])
        tonLeiste.spacing = 4
        tonLeiste.translatesAutoresizingMaskIntoConstraints = false
        tonLeiste.setContentCompressionResistancePriority(.required, for: .horizontal)
        tonLeiste.setContentHuggingPriority(.required, for: .horizontal)
        infoLeiste.addSubview(tonLeiste)
        tonKnopf = knopf
        regler = r
        wendeLautstaerkeAn()

        infoLeiste.translatesAutoresizingMaskIntoConstraints = false
        videoView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            infoLeiste.heightAnchor.constraint(equalToConstant: leisteH),

            spur.topAnchor.constraint(equalTo: infoLeiste.topAnchor),
            spur.leadingAnchor.constraint(equalTo: infoLeiste.leadingAnchor),
            spur.trailingAnchor.constraint(equalTo: infoLeiste.trailingAnchor),
            spur.heightAnchor.constraint(equalToConstant: 2),
            fuellung.topAnchor.constraint(equalTo: spur.topAnchor),
            fuellung.leadingAnchor.constraint(equalTo: spur.leadingAnchor),
            fuellung.heightAnchor.constraint(equalTo: spur.heightAnchor),
            fb,

            pauseKnopf.leadingAnchor.constraint(equalTo: infoLeiste.leadingAnchor, constant: 12),
            pauseKnopf.centerYAnchor.constraint(equalTo: infoLeiste.centerYAnchor, constant: 1),
            pauseKnopf.widthAnchor.constraint(equalToConstant: 22),
            liveKnopf.leadingAnchor.constraint(equalTo: pauseKnopf.trailingAnchor, constant: 10),
            liveKnopf.centerYAnchor.constraint(equalTo: jetztLabel.centerYAnchor),
            jetztLabel.leadingAnchor.constraint(equalTo: liveKnopf.trailingAnchor, constant: 8),
            jetztLabel.topAnchor.constraint(equalTo: infoLeiste.topAnchor, constant: 6),
            jetztLabel.trailingAnchor.constraint(lessThanOrEqualTo: tonLeiste.leadingAnchor, constant: -16),

            zeitLabel.leadingAnchor.constraint(equalTo: jetztLabel.leadingAnchor),
            zeitLabel.topAnchor.constraint(equalTo: jetztLabel.bottomAnchor, constant: 1),
            zeitLabel.trailingAnchor.constraint(lessThanOrEqualTo: tonLeiste.leadingAnchor, constant: -16),

            tonLeiste.trailingAnchor.constraint(equalTo: infoLeiste.trailingAnchor, constant: -12),
            tonLeiste.centerYAnchor.constraint(equalTo: infoLeiste.centerYAnchor, constant: 1),
        ])

        let inhalt = NSView()
        inhalt.wantsLayer = true
        inhalt.layer?.backgroundColor = NSColor.black.cgColor
        inhalt.addSubview(videoView)
        inhalt.addSubview(infoLeiste)
        ziehFlaeche.translatesAutoresizingMaskIntoConstraints = false
        ziehFlaeche.isHidden = true
        ziehFlaeche.toolTip = L("Doppelklick: zurück zum großen Fenster")
        ziehFlaeche.doppelklick = { [weak self] in self?.bildInBild() }
        ziehFlaeche.scrollen = { [weak self] d in
            guard let self = self, abs(d) > 0.5 else { return }
            self.lautstaerke += d > 0 ? 3 : -3
            self.stumm = false
            self.wendeLautstaerkeAn()
        }
        inhalt.addSubview(ziehFlaeche)
        videoUnten = videoView.bottomAnchor.constraint(equalTo: infoLeiste.topAnchor)
        videoUntenOhneLeiste = videoView.bottomAnchor.constraint(equalTo: inhalt.bottomAnchor)
        NSLayoutConstraint.activate([
            videoView.topAnchor.constraint(equalTo: inhalt.topAnchor),
            videoView.leadingAnchor.constraint(equalTo: inhalt.leadingAnchor),
            videoView.trailingAnchor.constraint(equalTo: inhalt.trailingAnchor),
            infoLeiste.leadingAnchor.constraint(equalTo: inhalt.leadingAnchor),
            infoLeiste.trailingAnchor.constraint(equalTo: inhalt.trailingAnchor),
            infoLeiste.bottomAnchor.constraint(equalTo: inhalt.bottomAnchor),
            ziehFlaeche.topAnchor.constraint(equalTo: videoView.topAnchor),
            ziehFlaeche.bottomAnchor.constraint(equalTo: videoView.bottomAnchor),
            ziehFlaeche.leadingAnchor.constraint(equalTo: videoView.leadingAnchor),
            ziehFlaeche.trailingAnchor.constraint(equalTo: videoView.trailingAnchor),
        ])
        setzeLeiste()
        return inhalt
    }
    func setzeLeiste() {
        let zeigen = infoAn && !miniModus
        infoLeiste.isHidden = !zeigen
        videoUnten?.isActive = zeigen
        videoUntenOhneLeiste?.isActive = !zeigen
    }

    // MARK: Bild-in-Bild (kleines schwebendes Fenster ohne Leisten, auf allen Schreibtischen)
    @objc func bildInBild() {
        if window.styleMask.contains(.fullScreen) { return }
        miniModus ? beendeMini() : starteMini()
    }
    func starteMini() {
        vorMini = (window.frame, window.toolbar?.isVisible ?? true)
        miniModus = true
        window.toolbar?.isVisible = false
        setzeLeiste()
        window.styleMask.insert(.fullSizeContentView)
        window.titlebarAppearsTransparent = true
        for b in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] { window.standardWindowButton(b)?.isHidden = true }
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        ziehFlaeche.isHidden = false
        window.contentView?.layoutSubtreeIfNeeded()
        let bereich = (window.screen ?? NSScreen.main)?.visibleFrame ?? .zero
        let breite: CGFloat = 400
        let rahmen = NSRect(x: bereich.maxX - breite - 20, y: bereich.minY + 20, width: breite, height: (breite * 9 / 16).rounded())
        window.setFrame(rahmen, display: true, animate: true)
        miniItem.state = .on
    }
    func beendeMini() {
        miniModus = false
        ziehFlaeche.isHidden = true
        window.styleMask.remove(.fullSizeContentView)
        window.titlebarAppearsTransparent = false
        for b in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] { window.standardWindowButton(b)?.isHidden = false }
        window.collectionBehavior = [.fullScreenPrimary]
        window.toolbar?.isVisible = vorMini?.senderleiste ?? true
        setzeLeiste()
        setzeVordergrund(immerOben)
        window.contentView?.layoutSubtreeIfNeeded()
        if let r = vorMini?.rahmen { window.setFrame(r, display: true, animate: true) } else { passeFensterAn() }
        miniItem.state = .off
    }

    // MARK: Erinnerungen und Mitteilungen
    var erinnerungen: [String: [String: Any]] {
        get { (defaults.dictionary(forKey: "erinnerungen") as? [String: [String: Any]]) ?? [:] }
        set { defaults.set(newValue, forKey: "erinnerungen") }
    }
    func hatErinnerung(_ id: Int) -> Bool { erinnerungen[String(id)] != nil }
    func erinnerungUmschalten(id: Int, titel: String, kanal: String, start: Double, fertig: @escaping (String) -> Void) {
        let zentrale = UNUserNotificationCenter.current()
        let kennung = "erinnerung-\(id)"
        if hatErinnerung(id) {
            zentrale.removePendingNotificationRequests(withIdentifiers: [kennung])
            erinnerungen[String(id)] = nil
            fertig(L("Erinnerung entfernt"))
            return
        }
        zentrale.requestAuthorization(options: [.alert, .sound]) { [weak self] erlaubt, _ in
            DispatchQueue.main.async {
                guard let self = self else { return }
                guard erlaubt else {
                    fertig(L("Mitteilungen sind für Flimmerkiste ausgeschaltet – bitte in den Systemeinstellungen erlauben."))
                    return
                }
                let df = DateFormatter(); df.dateFormat = "HH:mm"
                let inhalt = UNMutableNotificationContent()
                inhalt.title = LF("Gleich auf %@", kurzname(kanal))
                inhalt.body = LF("%@ beginnt um %@.", titel, df.string(from: Date(timeIntervalSince1970: start)))
                inhalt.sound = .default
                inhalt.userInfo = ["kanal": kanal]
                // zwei Minuten vor Beginn
                let sekunden = max(1, start - 120 - Date().timeIntervalSince1970)
                let anfrage = UNNotificationRequest(identifier: kennung, content: inhalt,
                                                    trigger: UNTimeIntervalNotificationTrigger(timeInterval: sekunden, repeats: false))
                zentrale.add(anfrage) { _ in }
                var e = self.erinnerungen
                e[String(id)] = ["start": start, "titel": titel, "kanal": kanal]
                self.erinnerungen = e
                fertig(LF("Erinnerung gesetzt: %@", titel))
            }
        }
    }
    func raeumeErinnerungenAuf() {
        let jetzt = Date().timeIntervalSince1970
        erinnerungen = erinnerungen.filter { (($0.value["start"] as? Double) ?? 0) > jetzt - 3600 }
    }
    // Klick auf eine Mitteilung: passenden Sender einschalten bzw. Aufnahmen öffnen
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let info = response.notification.request.content.userInfo
        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
            if let k = info["kanal"] as? String, let s = self.alleSender.first(where: { $0.tvhName == k }) {
                self.spiele(s)
                self.window.makeKeyAndOrderFront(nil)
            } else if info["aufnahme"] != nil {
                self.aufnahmenZeigen()
            }
        }
        completionHandler()
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
    // Alle paar Minuten schauen, ob eine Aufnahme fertig geworden ist
    func pruefeFertigeAufnahmen() {
        guard !server.isEmpty, let url = URL(string: "\(server)/api/dvr/entry/grid_finished?limit=50&sort=stop_real&dir=DESC") else { return }
        netz.dataTask(with: url) { [weak self] data, antwort, _ in
            guard ((antwort as? HTTPURLResponse)?.statusCode ?? 0) == 200,
                  let data = data, let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let eintraege = json["entries"] as? [[String: Any]] else { return }
            DispatchQueue.main.async {
                guard let self = self else { return }
                let neu = eintraege.compactMap { e -> (String, String, String, Double)? in
                    guard let u = e["uuid"] as? String else { return nil }
                    let ende = (e["stop_real"] as? NSNumber)?.doubleValue ?? (e["stop"] as? NSNumber)?.doubleValue ?? 0
                    return (u, (e["disp_title"] as? String) ?? "", (e["channelname"] as? String) ?? "", ende)
                }
                let bekannt = self.defaults.stringArray(forKey: "bekannteAufnahmen")
                self.defaults.set(neu.map { $0.0 }, forKey: "bekannteAufnahmen")
                guard let alt = bekannt.map(Set.init) else { return }      // erster Lauf: nur merken
                let jetzt = Date().timeIntervalSince1970
                let frisch = neu.filter { !alt.contains($0.0) && jetzt - $0.3 < 6 * 3600 }
                guard !frisch.isEmpty else { return }
                UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { erlaubt, _ in
                    guard erlaubt else { return }
                    for (uuid, titel, kanal, _) in frisch.prefix(5) {
                        let inhalt = UNMutableNotificationContent()
                        inhalt.title = L("Aufnahme fertig")
                        inhalt.body = kanal.isEmpty ? titel : LF("%@ (%@)", titel, kurzname(kanal))
                        inhalt.userInfo = ["aufnahme": uuid]
                        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "fertig-\(uuid)", content: inhalt, trigger: nil)) { _ in }
                    }
                }
                self.aufnahmenNeuLaden()
            }
        }.resume()
    }

    // MARK: Fenster immer passend zum 16:9-Bild (keine schwarzen Ränder)
    var leistenHoehe: CGFloat { infoAn && !miniModus ? leisteH : 0 }
    func zusatzHoehe() -> CGFloat {
        // Titelleiste + Senderleiste = Fensterhöhe minus Inhaltshöhe
        guard let cv = window.contentView else { return 0 }
        return window.frame.height - cv.frame.height
    }
    func windowWillResize(_ sender: NSWindow, to frameSize: NSSize) -> NSSize {
        if sender.styleMask.contains(.fullScreen) { return frameSize }
        return NSSize(width: frameSize.width, height: (frameSize.width * 9 / 16).rounded() + leistenHoehe + zusatzHoehe())
    }
    func passeFensterAn(breite: CGFloat? = nil, animiert: Bool = true) {
        guard !window.styleMask.contains(.fullScreen) else { return }
        var f = window.frame
        let b = breite ?? f.width
        let h = (b * 9 / 16).rounded() + leistenHoehe + zusatzHoehe()
        f.origin.y += f.height - h          // obere Kante bleibt stehen
        f.size = NSSize(width: b, height: h)
        window.setFrame(f, display: true, animate: animiert)
    }
    @objc func umschaltenInfo() {
        if miniModus { return }
        infoAn.toggle()
        setzeLeiste()
        infoItem.state = infoAn ? .on : .off
        window.contentView?.layoutSubtreeIfNeeded()
        passeFensterAn()
    }

    // MARK: Senderleiste
    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.flexibleSpace, .senderWahl, .weitere, .bildInBild, .wachHalten, .vordergrund]
    }
    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.senderWahl, .flexibleSpace, .weitere, .bildInBild, .wachHalten, .vordergrund]
    }
    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        if itemIdentifier == .wachHalten {
            let item = NSToolbarItem(itemIdentifier: itemIdentifier)
            wachKnopf.isBordered = false
            wachKnopf.imagePosition = .imageOnly
            wachKnopf.target = self
            wachKnopf.action = #selector(umschaltenWachHalten)
            zeigeWachHalten()
            item.view = wachKnopf
            item.label = L("Bildschirm wach halten")
            item.visibilityPriority = .high
            return item
        }
        if itemIdentifier == .bildInBild {
            let item = NSToolbarItem(itemIdentifier: itemIdentifier)
            pipKnopf.contentTintColor = .secondaryLabelColor
            item.view = pipKnopf
            item.label = L("Bild-in-Bild")
            item.visibilityPriority = .high
            return item
        }
        if itemIdentifier == .vordergrund {
            let item = NSToolbarItem(itemIdentifier: itemIdentifier)
            item.view = obenKnopf
            item.label = L("Immer im Vordergrund")
            item.visibilityPriority = .high
            return item
        }
        if itemIdentifier == .weitere {
            let item = NSToolbarItem(itemIdentifier: itemIdentifier)
            let p = NSPopUpButton(frame: .zero, pullsDown: true)
            p.controlSize = .small
            p.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
            p.addItem(withTitle: L("Weitere"))
            p.translatesAutoresizingMaskIntoConstraints = false
            p.widthAnchor.constraint(lessThanOrEqualToConstant: 170).isActive = true
            weitereMenue = p
            item.view = p
            item.label = L("Weitere Sender")
            item.visibilityPriority = .high
            fuelleWeitere()
            return item
        }
        guard itemIdentifier == .senderWahl else { return nil }
        let item = NSToolbarItem(itemIdentifier: itemIdentifier)
        let seg = NSSegmentedControl(labels: [], trackingMode: .selectOne,
                                     target: self, action: #selector(segmentGewaehlt(_:)))
        seg.controlSize = .small
        let kontext = NSMenu()
        kontext.addItem(withTitle: L("Favoriten bearbeiten …"), action: #selector(favoritenBearbeiten), keyEquivalent: "")
        kontext.addItem(withTitle: L("Aktuellen Sender hinzufügen"), action: #selector(favoritHinzufuegen), keyEquivalent: "")
        kontext.addItem(withTitle: L("Aktuellen Sender entfernen"), action: #selector(favoritEntfernen), keyEquivalent: "")
        seg.menu = kontext
        segment = seg
        baueSegmente()
        item.view = seg
        item.label = L("Sender")
        return item
    }
    // MARK: Weitere Sender aus der tvheadend-Playlist
    func ladePlaylist(fertig: ((Bool) -> Void)? = nil) {
        guard let url = URL(string: "\(server)/playlist/channels.m3u") else { fertig?(false); return }
        netz.dataTask(with: url) { [weak self] data, antwort, _ in
            let code = (antwort as? HTTPURLResponse)?.statusCode ?? 0
            guard code == 200, let data = data, let text = String(data: data, encoding: .utf8) else {
                DispatchQueue.main.async { fertig?(false) }
                return
            }
            var liste: [Sender] = []
            var name: String?
            var logo = ""
            for zeile in text.components(separatedBy: .newlines) {
                let z = zeile.trimmingCharacters(in: .whitespaces)
                if z.hasPrefix("#EXTINF"), let komma = z.lastIndex(of: ",") {
                    name = String(z[z.index(after: komma)...])
                    logo = ""
                    if let r = z.range(of: "tvg-logo=\""), let ende = z[r.upperBound...].firstIndex(of: "\"") {
                        logo = String(z[r.upperBound..<ende])
                    }
                } else if let n = name, z.hasPrefix("http"), let r = z.range(of: "channelid/") {
                    let kanal = String(z[r.upperBound...].prefix { $0.isNumber })
                    if !kanal.isEmpty {
                        liste.append(Sender(id: "k" + kanal, name: n, tvhName: n, kanalID: kanal, taste: "", logo: logo))
                    }
                    name = nil
                }
            }
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.kanaele = liste
                self.ladeLogos()
                // Erster Start: die ersten vier Sender des Servers als Favoriten
                if self.defaults.array(forKey: "favoriten") == nil && !liste.isEmpty {
                    self.favoriten = Array(liste.prefix(4))
                }
                self.favoritenGeaendert()
                if self.startAusstehend || self.sender.kanalID.isEmpty {
                    self.startAusstehend = false
                    self.spiele(self.sender)
                }
                fertig?(!liste.isEmpty)
            }
        }.resume()
    }
    func fuelleWeitere() {
        guard let p = weitereMenue else { return }
        p.removeAllItems()
        p.addItem(withTitle: L("Weitere"))          // Titel des Knopfs (bei Pull-down der erste Eintrag)
        for s in weitereSender {
            let item = NSMenuItem(title: s.name, action: #selector(weitererGewaehlt(_:)), keyEquivalent: "")
            item.image = logo(s.kanalID, hoehe: 16)
            item.representedObject = s.id
            item.target = self
            p.menu?.addItem(item)
        }
        p.isEnabled = !weitereSender.isEmpty
        markiereAuswahl()
    }
    @objc func weitererGewaehlt(_ item: NSMenuItem) {
        if let id = item.representedObject as? String, let s = weitereSender.first(where: { $0.id == id }) { spiele(s) }
    }
    func markiereAuswahl() {
        let s = sender
        if let i = favoriten.firstIndex(where: { $0.kanalID == s.kanalID }) {
            segment?.selectedSegment = i
            weitereMenue?.setTitle(L("Weitere"))
        } else {
            segment?.selectedSegment = -1
            weitereMenue?.setTitle(s.name)
        }
        weitereMenue?.itemArray.forEach { $0.state = ($0.representedObject as? String == s.id) ? .on : .off }
        for item in senderItems { item.state = (item.representedObject as? String == s.id) ? .on : .off }
    }

    // MARK: Favoriten
    func baueSegmente() {
        guard let seg = segment else { return }
        let fav = favoriten
        seg.segmentCount = fav.count
        for (i, f) in fav.enumerated() {
            if logosAn, let bild = logo(f.kanalID, hoehe: 17) {
                seg.setImage(bild, forSegment: i)
                seg.setImageScaling(.scaleProportionallyDown, forSegment: i)
                seg.setLabel("", forSegment: i)
            } else {
                seg.setImage(nil, forSegment: i)
                seg.setLabel(f.name, forSegment: i)
            }
            seg.setToolTip(f.name, forSegment: i)
            seg.setWidth(0, forSegment: i)
        }
        seg.isHidden = fav.isEmpty
        seg.sizeToFit()
        markiereAuswahl()
    }
    func favoritenGeaendert() {
        baueSegmente()
        baueSenderMenue()
        fuelleWeitere()
        markiereAuswahl()
    }
    @objc func favoritHinzufuegen() {
        var fav = favoriten
        guard !fav.contains(where: { $0.kanalID == sender.kanalID }) else { return }
        guard fav.count < maxFavoriten else { NSSound.beep(); return }
        fav.append(sender)
        favoriten = fav
        favoritenGeaendert()
    }
    @objc func favoritEntfernen() {
        favoriten = favoriten.filter { $0.kanalID != sender.kanalID }
        favoritenGeaendert()
    }
    @objc func favoritenBearbeiten() {
        // Auswahl: alle Kanäle aus der Playlist (plus Favoriten, falls die Playlist noch fehlt)
        var auswahl = kanaele
        for f in favoriten where !auswahl.contains(where: { $0.kanalID == f.kanalID }) { auswahl.append(f) }
        let fav = favoriten

        let a = NSAlert()
        a.messageText = L("Favoriten")
        a.informativeText = LF("Wähle bis zu %ld Sender für die Leiste oben. Der Name ist optional (z. B. „ARD“ statt „Das Erste HD“). Kürzel: ⌥⌘1 bis ⌥⌘%ld.", maxFavoriten, maxFavoriten)
        var zeilen: [(NSPopUpButton, NSTextField)] = []
        var views: [[NSView]] = []
        for i in 0..<maxFavoriten {
            let pop = NSPopUpButton(frame: .zero, pullsDown: false)
            pop.addItem(withTitle: L("— leer —"))
            for k in auswahl {
                let item = NSMenuItem(title: k.tvhName, action: nil, keyEquivalent: "")
                item.representedObject = k.kanalID
                pop.menu?.addItem(item)
            }
            let feld = NSTextField(string: "")
            feld.placeholderString = L("Name in der Leiste")
            if i < fav.count {
                if let j = auswahl.firstIndex(where: { $0.kanalID == fav[i].kanalID }) { pop.selectItem(at: j + 1) }
                if fav[i].name != kurzname(fav[i].tvhName) { feld.stringValue = fav[i].name }
            }
            feld.widthAnchor.constraint(equalToConstant: 140).isActive = true
            pop.widthAnchor.constraint(equalToConstant: 200).isActive = true
            zeilen.append((pop, feld))
            views.append([NSTextField(labelWithString: "\(i + 1)."), pop, feld])
        }
        let grid = NSGridView(views: views)
        grid.rowSpacing = 6
        grid.columnSpacing = 8
        grid.frame = NSRect(x: 0, y: 0, width: 380, height: CGFloat(maxFavoriten) * 30)
        a.accessoryView = grid
        a.addButton(withTitle: L("Speichern"))
        a.addButton(withTitle: L("Abbrechen"))
        a.addButton(withTitle: L("Zurücksetzen"))
        let antwort = a.runModal()
        if antwort == .alertThirdButtonReturn {
            // Zurücksetzen: wieder die ersten vier Sender des Servers
            favoriten = Array(kanaele.prefix(4))
            favoritenGeaendert()
            return
        }
        guard antwort == .alertFirstButtonReturn else { return }
        var neu: [Sender] = []
        for (pop, feld) in zeilen {
            guard pop.indexOfSelectedItem > 0, let k = pop.selectedItem?.representedObject as? String,
                  let kanal = auswahl.first(where: { $0.kanalID == k }),
                  !neu.contains(where: { $0.kanalID == k }) else { continue }
            let name = feld.stringValue.trimmingCharacters(in: .whitespaces)
            neu.append(Sender(id: "k" + k, name: name.isEmpty ? kurzname(kanal.tvhName) : name,
                              tvhName: kanal.tvhName, kanalID: k, taste: ""))
        }
        favoriten = neu
        favoritenGeaendert()
    }
    func baueSenderMenue() {
        senderMenu.removeAllItems()
        senderItems = []
        for (i, s) in favoriten.enumerated() {
            let item = NSMenuItem(title: s.name, action: #selector(senderWaehlen(_:)), keyEquivalent: i < 9 ? "\(i + 1)" : "")
            item.keyEquivalentModifierMask = [.command, .option]
            item.representedObject = s.id
            senderMenu.addItem(item)
            senderItems.append(item)
        }
        if !favoriten.isEmpty { senderMenu.addItem(.separator()) }
        let runter = NSMenuItem(title: L("Nächster Sender"), action: #selector(naechsterSender),
                                keyEquivalent: String(UnicodeScalar(NSDownArrowFunctionKey)!))
        let hoch = NSMenuItem(title: L("Voriger Sender"), action: #selector(vorigerSender),
                              keyEquivalent: String(UnicodeScalar(NSUpArrowFunctionKey)!))
        senderMenu.addItem(runter)
        senderMenu.addItem(hoch)
        senderMenu.addItem(.separator())
        let progItem = NSMenuItem(title: L("Programm …"), action: #selector(programmZeigen), keyEquivalent: "p")
        progItem.keyEquivalentModifierMask = [.command, .shift]
        senderMenu.addItem(progItem)
        let aufnItem = NSMenuItem(title: L("Aufnahmen …"), action: #selector(aufnahmenZeigen), keyEquivalent: "a")
        aufnItem.keyEquivalentModifierMask = [.command, .shift]
        senderMenu.addItem(aufnItem)
        senderMenu.addItem(.separator())
        senderMenu.addItem(withTitle: L("Favoriten bearbeiten …"), action: #selector(favoritenBearbeiten), keyEquivalent: "e")
        senderMenu.addItem(withTitle: L("Aktuellen Sender zu Favoriten"), action: #selector(favoritHinzufuegen), keyEquivalent: "d")
        senderMenu.addItem(withTitle: L("Aktuellen Sender aus Favoriten entfernen"), action: #selector(favoritEntfernen), keyEquivalent: "")
        markiereAuswahl()
    }

    @objc func segmentGewaehlt(_ seg: NSSegmentedControl) {
        let fav = favoriten
        guard seg.selectedSegment >= 0, seg.selectedSegment < fav.count else { return }
        spiele(fav[seg.selectedSegment])
    }

    // MARK: Aktionen
    func setzeVordergrund(_ an: Bool) {
        immerOben = an
        window.level = an || miniModus ? .floating : .normal
        vordergrundItem?.state = an ? .on : .off
        obenKnopf.image = NSImage(systemSymbolName: an ? "pin.fill" : "pin", accessibilityDescription: L("Immer im Vordergrund"))
        obenKnopf.contentTintColor = an ? .controlAccentColor : .secondaryLabelColor
        obenKnopf.toolTip = an ? L("Immer im Vordergrund: an (⌘T)") : L("Immer im Vordergrund: aus (⌘T)")
    }
    @objc func serverEinstellen() { serverDialog(hinweis: nil) }

    // MARK: Update-Prüfung über GitHub-Releases
    @objc func unterstuetzen() { if let u = URL(string: spendenURL) { NSWorkspace.shared.open(u) } }
    @objc func updatesSuchen() { NSLog("Update: Menü ausgelöst"); pruefeUpdate(stumm: false) }
    func pruefeUpdate(stumm: Bool) {
        // "https://github.com/NAME/REPO" → "NAME/REPO"
        let repo = githubURL.replacingOccurrences(of: "https://github.com/", with: "")
        guard !repo.contains("DEIN-" + "NAME"),     // getrennt geschrieben, damit das Hochlade-Skript es nicht ersetzt
              let url = URL(string: "https://api.github.com/repos/\(repo)/releases/latest") else {
            NSLog("Update: keine gültige GitHub-Adresse (%@)", githubURL); return
        }
        NSLog("Update: frage %@", url.absoluteString)
        var anfrage = URLRequest(url: url)
        anfrage.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        anfrage.setValue("Flimmerkiste", forHTTPHeaderField: "User-Agent")
        anfrage.timeoutInterval = 15
        anfrage.cachePolicy = .reloadIgnoringLocalCacheData
        if !stumm && aufnahme == nil { zeige(L("Suche nach Updates …")) }
        URLSession.shared.dataTask(with: anfrage) { [weak self] data, antwort, fehler in
            NSLog("Update: Antwort %ld, %ld Bytes, Fehler: %@", (antwort as? HTTPURLResponse)?.statusCode ?? 0,
                  data?.count ?? 0, fehler?.localizedDescription ?? "keiner")
            let json = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            let tag = (json?["tag_name"] as? String) ?? ""
            let seite = (json?["html_url"] as? String) ?? "\(githubURL)/releases/latest"
            let notizen = (json?["body"] as? String) ?? ""
            // fertige App-Datei des Releases (nur von github.com)
            let paket = (json?["assets"] as? [[String: Any]])?
                .first { (($0["name"] as? String) ?? "").hasPrefix("Flimmerkiste") && (($0["name"] as? String) ?? "").hasSuffix(".zip") }
            let paketURL = (paket?["browser_download_url"] as? String).flatMap { $0.hasPrefix("https://github.com/") ? URL(string: $0) : nil }
            DispatchQueue.main.async {
                guard let self = self else { return }
                if !stumm && self.aufnahme == nil { self.sendungEnde = 0; self.ladeEPG() }  // Infoleiste wieder mit dem Programm füllen
                self.defaults.set(Date().timeIntervalSince1970, forKey: "updateGeprueft")
                let neu = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
                let jetzt = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
                NSLog("Update: GitHub %@, installiert %@", neu, jetzt)
                if neu.isEmpty {
                    if !stumm { self.meldung(L("Update-Prüfung nicht möglich"), L("GitHub ist gerade nicht erreichbar. Versuch es später noch einmal.")) }
                    return
                }
                guard self.istNeuer(neu, als: jetzt) else {
                    if !stumm { self.meldung(L("Flimmerkiste ist aktuell"), LF("Du hast die neueste Version %@.", jetzt)) }
                    return
                }
                // automatisch nur einmal pro Version erinnern
                if stumm && self.defaults.string(forKey: "updateUebersprungen") == neu { return }
                let a = NSAlert()
                a.messageText = LF("Flimmerkiste %@ ist da", neu)
                var text = LF("Du hast Version %@.", jetzt)
                // erste Zeilen aus „Was ist neu“ ohne Markdown-Zeichen
                var zeilen = notizen.components(separatedBy: .newlines)
                if let i = zeilen.firstIndex(where: { $0.contains("Was ist neu") }) { zeilen = Array(zeilen[(i + 1)...]) }
                let kurz = zeilen
                    .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "#*-> ").union(.whitespaces)) }
                    .filter { !$0.isEmpty && !$0.hasPrefix("Flimmerkiste \(neu)") }
                    .prefix(3).joined(separator: "\n")
                if !kurz.isEmpty { text += "\n\n" + kurz }
                a.informativeText = text
                let selbst = paketURL != nil && self.kannSichSelbstErsetzen()
                a.addButton(withTitle: selbst ? L("Jetzt installieren") : L("Herunterladen"))
                a.addButton(withTitle: L("Später"))
                a.addButton(withTitle: L("Diese Version überspringen"))
                self.zeigeHinweis(a) { antwort in
                    switch antwort {
                    case .alertFirstButtonReturn:
                        // nur Seiten auf github.com öffnen
                        let ziel = seite.hasPrefix("https://github.com/") ? seite : "\(githubURL)/releases/latest"
                        if selbst, let p = paketURL {
                            self.installiereUpdate(von: p, version: neu, seite: ziel)
                        } else if let u = URL(string: ziel) { NSWorkspace.shared.open(u) }
                    case .alertThirdButtonReturn:
                        self.defaults.set(neu, forKey: "updateUebersprungen")
                    default: break
                    }
                }
            }
        }.resume()
    }
    // MARK: Update selbst installieren
    /// Team-ID, mit der eine App signiert ist (nil bei selbst gebauten, ad hoc signierten Versionen)
    func teamID(_ url: URL) -> String? {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess, let c = code else { return nil }
        var info: CFDictionary?
        guard SecCodeCopySigningInformation(c, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let d = info as? [String: Any] else { return nil }
        return d[kSecCodeInfoTeamIdentifier as String] as? String
    }
    /// Nur eine signierte App, die in einem beschreibbaren Ordner liegt, darf sich selbst ersetzen
    func kannSichSelbstErsetzen() -> Bool {
        let app = Bundle.main.bundleURL
        guard teamID(app) != nil, !app.path.contains("/AppTranslocation/") else { return false }
        return FileManager.default.isWritableFile(atPath: app.deletingLastPathComponent().path)
    }
    /// Prüft, ob die neue App vom selben Team signiert und von Apple notarisiert ist
    func istVertrauenswuerdig(_ neu: URL, team: String, version: String) -> Bool {
        var code: SecStaticCode?
        var anforderung: SecRequirement?
        let text = "anchor apple generic and certificate leaf[subject.OU] = \"\(team)\" and notarized"
        guard SecStaticCodeCreateWithPath(neu as CFURL, [], &code) == errSecSuccess, let c = code,
              SecRequirementCreateWithString(text as CFString, [], &anforderung) == errSecSuccess, let r = anforderung else { return false }
        let pruefung = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSCheckNestedCode | kSecCSStrictValidate)
        guard SecStaticCodeCheckValidity(c, pruefung, r) == errSecSuccess else { return false }
        // gleiche App, und wirklich die angekündigte, neuere Version (kein Zurückspielen alter Versionen)
        guard let b = Bundle(url: neu), b.bundleIdentifier == Bundle.main.bundleIdentifier,
              let v = b.infoDictionary?["CFBundleShortVersionString"] as? String, v == version else { return false }
        let jetzt = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
        return istNeuer(v, als: jetzt)
    }
    var updateLaeuft = false
    func installiereUpdate(von paket: URL, version: String, seite: String) {
        guard !updateLaeuft, let team = teamID(Bundle.main.bundleURL) else { return }
        updateLaeuft = true
        // kleines Fenster mit Fortschrittsbalken
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 360, height: 90), styleMask: [.titled], backing: .buffered, defer: false)
        panel.title = "Flimmerkiste"
        panel.isReleasedWhenClosed = false
        let text = NSTextField(labelWithString: LF("Lade Flimmerkiste %@ …", version))
        text.frame = NSRect(x: 20, y: 52, width: 320, height: 18)
        let balken = NSProgressIndicator(frame: NSRect(x: 20, y: 24, width: 320, height: 16))
        balken.isIndeterminate = false
        balken.minValue = 0; balken.maxValue = 1
        panel.contentView?.addSubview(text)
        panel.contentView?.addSubview(balken)
        panel.center()
        panel.level = .floating
        panel.makeKeyAndOrderFront(nil)

        func fehler(_ grund: String) {
            DispatchQueue.main.async {
                self.updateLaeuft = false
                panel.close()
                NSLog("Update: %@", grund)
                let a = NSAlert()
                a.messageText = L("Update fehlgeschlagen")
                a.informativeText = grund + "\n\n" + L("Du kannst die neue Version auch selbst von GitHub laden.")
                a.addButton(withTitle: L("Herunterladen"))
                a.addButton(withTitle: L("Später"))
                self.zeigeHinweis(a) { antwort in
                    if antwort == .alertFirstButtonReturn, let u = URL(string: seite) { NSWorkspace.shared.open(u) }
                }
            }
        }

        var beobachter: NSKeyValueObservation?
        let aufgabe = URLSession.shared.downloadTask(with: paket) { datei, antwort, f in
            beobachter?.invalidate()
            guard let datei = datei, (antwort as? HTTPURLResponse)?.statusCode == 200 else {
                fehler(f?.localizedDescription ?? L("Die Datei konnte nicht geladen werden.")); return
            }
            let fm = FileManager.default
            let ordner = fm.temporaryDirectory.appendingPathComponent("flimmerkiste-update-\(UUID().uuidString)")
            let zip = ordner.appendingPathComponent("update.zip")
            do {
                try fm.createDirectory(at: ordner, withIntermediateDirectories: true)
                try fm.moveItem(at: datei, to: zip)
            } catch { fehler(error.localizedDescription); return }
            DispatchQueue.main.async { text.stringValue = L("Prüfe die neue Version …"); balken.isIndeterminate = true; balken.startAnimation(nil) }
            DispatchQueue.global().async {
                // entpacken
                let ditto = Process()
                ditto.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
                ditto.arguments = ["-x", "-k", zip.path, ordner.path]
                do { try ditto.run() } catch { fehler(error.localizedDescription); return }
                ditto.waitUntilExit()
                let neu = ordner.appendingPathComponent("Flimmerkiste.app")
                guard ditto.terminationStatus == 0, fm.fileExists(atPath: neu.path) else {
                    fehler(L("Das Paket enthält keine Flimmerkiste.app.")); return
                }
                // nur eine vom selben Team signierte und notarisierte App einspielen
                guard self.istVertrauenswuerdig(neu, team: team, version: version) else {
                    fehler(L("Die heruntergeladene App ist nicht korrekt signiert und wurde deshalb nicht installiert.")); return
                }
                // Hilfsskript: wartet, bis die App beendet ist, tauscht sie aus und startet die neue
                let skript = ordner.appendingPathComponent("tauschen.sh")
                let inhalt = """
                #!/bin/sh
                while kill -0 "$1" 2>/dev/null; do sleep 0.3; done
                ALT="$2.alt-$$"
                if mv "$2" "$ALT"; then
                  if mv "$3" "$2"; then rm -rf "$ALT"; else mv "$ALT" "$2"; fi
                fi
                open "$2"
                rm -rf "$4"
                """
                do { try inhalt.write(to: skript, atomically: true, encoding: .utf8) } catch { fehler(error.localizedDescription); return }
                let tauschen = Process()
                tauschen.executableURL = URL(fileURLWithPath: "/bin/sh")
                tauschen.arguments = [skript.path, String(ProcessInfo.processInfo.processIdentifier),
                                      Bundle.main.bundleURL.path, neu.path, ordner.path]
                do { try tauschen.run() } catch { fehler(error.localizedDescription); return }
                DispatchQueue.main.async {
                    text.stringValue = L("Starte neu …")
                    NSApp.terminate(nil)
                }
            }
        }
        beobachter = aufgabe.progress.observe(\.fractionCompleted) { p, _ in
            DispatchQueue.main.async { balken.doubleValue = p.fractionCompleted }
        }
        aufgabe.resume()
    }
    func istNeuer(_ a: String, als b: String) -> Bool {
        let x = a.split(separator: ".").map { Int($0) ?? 0 }
        let y = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(x.count, y.count) {
            let p = i < x.count ? x[i] : 0, q = i < y.count ? y[i] : 0
            if p != q { return p > q }
        }
        return false
    }
    func meldung(_ titel: String, _ text: String) {
        let a = NSAlert()
        a.messageText = titel
        a.informativeText = text
        zeigeHinweis(a) { _ in }
    }
    // Hinweis direkt am Hauptfenster einblenden, damit er nie dahinter verschwindet
    func zeigeHinweis(_ a: NSAlert, fertig: @escaping (NSApplication.ModalResponse) -> Void) {
        NSLog("Update: zeige Hinweis „%@“ (Fenster sichtbar: %d, Blatt offen: %d)", a.messageText,
              window.isVisible ? 1 : 0, window.attachedSheet == nil ? 0 : 1)
        NSApp.activate(ignoringOtherApps: true)
        if window.isVisible && window.attachedSheet == nil && !window.styleMask.contains(.fullScreen) && !miniModus {
            window.makeKeyAndOrderFront(nil)
            a.beginSheetModal(for: window, completionHandler: fertig)
        } else {
            a.window.level = .modalPanel
            fertig(a.runModal())
        }
    }

    // MARK: Über Flimmerkiste
    @objc func ueber() {
        let absatz = NSMutableParagraphStyle()
        absatz.alignment = .center
        absatz.paragraphSpacing = 6
        let normal: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.labelColor, .paragraphStyle: absatz]
        let grau: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10), .foregroundColor: NSColor.secondaryLabelColor, .paragraphStyle: absatz]
        func link(_ text: String, _ url: String) -> NSAttributedString {
            var a = normal
            a[.link] = URL(string: url)
            return NSAttributedString(string: text, attributes: a)
        }
        let t = NSMutableAttributedString()
        t.append(NSAttributedString(string: L("Live-TV vom eigenen tvheadend-Server – mit Favoriten, Programminfo und 30 Minuten Timeshift.\n"), attributes: normal))
        t.append(link(githubURL.replacingOccurrences(of: "https://", with: ""), githubURL))
        t.append(NSAttributedString(string: "\n", attributes: normal))
        t.append(link(autorMail, "mailto:\(autorMail)"))
        t.append(NSAttributedString(string: "\n", attributes: normal))
        t.append(link(L("♥ Mit PayPal unterstützen"), spendenURL))
        t.append(NSAttributedString(string: "\n\nServer: \(server.isEmpty ? L("nicht eingestellt") : server)\n", attributes: grau))
        t.append(NSAttributedString(string: LF("Sender: %ld  ·  Favoriten: %ld\n", kanaele.count, favoriten.count), attributes: grau))
        t.append(NSAttributedString(string: L("Wiedergabe mit "), attributes: grau))
        t.append(link("VLCKit", "https://code.videolan.org/videolan/VLCKit"))
        t.append(NSAttributedString(string: L(" (LGPL 2.1) · Sender und EPG von "), attributes: grau))
        t.append(link("tvheadend", "https://tvheadend.org"))
        NSApp.orderFrontStandardAboutPanel(options: [
            .credits: t,
            .applicationName: "Flimmerkiste",
        ])
        NSApp.activate(ignoringOtherApps: true)
    }
    func serverDialog(hinweis: String?) {
        let a = NSAlert()
        a.messageText = "tvheadend-Server"
        a.informativeText = hinweis ?? L("Adresse deines tvheadend-Servers, z. B. 192.168.178.20 oder tvserver.fritz.box. Ohne Port wird 9981 verwendet. Benutzer und Passwort nur, falls dein tvheadend eine Anmeldung verlangt.")
        let adresse = NSTextField(string: server)
        adresse.placeholderString = "http://192.168.178.20:9981"
        let name = NSTextField(string: benutzer)
        name.placeholderString = L("optional")
        let pw = NSSecureTextField(string: Schluesselbund.lesen())
        pw.placeholderString = L("optional")
        for f in [adresse, name, pw] { f.widthAnchor.constraint(equalToConstant: 250).isActive = true }
        let grid = NSGridView(views: [
            [NSTextField(labelWithString: L("Adresse:")), adresse],
            [NSTextField(labelWithString: L("Benutzer:")), name],
            [NSTextField(labelWithString: L("Passwort:")), pw],
        ])
        grid.rowSpacing = 8
        grid.column(at: 0).xPlacement = .trailing
        grid.frame = NSRect(x: 0, y: 0, width: 330, height: 90)
        a.accessoryView = grid
        a.addButton(withTitle: L("Verbinden"))
        a.addButton(withTitle: L("Abbrechen"))
        a.window.initialFirstResponder = adresse
        guard a.runModal() == .alertFirstButtonReturn else { return }

        var neu = adresse.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !neu.isEmpty else { return }
        if !neu.lowercased().hasPrefix("http") { neu = "http://" + neu }
        if var c = URLComponents(string: neu), c.port == nil {      // Standard-Port ergänzen
            c.port = 9981
            neu = c.string ?? neu
        }
        let serverNeu = !server.isEmpty && neu != server
        defaults.set(neu, forKey: "server")
        defaults.set(name.stringValue.trimmingCharacters(in: .whitespaces), forKey: "benutzer")
        Schluesselbund.schreiben(pw.stringValue)
        if serverNeu {
            // anderer Server: Kanäle und Logos passen nicht mehr
            defaults.removeObject(forKey: "favoriten")
            defaults.removeObject(forKey: "senderKanal")
            defaults.removeObject(forKey: "bekannteAufnahmen")
            kanaele = []
            logos = [:]
            logosLaden = []
            favoritenGeaendert()
        }
        player.stop()
        puffer.stoppe()                       // alten Stream nicht im Hintergrund weiterladen
        startAusstehend = true
        zeige(LF("Verbinde mit %@ …", neu))
        ladePlaylist { [weak self] ok in
            guard let self = self else { return }
            if !ok {
                self.zeige(L("Keine Verbindung zu tvheadend"))
                self.serverDialog(hinweis: LF("Unter %@ wurden keine Sender gefunden. Bitte Adresse, Port und Zugangsdaten prüfen.", neu))
            }
        }
    }
    @objc func umschaltenVordergrund() { setzeVordergrund(!immerOben) }
    @objc func neuLaden() { spiele(sender) }
    @objc func senderWaehlen(_ item: NSMenuItem) {
        if let id = item.representedObject as? String, let s = favoriten.first(where: { $0.id == id }) { spiele(s) }
    }
    @objc func naechsterSender() { wechsle(+1) }
    @objc func vorigerSender() { wechsle(-1) }
    func wechsle(_ d: Int) {
        let liste = alleSender
        guard !liste.isEmpty else { return }
        guard let i = liste.firstIndex(where: { $0.kanalID == sender.kanalID }) else { spiele(liste[0]); return }
        spiele(liste[(i + d + liste.count) % liste.count])
    }
    @objc func groesse(_ sender: NSMenuItem) {
        passeFensterAn(breite: CGFloat(sender.tag))
    }

    // MARK: Menü
    func baueMenue() {
        let haupt = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: L("Über Flimmerkiste"), action: #selector(ueber), keyEquivalent: "")
        appMenu.addItem(withTitle: L("Nach Updates suchen …"), action: #selector(updatesSuchen), keyEquivalent: "")
        appMenu.addItem(withTitle: L("Flimmerkiste unterstützen …"), action: #selector(unterstuetzen), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: L("Server einstellen …"), action: #selector(serverEinstellen), keyEquivalent: ",")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: L("Flimmerkiste ausblenden"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: L("Flimmerkiste beenden"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        haupt.addItem(appItem)

        // Bearbeiten-Menü, damit Kopieren/Einfügen in Textfeldern funktioniert
        let bearbItem = NSMenuItem()
        let bearb = NSMenu(title: L("Bearbeiten"))
        bearb.addItem(withTitle: L("Ausschneiden"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        bearb.addItem(withTitle: L("Kopieren"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        bearb.addItem(withTitle: L("Einfügen"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        bearb.addItem(withTitle: L("Alles auswählen"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        bearbItem.submenu = bearb
        haupt.addItem(bearbItem)

        let senderItem = NSMenuItem()
        baueSenderMenue()
        senderItem.submenu = senderMenu
        haupt.addItem(senderItem)

        let wiederItem = NSMenuItem()
        let wieder = NSMenu(title: L("Wiedergabe"))
        pauseItem = NSMenuItem(title: L("Pause  (Leertaste)"), action: #selector(pauseWeiter), keyEquivalent: "")
        wieder.addItem(pauseItem)
        aufholItem = NSMenuItem(title: L("Aufholen (1,5×)"), action: #selector(aufholenUmschalten), keyEquivalent: "j")
        wieder.addItem(aufholItem)
        wieder.addItem(withTitle: L("Zurück zu live"), action: #selector(zuLive), keyEquivalent: "l")
        wieder.addItem(withTitle: L("Aufnahme von vorn"), action: #selector(aufnahmeVonVorn), keyEquivalent: "")
        wieder.addItem(.separator())
        for (titel, aktion) in [
            (L("10 s zurück  (←)"), #selector(zurueck10)),
            (L("10 s vor  (→)"), #selector(vor10)),
            (L("1 min zurück  (⇧←)"), #selector(zurueck60)),
            (L("1 min vor  (⇧→)"), #selector(vor60))] {
            wieder.addItem(NSMenuItem(title: titel, action: aktion, keyEquivalent: ""))
        }
        wiederItem.submenu = wieder
        haupt.addItem(wiederItem)

        let tonItem = NSMenuItem()
        let tonMenu = NSMenu(title: L("Ton"))
        let lauterItem = NSMenuItem(title: L("Lauter"), action: #selector(lauter),
                                    keyEquivalent: String(UnicodeScalar(NSUpArrowFunctionKey)!))
        lauterItem.keyEquivalentModifierMask = [.command, .option]
        let leiserItem = NSMenuItem(title: L("Leiser"), action: #selector(leiser),
                                    keyEquivalent: String(UnicodeScalar(NSDownArrowFunctionKey)!))
        leiserItem.keyEquivalentModifierMask = [.command, .option]
        stummItem = NSMenuItem(title: L("Ton aus"), action: #selector(stummSchalten), keyEquivalent: "m")
        stummItem.keyEquivalentModifierMask = [.command, .option]
        tonMenu.addItem(lauterItem)
        tonMenu.addItem(leiserItem)
        tonMenu.addItem(stummItem)
        tonMenu.addItem(.separator())
        let spurItem = NSMenuItem(title: L("Tonspur"), action: nil, keyEquivalent: "")
        tonspurMenue.delegate = self
        spurItem.submenu = tonspurMenue
        tonMenu.addItem(spurItem)
        let utItem = NSMenuItem(title: L("Untertitel"), action: nil, keyEquivalent: "")
        untertitelMenue.delegate = self
        utItem.submenu = untertitelMenue
        tonMenu.addItem(utItem)
        tonItem.submenu = tonMenu
        haupt.addItem(tonItem)

        let ansichtItem = NSMenuItem()
        let ansicht = NSMenu(title: L("Ansicht"))
        vordergrundItem = NSMenuItem(title: L("Immer im Vordergrund"), action: #selector(umschaltenVordergrund), keyEquivalent: "t")
        ansicht.addItem(vordergrundItem)
        let leiste = NSMenuItem(title: L("Senderleiste ein/aus"), action: #selector(NSWindow.toggleToolbarShown(_:)), keyEquivalent: "t")
        leiste.keyEquivalentModifierMask = [.command, .option]
        ansicht.addItem(leiste)
        infoItem = NSMenuItem(title: L("Infoleiste unten"), action: #selector(umschaltenInfo), keyEquivalent: "i")
        infoItem.keyEquivalentModifierMask = [.command, .option]
        infoItem.state = infoAn ? .on : .off
        ansicht.addItem(infoItem)
        logosItem = NSMenuItem(title: L("Senderlogos in der Leiste"), action: #selector(umschaltenLogos), keyEquivalent: "")
        logosItem.state = logosAn ? .on : .off
        ansicht.addItem(logosItem)
        wachItem = NSMenuItem(title: L("Bildschirm wach halten"), action: #selector(umschaltenWachHalten), keyEquivalent: "")
        wachItem.state = wachHalten ? .on : .off
        ansicht.addItem(wachItem)
        miniItem = NSMenuItem(title: L("Bild-in-Bild"), action: #selector(bildInBild), keyEquivalent: "p")
        miniItem.keyEquivalentModifierMask = [.command, .option]
        ansicht.addItem(miniItem)
        ansicht.addItem(withTitle: L("Neu verbinden"), action: #selector(neuLaden), keyEquivalent: "r")
        ansicht.addItem(.separator())
        for (titel, breite, taste) in [(L("Klein (480 px)"), 480, "1"), (L("Mittel (800 px)"), 800, "2"), (L("Groß (1280 px)"), 1280, "3")] {
            let item = NSMenuItem(title: titel, action: #selector(groesse(_:)), keyEquivalent: taste)
            item.tag = breite
            ansicht.addItem(item)
        }
        ansicht.addItem(.separator())
        let vollbild = NSMenuItem(title: L("Vollbild"), action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f")
        vollbild.keyEquivalentModifierMask = [.command, .control]
        ansicht.addItem(vollbild)
        ansichtItem.submenu = ansicht
        haupt.addItem(ansichtItem)

        let fensterItem = NSMenuItem()
        let fenster = NSMenu(title: L("Fenster"))
        fenster.addItem(withTitle: L("Minimieren"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        fenster.addItem(withTitle: L("Schließen"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        fensterItem.submenu = fenster
        haupt.addItem(fensterItem)

        NSApp.mainMenu = haupt
        NSApp.windowsMenu = fenster
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
