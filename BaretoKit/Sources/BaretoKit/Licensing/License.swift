import CryptoKit
import Foundation

public enum LicenseTier: String, Codable, Sendable {
  case standard
  case pro
  case lifetime
}

/// What a license file says. It is signed, so none of it can be edited without the signature failing.
public struct LicensePayload: Codable, Equatable, Sendable {
  public var name: String
  public var email: String
  public var tier: LicenseTier
  public var issued: Date
  /// `nil` for a license that never expires.
  public var expires: Date?

  public init(name: String, email: String, tier: LicenseTier, issued: Date, expires: Date? = nil) {
    self.name = name
    self.email = email
    self.tier = tier
    self.issued = issued
    self.expires = expires
  }
}

public enum LicenseState: Equatable, Sendable {
  /// This build carries no license key to check against, so nothing is enforced.
  case notRequired
  case trial(daysLeft: Int)
  case trialEnded
  case licensed(LicensePayload)
  case expired(LicensePayload)

  public var summary: String {
    switch self {
    case .notRequired: "Development build — no license needed"
    case .trial(let days): days == 1 ? "Trial — 1 day left" : "Trial — \(days) days left"
    case .trialEnded: "Trial ended"
    case .licensed(let payload): "Licensed to \(payload.name) (\(payload.tier.rawValue.capitalized))"
    case .expired(let payload): "License for \(payload.name) has expired"
    }
  }
}

public enum LicenseError: Error, Equatable {
  case malformed
  case badSignature
}

/// A license is two base64 lines: the payload JSON, then its Ed25519 signature. It is checked
/// offline against the public key built into the app, so no server is involved.
public struct LicenseVerifier: Sendable {
  public static let trialLength = 28

  private let publicKey: Curve25519.Signing.PublicKey?

  /// `publicKeyBase64` comes from the app's Info.plist; a build without one enforces nothing.
  public init(publicKeyBase64: String?) {
    publicKey = publicKeyBase64.flatMap { Data(base64Encoded: $0) }
      .flatMap { try? Curve25519.Signing.PublicKey(rawRepresentation: $0) }
  }

  public var isEnforced: Bool { publicKey != nil }

  public func verify(_ license: String) throws -> LicensePayload {
    let lines = license.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
    guard lines.count == 2, let payloadData = Data(base64Encoded: lines[0]),
      let signature = Data(base64Encoded: lines[1])
    else { throw LicenseError.malformed }
    guard let publicKey, publicKey.isValidSignature(signature, for: payloadData) else {
      throw LicenseError.badSignature
    }
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    guard let payload = try? decoder.decode(LicensePayload.self, from: payloadData) else {
      throw LicenseError.malformed
    }
    return payload
  }

  public func state(license: String?, firstLaunch: Date, now: Date = Date()) -> LicenseState {
    guard isEnforced else { return .notRequired }
    if let license, let payload = try? verify(license) {
      if let expires = payload.expires, expires < now { return .expired(payload) }
      return .licensed(payload)
    }
    let elapsedDays = Int(now.timeIntervalSince(firstLaunch) / 86_400)
    let left = Self.trialLength - elapsedDays
    return left > 0 ? .trial(daysLeft: left) : .trialEnded
  }

  /// Produces a license. Lives here so tests and the vendor's own tooling share one format.
  public static func issue(_ payload: LicensePayload, with privateKey: Curve25519.Signing.PrivateKey) throws -> String {
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    encoder.outputFormatting = .sortedKeys
    let data = try encoder.encode(payload)
    let signature = try privateKey.signature(for: data)
    return data.base64EncodedString() + "\n" + signature.base64EncodedString()
  }
}

/// Where the license text and the first-launch date are kept.
public protocol LicenseStoring: AnyObject {
  var license: String? { get set }
  var firstLaunch: Date? { get set }
}

public final class DefaultsLicenseStore: LicenseStoring {
  private let defaults: UserDefaults

  public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

  public var license: String? {
    get { defaults.string(forKey: "license") }
    set { defaults.set(newValue, forKey: "license") }
  }

  public var firstLaunch: Date? {
    get { defaults.object(forKey: "firstLaunch") as? Date }
    set { defaults.set(newValue, forKey: "firstLaunch") }
  }
}

public final class InMemoryLicenseStore: LicenseStoring {
  public var license: String?
  public var firstLaunch: Date?

  public init() {}
}

@MainActor
public final class LicenseModel: ObservableObject {
  @Published public private(set) var state: LicenseState = .notRequired
  @Published public private(set) var lastError: String?

  private let verifier: LicenseVerifier
  private let store: any LicenseStoring
  private let now: () -> Date

  public init(verifier: LicenseVerifier, store: any LicenseStoring, now: @escaping () -> Date = Date.init) {
    self.verifier = verifier
    self.store = store
    self.now = now
    if store.firstLaunch == nil { store.firstLaunch = now() }
    refresh()
  }

  public func refresh() {
    state = verifier.state(license: store.license, firstLaunch: store.firstLaunch ?? now(), now: now())
  }

  /// Returns true when the license was accepted.
  @discardableResult
  public func enter(_ license: String) -> Bool {
    do {
      _ = try verifier.verify(license)
      store.license = license
      lastError = nil
      refresh()
      return true
    } catch LicenseError.badSignature {
      lastError = verifier.isEnforced ? "That license is not valid for Bareto." : "This build does not use licenses."
    } catch {
      lastError = "That does not look like a Bareto license."
    }
    return false
  }

  public func remove() {
    store.license = nil
    refresh()
  }
}
