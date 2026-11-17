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
    let general = try #require(result["general"] as? ConfigJSON)
    #expect(general["revealOnHover"] as? Bool == true)
    #expect(general["hoverDelay"] as? Double == 0.5)
    #expect(general["revealOnClick"] as? Bool == true)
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

  @Test func everyVersionBelowCurrentHasAMigration() {
    for version in 0..<AppConfig.currentSchemaVersion {
      #expect(ConfigMigrations.all.contains { $0.fromVersion == version }, "no migration from v\(version)")
    }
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
    config.general.revealOnHover = true
    config.general.autoRehideDelay = 3
    config.general.newItemPlacement = .hidden
    try FileConfigStore(directory: directory).save(config)
    #expect(FileConfigStore(directory: directory).load() == config)
  }

  @Test func versionZeroFileIsMigratedOnLoad() throws {
    let directory = temporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let legacy = #"{"revealOnScroll": true, "autoRehideDelay": 4}"#
    let store = FileConfigStore(directory: directory)
    try Data(legacy.utf8).write(to: store.fileURL)
    let loaded = store.load()
    #expect(loaded.general.revealOnScroll)
    #expect(loaded.general.autoRehideDelay == 4)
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
