import XCTest
import HerdrKit
import NIOCore
import NIOPosix

final class DialTests: XCTestCase {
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
