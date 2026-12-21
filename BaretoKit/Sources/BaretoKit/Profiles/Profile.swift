import Foundation

/// A named look for the menu bar: its style and the Secondary Bar's style.
public struct Profile: Codable, Equatable, Identifiable, Sendable {
  public var id: UUID
  public var name: String
  public var menuBarStyle: BarStyle
  public var secondaryBarStyle: BarStyle

  public init(
    id: UUID = UUID(),
    name: String,
    menuBarStyle: BarStyle = BarStyle(),
    secondaryBarStyle: BarStyle = BarStyle(kind: .glass, cornerRadius: 12)
  ) {
    self.id = id
    self.name = name
    self.menuBarStyle = menuBarStyle
    self.secondaryBarStyle = secondaryBarStyle
  }
}
