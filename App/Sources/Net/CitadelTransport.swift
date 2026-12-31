import Foundation
import HerdrKit
import Citadel
import Crypto
import NIOCore
import NIOPosix
import NIOSSH

/// `ByteTransport` over an SSH exec channel (no PTY) running
/// `herdrConnectCommand`, via Citadel.
final class CitadelTransport: ByteTransport, @unchecked Sendable {
    enum Auth {
        case key(Curve25519.Signing.PrivateKey)
        case password(String)
    }

    let host: String, port: Int, user: String
    private let auth: Auth
    private let validator: HostKeys.Validator
    private let lock = NSLock()
    private var channels: [Channel] = []
    private var client: SSHClient?
    private var writer: TTYStdinWriter?
    private var task: Task<Void, Never>?
    private var closed = false
    private var onClose: (@Sendable (Error?) -> Void)?

    init(host: String, port: Int, user: String, auth: Auth) throws {
        validator = try HostKeys.Validator(host: host, port: port)
        self.host = host; self.port = port; self.user = user; self.auth = auth
    }

    func start(onBytes: @escaping @Sendable (Data) -> Void,
               onStderr: @escaping @Sendable (Data) -> Void,
               onClose: @escaping @Sendable (Error?) -> Void) async throws {
        guard (1...65535).contains(port) else {
            throw HerdrError(kind: "invalid_port", message: "SSH port must be between 1 and 65535")
        }
        let client: SSHClient
        do {
            let channel = try await dial()
            let settings = SSHClientSettings(host: host, port: port, authenticationMethod: { [auth, user] in
                switch auth {
                case .key(let k): .ed25519(username: user, privateKey: k)
                case .password(let p): .passwordBased(username: user, password: p)
                }
            }, hostKeyValidator: .custom(validator))
            client = try await withTaskExecutorPreference(LoginExecutor(channel)) {
                try await SSHClient.connect(on: channel, settings: settings)
            }
        } catch {
            close()
            throw Self.friendly(error, host: host, port: port, user: user)
        }
        let isClosed: Bool = lock.withLock {
            guard !closed else { return true }
            channels.removeAll()
            self.client = client
            self.onClose = onClose
            return false
        }
        if isClosed { try? await client.close(); throw HerdrError(code: -1, kind: "closed", message: "Disconnected") }

        // The exec channel lives in this task; `start` returns once stdin is writable.
        try await withCheckedThrowingContinuation { (ready: CheckedContinuation<Void, Error>) in
            let readyOnce = Once(ready)
            let t = Task.detached { [weak self] in
                var failure: Error?
                do {
                    try await client.withExec(herdrConnectCommand) { inbound, outbound in
                        self?.lock.withLock { self?.writer = outbound }
                        readyOnce.resume(.success(()))
                        for try await out in inbound {
                            switch out {
                            case .stdout(let b): onBytes(Data(b.readableBytesView))
                            case .stderr(let b): onStderr(Data(b.readableBytesView))
                            }
                        }
                    }
                } catch let e as SSHClient.CommandFailed where e.exitCode == 127 {
                    failure = HerdrError(code: -1, kind: "not_installed", message: "herdr-core is not installed on this machine",
                                         hint: "install herdr-core in ~/.local/bin")
                } catch is CancellationError {
                } catch {
                    failure = error
                }
                readyOnce.resume(.failure(failure ?? HerdrError.lost))
                self?.finish(failure)
            }
            lock.withLock { task = t }
        }
    }

    private func dial() async throws -> Channel {
        let bootstrap = ClientBootstrap(group: MultiThreadedEventLoopGroup.singleton)
            .connectTimeout(.seconds(12))
            .channelOption(ChannelOptions.autoRead, value: false)
            .channelInitializer { [self] channel in
                lock.withLock {
                    guard !closed else { return channel.eventLoop.makeFailedFuture(ChannelError.ioOnClosedChannel) }
                    channels.append(channel)
                    return channel.pipeline.addHandler(LoginEOF())
                }
            }
        if dialDirectly(host) {
            return try await bootstrap.connect(to: SocketAddress(ipAddress: host, port: port)).get()
        }
        return try await bootstrap.connect(host: host, port: port).get()
    }

    func write(_ data: Data) async throws {
        guard let w = lock.withLock({ closed ? nil : writer }) else { throw HerdrError.lost }
        try await w.write(ByteBuffer(bytes: data))
    }

    func close() { finish(nil) }

    private func finish(_ err: Error?) {
        let resources: (Task<Void, Never>?, SSHClient?, [Channel], (@Sendable (Error?) -> Void)?)? = lock.withLock {
            guard !closed else { return nil }
            closed = true
            defer { task = nil; client = nil; channels = []; onClose = nil; writer = nil }
            return (task, client, channels, onClose)
        }
        guard let (t, c, pending, cb) = resources else { return }
        t?.cancel()
        for channel in pending { channel.close(promise: nil) }
        if let c { Task.detached { try? await c.close() } }
        cb?(err)
    }

    /// SSH failures in words a person can act on.
    static func friendly(_ error: Error, host: String, port: Int, user: String) -> Error {
        if error is HostKeys.Mismatch || error is HostKeys.Unknown || error is KeyStore.KeyError { return error }
        if let e = error as? SSHClientError,
           [.allAuthenticationOptionsFailed, .unsupportedPasswordAuthentication, .unsupportedPrivateKeyAuthentication].contains(e) {
            return HerdrError(code: -1, kind: "auth", message: "\(host) didn't accept the login for \(user)",
                              hint: "add this app's public key to ~/.ssh/authorized_keys, or use a password")
        }
        if let channelError = error as? ChannelError, case .eof = channelError {
            return HerdrError(kind: "ssh", message: "\(host) closed the SSH connection before login")
        }
        let text = String(describing: error)
        if text.contains("connectTimeout") || text.contains("timeout") || text.contains("Timeout") {
            return HerdrError(code: -1, kind: "unreachable", message: "Couldn't reach \(host)", hint: "is Tailscale connected?")
        }
        if text.contains("connectionRefused") || text.contains("Connection refused") {
            return HerdrError(code: -1, kind: "unreachable", message: "\(host) refused the SSH connection", hint: "is sshd running on port \(port)?")
        }
        if text.contains("NIOConnectionError") || text.contains("unreachable") || text.contains("resolve") {
            return HerdrError(code: -1, kind: "unreachable", message: "Couldn't reach \(host)", hint: "check the address and your network")
        }
        return HerdrError(code: -1, kind: "ssh", message: "SSH to \(host) failed", hint: text)
    }
}

private final class LoginEOF: ChannelInboundHandler, Sendable {
    typealias InboundIn = ByteBuffer

    func channelInactive(context: ChannelHandlerContext) {
        context.fireErrorCaught(ChannelError.eof)
        context.fireChannelInactive()
    }
}

/// Resumes a continuation at most once.
private final class Once: @unchecked Sendable {
    private let lock = NSLock()
    private var cont: CheckedContinuation<Void, Error>?
    init(_ c: CheckedContinuation<Void, Error>) { cont = c }
    func resume(_ r: Result<Void, Error>) {
        let c: CheckedContinuation<Void, Error>? = lock.withLock { defer { cont = nil }; return cont }
        c?.resume(with: r)
    }
}

// Adapted from zzulanas/herdr-ios App/Sources/Net/SSHDial.swift (Apache-2.0).
private final class LoginExecutor: TaskExecutor {
    private let channel: Channel
    init(_ channel: Channel) { self.channel = channel }

    func enqueue(_ job: consuming ExecutorJob) {
        let pending = UnownedJob(job)
        channel.eventLoop.execute { [self] in
            pending.runSynchronously(on: asUnownedTaskExecutor())
            if (try? channel.pipeline.syncOperations.handler(type: NIOSSHHandler.self)) != nil {
                channel.setOption(ChannelOptions.autoRead, value: true).whenFailure { _ in }
            }
        }
    }
}
