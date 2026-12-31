import Foundation
import Network

public struct Reconnection {
    public enum Action: Equatable {
        case none, connect, probe, wait(Duration), fail
    }

    private enum State {
        case stopped, connecting, moved, waiting, expired, connected, probing
    }

    private var state = State.stopped
    private var delay = 1
    private var expediteAfter: ContinuousClock.Instant?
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
        if deadline == nil { deadline = now + .seconds(180) }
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
        guard deadline != nil else { return .none }
        self = Self()
        state = .expired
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

    public mutating func resume(foreground: Bool, now: ContinuousClock.Instant) -> Action {
        switch state {
        case .stopped, .probing: return .none
        case .connecting, .moved:
            if !foreground { state = .moved }
            else if deadline != nil { deadline = now + .seconds(180) }
            return .none
        case .connected: return check()
        case .expired, .waiting:
            if foreground || state == .expired {
                begin()
                deadline = now + .seconds(180)
                return .connect
            }
            guard expedite(now) else { return .none }
            return retry(now: now)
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
    if let ip = IPv4Address(host) {
        let bytes = ip.rawValue
        switch (bytes[0], bytes[1]) {
        case (10, _), (127, _), (100, 64...127), (172, 16...31), (192, 168): return true
        default: return false
        }
    }
    guard let ip = IPv6Address(host) else { return false }
    return ip.isLoopback || ip.rawValue[0] & 0xfe == 0xfc
}
