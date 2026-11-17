import CryptoKit
import Foundation
import Testing

@testable import BaretoKit

@Suite struct LicenseVerifierTests {
  private let privateKey = Curve25519.Signing.PrivateKey()
  private var verifier: LicenseVerifier {
    LicenseVerifier(publicKeyBase64: privateKey.publicKey.rawRepresentation.base64EncodedString())
  }
  private let day: TimeInterval = 86_400
  private let start = Date(timeIntervalSince1970: 1_800_000_000)

  private func payload(expires: Date? = nil) -> LicensePayload {
    LicensePayload(name: "Ada Lovelace", email: "ada@example.com", tier: .pro, issued: start, expires: expires)
  }

  @Test func aSignedLicenseVerifies() throws {
    let license = try LicenseVerifier.issue(payload(), with: privateKey)
    #expect(try verifier.verify(license) == payload())
  }

  @Test func aTamperedPayloadIsRejected() throws {
    let license = try LicenseVerifier.issue(payload(), with: privateKey)
    let lines = license.split(separator: "\n")
    var forged = payload()
    forged.tier = .lifetime
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    encoder.outputFormatting = .sortedKeys
    let tampered = try encoder.encode(forged).base64EncodedString() + "\n" + lines[1]
    #expect(throws: LicenseError.badSignature) { try verifier.verify(tampered) }
  }

  @Test func aLicenseFromAnotherKeyIsRejected() throws {
    let license = try LicenseVerifier.issue(payload(), with: Curve25519.Signing.PrivateKey())
    #expect(throws: LicenseError.badSignature) { try verifier.verify(license) }
  }

  @Test func garbageIsMalformed() {
    #expect(throws: LicenseError.malformed) { try verifier.verify("hello") }
    #expect(throws: LicenseError.malformed) { try verifier.verify("not base64!\nalso not") }
    #expect(throws: LicenseError.malformed) { try verifier.verify("") }
  }

  @Test func trialCountsDownThenEnds() {
    #expect(verifier.state(license: nil, firstLaunch: start, now: start) == .trial(daysLeft: 28))
    #expect(verifier.state(license: nil, firstLaunch: start, now: start + 27.5 * day) == .trial(daysLeft: 1))
    #expect(verifier.state(license: nil, firstLaunch: start, now: start + 28 * day) == .trialEnded)
  }

  @Test func aValidLicenseBeatsTheTrialClock() throws {
    let license = try LicenseVerifier.issue(payload(), with: privateKey)
    #expect(verifier.state(license: license, firstLaunch: start, now: start + 400 * day) == .licensed(payload()))
  }

  @Test func subscriptionsExpire() throws {
    let expiring = payload(expires: start + 365 * day)
    let license = try LicenseVerifier.issue(expiring, with: privateKey)
    #expect(verifier.state(license: license, firstLaunch: start, now: start + 100 * day) == .licensed(expiring))
    #expect(verifier.state(license: license, firstLaunch: start, now: start + 366 * day) == .expired(expiring))
  }

  @Test func aBuildWithoutAKeyEnforcesNothing() {
    let open = LicenseVerifier(publicKeyBase64: nil)
    #expect(!open.isEnforced)
    #expect(open.state(license: nil, firstLaunch: start, now: start + 900 * day) == .notRequired)
    #expect(LicenseVerifier(publicKeyBase64: "not a key").state(license: nil, firstLaunch: start) == .notRequired)
  }

  @Test func summariesReadNaturally() {
    #expect(LicenseState.trial(daysLeft: 1).summary == "Trial — 1 day left")
    #expect(LicenseState.trial(daysLeft: 12).summary == "Trial — 12 days left")
    #expect(LicenseState.licensed(payload()).summary == "Licensed to Ada Lovelace (Pro)")
  }
}

@MainActor
@Suite struct LicenseModelTests {
  private let privateKey = Curve25519.Signing.PrivateKey()
  private let start = Date(timeIntervalSince1970: 1_800_000_000)

  private func make(now: Date? = nil) -> (LicenseModel, InMemoryLicenseStore) {
    let store = InMemoryLicenseStore()
    let verifier = LicenseVerifier(publicKeyBase64: privateKey.publicKey.rawRepresentation.base64EncodedString())
    let current = now ?? start
    return (LicenseModel(verifier: verifier, store: store, now: { current }), store)
  }

  @Test func firstLaunchStartsTheTrialAndIsRemembered() {
    let (model, store) = make()
    #expect(model.state == .trial(daysLeft: 28))
    #expect(store.firstLaunch == start)
  }

  @Test func enteringAValidLicenseStoresIt() throws {
    let (model, store) = make()
    let payload = LicensePayload(name: "Ada", email: "ada@example.com", tier: .standard, issued: start)
    let license = try LicenseVerifier.issue(payload, with: privateKey)
    #expect(model.enter(license))
    #expect(model.state == .licensed(payload))
    #expect(store.license == license)
    model.remove()
    #expect(model.state == .trial(daysLeft: 28))
  }

  @Test func aBadLicenseIsRefusedWithAReasonAndNotStored() throws {
    let (model, store) = make()
    #expect(!model.enter("nonsense"))
    #expect(model.lastError == "That does not look like a Bareto license.")
    let stranger = try LicenseVerifier.issue(
      LicensePayload(name: "X", email: "x@example.com", tier: .pro, issued: start),
      with: Curve25519.Signing.PrivateKey())
    #expect(!model.enter(stranger))
    #expect(model.lastError == "That license is not valid for Bareto.")
    #expect(store.license == nil)
  }
}
