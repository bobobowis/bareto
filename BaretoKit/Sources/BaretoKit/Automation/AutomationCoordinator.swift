import Combine
import Foundation

@MainActor
public protocol FactsProviding: AnyObject {
  /// Starts the sources the given conditions need and stops the rest.
  func watch(_ conditions: [Condition], onChange: @escaping @MainActor () -> Void)
  func current() -> SystemFacts
}

/// Owns the fact sources and runs only those an enabled trigger depends on.
public final class FactsMonitor: FactsProviding {
  private let sources: [FactKind: any FactSource]
  private var running: Set<FactKind> = []
  /// Displays are always watched: profile pairings depend on them even without triggers.
  private let alwaysOn: Set<FactKind> = [.displays]

  public init(sources: [FactKind: any FactSource]) { self.sources = sources }

  public static func live(focus: FocusFactSource) -> FactsMonitor {
    FactsMonitor(sources: [
      .battery: BatteryFactSource(),
      .wifi: WiFiFactSource(),
      .apps: AppsFactSource(),
      .microphone: MicrophoneFactSource(),
      .camera: CameraFactSource(),
      .schedule: ScheduleFactSource(),
      .displays: DisplayFactSource(),
      .script: ScriptFactSource(),
      .location: LocationFactSource(),
      .focus: focus,
    ])
  }

  public func watch(_ conditions: [Condition], onChange: @escaping @MainActor () -> Void) {
    let needed = Set(conditions.map(\.factKind)).union(alwaysOn)
    for kind in running.subtracting(needed) { sources[kind]?.stop() }
    for kind in needed {
      // Restarted even when already running: schedules and scripts depend on the conditions themselves.
      sources[kind]?.start(watching: conditions.filter { $0.factKind == kind }, onChange: onChange)
    }
    running = needed
  }

  public func current() -> SystemFacts {
    var facts = SystemFacts()
    for kind in running { sources[kind]?.fill(&facts) }
    return facts
  }

  public var runningKinds: Set<FactKind> { running }
}

public final class FakeFacts: FactsProviding {
  public var facts = SystemFacts()
  public private(set) var watched: [Condition] = []
  private var onChange: (@MainActor () -> Void)?

  public init() {}

  public func watch(_ conditions: [Condition], onChange: @escaping @MainActor () -> Void) {
    watched = conditions
    self.onChange = onChange
  }

  public func current() -> SystemFacts { facts }

  public func change(_ update: (inout SystemFacts) -> Void) {
    update(&facts)
    onChange?()
  }
}

/// Works out which profile the pairings and triggers call for.
@MainActor
public final class AutomationCoordinator: ObservableObject {
  @Published public private(set) var activeTriggers: [UUID] = []
  @Published public private(set) var effectiveProfileID: UUID?

  private let model: AppModel
  private let facts: any FactsProviding
  private var engine = TriggerEngine()
  private var pending: Task<Void, Never>?
  private let debounce: Duration
  private var subscription: AnyCancellable?

  public init(
    model: AppModel,
    facts: any FactsProviding,
    debounce: Duration = .milliseconds(500)
  ) {
    self.model = model
    self.facts = facts
    self.debounce = debounce
  }

  public func start() {
    rewatch()
    subscription = model.$config
      .map { AutomationInputs(config: $0) }
      .removeDuplicates()
      .dropFirst()
      .sink { [weak self] _ in
        // The published value arrives before the model's property is set.
        Task { @MainActor in
          self?.rewatch()
          self?.scheduleEvaluation()
        }
      }
    scheduleEvaluation()
  }

  private func rewatch() {
    facts.watch(model.config.triggers.watchedConditions) { [weak self] in self?.scheduleEvaluation() }
  }

  /// Several facts often change together (docking a laptop changes displays, power and Wi-Fi),
  /// so evaluations are coalesced.
  public func scheduleEvaluation() {
    pending?.cancel()
    pending = Task { [weak self, debounce] in
      try? await Task.sleep(for: debounce)
      guard !Task.isCancelled else { return }
      self?.evaluateNow()
    }
  }

  public func evaluateNow() {
    let config = model.config
    let result = engine.evaluate(
      profiles: config.profiles,
      selectedProfileID: config.activeProfileID,
      pairings: config.profilePairings,
      triggers: config.triggers,
      facts: facts.current()
    )
    for case .selectProfile(let id) in result.permanent
    where model.config.profiles.contains(where: { $0.id == id }) {
      model.config.activeProfileID = id
    }
    if activeTriggers != result.state.activeTriggers { activeTriggers = result.state.activeTriggers }
    if effectiveProfileID != result.state.profileID { effectiveProfileID = result.state.profileID }
  }
}

/// The parts of the config that automation depends on.
private struct AutomationInputs: Equatable {
  var profiles: [Profile]
  var activeProfileID: UUID
  var pairings: [ProfilePairing]
  var triggers: [Trigger]

  init(config: AppConfig) {
    profiles = config.profiles
    activeProfileID = config.activeProfileID
    pairings = config.profilePairings
    triggers = config.triggers
  }
}
