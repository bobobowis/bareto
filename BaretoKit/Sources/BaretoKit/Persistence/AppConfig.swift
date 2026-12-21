import Foundation

public struct SecondaryBarSettings: Codable, Equatable, Sendable {
  public var enabled: Bool
  public var placement: SecondaryBarPlacement
  /// Pausing the pointer in the menu bar opens the Secondary Bar.
  public var showOnHover: Bool
  /// Seconds the pointer must rest in the menu bar before the Secondary Bar opens.
  public var hoverDelay: Double
  /// Clicking the Bareto icon opens the Secondary Bar, when it does not open the Shelf.
  public var showOnIconClick: Bool

  public init(
    enabled: Bool = true,
    placement: SecondaryBarPlacement = .underIcon,
    showOnHover: Bool = false,
    hoverDelay: Double = 0.25,
    showOnIconClick: Bool = false
  ) {
    self.enabled = enabled
    self.placement = placement
    self.showOnHover = showOnHover
    self.hoverDelay = hoverDelay
    self.showOnIconClick = showOnIconClick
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
  public static let currentSchemaVersion = 12
  /// The profile every install starts with. A fixed ID keeps default configs comparable.
  public static let defaultProfileID = UUID(uuidString: "00000000-0000-4000-8000-000000000001")!

  public var schemaVersion: Int
  public var hasCompletedOnboarding: Bool
  public var profiles: [Profile]
  public var activeProfileID: UUID
  public var secondaryBar: SecondaryBarSettings
  public var commandBar: CommandBarSettings
  public var triggers: [Trigger]
  public var profilePairings: [ProfilePairing]
  public var spacers: [SpacerItem]
  public var groups: [ItemGroup]
  public var widgets: [Widget]
  public var shelf: ShelfSettings
  public var curtain: CurtainSettings

  public init(
    schemaVersion: Int = AppConfig.currentSchemaVersion,
    hasCompletedOnboarding: Bool = false,
    profiles: [Profile] = [Profile(id: AppConfig.defaultProfileID, name: "Default")],
    activeProfileID: UUID = AppConfig.defaultProfileID,
    secondaryBar: SecondaryBarSettings = SecondaryBarSettings(),
    commandBar: CommandBarSettings = CommandBarSettings(),
    triggers: [Trigger] = [],
    profilePairings: [ProfilePairing] = [],
    spacers: [SpacerItem] = [],
    groups: [ItemGroup] = [],
    widgets: [Widget] = [],
    shelf: ShelfSettings = ShelfSettings(),
    curtain: CurtainSettings = CurtainSettings()
  ) {
    self.schemaVersion = schemaVersion
    self.hasCompletedOnboarding = hasCompletedOnboarding
    self.profiles = profiles
    self.activeProfileID = activeProfileID
    self.secondaryBar = secondaryBar
    self.commandBar = commandBar
    self.triggers = triggers
    self.profilePairings = profilePairings
    self.spacers = spacers
    self.groups = groups
    self.widgets = widgets
    self.shelf = shelf
    self.curtain = curtain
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
}

/// What a plain click on the Bareto icon opens.
public enum IconClickAction: String, CaseIterable, Sendable {
  case shelf
  case secondaryBar
  case menu
}

extension AppConfig {
  /// One choice over the flags that decide it: the Shelf wins, then the Secondary Bar if it is on
  /// and set to open from the icon, else the icon shows its menu.
  public var iconClickAction: IconClickAction {
    get {
      if shelf.openOnIconClick { return .shelf }
      if secondaryBar.enabled, secondaryBar.showOnIconClick { return .secondaryBar }
      return .menu
    }
    set {
      shelf.openOnIconClick = newValue == .shelf
      secondaryBar.showOnIconClick = newValue == .secondaryBar
      if newValue == .secondaryBar { secondaryBar.enabled = true }
    }
  }
}
