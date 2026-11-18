/// Where the menu bar's items can be read from.
public enum BarSource: String, Sendable, Codable {
  /// macOS 14–26: each app's own extras menu bar.
  case extras
  /// macOS 27+: `MenuBarAgent` draws the whole bar and holds every item.
  case agent

  public static func forSystem(majorVersion: Int) -> BarSource {
    majorVersion >= 27 ? .agent : .extras
  }
}
