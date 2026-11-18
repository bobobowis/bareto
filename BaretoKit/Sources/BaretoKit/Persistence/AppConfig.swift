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

public struct SecondaryBarSettings: Codable, Equatable, Sendable {
  public var enabled: Bool
  public var placement: SecondaryBarPlacement
  /// Pausing the pointer in the menu bar opens the Secondary Bar instead of widening the bar.
  public var showOnHover: Bool
  /// Clicking the Bareto icon opens the Secondary Bar instead of widening the bar.
  public var showOnIconClick: Bool
  public var includeAlwaysHidden: Bool

  public init(
    enabled: Bool = true,
    placement: SecondaryBarPlacement = .underIcon,
    showOnHover: Bool = false,
    showOnIconClick: Bool = false,
    includeAlwaysHidden: Bool = true
  ) {
    self.enabled = enabled
    self.placement = placement
    self.showOnHover = showOnHover
    self.showOnIconClick = showOnIconClick
    self.includeAlwaysHidden = includeAlwaysHidden
  }
}

public struct NotchSettings: Codable, Equatable, Sendable {
  /// Items the notch covers are offered in the Secondary Bar.
  public var showBlockedInSecondaryBar: Bool
  /// Items the notch covers are moved to the hidden section so they stop taking up room.
  public var hideBlockedAutomatically: Bool

  public init(showBlockedInSecondaryBar: Bool = true, hideBlockedAutomatically: Bool = false) {
    self.showBlockedInSecondaryBar = showBlockedInSecondaryBar
    self.hideBlockedAutomatically = hideBlockedAutomatically
  }
}

public struct CommandBarSettings: Codable, Equatable, Sendable {
  public var clipboardHistoryEnabled: Bool
  public var clipboardLimit: Int

  public init(clipboardHistoryEnabled: Bool = false, clipboardLimit: Int = 100) {
    self.clipboardHistoryEnabled = clipboardHistoryEnabled
    self.clipboardLimit = clipboardLimit
  }
}

public struct AppConfig: Codable, Equatable, Sendable {
  public static let currentSchemaVersion = 8
  /// The profile every install starts with. A fixed ID keeps default configs comparable.
  public static let defaultProfileID = UUID(uuidString: "00000000-0000-4000-8000-000000000001")!

  public var schemaVersion: Int
  public var hasCompletedOnboarding: Bool
  public var general: GeneralSettings
  public var profiles: [Profile]
  public var activeProfileID: UUID
  public var itemOptions: [ItemOptions]
  public var secondaryBar: SecondaryBarSettings
  public var notch: NotchSettings
  public var commandBar: CommandBarSettings
  public var triggers: [Trigger]
  public var profilePairings: [ProfilePairing]
  public var spacers: [SpacerItem]
  public var groups: [ItemGroup]
  public var widgets: [Widget]
  public var shelf: ShelfSettings

  public init(
    schemaVersion: Int = AppConfig.currentSchemaVersion,
    hasCompletedOnboarding: Bool = false,
    general: GeneralSettings = GeneralSettings(),
    profiles: [Profile] = [Profile(id: AppConfig.defaultProfileID, name: "Default")],
    activeProfileID: UUID = AppConfig.defaultProfileID,
    itemOptions: [ItemOptions] = [],
    secondaryBar: SecondaryBarSettings = SecondaryBarSettings(),
    notch: NotchSettings = NotchSettings(),
    commandBar: CommandBarSettings = CommandBarSettings(),
    triggers: [Trigger] = [],
    profilePairings: [ProfilePairing] = [],
    spacers: [SpacerItem] = [],
    groups: [ItemGroup] = [],
    widgets: [Widget] = [],
    shelf: ShelfSettings = ShelfSettings()
  ) {
    self.schemaVersion = schemaVersion
    self.hasCompletedOnboarding = hasCompletedOnboarding
    self.general = general
    self.profiles = profiles
    self.activeProfileID = activeProfileID
    self.itemOptions = itemOptions
    self.secondaryBar = secondaryBar
    self.notch = notch
    self.commandBar = commandBar
    self.triggers = triggers
    self.profilePairings = profilePairings
    self.spacers = spacers
    self.groups = groups
    self.widgets = widgets
    self.shelf = shelf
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
