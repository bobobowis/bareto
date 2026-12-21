import Foundation
import Testing

@testable import BaretoKit

@Suite struct ConfigMigratorTests {
  @Test func currentVersionPassesThroughUnchanged() throws {
    let json: ConfigJSON = ["schemaVersion": AppConfig.currentSchemaVersion, "marker": 7]
    let result = try ConfigMigrator.standard.migrate(json)
    #expect(result["marker"] as? Int == 7)
    #expect(result["schemaVersion"] as? Int == AppConfig.currentSchemaVersion)
  }

  @Test func unversionedFileIsTreatedAsVersionZero() throws {
    let json: ConfigJSON = ["revealOnHover": true, "hoverDelay": 0.5]
    let result = try ConfigMigrator.standard.migrate(json)
    // The reveal options are gone; the hover delay now belongs to the Secondary Bar.
    let secondaryBar = try #require(result["secondaryBar"] as? ConfigJSON)
    #expect(secondaryBar["hoverDelay"] as? Double == 0.5)
    #expect(result["general"] == nil)
    #expect(result["revealOnHover"] == nil)
    #expect(result["schemaVersion"] as? Int == AppConfig.currentSchemaVersion)
  }

  @Test func newerSchemaIsRejected() {
    let json: ConfigJSON = ["schemaVersion": AppConfig.currentSchemaVersion + 1]
    #expect(throws: ConfigError.newerSchema(found: AppConfig.currentSchemaVersion + 1)) {
      try ConfigMigrator.standard.migrate(json)
    }
  }

  @Test func missingStepIsReported() {
    let migrator = ConfigMigrator(targetVersion: 3, migrations: [ConfigMigration(fromVersion: 0) { _ in }])
    #expect(throws: ConfigError.missingMigration(from: 1)) {
      try migrator.migrate([:])
    }
  }

  @Test func stepsRunInOrder() throws {
    let migrator = ConfigMigrator(
      targetVersion: 2,
      migrations: [
        ConfigMigration(fromVersion: 1) { $0["trail"] = ($0["trail"] as? String ?? "") + "b" },
        ConfigMigration(fromVersion: 0) { $0["trail"] = ($0["trail"] as? String ?? "") + "a" },
      ]
    )
    let result = try migrator.migrate([:])
    #expect(result["trail"] as? String == "ab")
    #expect(result["schemaVersion"] as? Int == 2)
  }

  @Test func versionOneGainsADefaultProfile() throws {
    let v1 =
      #"{"schemaVersion": 1, "hasCompletedOnboarding": true, "general": {"revealOnClick": false, "revealOnHover": true, "hoverDelay": 0.4, "revealOnScroll": false, "autoRehide": true, "autoRehideDelay": 7, "newItemPlacement": "hidden"}}"#
    let config = try FileConfigStore.decode(Data(v1.utf8))
    #expect(config.schemaVersion == AppConfig.currentSchemaVersion)
    #expect(config.hasCompletedOnboarding)
    #expect(config.secondaryBar.hoverDelay == 0.4)
    #expect(config.profiles.map(\.name) == ["Default"])
    #expect(config.activeProfileID == AppConfig.defaultProfileID)
  }

  @Test func versionTwoGainsSecondaryBarSettings() throws {
    var json = try #require(
      JSONSerialization.jsonObject(with: FileConfigStore.encode(AppConfig())) as? ConfigJSON)
    json["schemaVersion"] = 2
    for key in ["secondaryBar", "commandBar"] { json.removeValue(forKey: key) }
    let config = try FileConfigStore.decode(JSONSerialization.data(withJSONObject: json))
    #expect(config.schemaVersion == AppConfig.currentSchemaVersion)
    #expect(config.secondaryBar == SecondaryBarSettings())
  }

  @Test func versionFourteenDropsSpacingFromProfiles() throws {
    var json: ConfigJSON = ["schemaVersion": 14, "profiles": [["name": "Mine", "spacing": "tiny"]]]
    ConfigMigrations.v14ToV15.apply(&json)
    let profiles = try #require(json["profiles"] as? [ConfigJSON])
    #expect(profiles[0]["spacing"] == nil)
    #expect(profiles[0]["name"] as? String == "Mine")
  }

  @Test func versionThirteenDropsTheCommandBar() {
    var json: ConfigJSON = [
      "schemaVersion": 13, "commandBar": ["clipboardHistoryEnabled": true, "clipboardLimit": 50],
    ]
    ConfigMigrations.v13ToV14.apply(&json)
    #expect(json["commandBar"] == nil)
  }

  @Test func versionThreeGainsTriggersAndPairings() throws {
    var json = try #require(
      JSONSerialization.jsonObject(with: FileConfigStore.encode(AppConfig())) as? ConfigJSON)
    json["schemaVersion"] = 3
    json.removeValue(forKey: "triggers")
    json.removeValue(forKey: "profilePairings")
    let config = try FileConfigStore.decode(JSONSerialization.data(withJSONObject: json))
    #expect(config.schemaVersion == AppConfig.currentSchemaVersion)
    #expect(config.triggers.isEmpty)
    #expect(config.profilePairings.isEmpty)
  }

  @Test func versionFourProfilesGainStylesAndSpacing() throws {
    var json = try #require(
      JSONSerialization.jsonObject(with: FileConfigStore.encode(AppConfig())) as? ConfigJSON)
    json["schemaVersion"] = 4
    json.removeValue(forKey: "spacers")
    json.removeValue(forKey: "groups")
    var profiles = try #require(json["profiles"] as? [ConfigJSON])
    for key in ["menuBarStyle", "secondaryBarStyle"] { profiles[0].removeValue(forKey: key) }
    profiles[0]["name"] = "Mine"
    json["profiles"] = profiles
    let config = try FileConfigStore.decode(JSONSerialization.data(withJSONObject: json))
    #expect(config.schemaVersion == AppConfig.currentSchemaVersion)
    #expect(config.profiles[0].name == "Mine")
    #expect(config.profiles[0].menuBarStyle.kind == .none)
    #expect(config.profiles[0].secondaryBarStyle.kind == .glass)
    #expect(config.spacers.isEmpty)
    #expect(config.groups.isEmpty)
  }

  @Test func versionFiveGainsWidgets() throws {
    var json = try #require(
      JSONSerialization.jsonObject(with: FileConfigStore.encode(AppConfig())) as? ConfigJSON)
    json["schemaVersion"] = 5
    json.removeValue(forKey: "widgets")
    let config = try FileConfigStore.decode(JSONSerialization.data(withJSONObject: json))
    #expect(config.schemaVersion == AppConfig.currentSchemaVersion)
    #expect(config.widgets.isEmpty)
  }

  @Test func versionEightLosesEverythingAboutHiding() throws {
    let item: ConfigJSON = ["bundleID": "com.a", "key": "x"]
    var current = AppConfig()
    current.shelf.groups = [ShelfGroup(name: "TF", members: [MenuItemID(bundleID: "com.a", key: "x")])]
    current.secondaryBar.placement = .left
    current.triggers = [Trigger(name: "T", conditions: [.focus], actions: [.profile(AppConfig.defaultProfileID)])]
    var json = try #require(JSONSerialization.jsonObject(with: FileConfigStore.encode(current)) as? ConfigJSON)
    // Dressed up as the file version 8 wrote.
    json["schemaVersion"] = 8
    json["general"] = ["revealOnClick": true, "hoverDelay": 0.6, "newItemPlacement": "hidden"] as ConfigJSON
    json["notch"] = ["showBlockedInSecondaryBar": true, "hideBlockedAutomatically": false] as ConfigJSON
    json["itemOptions"] = [["id": item, "showOnUpdate": true, "showOnUpdateDuration": 5] as ConfigJSON]
    var secondaryBar = try #require(json["secondaryBar"] as? ConfigJSON)
    secondaryBar.removeValue(forKey: "hoverDelay")
    secondaryBar["includeAlwaysHidden"] = true
    json["secondaryBar"] = secondaryBar
    var shelf = try #require(json["shelf"] as? ConfigJSON)
    shelf["hidesItems"] = true
    json["shelf"] = shelf
    var profiles = try #require(json["profiles"] as? [ConfigJSON])
    profiles[0]["layout"] = ["shown": [Any](), "hidden": [item], "alwaysHidden": [Any]()] as ConfigJSON
    json["profiles"] = profiles
    var triggers = try #require(json["triggers"] as? [ConfigJSON])
    let actions = try #require(triggers[0]["actions"] as? [ConfigJSON])
    triggers[0]["actions"] = [["hide": ["_0": [item]]] as ConfigJSON, ["show": ["_0": [item]]] as ConfigJSON] + actions
    json["triggers"] = triggers

    let migrated = try ConfigMigrator.standard.migrate(json)
    #expect(migrated["general"] == nil)
    #expect(migrated["notch"] == nil)
    #expect(migrated["itemOptions"] == nil)
    #expect((migrated["shelf"] as? ConfigJSON)?["hidesItems"] == nil)
    #expect((migrated["profiles"] as? [ConfigJSON])?.first?["layout"] == nil)

    let config = try FileConfigStore.decode(JSONSerialization.data(withJSONObject: json))
    #expect(config.schemaVersion == AppConfig.currentSchemaVersion)
    #expect(config.shelf.groups == current.shelf.groups)
    #expect(config.secondaryBar.placement == .left)
    #expect(config.secondaryBar.hoverDelay == 0.6)
    #expect(config.triggers.first?.actions == [.profile(AppConfig.defaultProfileID)])
  }

  @Test func everyVersionBelowCurrentHasAMigration() {
    for version in 0..<AppConfig.currentSchemaVersion {
      #expect(ConfigMigrations.all.contains { $0.fromVersion == version }, "no migration from v\(version)")
    }
  }
}

@Suite struct AppConfigTests {
  @Test func activeProfileFallsBackToTheFirstProfile() {
    var config = AppConfig()
    config.activeProfileID = UUID()
    #expect(config.activeProfile.name == "Default")
  }

  @Test func settingTheActiveProfileUpdatesItInPlace() {
    var config = AppConfig()
    var profile = config.activeProfile
    profile.name = "Renamed"
    config.activeProfile = profile
    #expect(config.profiles.map(\.name) == ["Renamed"])
  }

  @Test func aFullConfigSurvivesEncoding() throws {
    var config = AppConfig()
    let item = MenuItemID(bundleID: "com.example", key: "a")
    config.triggers = [
      Trigger(
        name: "Unplugged", conditions: [.battery(.onBattery), .schedule(Schedule())],
        actions: [.profile(AppConfig.defaultProfileID)])
    ]
    config.activeProfile.menuBarStyle = BarStyle(kind: .gradient, borderWidth: 1, cornerRadius: 9, inset: true)
    config.spacers = [SpacerItem(width: 24, label: "🔥", symbol: "bolt")]
    config.groups = [ItemGroup(name: "Cloud", members: [item])]
    config.widgets = [Widget(builtin: .cpu), Widget(name: "S", source: .script(command: "true"), template: "{output}")]
    config.profilePairings = [
      ProfilePairing(
        signature: DisplaySignature([DisplayDescriptor(width: 1512, height: 982, isBuiltIn: true)]),
        profileID: AppConfig.defaultProfileID)
    ]
    config.shelf.groups = [ShelfGroup(name: "Work", members: [item])]
    #expect(try FileConfigStore.decode(FileConfigStore.encode(config)) == config)
  }
}

@Suite struct FileConfigStoreTests {
  private func temporaryDirectory() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("bareto-tests-\(UUID().uuidString)")
  }

  @Test func missingFileYieldsDefaults() {
    let store = FileConfigStore(directory: temporaryDirectory())
    #expect(store.load() == AppConfig())
  }

  @Test func savedConfigSurvivesReload() throws {
    let directory = temporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    var config = AppConfig()
    config.hasCompletedOnboarding = true
    config.secondaryBar.showOnHover = true
    config.secondaryBar.hoverDelay = 3
    let item = MenuItemID(bundleID: "com.example.sync", key: "status")
    config.shelf.groups = [ShelfGroup(name: "Sync", members: [item])]
    config.profiles.append(Profile(name: "Focus"))
    try FileConfigStore(directory: directory).save(config)
    #expect(FileConfigStore(directory: directory).load() == config)
  }

  @Test func versionZeroFileIsMigratedOnLoad() throws {
    let directory = temporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let legacy = #"{"revealOnScroll": true, "hoverDelay": 4}"#
    let store = FileConfigStore(directory: directory)
    try Data(legacy.utf8).write(to: store.fileURL)
    let loaded = store.load()
    #expect(loaded.secondaryBar.hoverDelay == 4)
    #expect(loaded.schemaVersion == AppConfig.currentSchemaVersion)
  }

  @Test func unreadableFileIsSetAsideNotOverwritten() throws {
    let directory = temporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let store = FileConfigStore(directory: directory)
    try Data("not json".utf8).write(to: store.fileURL)
    #expect(store.load() == AppConfig())
    let names = try FileManager.default.contentsOfDirectory(atPath: directory.path)
    #expect(names.contains { $0.hasPrefix("config.unreadable.") })
    #expect(!names.contains("config.json"))
  }

  @Test func newerSchemaFileIsPreserved() throws {
    let directory = temporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let store = FileConfigStore(directory: directory)
    let future = #"{"schemaVersion": 9999, "fromTheFuture": true}"#
    try Data(future.utf8).write(to: store.fileURL)
    #expect(store.load() == AppConfig())
    let names = try FileManager.default.contentsOfDirectory(atPath: directory.path)
    let backup = try #require(names.first { $0.hasPrefix("config.newer-v9999.") })
    let kept = try String(contentsOf: directory.appendingPathComponent(backup), encoding: .utf8)
    #expect(kept == future)
  }
}
