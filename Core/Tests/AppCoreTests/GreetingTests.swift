import XCTest
import AppCore

final class GreetingTests: XCTestCase {
    func testMessageIsNotEmpty() {
        XCTAssertEqual(Greeting.message, "Hello from AppCore")
    }
}
