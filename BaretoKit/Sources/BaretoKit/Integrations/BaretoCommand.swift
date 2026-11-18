import Foundation

/// Everything Bareto can be told to do from outside: by URL, AppleScript, Shortcuts or Siri.
public enum BaretoCommand: Equatable, Sendable {
  case openItem(String)
  case switchProfile(String)
  case toggleShelf
  case toggleSecondaryBar
  case toggleHidden
  case showCommandBar
  case setFocus(Bool)
  case openSettings(pane: String?)
}

public enum CommandError: Error, Equatable, LocalizedError {
  case unknownItem(String)
  case unknownProfile(String)
  case notReady(String)

  public var errorDescription: String? {
    switch self {
    case .unknownItem(let name): "Bareto has no menu bar item called “\(name)”."
    case .unknownProfile(let name): "Bareto has no profile called “\(name)”."
    case .notReady(let reason): reason
    }
  }
}

public enum CommandURL {
  public static let scheme = "bareto"

  /// Parses `bareto://…` links:
  ///
  ///     bareto://profile/Focus          bareto://item/open?name=Dropbox
  ///     bareto://shelf                  bareto://focus?on=1
  ///     bareto://secondary-bar          bareto://settings?pane=shelf
  ///     bareto://command-bar            bareto://hidden
  public static func parse(_ url: URL) -> BaretoCommand? {
    guard url.scheme?.lowercased() == scheme, let host = url.host?.lowercased() else { return nil }
    let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
    let query = components?.queryItems ?? []
    func value(_ name: String) -> String? { query.first { $0.name == name }?.value }
    let path = url.pathComponents.filter { $0 != "/" }

    switch host {
    case "profile":
      guard let name = path.first ?? value("name"), !name.isEmpty else { return nil }
      return .switchProfile(name)
    case "item":
      guard let verb = path.first?.lowercased(), let name = value("name") ?? path.dropFirst().first, !name.isEmpty
      else { return nil }
      switch verb {
      case "open", "activate": return .openItem(name)
      default: return nil
      }
    case "shelf": return .toggleShelf
    case "secondary-bar": return .toggleSecondaryBar
    case "hidden": return .toggleHidden
    case "command-bar": return .showCommandBar
    case "focus":
      guard let raw = value("on")?.lowercased() else { return nil }
      return .setFocus(["1", "true", "yes", "on"].contains(raw))
    case "settings": return .openSettings(pane: value("pane"))
    default: return nil
    }
  }

  /// The link for a command, for the examples shown in Settings.
  public static func url(for command: BaretoCommand) -> URL? {
    var components = URLComponents()
    components.scheme = scheme
    func item(_ verb: String, _ name: String) {
      components.host = "item"
      components.path = "/\(verb)"
      components.queryItems = [URLQueryItem(name: "name", value: name)]
    }
    switch command {
    case .openItem(let name): item("open", name)
    case .switchProfile(let name):
      components.host = "profile"
      components.path = "/\(name)"
    case .toggleShelf: components.host = "shelf"
    case .toggleSecondaryBar: components.host = "secondary-bar"
    case .toggleHidden: components.host = "hidden"
    case .showCommandBar: components.host = "command-bar"
    case .setFocus(let on):
      components.host = "focus"
      components.queryItems = [URLQueryItem(name: "on", value: on ? "1" : "0")]
    case .openSettings(let pane):
      components.host = "settings"
      if let pane { components.queryItems = [URLQueryItem(name: "pane", value: pane)] }
    }
    return components.url
  }
}

/// Carries out commands. The app registers itself here at launch so that AppleScript commands
/// and App Intents, which the system creates on its own, can reach the running app.
@MainActor
public protocol CommandPerforming: AnyObject {
  func perform(_ command: BaretoCommand) async throws
  var profileNames: [String] { get }
  var itemNames: [String] { get }
}

@MainActor
public enum CommandCenter {
  public static weak var performer: (any CommandPerforming)?

  public static func perform(_ command: BaretoCommand) async throws {
    guard let performer else { throw CommandError.notReady("Bareto is still starting.") }
    try await performer.perform(command)
  }
}

public enum ItemNameMatcher {
  /// Finds the item a person means by `name`: its exact ID, then its title, then its app's
  /// name, each compared without regard to case.
  public static func find(_ name: String, in items: [MenuBarItem]) -> MenuBarItem? {
    let wanted = name.trimmingCharacters(in: .whitespaces)
    func same(_ text: String) -> Bool { text.caseInsensitiveCompare(wanted) == .orderedSame }
    return items.first { $0.id.description == wanted }
      ?? items.first { same($0.title) }
      ?? items.first { same($0.ownerName) }
      ?? items.first { same($0.id.bundleID) }
  }
}
