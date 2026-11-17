import AppIntents

/// Bareto's actions for the Shortcuts app and Siri. They live in this package; the app target
/// lists the package through `AppIntentsPackage` so the build step that extracts intent
/// metadata finds them (that step exists only in Xcode builds).
public struct BaretoIntentsPackage: AppIntentsPackage {}

public struct ProfileEntity: AppEntity {
  public static let typeDisplayRepresentation: TypeDisplayRepresentation = "Profile"
  public static let defaultQuery = ProfileQuery()

  public var id: String

  public init(id: String) { self.id = id }

  public var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(id)") }
}

public struct ProfileQuery: EntityQuery {
  public init() {}

  @MainActor
  public func entities(for identifiers: [String]) async throws -> [ProfileEntity] {
    let names = CommandCenter.performer?.profileNames ?? []
    return identifiers.filter(names.contains).map(ProfileEntity.init)
  }

  @MainActor
  public func suggestedEntities() async throws -> [ProfileEntity] {
    (CommandCenter.performer?.profileNames ?? []).map(ProfileEntity.init)
  }
}

public struct SwitchProfileIntent: AppIntent {
  public static let title: LocalizedStringResource = "Switch Menu Bar Profile"
  public static let description = IntentDescription("Switches Bareto to one of your menu bar profiles.")

  @Parameter(title: "Profile") public var profile: ProfileEntity

  public init() {}

  @MainActor
  public func perform() async throws -> some IntentResult {
    try await CommandCenter.perform(.switchProfile(profile.id))
    return .result()
  }
}

public struct GetProfilesIntent: AppIntent {
  public static let title: LocalizedStringResource = "Get Menu Bar Profiles"
  public static let description = IntentDescription("Returns the names of your Bareto profiles.")

  public init() {}

  @MainActor
  public func perform() async throws -> some IntentResult & ReturnsValue<[String]> {
    .result(value: CommandCenter.performer?.profileNames ?? [])
  }
}

public enum ItemOperation: String, AppEnum {
  case show
  case hide
  case toggle
  case open

  public static let typeDisplayRepresentation: TypeDisplayRepresentation = "Menu Bar Item Action"
  public static let caseDisplayRepresentations: [ItemOperation: DisplayRepresentation] = [
    .show: "Show", .hide: "Hide", .toggle: "Toggle", .open: "Open",
  ]
}

public struct MenuBarItemIntent: AppIntent {
  public static let title: LocalizedStringResource = "Change Menu Bar Item"
  public static let description = IntentDescription("Shows, hides, toggles or opens a menu bar item.")

  @Parameter(title: "Action") public var operation: ItemOperation
  @Parameter(title: "Item name") public var name: String

  public init() {}

  @MainActor
  public func perform() async throws -> some IntentResult {
    let command: BaretoCommand =
      switch operation {
      case .show: .showItem(name)
      case .hide: .hideItem(name)
      case .toggle: .toggleItem(name)
      case .open: .openItem(name)
      }
    try await CommandCenter.perform(command)
    return .result()
  }
}

public struct RevealHiddenIntent: AppIntent {
  public static let title: LocalizedStringResource = "Reveal Hidden Menu Bar Items"
  public static let description = IntentDescription("Shows or hides the hidden section of the menu bar.")

  @Parameter(title: "Reveal", default: true) public var reveal: Bool

  public init() {}

  @MainActor
  public func perform() async throws -> some IntentResult {
    try await CommandCenter.perform(reveal ? .revealHidden : .hideHidden)
    return .result()
  }
}

public struct SetFocusStateIntent: AppIntent {
  public static let title: LocalizedStringResource = "Set Focus State"
  public static let description = IntentDescription(
    "Tells Bareto whether a Focus is on. Run it from a Focus automation so Focus triggers can react.")

  @Parameter(title: "Focus is on") public var isOn: Bool

  public init() {}

  @MainActor
  public func perform() async throws -> some IntentResult {
    try await CommandCenter.perform(.setFocus(isOn))
    return .result()
  }
}
