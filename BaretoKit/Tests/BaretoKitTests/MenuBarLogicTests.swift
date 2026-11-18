import Testing

@testable import BaretoKit

@Suite struct BarSourceTests {
  @Test func theSourceFollowsTheSystemVersion() {
    #expect(BarSource.forSystem(majorVersion: 14) == .extras)
    #expect(BarSource.forSystem(majorVersion: 26) == .extras)
    #expect(BarSource.forSystem(majorVersion: 27) == .agent)
  }
}
