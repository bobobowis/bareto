import Foundation

public enum ConfigError: Error, Equatable {
  case malformed
  case newerSchema(found: Int)
  case missingMigration(from: Int)
}

public typealias ConfigJSON = [String: Any]

/// One step that upgrades raw config JSON from `fromVersion` to `fromVersion + 1`.
public struct ConfigMigration: Sendable {
  public let fromVersion: Int
  public let apply: @Sendable (inout ConfigJSON) -> Void

  public init(fromVersion: Int, apply: @escaping @Sendable (inout ConfigJSON) -> Void) {
    self.fromVersion = fromVersion
    self.apply = apply
  }
}

public struct ConfigMigrator: Sendable {
  public let targetVersion: Int
  public let migrations: [ConfigMigration]

  public init(targetVersion: Int, migrations: [ConfigMigration]) {
    self.targetVersion = targetVersion
    self.migrations = migrations
  }

  public static let standard = ConfigMigrator(
    targetVersion: AppConfig.currentSchemaVersion,
    migrations: ConfigMigrations.all
  )

  /// Files written before versioning existed carry no `schemaVersion`; they count as version 0.
  public func migrate(_ json: ConfigJSON) throws -> ConfigJSON {
    var json = json
    var version = json["schemaVersion"] as? Int ?? 0
    guard version <= targetVersion else { throw ConfigError.newerSchema(found: version) }
    while version < targetVersion {
      guard let step = migrations.first(where: { $0.fromVersion == version }) else {
        throw ConfigError.missingMigration(from: version)
      }
      step.apply(&json)
      version += 1
      json["schemaVersion"] = version
    }
    return json
  }
}

public enum ConfigMigrations {
  public static let all: [ConfigMigration] = [
    v0ToV1, v1ToV2, v2ToV3, v3ToV4, v4ToV5, v5ToV6, v6ToV7, v7ToV8,
  ]

  /// Version 8 adds the switch for taking items out of the bar. It starts off: from now on
  /// Bareto leaves the bar alone unless asked.
  static let v7ToV8 = ConfigMigration(fromVersion: 7) { json in
    var shelf = json["shelf"] as? ConfigJSON ?? [:]
    shelf["hidesItems"] = shelf["hidesItems"] ?? false
    json["shelf"] = shelf
  }

  /// Version 7 adds the Shelf and its groups.
  static let v6ToV7 = ConfigMigration(fromVersion: 6) { json in
    json["shelf"] = json["shelf"] ?? defaults(ShelfSettings())
  }

  /// Version 6 adds widgets.
  static let v5ToV6 = ConfigMigration(fromVersion: 5) { json in
    json["widgets"] = json["widgets"] ?? [Any]()
  }

  /// Version 5 gives every profile its own styles and spacing, and adds spacers and groups.
  static let v4ToV5 = ConfigMigration(fromVersion: 4) { json in
    let template = Profile(name: "")
    let profiles = (json["profiles"] as? [ConfigJSON] ?? []).map { profile -> ConfigJSON in
      var profile = profile
      profile["menuBarStyle"] = profile["menuBarStyle"] ?? defaults(template.menuBarStyle)
      profile["secondaryBarStyle"] = profile["secondaryBarStyle"] ?? defaults(template.secondaryBarStyle)
      profile["spacing"] = profile["spacing"] ?? template.spacing.rawValue
      return profile
    }
    json["profiles"] = profiles
    json["spacers"] = json["spacers"] ?? [Any]()
    json["groups"] = json["groups"] ?? [Any]()
  }

  /// Version 4 adds triggers and display pairings for profiles.
  static let v3ToV4 = ConfigMigration(fromVersion: 3) { json in
    json["triggers"] = json["triggers"] ?? [Any]()
    json["profilePairings"] = json["profilePairings"] ?? [Any]()
  }

  /// Version 3 adds the Secondary Bar, notch and Command Bar settings.
  static let v2ToV3 = ConfigMigration(fromVersion: 2) { json in
    json["secondaryBar"] = json["secondaryBar"] ?? defaults(SecondaryBarSettings())
    json["notch"] = json["notch"] ?? defaults(NotchSettings())
    json["commandBar"] = json["commandBar"] ?? defaults(CommandBarSettings())
  }

  /// The JSON form of a settings value, for migrations that add a whole new section.
  static func defaults<Value: Encodable>(_ value: Value) -> Any {
    guard let data = try? JSONEncoder().encode(value),
      let json = try? JSONSerialization.jsonObject(with: data)
    else { return ConfigJSON() }
    return json
  }

  /// Version 2 adds profiles and per-item options.
  static let v1ToV2 = ConfigMigration(fromVersion: 1) { json in
    let defaultID = AppConfig.defaultProfileID.uuidString
    if (json["profiles"] as? [Any])?.isEmpty ?? true {
      json["profiles"] = [
        [
          "id": defaultID,
          "name": "Default",
          "layout": ["shown": [Any](), "hidden": [Any](), "alwaysHidden": [Any]()],
        ] as ConfigJSON
      ]
      json["activeProfileID"] = defaultID
    }
    json["activeProfileID"] = json["activeProfileID"] ?? defaultID
    json["itemOptions"] = json["itemOptions"] ?? [Any]()
  }

  /// Version 0 was the pre-release flat layout: reveal options sat at the top level.
  static let v0ToV1 = ConfigMigration(fromVersion: 0) { json in
    var general = json["general"] as? ConfigJSON ?? [:]
    let defaults = GeneralSettings()
    let moved: [(String, Any)] = [
      ("revealOnClick", defaults.revealOnClick),
      ("revealOnHover", defaults.revealOnHover),
      ("hoverDelay", defaults.hoverDelay),
      ("revealOnScroll", defaults.revealOnScroll),
      ("autoRehide", defaults.autoRehide),
      ("autoRehideDelay", defaults.autoRehideDelay),
      ("newItemPlacement", defaults.newItemPlacement.rawValue),
    ]
    for (key, fallback) in moved {
      general[key] = json.removeValue(forKey: key) ?? general[key] ?? fallback
    }
    json["general"] = general
    json["hasCompletedOnboarding"] = json["hasCompletedOnboarding"] ?? false
  }
}
