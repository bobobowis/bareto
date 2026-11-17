import AppKit
import KeyboardShortcuts
import SwiftUI

@MainActor
final class OnboardingWindowController {
  private let controller: HostedWindowController<AnyView>

  init(model: AppModel) {
    let holder = CloseHolder()
    controller = HostedWindowController(
      title: "Welcome to Bareto",
      size: NSSize(width: 560, height: 460),
      resizable: false
    ) {
      AnyView(OnboardingView(onFinish: { holder.close?() }).environmentObject(model))
    }
    holder.close = { [controller] in controller.close() }
  }

  func show() { controller.show() }
}

@MainActor
private final class CloseHolder {
  var close: (() -> Void)?
}

struct OnboardingView: View {
  enum Step: Int, CaseIterable {
    case welcome
    case permissions
    case shortcuts
    case done
  }

  @EnvironmentObject private var model: AppModel
  @State private var step: Step = .welcome
  let onFinish: () -> Void

  var body: some View {
    VStack(spacing: 0) {
      Group {
        switch step {
        case .welcome: welcome
        case .permissions: permissions
        case .shortcuts: shortcuts
        case .done: done
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      Divider()
      HStack {
        if step != .welcome {
          Button("Back") { move(-1) }
        }
        Spacer()
        Button(step == .done ? "Finish" : "Continue") {
          if step == .done {
            model.config.hasCompletedOnboarding = true
            onFinish()
          } else {
            move(1)
          }
        }
        .keyboardShortcut(.defaultAction)
        .disabled(step == .permissions && !model.hasRequiredPermissions)
      }
      .padding(16)
    }
    .onAppear { model.beginWatchingPermissions() }
    .onDisappear { model.endWatchingPermissions() }
  }

  private func move(_ delta: Int) {
    if let next = Step(rawValue: step.rawValue + delta) { step = next }
  }

  private var welcome: some View {
    VStack(spacing: 14) {
      Image(systemName: "rectangle.topthird.inset.filled")
        .font(.system(size: 54))
        .foregroundStyle(.tint)
      Text("Welcome to Bareto").font(.largeTitle.bold())
      Text(
        "Decide which menu bar items stay in view, which wait out of sight, and bring any of them back with a click or a key."
      )
      .multilineTextAlignment(.center)
      .foregroundStyle(.secondary)
      .padding(.horizontal, 48)
    }
  }

  private var permissions: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("Permissions").font(.title.bold())
      Text("Turn Bareto on in System Settings. This page updates as soon as you do.")
        .foregroundStyle(.secondary)
      ForEach(Permission.allCases) { permission in
        PermissionRow(permission: permission)
        if permission != Permission.allCases.last { Divider() }
      }
      Spacer()
    }
    .padding(28)
  }

  private var shortcuts: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("Keyboard shortcuts").font(.title.bold())
      Text("Optional. Pick keys now or later in Settings; everything in Bareto can be done from the keyboard.")
        .foregroundStyle(.secondary)
      Form {
        KeyboardShortcuts.Recorder("Show or hide hidden items", name: .toggleHidden)
        KeyboardShortcuts.Recorder("Open the Command Bar", name: .toggleCommandBar)
        KeyboardShortcuts.Recorder("Show or hide the Secondary Bar", name: .toggleSecondaryBar)
      }
      .formStyle(.grouped)
      Spacer()
    }
    .padding(28)
  }

  private var done: some View {
    VStack(spacing: 14) {
      Image(systemName: "checkmark.circle.fill")
        .font(.system(size: 54))
        .foregroundStyle(.green)
      Text("Bareto is ready").font(.largeTitle.bold())
      Text(
        "Find it in the menu bar. Hold ⌘ and drag items to the left of Bareto's marker to hide them, or arrange them in Settings → Menu Bar Layout."
      )
      .multilineTextAlignment(.center)
      .foregroundStyle(.secondary)
      .padding(.horizontal, 48)
    }
  }
}
