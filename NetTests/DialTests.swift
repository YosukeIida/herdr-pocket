import XCTest
import HerdrKit
import NIOCore
import NIOPosix

final class DialTests: XCTestCase {
    func testClosingDuringLoginReleasesSocket() async throws {
        let accepted = expectation(description: "socket accepted")
        let closed = expectation(description: "peer saw close")
        let listener = try await ServerBootstrap(group: MultiThreadedEventLoopGroup.singleton)
            .childChannelInitializer { channel in
                channel.closeFuture.whenComplete { _ in closed.fulfill() }
                accepted.fulfill()
                return channel.eventLoop.makeSucceededVoidFuture()
            }
            .bind(to: SocketAddress(ipAddress: "127.0.0.1", port: 0)).get()
        defer { listener.close(promise: nil) }
        let transport = CitadelTransport(host: "127.0.0.1", port: try XCTUnwrap(listener.localAddress?.port),
                                         user: "test", auth: .password(""))
        let login = Task {
            try await transport.start(onBytes: { _ in }, onStderr: { _ in }, onClose: { _ in })
        }
        await fulfillment(of: [accepted], timeout: 2)
        transport.close()
        await fulfillment(of: [closed], timeout: 2)
        if case .success = await login.result { XCTFail("Unexpected login") }
    }

    func testCleanCloseBeforeLogin() async throws {
        let listener = try await ServerBootstrap(group: MultiThreadedEventLoopGroup.singleton)
            .childChannelInitializer { channel in
                channel.eventLoop.scheduleTask(in: .milliseconds(50)) { channel.close(promise: nil) }
                return channel.eventLoop.makeSucceededVoidFuture()
            }
            .bind(to: SocketAddress(ipAddress: "127.0.0.1", port: 0)).get()
        defer { listener.close(promise: nil) }
        let transport = CitadelTransport(host: "127.0.0.1", port: try XCTUnwrap(listener.localAddress?.port),
                                         user: "test", auth: .password(""))
        defer { transport.close() }
        let start = ContinuousClock.now
        do {
            try await transport.start(onBytes: { _ in }, onStderr: { _ in }, onClose: { _ in })
            XCTFail("Unexpected login")
        } catch let error as HerdrError {
            XCTAssertLessThan(start.duration(to: .now), .seconds(1))
            XCTAssertTrue(error.localizedDescription.contains("closed"), error.localizedDescription)
        }
    }

    func testLoopbackReadsEarlyBannerAndReportsRefusedPort() async throws {
        let listener = try await ServerBootstrap(group: MultiThreadedEventLoopGroup.singleton)
            .childChannelInitializer { channel in
                channel.writeAndFlush(ByteBuffer(string: "SSH-1.0-loopback\r\n"), promise: nil)
                return channel.eventLoop.makeSucceededVoidFuture()
            }
            .bind(to: SocketAddress(ipAddress: "127.0.0.1", port: 0)).get()
        defer { listener.close(promise: nil) }
        let port = try XCTUnwrap(listener.localAddress?.port)

        func connect(_ port: Int) async throws -> HerdrError {
            let transport = CitadelTransport(host: "127.0.0.1", port: port, user: "test", auth: .password(""))
            defer { transport.close() }
            do {
                try await transport.start(onBytes: { _ in }, onStderr: { _ in }, onClose: { _ in })
            } catch let error as HerdrError {
                return error
            }
            XCTFail("Unexpected SSH login")
            throw HerdrError.lost
        }

        let invalidPort = try await connect(65536)
        XCTAssertEqual(invalidPort.kind, "invalid_port")
        let invalid = try await connect(port)
        XCTAssertTrue(invalid.localizedDescription.contains("unsupportedVersion"), invalid.localizedDescription)
        try await listener.close()
        let refused = try await connect(port)
        XCTAssertTrue(refused.localizedDescription.contains("port \(port)"), refused.localizedDescription)
    }
}
