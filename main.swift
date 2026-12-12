// Flimmerkiste – kleines Fenster für Live-TV über tvheadend
// Wiedergabe mit VLCKit, Senderliste und Programminfo kommen vom eigenen tvheadend-Server
import Cocoa
import Network
import Security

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
    fertig(.useCredential, URLCredential(user: benutzer, password: Schluesselbund.lesen(), persistence: .forSession))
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

extension NSToolbarItem.Identifier {
    static let senderWahl = NSToolbarItem.Identifier("senderWahl")
    static let lautstaerke = NSToolbarItem.Identifier("lautstaerke")
    static let weitere = NSToolbarItem.Identifier("weitere")
    static let vordergrund = NSToolbarItem.Identifier("vordergrund")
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
            return URL(string: "http://127.0.0.1:\(port)/tv.ts?g=\(generation)&p=\(p)")!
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
            var gen = -1, pos: Int64 = 0
            for it in URLComponents(string: pfad)?.queryItems ?? [] {
                if it.name == "g" { gen = Int(it.value ?? "") ?? -1 }
                if it.name == "p" { pos = Int64(it.value ?? "") ?? 0 }
            }
            guard gen == self.generation else { c.cancel(); return }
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

// Eine fertige Aufnahme aus tvheadend
struct Aufnahme {
    let uuid: String
    let titel: String
    let untertitel: String
    let sender: String
    let start: Double
    let ende: Double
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
                         NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate {
    var window: NSWindow!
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
    var startAusstehend = false           // alle Kanäle aus der tvheadend-Playlist
    var senderMenu = NSMenu(title: "Sender")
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
                let name = defaults.string(forKey: "senderName") ?? "Sender"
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
        setzeVordergrund(immerOben)
        if server.isEmpty {
            // erster Start: nach dem Server fragen
            zeige("Kein tvheadend-Server eingestellt – ⌘, drücken")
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
    func applicationWillTerminate(_ notification: Notification) { player.stop(); puffer.stoppe() }

    // MARK: Wiedergabe
    func spiele(_ s: Sender) {
        guard !s.kanalID.isEmpty, !server.isEmpty else {
            player.stop()
            zeige(server.isEmpty ? "Kein tvheadend-Server eingestellt – ⌘, drücken" : "Keine Sender gefunden")
            return
        }
        sender = s
        aufnahme = nil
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
        if aufnahme != nil {
            if st == .ended { pausiert = true; zeigeVersatz() }
            if st == .error { zeige("⚠︎ Aufnahme lässt sich nicht abspielen") }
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
    }
    @objc func zuLive() {
        if aufnahme != nil { aufnahmeMedia = nil; spiele(sender); return }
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
        if aufnahme != nil { zeigeVersatz(); zeigeFortschritt(); return }
        if aufholen && puffer.status().versatz <= liveGrenze { aufholen = false; player.rate = 1 }
        zeigeVersatz()
    }
    func zeigeVersatz() {
        let st = puffer.status()
        let attr: [NSAttributedString.Key: Any]
        let text: String
        if aufnahme != nil {
            text = (pausiert ? "⏸" : (aufholen ? "⏩" : "▶︎")) + " AUFNAHME"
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
                                   accessibilityDescription: pausiert ? "Weiter" : "Pause")
        pauseKnopf.toolTip = pausiert ? "Weiter (Leertaste)" : "Pause (Leertaste)"
        let min = Int(st.puffer / 60)
        liveKnopf.toolTip = aufnahme != nil ? "Zurück zum Live-Fernsehen (⌘L)" : "Zurück zu live (⌘L) – Puffer: \(min) min"
        pauseItem?.title = pausiert ? "Weiter  (Leertaste)" : "Pause  (Leertaste)"
        aufholItem?.state = aufholen ? .on : .off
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
        tonKnopf?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Ton")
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
    }
    func zeigeFortschritt() {
        if let a = aufnahme {
            // Aufnahme: Position / Gesamtlänge
            let laenge = Double(aufnahmeMedia?.length.intValue ?? 0) / 1000
            let gesamt = laenge > 0 ? laenge : a.dauer
            let pos = Double(player.position) * gesamt
            fuellBreite?.constant = gesamt > 0 ? (infoLeiste.bounds.width * CGFloat(max(0, min(1, pos / gesamt)))).rounded() : 0
            let f = DateFormatter(); f.dateFormat = "dd.MM.yy HH:mm"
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
            if rest > 0 { teile.append("noch \(rest) min") }
        } else {
            fuellBreite?.constant = 0
        }
        if !danachText.isEmpty { teile.append("danach: " + danachText) }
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
        p.title = "Aufnahmen"
        p.isFloatingPanel = true
        p.hidesOnDeactivate = false
        p.setFrameAutosaveName("FlimmerkisteAufnahmen")
        p.minSize = NSSize(width: 420, height: 240)

        let suche = NSSearchField()
        suche.placeholderString = "Aufnahmen durchsuchen"
        suche.delegate = self
        suche.translatesAutoresizingMaskIntoConstraints = false

        let tabelle = NSTableView()
        tabelle.usesAlternatingRowBackgroundColors = true
        tabelle.style = .inset
        tabelle.rowHeight = 22
        tabelle.allowsMultipleSelection = false
        for (id, titel, breite) in [("titel", "Titel", 280.0), ("sender", "Sender", 120.0), ("datum", "Datum", 110.0), ("dauer", "Dauer", 60.0)] {
            let spalte = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(id))
            spalte.title = titel
            spalte.width = CGFloat(breite)
            tabelle.addTableColumn(spalte)
        }
        tabelle.dataSource = self
        tabelle.delegate = self
        tabelle.target = self
        tabelle.doubleAction = #selector(aufnahmeDoppelklick)

        let scroll = NSScrollView()
        scroll.documentView = tabelle
        scroll.hasVerticalScroller = true
        scroll.translatesAutoresizingMaskIntoConstraints = false

        let status = NSTextField(labelWithString: "")
        status.font = NSFont.systemFont(ofSize: 11)
        status.textColor = .secondaryLabelColor
        status.translatesAutoresizingMaskIntoConstraints = false

        let abspielen = NSButton(title: "Abspielen", target: self, action: #selector(aufnahmeDoppelklick))
        abspielen.keyEquivalent = "\r"
        abspielen.translatesAutoresizingMaskIntoConstraints = false
        let neu = NSButton(title: "Aktualisieren", target: self, action: #selector(ladeAufnahmenKnopf))
        neu.translatesAutoresizingMaskIntoConstraints = false

        let v = NSView()
        for x in [suche, scroll, status, abspielen, neu] as [NSView] { v.addSubview(x) }
        NSLayoutConstraint.activate([
            suche.topAnchor.constraint(equalTo: v.topAnchor, constant: 10),
            suche.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: 12),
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
    }
    @objc func ladeAufnahmenKnopf() { ladeAufnahmen() }
    func ladeAufnahmen() {
        aufnahmenStatus?.stringValue = "Lade Aufnahmen …"
        guard let url = URL(string: "\(server)/api/dvr/entry/grid_finished?limit=2000") else { return }
        netz.dataTask(with: url) { [weak self] data, antwort, _ in
            let code = (antwort as? HTTPURLResponse)?.statusCode ?? 0
            let json = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            let eintraege = (json?["entries"] as? [[String: Any]]) ?? []
            let liste: [Aufnahme] = eintraege.compactMap { e in
                guard let uuid = e["uuid"] as? String else { return nil }
                func txt(_ k: String) -> String { (e[k] as? String) ?? "" }
                func zahl(_ k: String) -> Double { (e[k] as? NSNumber)?.doubleValue ?? 0 }
                let titel = txt("disp_title").isEmpty ? "(ohne Titel)" : txt("disp_title")
                let unter = txt("disp_subtitle").isEmpty ? txt("disp_extratext") : txt("disp_subtitle")
                let start = zahl("start_real") > 0 ? zahl("start_real") : zahl("start")
                let ende = zahl("stop_real") > 0 ? zahl("stop_real") : zahl("stop")
                return Aufnahme(uuid: uuid, titel: titel, untertitel: unter, sender: txt("channelname"), start: start, ende: ende)
            }.sorted { $0.start > $1.start }
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.aufnahmen = liste
                self.filtereAufnahmen()
                if code != 200 {
                    self.aufnahmenStatus?.stringValue = code == 403 || code == 401
                        ? "Kein Zugriff – der tvheadend-Benutzer braucht das Recht für Aufnahmen (DVR)."
                        : "Aufnahmen konnten nicht geladen werden."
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
        aufnahmenStatus?.stringValue = n == 1 ? "1 Aufnahme" : "\(n) Aufnahmen"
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
        let df = DateFormatter(); df.dateFormat = "dd.MM.yy HH:mm"
        switch id.rawValue {
        case "titel":
            feld.stringValue = a.untertitel.isEmpty ? a.titel : "\(a.titel) – \(a.untertitel)"
            feld.toolTip = feld.stringValue
        case "sender": feld.stringValue = a.sender
        case "datum": feld.stringValue = df.string(from: Date(timeIntervalSince1970: a.start))
        default: feld.stringValue = "\(Int((a.dauer / 60).rounded())) min"
        }
        feld.textColor = id.rawValue == "titel" ? .labelColor : .secondaryLabelColor
        return feld
    }
    @objc func aufnahmeDoppelklick() {
        guard let t = aufnahmenTabelle else { return }
        let row = t.clickedRow >= 0 ? t.clickedRow : t.selectedRow
        guard row >= 0, row < aufnahmenGefiltert.count else { return }
        spieleAufnahme(aufnahmenGefiltert[row])
    }
    func spieleAufnahme(_ a: Aufnahme) {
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
        weitereMenue?.setTitle("Weitere")
        window.title = "\(a.titel) – Aufnahme"
        sendungStart = 0; sendungEnde = 0
        zeige(a.titel, tip: a.untertitel.isEmpty ? a.titel : a.untertitel)
        zeigeVersatz()
        window.makeKeyAndOrderFront(nil)
    }

    // MARK: Infoleiste unten
    func baueInhalt() -> NSView {
        infoLeiste.material = .titlebar
        infoLeiste.blendingMode = .withinWindow
        infoLeiste.state = .followsWindowActiveState

        // Zeile 1: LIVE-Anzeige + Sendungstitel, Zeile 2: Zeiten und was danach kommt
        jetztLabel.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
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
        let knopf = NSButton(image: NSImage(systemSymbolName: "speaker.wave.2.fill", accessibilityDescription: "Ton")!,
                             target: self, action: #selector(stummSchalten))
        knopf.isBordered = false
        knopf.toolTip = "Ton aus/an (⌥⌘M)"
        let r = NSSlider(value: Double(lautstaerke), minValue: 0, maxValue: 150,
                         target: self, action: #selector(reglerBewegt(_:)))
        r.controlSize = .mini
        r.isContinuous = true
        r.toolTip = "Lautstärke (⌥⌘↑ / ⌥⌘↓)"
        r.widthAnchor.constraint(equalToConstant: 80).isActive = true
        // Stecknadel: immer im Vordergrund (sitzt oben rechts in der Senderleiste)
        obenKnopf.isBordered = false
        obenKnopf.imagePosition = .imageOnly
        obenKnopf.target = self
        obenKnopf.action = #selector(umschaltenVordergrund)
        let tonLeiste = NSStackView(views: [knopf, r])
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
        videoUnten = videoView.bottomAnchor.constraint(equalTo: infoLeiste.topAnchor)
        videoUntenOhneLeiste = videoView.bottomAnchor.constraint(equalTo: inhalt.bottomAnchor)
        NSLayoutConstraint.activate([
            videoView.topAnchor.constraint(equalTo: inhalt.topAnchor),
            videoView.leadingAnchor.constraint(equalTo: inhalt.leadingAnchor),
            videoView.trailingAnchor.constraint(equalTo: inhalt.trailingAnchor),
            infoLeiste.leadingAnchor.constraint(equalTo: inhalt.leadingAnchor),
            infoLeiste.trailingAnchor.constraint(equalTo: inhalt.trailingAnchor),
            infoLeiste.bottomAnchor.constraint(equalTo: inhalt.bottomAnchor),
        ])
        setzeLeiste()
        return inhalt
    }
    func setzeLeiste() {
        infoLeiste.isHidden = !infoAn
        videoUnten?.isActive = infoAn
        videoUntenOhneLeiste?.isActive = !infoAn
    }

    // MARK: Fenster immer passend zum 16:9-Bild (keine schwarzen Ränder)
    var leistenHoehe: CGFloat { infoAn ? leisteH : 0 }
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
        infoAn.toggle()
        setzeLeiste()
        infoItem.state = infoAn ? .on : .off
        window.contentView?.layoutSubtreeIfNeeded()
        passeFensterAn()
    }

    // MARK: Senderleiste
    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.flexibleSpace, .senderWahl, .weitere, .vordergrund]
    }
    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.senderWahl, .flexibleSpace, .weitere, .vordergrund]
    }
    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        if itemIdentifier == .vordergrund {
            let item = NSToolbarItem(itemIdentifier: itemIdentifier)
            item.view = obenKnopf
            item.label = "Immer im Vordergrund"
            item.visibilityPriority = .high
            return item
        }
        if itemIdentifier == .weitere {
            let item = NSToolbarItem(itemIdentifier: itemIdentifier)
            let p = NSPopUpButton(frame: .zero, pullsDown: true)
            p.controlSize = .small
            p.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
            p.addItem(withTitle: "Weitere")
            p.translatesAutoresizingMaskIntoConstraints = false
            p.widthAnchor.constraint(lessThanOrEqualToConstant: 170).isActive = true
            weitereMenue = p
            item.view = p
            item.label = "Weitere Sender"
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
        kontext.addItem(withTitle: "Favoriten bearbeiten …", action: #selector(favoritenBearbeiten), keyEquivalent: "")
        kontext.addItem(withTitle: "Aktuellen Sender hinzufügen", action: #selector(favoritHinzufuegen), keyEquivalent: "")
        kontext.addItem(withTitle: "Aktuellen Sender entfernen", action: #selector(favoritEntfernen), keyEquivalent: "")
        seg.menu = kontext
        segment = seg
        baueSegmente()
        item.view = seg
        item.label = "Sender"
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
            for zeile in text.components(separatedBy: .newlines) {
                let z = zeile.trimmingCharacters(in: .whitespaces)
                if z.hasPrefix("#EXTINF"), let komma = z.lastIndex(of: ",") {
                    name = String(z[z.index(after: komma)...])
                } else if let n = name, z.hasPrefix("http"), let r = z.range(of: "channelid/") {
                    let kanal = String(z[r.upperBound...].prefix { $0.isNumber })
                    if !kanal.isEmpty {
                        liste.append(Sender(id: "k" + kanal, name: n, tvhName: n, kanalID: kanal, taste: ""))
                    }
                    name = nil
                }
            }
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.kanaele = liste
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
        p.addItem(withTitle: "Weitere")          // Titel des Knopfs (bei Pull-down der erste Eintrag)
        for s in weitereSender {
            p.addItem(withTitle: s.name)
            p.lastItem?.representedObject = s.id
            p.lastItem?.target = self
            p.lastItem?.action = #selector(weitererGewaehlt(_:))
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
            weitereMenue?.setTitle("Weitere")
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
            seg.setLabel(f.name, forSegment: i)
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
        a.messageText = "Favoriten"
        a.informativeText = "Wähle bis zu \(maxFavoriten) Sender für die Leiste oben. Der Name ist optional (z. B. „ARD“ statt „Das Erste HD“). Kürzel: ⌥⌘1 bis ⌥⌘\(maxFavoriten)."
        var zeilen: [(NSPopUpButton, NSTextField)] = []
        var views: [[NSView]] = []
        for i in 0..<maxFavoriten {
            let pop = NSPopUpButton(frame: .zero, pullsDown: false)
            pop.addItem(withTitle: "— leer —")
            for k in auswahl { pop.addItem(withTitle: k.tvhName); pop.lastItem?.representedObject = k.kanalID }
            let feld = NSTextField(string: "")
            feld.placeholderString = "Name in der Leiste"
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
        a.addButton(withTitle: "Speichern")
        a.addButton(withTitle: "Abbrechen")
        a.addButton(withTitle: "Zurücksetzen")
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
        let runter = NSMenuItem(title: "Nächster Sender", action: #selector(naechsterSender),
                                keyEquivalent: String(UnicodeScalar(NSDownArrowFunctionKey)!))
        let hoch = NSMenuItem(title: "Voriger Sender", action: #selector(vorigerSender),
                              keyEquivalent: String(UnicodeScalar(NSUpArrowFunctionKey)!))
        senderMenu.addItem(runter)
        senderMenu.addItem(hoch)
        senderMenu.addItem(.separator())
        let aufnItem = NSMenuItem(title: "Aufnahmen …", action: #selector(aufnahmenZeigen), keyEquivalent: "a")
        aufnItem.keyEquivalentModifierMask = [.command, .shift]
        senderMenu.addItem(aufnItem)
        senderMenu.addItem(.separator())
        senderMenu.addItem(withTitle: "Favoriten bearbeiten …", action: #selector(favoritenBearbeiten), keyEquivalent: "e")
        senderMenu.addItem(withTitle: "Aktuellen Sender zu Favoriten", action: #selector(favoritHinzufuegen), keyEquivalent: "d")
        senderMenu.addItem(withTitle: "Aktuellen Sender aus Favoriten entfernen", action: #selector(favoritEntfernen), keyEquivalent: "")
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
        window.level = an ? .floating : .normal
        vordergrundItem?.state = an ? .on : .off
        obenKnopf.image = NSImage(systemSymbolName: an ? "pin.fill" : "pin", accessibilityDescription: "Immer im Vordergrund")
        obenKnopf.contentTintColor = an ? .controlAccentColor : .secondaryLabelColor
        obenKnopf.toolTip = an ? "Immer im Vordergrund: an (⌘T)" : "Immer im Vordergrund: aus (⌘T)"
    }
    @objc func serverEinstellen() { serverDialog(hinweis: nil) }

    // MARK: Update-Prüfung über GitHub-Releases
    @objc func updatesSuchen() { pruefeUpdate(stumm: false) }
    func pruefeUpdate(stumm: Bool) {
        // "https://github.com/NAME/REPO" → "NAME/REPO"
        let repo = githubURL.replacingOccurrences(of: "https://github.com/", with: "")
        guard !repo.contains("pr0xyzer"),
              let url = URL(string: "https://api.github.com/repos/\(repo)/releases/latest") else { return }
        var anfrage = URLRequest(url: url)
        anfrage.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        anfrage.setValue("Flimmerkiste", forHTTPHeaderField: "User-Agent")
        anfrage.timeoutInterval = 15
        URLSession.shared.dataTask(with: anfrage) { [weak self] data, _, _ in
            let json = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            let tag = (json?["tag_name"] as? String) ?? ""
            let seite = (json?["html_url"] as? String) ?? "\(githubURL)/releases/latest"
            let notizen = (json?["body"] as? String) ?? ""
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.defaults.set(Date().timeIntervalSince1970, forKey: "updateGeprueft")
                let neu = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
                let jetzt = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
                if neu.isEmpty {
                    if !stumm { self.meldung("Update-Prüfung nicht möglich", "GitHub ist gerade nicht erreichbar. Versuch es später noch einmal.") }
                    return
                }
                guard self.istNeuer(neu, als: jetzt) else {
                    if !stumm { self.meldung("Flimmerkiste ist aktuell", "Du hast die neueste Version \(jetzt).") }
                    return
                }
                // automatisch nur einmal pro Version erinnern
                if stumm && self.defaults.string(forKey: "updateUebersprungen") == neu { return }
                let a = NSAlert()
                a.messageText = "Flimmerkiste \(neu) ist da"
                var text = "Du hast Version \(jetzt)."
                // erste Zeilen der Release-Notizen ohne Markdown-Zeichen
                let kurz = notizen.components(separatedBy: .newlines)
                    .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "#*-> ").union(.whitespaces)) }
                    .filter { !$0.isEmpty && !$0.hasPrefix("Flimmerkiste \(neu)") }
                    .prefix(3).joined(separator: "\n")
                if !kurz.isEmpty { text += "\n\n" + kurz }
                a.informativeText = text
                a.addButton(withTitle: "Herunterladen")
                a.addButton(withTitle: "Später")
                a.addButton(withTitle: "Diese Version überspringen")
                switch a.runModal() {
                case .alertFirstButtonReturn:
                    if let u = URL(string: seite) { NSWorkspace.shared.open(u) }
                case .alertThirdButtonReturn:
                    self.defaults.set(neu, forKey: "updateUebersprungen")
                default: break
                }
            }
        }.resume()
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
        a.runModal()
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
        t.append(NSAttributedString(string: "Live-TV vom eigenen tvheadend-Server – mit Favoriten, Programminfo und 30 Minuten Timeshift.\n", attributes: normal))
        t.append(link(githubURL.replacingOccurrences(of: "https://", with: ""), githubURL))
        t.append(NSAttributedString(string: "\n\nServer: \(server.isEmpty ? "nicht eingestellt" : server)\n", attributes: grau))
        t.append(NSAttributedString(string: "Sender: \(kanaele.count)  ·  Favoriten: \(favoriten.count)\n", attributes: grau))
        t.append(NSAttributedString(string: "Wiedergabe mit ", attributes: grau))
        t.append(link("VLCKit", "https://code.videolan.org/videolan/VLCKit"))
        t.append(NSAttributedString(string: " (LGPL 2.1) · Sender und EPG von ", attributes: grau))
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
        a.informativeText = hinweis ?? "Adresse deines tvheadend-Servers, z. B. 192.168.178.20 oder tvserver.fritz.box. Ohne Port wird 9981 verwendet. Benutzer und Passwort nur, falls dein tvheadend eine Anmeldung verlangt."
        let adresse = NSTextField(string: server)
        adresse.placeholderString = "http://192.168.178.20:9981"
        let name = NSTextField(string: benutzer)
        name.placeholderString = "optional"
        let pw = NSSecureTextField(string: Schluesselbund.lesen())
        pw.placeholderString = "optional"
        for f in [adresse, name, pw] { f.widthAnchor.constraint(equalToConstant: 250).isActive = true }
        let grid = NSGridView(views: [
            [NSTextField(labelWithString: "Adresse:"), adresse],
            [NSTextField(labelWithString: "Benutzer:"), name],
            [NSTextField(labelWithString: "Passwort:"), pw],
        ])
        grid.rowSpacing = 8
        grid.column(at: 0).xPlacement = .trailing
        grid.frame = NSRect(x: 0, y: 0, width: 330, height: 90)
        a.accessoryView = grid
        a.addButton(withTitle: "Verbinden")
        a.addButton(withTitle: "Abbrechen")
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
            // anderer Server: Kanäle passen nicht mehr
            defaults.removeObject(forKey: "favoriten")
            defaults.removeObject(forKey: "senderKanal")
        }
        player.stop()
        startAusstehend = true
        zeige("Verbinde mit \(neu) …")
        ladePlaylist { [weak self] ok in
            guard let self = self else { return }
            if !ok {
                self.zeige("Keine Verbindung zu tvheadend")
                self.serverDialog(hinweis: "Unter \(neu) wurden keine Sender gefunden. Bitte Adresse, Port und Zugangsdaten prüfen.")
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
        appMenu.addItem(withTitle: "Über Flimmerkiste", action: #selector(ueber), keyEquivalent: "")
        appMenu.addItem(withTitle: "Nach Updates suchen …", action: #selector(updatesSuchen), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Server einstellen …", action: #selector(serverEinstellen), keyEquivalent: ",")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Flimmerkiste ausblenden", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Flimmerkiste beenden", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        haupt.addItem(appItem)

        // Bearbeiten-Menü, damit Kopieren/Einfügen in Textfeldern funktioniert
        let bearbItem = NSMenuItem()
        let bearb = NSMenu(title: "Bearbeiten")
        bearb.addItem(withTitle: "Ausschneiden", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        bearb.addItem(withTitle: "Kopieren", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        bearb.addItem(withTitle: "Einfügen", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        bearb.addItem(withTitle: "Alles auswählen", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        bearbItem.submenu = bearb
        haupt.addItem(bearbItem)

        let senderItem = NSMenuItem()
        baueSenderMenue()
        senderItem.submenu = senderMenu
        haupt.addItem(senderItem)

        let wiederItem = NSMenuItem()
        let wieder = NSMenu(title: "Wiedergabe")
        pauseItem = NSMenuItem(title: "Pause  (Leertaste)", action: #selector(pauseWeiter), keyEquivalent: "")
        wieder.addItem(pauseItem)
        aufholItem = NSMenuItem(title: "Aufholen (1,5×)", action: #selector(aufholenUmschalten), keyEquivalent: "j")
        wieder.addItem(aufholItem)
        wieder.addItem(withTitle: "Zurück zu live", action: #selector(zuLive), keyEquivalent: "l")
        wieder.addItem(.separator())
        for (titel, aktion) in [
            ("10 s zurück  (←)", #selector(zurueck10)),
            ("10 s vor  (→)", #selector(vor10)),
            ("1 min zurück  (⇧←)", #selector(zurueck60)),
            ("1 min vor  (⇧→)", #selector(vor60))] {
            wieder.addItem(NSMenuItem(title: titel, action: aktion, keyEquivalent: ""))
        }
        wiederItem.submenu = wieder
        haupt.addItem(wiederItem)

        let tonItem = NSMenuItem()
        let tonMenu = NSMenu(title: "Ton")
        let lauterItem = NSMenuItem(title: "Lauter", action: #selector(lauter),
                                    keyEquivalent: String(UnicodeScalar(NSUpArrowFunctionKey)!))
        lauterItem.keyEquivalentModifierMask = [.command, .option]
        let leiserItem = NSMenuItem(title: "Leiser", action: #selector(leiser),
                                    keyEquivalent: String(UnicodeScalar(NSDownArrowFunctionKey)!))
        leiserItem.keyEquivalentModifierMask = [.command, .option]
        stummItem = NSMenuItem(title: "Ton aus", action: #selector(stummSchalten), keyEquivalent: "m")
        stummItem.keyEquivalentModifierMask = [.command, .option]
        tonMenu.addItem(lauterItem)
        tonMenu.addItem(leiserItem)
        tonMenu.addItem(stummItem)
        tonItem.submenu = tonMenu
        haupt.addItem(tonItem)

        let ansichtItem = NSMenuItem()
        let ansicht = NSMenu(title: "Ansicht")
        vordergrundItem = NSMenuItem(title: "Immer im Vordergrund", action: #selector(umschaltenVordergrund), keyEquivalent: "t")
        ansicht.addItem(vordergrundItem)
        let leiste = NSMenuItem(title: "Senderleiste ein/aus", action: #selector(NSWindow.toggleToolbarShown(_:)), keyEquivalent: "t")
        leiste.keyEquivalentModifierMask = [.command, .option]
        ansicht.addItem(leiste)
        infoItem = NSMenuItem(title: "Infoleiste unten", action: #selector(umschaltenInfo), keyEquivalent: "i")
        infoItem.keyEquivalentModifierMask = [.command, .option]
        infoItem.state = infoAn ? .on : .off
        ansicht.addItem(infoItem)
        ansicht.addItem(withTitle: "Neu verbinden", action: #selector(neuLaden), keyEquivalent: "r")
        ansicht.addItem(.separator())
        for (titel, breite, taste) in [("Klein (480 px)", 480, "1"), ("Mittel (800 px)", 800, "2"), ("Groß (1280 px)", 1280, "3")] {
            let item = NSMenuItem(title: titel, action: #selector(groesse(_:)), keyEquivalent: taste)
            item.tag = breite
            ansicht.addItem(item)
        }
        ansicht.addItem(.separator())
        let vollbild = NSMenuItem(title: "Vollbild", action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f")
        vollbild.keyEquivalentModifierMask = [.command, .control]
        ansicht.addItem(vollbild)
        ansichtItem.submenu = ansicht
        haupt.addItem(ansichtItem)

        let fensterItem = NSMenuItem()
        let fenster = NSMenu(title: "Fenster")
        fenster.addItem(withTitle: "Minimieren", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        fenster.addItem(withTitle: "Schließen", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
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
