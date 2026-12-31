import Foundation
import Network

public struct Reconnection {
    public enum Action: Equatable {
        case none, connect, probe, wait(Duration), fail
    }

    private enum State: Equatable {
        case stopped, connecting, moved, waiting, expired(Duration), connected, probing
    }

    private var state = State.stopped
    private var delay = 1
    private var expediteAfter: ContinuousClock.Instant?
    private var retryLimit: ContinuousClock.Instant?
    public private(set) var deadline: ContinuousClock.Instant?

    public init() {}

    public mutating func begin() {
        self = Self()
        state = .connecting
    }

    public mutating func connected() -> Action {
        let moved = state == .moved
        self = Self()
        state = moved ? .probing : .connected
        return moved ? .probe : .none
    }

    public mutating func disconnect() {
        self = Self()
    }

    public mutating func suspend() {
        self = Self()
        state = .waiting
    }

    public mutating func failed(known: Bool, kind: String?, now: ContinuousClock.Instant) -> Action {
        guard state != .stopped else { return .none }
        guard known, !["auth", "invalid_port", "needs_update", "not_installed"].contains(kind ?? "") else {
            self = Self()
            return .fail
        }
        if deadline == nil { renew(now) }
        if let deadline, now >= deadline { return expire() }
        let previous = state
        state = .waiting
        if previous == .moved && expedite(now) {
            return .wait(.milliseconds(300))
        }
        let wait: Duration = previous == .connected || previous == .probing ? .milliseconds(300) : .seconds(delay)
        delay = min(delay * 2, 15)
        return .wait(wait)
    }

    public mutating func expire() -> Action {
        guard let deadline, let retryLimit else { return .none }
        self = Self()
        state = .expired(deadline.duration(to: retryLimit))
        return .fail
    }

    public mutating func retry(now: ContinuousClock.Instant) -> Action {
        guard state == .waiting else { return .none }
        if let deadline, now >= deadline { return expire() }
        state = .connecting
        return .connect
    }

    private mutating func expedite(_ now: ContinuousClock.Instant) -> Bool {
        if let expediteAfter, now < expediteAfter { return false }
        expediteAfter = now + .seconds(5)
        return true
    }

    private mutating func renew(_ now: ContinuousClock.Instant) {
        let limit = retryLimit ?? now + .seconds(360)
        retryLimit = limit
        deadline = min(limit, now + .seconds(180))
    }

    public mutating func resume(foreground: Bool, now: ContinuousClock.Instant) -> Action {
        switch state {
        case .stopped, .probing: return .none
        case .connected: return check()
        case .expired(let remaining):
            guard foreground || remaining > .zero else { return .none }
            if !foreground { retryLimit = now + remaining }
            renew(now)
            state = .connecting
            return .connect
        case .connecting, .moved, .waiting:
            if foreground {
                let retrying = deadline != nil || state == .waiting
                begin()
                if retrying { renew(now) }
                return .connect
            }
            if let retryLimit, now >= retryLimit { return expire() }
            if deadline != nil || state == .waiting { renew(now) }
            if state == .waiting {
                guard expedite(now) else { return .none }
                return retry(now: now)
            }
            state = .moved
            return .none
        }
    }

    public mutating func check() -> Action {
        guard state == .connected else { return .none }
        state = .probing
        return .probe
    }

    public mutating func checked(alive: Bool, now: ContinuousClock.Instant) -> Action {
        guard state == .probing else { return .none }
        if !alive { return failed(known: true, kind: "lost", now: now) }
        state = .connected
        return .none
    }
}

public func dialDirectly(_ host: String) -> Bool {
    guard !host.utf8.contains(0), !host.contains("%") else { return false }
    if let ip = IPv4Address(host) {
        let bytes = ip.rawValue
        guard bytes.map(String.init).joined(separator: ".") == host else { return false }
        switch (bytes[0], bytes[1]) {
        case (10, _), (127, _), (100, 64...127), (172, 16...31), (192, 168): return true
        default: return false
        }
    }
    var address = in6_addr()
    guard inet_pton(AF_INET6, host, &address) == 1, let ip = IPv6Address(host) else { return false }
    return ip.isLoopback || ip.rawValue[0] & 0xfe == 0xfc
}
