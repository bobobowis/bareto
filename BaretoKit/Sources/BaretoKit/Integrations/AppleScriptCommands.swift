import Foundation

/// Base for Bareto's AppleScript commands (see Resources/Bareto.sdef). Cocoa scripting creates
/// these by the class names in the scripting definition and runs them on the main thread.
class BaretoScriptCommand: NSScriptCommand {
  /// The command to run, built from the direct parameter. `nil` reports a bad parameter.
  func command(text: String?, flag: Bool?) -> BaretoCommand? { nil }

  override func performDefaultImplementation() -> Any? {
    let parameter = directParameter
    guard let command = command(text: parameter as? String, flag: (parameter as? NSNumber)?.boolValue) else {
      fail("This command needs a value.")
      return nil
    }
    // The command is suspended until the work finishes, so the script sees its errors.
    suspendExecution()
    let suspended = MainThreadOnly(self)
    Task { @MainActor in
      do {
        try await CommandCenter.perform(command)
      } catch {
        suspended.value.fail(error.localizedDescription)
      }
      suspended.value.resumeExecution(withResult: nil)
    }
    return nil
  }

  func fail(_ message: String) {
    scriptErrorNumber = errOSAGeneralError
    scriptErrorString = message
  }
}

/// Carries a script command into a main-actor task. Cocoa scripting only ever touches a command
/// on the main thread, which the compiler cannot see because `NSScriptCommand` predates actors.
private struct MainThreadOnly<Value>: @unchecked Sendable {
  let value: Value

  init(_ value: Value) { self.value = value }
}

@objc(BaretoActivateProfileCommand)
final class BaretoActivateProfileCommand: BaretoScriptCommand {
  override func command(text: String?, flag: Bool?) -> BaretoCommand? { text.map(BaretoCommand.switchProfile) }
}

@objc(BaretoShowItemCommand)
final class BaretoShowItemCommand: BaretoScriptCommand {
  override func command(text: String?, flag: Bool?) -> BaretoCommand? { text.map(BaretoCommand.showItem) }
}

@objc(BaretoHideItemCommand)
final class BaretoHideItemCommand: BaretoScriptCommand {
  override func command(text: String?, flag: Bool?) -> BaretoCommand? { text.map(BaretoCommand.hideItem) }
}

@objc(BaretoToggleItemCommand)
final class BaretoToggleItemCommand: BaretoScriptCommand {
  override func command(text: String?, flag: Bool?) -> BaretoCommand? { text.map(BaretoCommand.toggleItem) }
}

@objc(BaretoOpenItemCommand)
final class BaretoOpenItemCommand: BaretoScriptCommand {
  override func command(text: String?, flag: Bool?) -> BaretoCommand? { text.map(BaretoCommand.openItem) }
}

@objc(BaretoRevealCommand)
final class BaretoRevealCommand: BaretoScriptCommand {
  override func command(text: String?, flag: Bool?) -> BaretoCommand? { .revealHidden }
}

@objc(BaretoConcealCommand)
final class BaretoConcealCommand: BaretoScriptCommand {
  override func command(text: String?, flag: Bool?) -> BaretoCommand? { .hideHidden }
}

@objc(BaretoSetFocusCommand)
final class BaretoSetFocusCommand: BaretoScriptCommand {
  override func command(text: String?, flag: Bool?) -> BaretoCommand? { flag.map(BaretoCommand.setFocus) }
}

@objc(BaretoListProfilesCommand)
final class BaretoListProfilesCommand: NSScriptCommand {
  override func performDefaultImplementation() -> Any? {
    let names: [String] = MainActor.assumeIsolated { CommandCenter.performer?.profileNames ?? [] }
    return names
  }
}

@objc(BaretoListItemsCommand)
final class BaretoListItemsCommand: NSScriptCommand {
  override func performDefaultImplementation() -> Any? {
    let names: [String] = MainActor.assumeIsolated { CommandCenter.performer?.itemNames ?? [] }
    return names
  }
}
