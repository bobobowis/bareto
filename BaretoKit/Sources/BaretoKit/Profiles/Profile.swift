import Foundation

/// A named look for the menu bar: its style, the Secondary Bar's style and the spacing.
public struct Profile: Codable, Equatable, Identifiable, Sendable {
  public var id: UUID
  public var name: String
  public var menuBarStyle: BarStyle
  public var secondaryBarStyle: BarStyle
  public var spacing: SpacingPreset

  public init(
    id: UUID = UUID(),
    name: String,
    menuBarStyle: BarStyle = BarStyle(),
    secondaryBarStyle: BarStyle = BarStyle(kind: .glass, cornerRadius: 12),
    spacing: SpacingPreset = .standard
  ) {
    self.id = id
    self.name = name
    self.menuBarStyle = menuBarStyle
    self.secondaryBarStyle = secondaryBarStyle
    self.spacing = spacing
  }
}
