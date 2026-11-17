import Foundation

/// Where a menu bar item lives.
public enum MenuBarSection: String, Codable, CaseIterable, Sendable {
  case shown
  case hidden
  case alwaysHidden
}

public struct GeneralSettings: Codable, Equatable, Sendable {
  public var revealOnClick: Bool
  public var revealOnHover: Bool
  public var hoverDelay: Double
  public var revealOnScroll: Bool
  public var autoRehide: Bool
  public var autoRehideDelay: Double
  public var newItemPlacement: MenuBarSection

  public init(
    revealOnClick: Bool = true,
    revealOnHover: Bool = false,
    hoverDelay: Double = 0.25,
    revealOnScroll: Bool = false,
    autoRehide: Bool = true,
    autoRehideDelay: Double = 10,
    newItemPlacement: MenuBarSection = .shown
  ) {
    self.revealOnClick = revealOnClick
    self.revealOnHover = revealOnHover
    self.hoverDelay = hoverDelay
    self.revealOnScroll = revealOnScroll
    self.autoRehide = autoRehide
    self.autoRehideDelay = autoRehideDelay
    self.newItemPlacement = newItemPlacement
  }
}

public struct AppConfig: Codable, Equatable, Sendable {
  public static let currentSchemaVersion = 1

  public var schemaVersion: Int
  public var hasCompletedOnboarding: Bool
  public var general: GeneralSettings

  public init(
    schemaVersion: Int = AppConfig.currentSchemaVersion,
    hasCompletedOnboarding: Bool = false,
    general: GeneralSettings = GeneralSettings()
  ) {
    self.schemaVersion = schemaVersion
    self.hasCompletedOnboarding = hasCompletedOnboarding
    self.general = general
  }
}
