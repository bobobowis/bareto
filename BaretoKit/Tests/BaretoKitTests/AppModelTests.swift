import Foundation
import Testing

@testable import BaretoKit

@MainActor
@Suite struct AppModelTests {
  private struct Failure: Error {}

  private func makeModel(
    config: AppConfig = AppConfig(),
    granted: Set<Permission> = []
  ) -> (AppModel, InMemoryConfigStore, FakePermissions, FakeLoginItem) {
    let store = InMemoryConfigStore(config)
    let permissions = FakePermissions(granted: granted)
    let loginItem = FakeLoginItem()
    let environment = AppEnvironment(configStore: store, permissions: permissions, loginItem: loginItem)
    return (AppModel(environment: environment), store, permissions, loginItem)
  }

  @Test func configChangesArePersisted() {
    let (model, store, _, _) = makeModel()
    model.config.secondaryBar.showOnHover = true
    #expect(store.load().secondaryBar.showOnHover)
  }

  @Test func requiredPermissionGatesReadiness() {
    let (model, _, permissions, _) = makeModel(granted: [.screenRecording])
    #expect(!model.hasRequiredPermissions)
    permissions.granted.insert(.accessibility)
    model.refreshPermissions()
    #expect(model.hasRequiredPermissions)
  }

  @Test func screenRecordingIsOptional() {
    let (model, _, _, _) = makeModel(granted: [.accessibility])
    #expect(model.hasRequiredPermissions)
    #expect(!model.grantedPermissions.contains(.screenRecording))
  }

  @Test func grantPromptsAndOpensSettings() {
    let (model, _, permissions, _) = makeModel()
    model.grant(.accessibility)
    #expect(permissions.requested == [.accessibility])
    #expect(permissions.openedSettings == [.accessibility])
  }

  @Test func loginItemToggleReflectsSystemState() {
    let (model, _, _, loginItem) = makeModel()
    model.setLaunchAtLogin(true)
    #expect(model.launchAtLogin)
    #expect(loginItem.isEnabled)
  }

  @Test func loginItemFailureIsSurfacedAndStateStaysTruthful() {
    let (model, _, _, loginItem) = makeModel()
    loginItem.failure = Failure()
    model.setLaunchAtLogin(true)
    #expect(!model.launchAtLogin)
    #expect(model.lastError != nil)
  }
}
