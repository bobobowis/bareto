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
  public static let currentSchemaVersion = 2
  /// The profile every install starts with. A fixed ID keeps default configs comparable.
  public static let defaultProfileID = UUID(uuidString: "00000000-0000-4000-8000-000000000001")!

  public var schemaVersion: Int
  public var hasCompletedOnboarding: Bool
  public var general: GeneralSettings
  public var profiles: [Profile]
  public var activeProfileID: UUID
  public var itemOptions: [ItemOptions]

  public init(
    schemaVersion: Int = AppConfig.currentSchemaVersion,
    hasCompletedOnboarding: Bool = false,
    general: GeneralSettings = GeneralSettings(),
    profiles: [Profile] = [Profile(id: AppConfig.defaultProfileID, name: "Default")],
    activeProfileID: UUID = AppConfig.defaultProfileID,
    itemOptions: [ItemOptions] = []
  ) {
    self.schemaVersion = schemaVersion
    self.hasCompletedOnboarding = hasCompletedOnboarding
    self.general = general
    self.profiles = profiles
    self.activeProfileID = activeProfileID
    self.itemOptions = itemOptions
  }

  public var activeProfile: Profile {
    get {
      profiles.first { $0.id == activeProfileID } ?? profiles.first ?? Profile(id: activeProfileID, name: "Default")
    }
    set {
      if let index = profiles.firstIndex(where: { $0.id == newValue.id }) {
        profiles[index] = newValue
      } else {
        profiles.append(newValue)
      }
      activeProfileID = newValue.id
    }
  }

  public func options(for id: MenuItemID) -> ItemOptions {
    itemOptions.first { $0.id == id } ?? ItemOptions(id: id)
  }

  /// Stores `options`, dropping the entry when it holds nothing but defaults.
  public mutating func setOptions(_ options: ItemOptions) {
    itemOptions.removeAll { $0.id == options.id }
    if !options.isDefault { itemOptions.append(options) }
  }
}
