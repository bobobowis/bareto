import AppKit
import ApplicationServices

/// A plain copy of an accessibility element and its descendants. Parsing works on snapshots so
/// it can be tested without the Accessibility permission.
public struct AXSnapshot: Codable, Equatable, Sendable {
  public var role: String?
  public var subrole: String?
  public var identifier: String?
  public var title: String?
  /// `AXDescription`.
  public var label: String?
  public var frame: CGRect?
  public var pid: Int32
  public var actions: [String]
  public var children: [AXSnapshot]

  public init(
    role: String? = nil,
    subrole: String? = nil,
    identifier: String? = nil,
    title: String? = nil,
    label: String? = nil,
    frame: CGRect? = nil,
    pid: Int32 = 0,
    actions: [String] = [],
    children: [AXSnapshot] = []
  ) {
    self.role = role
    self.subrole = subrole
    self.identifier = identifier
    self.title = title
    self.label = label
    self.frame = frame
    self.pid = pid
    self.actions = actions
    self.children = children
  }
}

/// Which element of an app a path starts from.
public enum AXRoot: String, Codable, Sendable {
  case application
  /// `AXExtrasMenuBar`: the app's own status items (macOS 14–26).
  case extrasMenuBar
  /// `AXMenuBar`: the app's menus.
  case menuBar
}

@MainActor
public protocol AccessibilityReading: AnyObject {
  func snapshot(pid: Int32, root: AXRoot, maxDepth: Int) -> AXSnapshot?
  @discardableResult
  func perform(_ action: String, pid: Int32, root: AXRoot, path: [Int]) -> Bool
}

public final class SystemAccessibility: AccessibilityReading {
  /// A hung app must not stall Bareto: every accessibility call is an IPC round trip.
  private let messagingTimeout: Float = 0.3
  private var silentUntil: [pid_t: Date] = [:]

  public init() {
    // The per-element timeout below only covers the app asked first. The menu bar agent's tree
    // holds elements that belong to other apps, and those fall back to this process-wide
    // setting; the system default of six seconds per attribute would stall on one hung app.
    AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), messagingTimeout)
  }

  public func snapshot(pid: Int32, root: AXRoot, maxDepth: Int) -> AXSnapshot? {
    guard let element = rootElement(pid: pid, root: root) else { return nil }
    return snapshot(of: element, depth: maxDepth)
  }

  public func perform(_ action: String, pid: Int32, root: AXRoot, path: [Int]) -> Bool {
    guard var element = rootElement(pid: pid, root: root) else { return false }
    for index in path {
      let children = self.children(of: element)
      guard children.indices.contains(index) else { return false }
      element = children[index]
    }
    return AXUIElementPerformAction(element, action as CFString) == .success
  }

  private func rootElement(pid: Int32, root: AXRoot) -> AXUIElement? {
    if let until = silentUntil[pid], until > Date() { return nil }
    let application = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(application, messagingTimeout)
    switch root {
    case .application: return application
    case .extrasMenuBar: return elementAttribute(application, "AXExtrasMenuBar")
    case .menuBar: return elementAttribute(application, "AXMenuBar")
    }
  }

  private func snapshot(of element: AXUIElement, depth: Int) -> AXSnapshot {
    var pid: pid_t = 0
    AXUIElementGetPid(element, &pid)
    // An app that does not answer would time out again on every attribute of every element it
    // owns, so it is left alone for a while after the first failure.
    if let until = silentUntil[pid], until > Date() { return AXSnapshot(pid: pid) }
    var roleValue: CFTypeRef?
    let roleStatus = AXUIElementCopyAttributeValue(element, "AXRole" as CFString, &roleValue)
    if roleStatus == .cannotComplete, pid != getpid() {
      silentUntil[pid] = Date().addingTimeInterval(30)
      return AXSnapshot(pid: pid)
    }
    if roleStatus == .invalidUIElement { return AXSnapshot(pid: pid) }
    var actionNames: CFArray?
    AXUIElementCopyActionNames(element, &actionNames)
    return AXSnapshot(
      role: roleValue as? String,
      subrole: stringAttribute(element, "AXSubrole"),
      identifier: stringAttribute(element, "AXIdentifier"),
      title: stringAttribute(element, "AXTitle"),
      label: stringAttribute(element, "AXDescription"),
      frame: frame(of: element),
      pid: pid,
      actions: actionNames as? [String] ?? [],
      children: depth > 0 ? children(of: element).map { snapshot(of: $0, depth: depth - 1) } : []
    )
  }

  private func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
    return value
  }

  private func stringAttribute(_ element: AXUIElement, _ name: String) -> String? {
    guard let text = attribute(element, name) as? String, !text.isEmpty else { return nil }
    return text
  }

  private func elementAttribute(_ element: AXUIElement, _ name: String) -> AXUIElement? {
    guard let value = attribute(element, name), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
    // The type ID check above makes this cast safe.
    return (value as! AXUIElement)
  }

  private func children(of element: AXUIElement) -> [AXUIElement] {
    attribute(element, "AXChildren") as? [AXUIElement] ?? []
  }

  private func frame(of element: AXUIElement) -> CGRect? {
    guard let positionValue = attribute(element, "AXPosition"), let sizeValue = attribute(element, "AXSize"),
      CFGetTypeID(positionValue) == AXValueGetTypeID(), CFGetTypeID(sizeValue) == AXValueGetTypeID()
    else { return nil }
    var origin = CGPoint.zero
    var size = CGSize.zero
    // The type ID checks above make these casts safe.
    guard AXValueGetValue(positionValue as! AXValue, .cgPoint, &origin),
      AXValueGetValue(sizeValue as! AXValue, .cgSize, &size)
    else { return nil }
    return CGRect(origin: origin, size: size)
  }
}

public final class FakeAccessibility: AccessibilityReading {
  public var trees: [Int32: [AXRoot: AXSnapshot]] = [:]
  public private(set) var performed: [(action: String, pid: Int32, root: AXRoot, path: [Int])] = []
  public var performResult = true

  public init() {}

  public func snapshot(pid: Int32, root: AXRoot, maxDepth: Int) -> AXSnapshot? { trees[pid]?[root] }

  public func perform(_ action: String, pid: Int32, root: AXRoot, path: [Int]) -> Bool {
    performed.append((action, pid, root, path))
    return performResult
  }
}
