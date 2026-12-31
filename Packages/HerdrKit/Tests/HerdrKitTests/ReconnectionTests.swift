import XCTest
@testable import HerdrKit

final class ReconnectionTests: XCTestCase {
    private let now = ContinuousClock.now
    private var link = Reconnection()

    func testLaunchBackoffAndDeadline() {
        link.begin()
        XCTAssertEqual(link.failed(known: false, kind: "unreachable", now: now), .fail)
        XCTAssertEqual(link.resume(foreground: false, now: now), .none)
        link.begin()
        var time = now
        for seconds in [1, 2, 4, 8, 15, 15] {
            XCTAssertEqual(link.failed(known: true, kind: "unreachable", now: time), .wait(.seconds(seconds)))
            time += .seconds(seconds)
            XCTAssertEqual(link.retry(now: time), .connect)
        }
        XCTAssertEqual(link.deadline, now + .seconds(180))
        XCTAssertEqual(link.failed(known: true, kind: "lost", now: now + .seconds(179)), .wait(.seconds(15)))
        let end = now + .seconds(180)
        XCTAssertEqual(link.retry(now: end), .fail)
        XCTAssertEqual(link.retry(now: end), .none)
        XCTAssertEqual(link.resume(foreground: false, now: end), .connect)
        XCTAssertEqual(link.deadline, end + .seconds(180))
        XCTAssertEqual(link.expire(), .fail)
        XCTAssertEqual(link.resume(foreground: true, now: end), .connect)
    }

    func testAuthAndDisconnectBlockAutomaticRecovery() {
        link.begin()
        XCTAssertEqual(link.failed(known: true, kind: "auth", now: now), .fail)
        for foreground in [true, false] {
            XCTAssertEqual(link.resume(foreground: foreground, now: now), .none)
        }
        link.begin()
        XCTAssertEqual(link.failed(known: true, kind: "lost", now: now), .wait(.seconds(1)))
        link.disconnect()
        XCTAssertEqual(link.failed(known: true, kind: "lost", now: now), .none)
        XCTAssertEqual(link.retry(now: now), .none)
        XCTAssertEqual(link.resume(foreground: false, now: now), .none)
        XCTAssertEqual(link.resume(foreground: true, now: now), .none)
    }

    func testSwitchingMachinesDiscardsTheOldRetryAndDeadline() {
        link.begin()
        XCTAssertEqual(link.failed(known: true, kind: "lost", now: now), .wait(.seconds(1)))
        link.begin()
        XCTAssertEqual(link.retry(now: now + .seconds(1)), .none)
        XCTAssertEqual(link.expire(), .none)
        XCTAssertEqual(link.connected(), .none)
    }

    func testPathFlapsDuringWaitAndDial() {
        link.begin()
        XCTAssertEqual(link.failed(known: true, kind: "lost", now: now), .wait(.seconds(1)))
        XCTAssertEqual(link.resume(foreground: false, now: now), .connect)
        XCTAssertEqual(link.resume(foreground: false, now: now), .none)
        XCTAssertEqual(link.failed(known: true, kind: "lost", now: now), .wait(.seconds(2)))
        XCTAssertEqual(link.resume(foreground: false, now: now), .none)
        XCTAssertEqual(link.retry(now: now + .seconds(2)), .connect)
        XCTAssertEqual(link.resume(foreground: false, now: now + .seconds(2)), .none)
        XCTAssertEqual(link.connected(), .probe)
        XCTAssertEqual(link.deadline, nil)
        XCTAssertEqual(link.checked(alive: true, now: now), .none)
        XCTAssertEqual(link.resume(foreground: false, now: now), .probe)
        XCTAssertEqual(link.resume(foreground: false, now: now), .none)
    }

    func testForegroundDuringRetryRestartsAttemptAndRenewsDeadline() {
        link.begin()
        XCTAssertEqual(link.resume(foreground: false, now: now), .none)
        XCTAssertEqual(link.failed(known: true, kind: "lost", now: now), .wait(.milliseconds(300)))
        XCTAssertEqual(link.retry(now: now + .seconds(1)), .connect)
        let later = now + .seconds(200)
        XCTAssertEqual(link.resume(foreground: true, now: later), .connect)
        XCTAssertEqual(link.deadline, later + .seconds(180))
        XCTAssertEqual(link.connected(), .none)
        XCTAssertEqual(link.expire(), .none)
    }

    func testForegroundRestartsInitialDial() {
        link.begin()
        XCTAssertEqual(link.resume(foreground: true, now: now), .connect)
        XCTAssertNil(link.deadline)
        XCTAssertEqual(link.failed(known: false, kind: "lost", now: now), .fail)
    }

    func testTimeOfflineAfterExpiryDoesNotConsumeTheNextRound() {
        link.begin()
        _ = link.failed(known: true, kind: "lost", now: now)
        XCTAssertEqual(link.retry(now: now + .seconds(180)), .fail)
        let online = now + .seconds(3600)
        XCTAssertEqual(link.resume(foreground: false, now: online), .connect)
        XCTAssertEqual(link.deadline, online + .seconds(180))
        XCTAssertEqual(link.expire(), .fail)
        XCTAssertEqual(link.resume(foreground: false, now: online + .seconds(181)), .none)
    }

    func testNetworkRenewsWaitingAndRunningRetriesWithinSixMinutes() {
        for running in [false, true] {
            link.begin()
            _ = link.failed(known: true, kind: "lost", now: now)
            if running { XCTAssertEqual(link.retry(now: now + .seconds(174)), .connect) }
            XCTAssertEqual(link.resume(foreground: false, now: now + .seconds(175)), running ? .none : .connect)
            XCTAssertEqual(link.deadline, now + .seconds(355))
            for second in stride(from: 180, to: 360, by: 5) {
                XCTAssertEqual(link.resume(foreground: false, now: now + .seconds(second)), .none)
            }
            XCTAssertEqual(link.deadline, now + .seconds(360))
            XCTAssertEqual(link.expire(), .fail)
            XCTAssertEqual(link.resume(foreground: false, now: now + .seconds(361)), .none)
            XCTAssertEqual(link.resume(foreground: true, now: now + .seconds(362)), .connect)
        }
    }

    func testTimeoutChecksBeforeDropping() {
        link.begin()
        XCTAssertEqual(link.connected(), .none)
        XCTAssertEqual(link.check(), .probe)
        XCTAssertEqual(link.check(), .none)
        XCTAssertEqual(link.checked(alive: true, now: now), .none)
        XCTAssertEqual(link.check(), .probe)
        XCTAssertEqual(link.checked(alive: false, now: now), .wait(.milliseconds(300)))
        XCTAssertEqual(link.retry(now: now + .milliseconds(300)), .connect)
    }

    func testDialRoute() {
        for host in ["100.64.0.0", "100.127.255.255", "fd7a:115c:a1e0::1", "fd00::1", "10.1.1.1",
                     "172.16.0.1", "172.31.255.255", "192.168.0.1", "127.0.0.1", "::1"] {
            XCTAssertTrue(dialDirectly(host), host)
        }
        for host in ["100.63.255.255", "100.128.0.0", "172.15.0.1", "172.32.0.1", "8.8.8.8",
                     "2606:4700:4700::1111", "box.ts.net", "localhost", "10.invalid", "127.1", "010.0.0.1", "127.0.00.1", "fd00::1%en0"] {
            XCTAssertFalse(dialDirectly(host), host)
        }
    }
}
