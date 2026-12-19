import Foundation
import Combine
import Network
import CryptoKit
import Security

enum PeerTurn: Codable, Equatable {
    case move(CheckersMove)
    case ready
    case shot(GridCoord)
    case reply(BattleshipTurnPayload, NavalShip?)
}

/// Each connection is one game. Only the three-digit room prefix is advertised.
@MainActor
public final class NearbyMatch: ObservableObject {
    enum Status { case idle, hosting, searching, connected, failed }
    @Published private(set) var status = Status.idle
    @Published private(set) var game = ""
    @Published private(set) var code = ""
    @Published private(set) var checkers: CheckersSession?
    @Published private(set) var battle: BattleshipSession?
    private var listener: NWListener?
    private var browser: NWBrowser?
    private var connection: NWConnection?
    private var deadline: Task<Void, Never>?
    private var host = false
    private var sent = 0
    private var received = 0
    private let type = "_axo-play._tcp"
    private var service: String { "Axolotl-1-\(game)-\(code.prefix(3))" }
    var port: NWEndpoint.Port? {
        guard let port = listener?.port, port.rawValue > 0 else { return nil }
        return port
    }

    private struct Packet: Codable {
        let game: String
        let sequence: Int
        let turn: PeerTurn
    }

    public init() {}

    private func parameters() -> NWParameters {
        let tls = NWProtocolTLS.Options()
        let key = SymmetricKey(data: Data(code.utf8))
        let secret = HMAC<SHA256>.authenticationCode(for: Data(service.utf8), using: key)
        let psk = secret.withUnsafeBytes { DispatchData(bytes: $0) }
        let identity = Data(service.utf8).withUnsafeBytes { DispatchData(bytes: $0) }
        sec_protocol_options_add_pre_shared_key(tls.securityProtocolOptions, psk as __DispatchData, identity as __DispatchData)
        let tcp = NWProtocolTCP.Options()
        tcp.enableKeepalive = true
        tcp.keepaliveIdle = 10
        let result = NWParameters(tls: tls, tcp: tcp)
        result.includePeerToPeer = true
        return result
    }

    func create(_ game: String, loopback: Bool = false) {
        leave()
        self.game = game
        host = true
        code = String(Int.random(in: 100_000_000...999_999_999))
        status = .hosting
        do {
            let options = parameters()
            if loopback {
                options.includePeerToPeer = false
                options.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
            }
            let server = try NWListener(using: options)
            listener = server
            if !loopback { server.service = .init(name: service, type: type) }
            server.stateUpdateHandler = { [weak self, weak server] state in
                MainActor.assumeIsolated {
                    guard let self, let server, self.listener === server else { return }
                    if case .failed = state { self.fail() }
                }
            }
            server.newConnectionHandler = { [weak self, weak server] peer in
                MainActor.assumeIsolated {
                    guard let self, let server, self.listener === server, self.connection == nil else {
                        peer.cancel()
                        return
                    }
                    self.attach(peer)
                }
            }
            server.start(queue: .main)
            timeout(180)
        } catch { fail() }
    }

    func join(_ game: String, code: String, endpoint: NWEndpoint? = nil) {
        leave()
        guard code.count == 9, code.allSatisfy({ $0.isASCII && $0.isNumber }) else { fail(); return }
        self.game = game
        self.code = code
        host = false
        status = .searching
        timeout(20)
        if let endpoint {
            let direct = parameters()
            direct.includePeerToPeer = false
            attach(NWConnection(to: endpoint, using: direct))
            return
        }
        let options = NWParameters.tcp
        options.includePeerToPeer = true
        let search = NWBrowser(for: .bonjour(type: type, domain: nil), using: options)
        browser = search
        search.stateUpdateHandler = { [weak self, weak search] state in
            MainActor.assumeIsolated {
                guard let self, let search, self.browser === search else { return }
                if case .failed = state { self.fail() }
            }
        }
        search.browseResultsChangedHandler = { [weak self, weak search] results, _ in
            MainActor.assumeIsolated {
                guard let self, let search, self.browser === search, self.connection == nil else { return }
                for result in results {
                    guard case let .service(name, _, _, _) = result.endpoint, name == self.service else { continue }
                    self.attach(NWConnection(to: result.endpoint, using: self.parameters()))
                    return
                }
            }
        }
        search.start(queue: .main)
    }

    private func timeout(_ seconds: Int) {
        deadline?.cancel()
        deadline = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { self?.fail() }
        }
    }

    private func attach(_ peer: NWConnection) {
        connection = peer
        timeout(12)
        peer.stateUpdateHandler = { [weak self, weak peer] state in
            MainActor.assumeIsolated {
                guard let self, let peer, self.connection === peer else { return }
                switch state {
                case .ready:
                    self.listener?.cancel()
                    self.listener = nil
                    self.browser?.cancel()
                    self.browser = nil
                    self.deadline?.cancel()
                    let send: (PeerTurn) -> Void = { [weak self] in self?.send($0) }
                    if self.game == "checkers" {
                        self.checkers = CheckersSession(host: self.host, send: send)
                    } else {
                        self.battle = BattleshipSession(host: self.host, send: send)
                    }
                    self.status = .connected
                    self.receive(peer)
                case .failed, .cancelled: self.fail()
                default: break
                }
            }
        }
        peer.start(queue: .main)
    }

    private func send(_ turn: PeerTurn) {
        guard status == .connected, let connection else { return }
        let packet = Packet(game: game, sequence: sent, turn: turn)
        guard let data = try? JSONEncoder().encode(packet), data.count <= 4096 else { fail(); return }
        sent += 1
        let header = Data([UInt8(data.count >> 8), UInt8(data.count & 255)])
        connection.send(content: header + data, completion: .contentProcessed { [weak self, weak connection] error in
            MainActor.assumeIsolated {
                if error != nil, let connection, self?.connection === connection { self?.fail() }
            }
        })
    }

    private func receive(_ peer: NWConnection, length: Int? = nil) {
        let count = length ?? 2
        peer.receive(minimumIncompleteLength: count, maximumLength: count) { [weak self, weak peer] data, _, _, error in
            MainActor.assumeIsolated {
                guard let self, let peer, self.connection === peer else { return }
                guard error == nil, let data, data.count == count else { self.fail(); return }
                if length == nil {
                    let size = data.reduce(0) { $0 * 256 + Int($1) }
                    guard (1...4096).contains(size) else { self.fail(); return }
                    self.receive(peer, length: size)
                } else {
                    guard let packet = try? JSONDecoder().decode(Packet.self, from: data),
                          packet.game == self.game, packet.sequence == self.received,
                          (self.checkers?.accept(packet.turn) ?? self.battle?.accept(packet.turn)) == true
                    else { self.fail(); return }
                    self.received += 1
                    self.receive(peer)
                }
            }
        }
    }

    private func fail() {
        leave()
        status = .failed
    }

    public func leave() {
        deadline?.cancel()
        listener?.cancel()
        listener = nil
        browser?.cancel()
        browser = nil
        connection?.cancel()
        connection = nil
        checkers = nil
        battle = nil
        code = ""
        sent = 0
        received = 0
        status = .idle
    }

    deinit {
        deadline?.cancel()
        browser?.cancel()
        listener?.cancel()
        connection?.cancel()
    }
}
