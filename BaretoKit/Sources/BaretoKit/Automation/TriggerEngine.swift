import Foundation

/// What the menu bar should look like right now.
public struct DesiredBarState: Equatable, Sendable {
  public var profileID: UUID
  public var layout: BarLayout
  public var activeTriggers: [UUID]
}

/// A lasting change a one-shot trigger makes to the user's own setup.
public enum PermanentChange: Equatable, Sendable {
  case selectProfile(UUID)
  case moveItems([MenuItemID], to: MenuBarSection)
}

/// Decides the bar's state from the user's setup and the facts of the moment.
///
/// Layers, lowest first: the profile the user selected; a profile paired with the current
/// display setup; then each active reverting trigger in list order, so a later trigger wins
/// over an earlier one. One-shot triggers are reported separately, on the moment they fire.
public struct TriggerEngine: Sendable {
  private var previouslyActive: Set<UUID> = []

  public init() {}

  public mutating func evaluate(
    profiles: [Profile],
    selectedProfileID: UUID,
    pairings: [ProfilePairing],
    triggers: [Trigger],
    facts: SystemFacts
  ) -> (state: DesiredBarState, permanent: [PermanentChange]) {
    let active = triggers.filter { $0.isActive(for: facts) }
    let activeIDs = Set(active.map(\.id))
    let entered = active.filter { !previouslyActive.contains($0.id) }
    previouslyActive = activeIDs

    var permanent: [PermanentChange] = []
    for trigger in entered where !trigger.revertOnExit {
      for action in trigger.actions {
        switch action {
        case .profile(let id): permanent.append(.selectProfile(id))
        case .show(let ids): permanent.append(.moveItems(ids, to: .shown))
        case .hide(let ids): permanent.append(.moveItems(ids, to: .hidden))
        }
      }
    }

    func profile(_ id: UUID) -> Profile? { profiles.first { $0.id == id } }
    var selectedID = selectedProfileID
    for case .selectProfile(let id) in permanent where profile(id) != nil { selectedID = id }

    var effective = profile(selectedID) ?? profiles.first ?? Profile(id: selectedID, name: "Default")
    if let paired = pairings.first(where: { $0.signature == facts.displaySignature }).flatMap({ profile($0.profileID) })
    {
      effective = paired
    }
    let reverting = active.filter(\.revertOnExit)
    for trigger in reverting {
      for case .profile(let id) in trigger.actions {
        if let switched = profile(id) { effective = switched }
      }
    }
    var layout = effective.layout
    for case .moveItems(let ids, let section) in permanent {
      for id in ids { layout.place(id, in: section) }
    }
    for trigger in reverting {
      for action in trigger.actions {
        switch action {
        case .show(let ids): for id in ids { layout.place(id, in: .shown, at: 0) }
        case .hide(let ids): for id in ids { layout.place(id, in: .hidden) }
        case .profile: break
        }
      }
    }
    return (
      DesiredBarState(profileID: effective.id, layout: layout, activeTriggers: active.map(\.id)),
      permanent
    )
  }
}

/// Ties a profile to a display arrangement: it applies by itself whenever that arrangement is connected.
public struct ProfilePairing: Codable, Equatable, Sendable {
  public var signature: DisplaySignature
  public var profileID: UUID

  public init(signature: DisplaySignature, profileID: UUID) {
    self.signature = signature
    self.profileID = profileID
  }
}

extension Array where Element == Trigger {
  /// The conditions of the enabled triggers: what the monitors need to watch.
  public var watchedConditions: [Condition] {
    filter(\.enabled).flatMap(\.conditions)
  }
}
