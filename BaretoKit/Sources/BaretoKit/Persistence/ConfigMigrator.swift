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
    v0ToV1, v1ToV2, v2ToV3, v3ToV4, v4ToV5, v5ToV6, v6ToV7, v7ToV8, v8ToV9, v9ToV10, v10ToV11, v11ToV12, v12ToV13,
    v13ToV14, v14ToV15,
  ]

  /// Version 15 drops the spacing kept in each profile. Spacing is a system-wide default that apps
  /// read only when they start, so it cannot follow a profile switch; Settings reads and writes the
  /// system's value directly.
  static let v14ToV15 = ConfigMigration(fromVersion: 14) { json in
    guard let profiles = json["profiles"] as? [ConfigJSON] else { return }
    json["profiles"] = profiles.map { profile -> ConfigJSON in
      var profile = profile
      profile.removeValue(forKey: "spacing")
      return profile
    }
  }

  /// Version 14 drops the Command Bar and its clipboard history.
  static let v13ToV14 = ConfigMigration(fromVersion: 13) { json in
    json.removeValue(forKey: "commandBar")
  }

  /// Version 13 drops the Secondary Bar's on/off switch: the bar opens only from what is set to
  /// open it. A bar that was off gets nothing set to open it, so it stays closed.
  static let v12ToV13 = ConfigMigration(fromVersion: 12) { json in
    guard var bar = json["secondaryBar"] as? ConfigJSON else { return }
    if bar["enabled"] as? Bool == false {
      bar["showOnHover"] = false
      bar["showOnIconClick"] = false
    }
    bar.removeValue(forKey: "enabled")
    json["secondaryBar"] = bar
  }

  /// Version 12 drops the pills style. Profiles that used it get glass.
  static let v11ToV12 = ConfigMigration(fromVersion: 11) { json in
    guard var profiles = json["profiles"] as? [ConfigJSON] else { return }
    for index in profiles.indices {
      for key in ["menuBarStyle", "secondaryBarStyle"] {
        guard var style = profiles[index][key] as? ConfigJSON, style["kind"] as? String == "pills" else { continue }
        style["kind"] = "glass"
        profiles[index][key] = style
      }
    }
    json["profiles"] = profiles
  }

  /// Version 11 lets items be picked as hidden one by one, without dragging them anywhere.
  static let v10ToV11 = ConfigMigration(fromVersion: 10) { json in
    var curtain = json["curtain"] as? ConfigJSON ?? [:]
    curtain["hidden"] = curtain["hidden"] ?? [Any]()
    curtain["alwaysHiddenItems"] = curtain["alwaysHiddenItems"] ?? [Any]()
    json["curtain"] = curtain
  }

  /// Version 10 adds hiding by covering. It starts off.
  static let v9ToV10 = ConfigMigration(fromVersion: 9) { json in
    json["curtain"] =
      json["curtain"] ?? ["enabled": false, "alwaysHidden": false, "revealOnHover": false, "rehideDelay": 10]
      as ConfigJSON
  }

  /// Version 9 drops everything that took items out of the menu bar: the hidden sections, the
  /// saved layouts, and the settings and trigger actions that drove them. Bareto now leaves the
  /// bar alone.
  static let v8ToV9 = ConfigMigration(fromVersion: 8) { json in
    let general = json.removeValue(forKey: "general") as? ConfigJSON
    json.removeValue(forKey: "notch")
    json.removeValue(forKey: "itemOptions")
    var secondaryBar = json["secondaryBar"] as? ConfigJSON ?? [:]
    secondaryBar.removeValue(forKey: "includeAlwaysHidden")
    // The pause before a hover counts was a general setting; only the Secondary Bar uses it now.
    secondaryBar["hoverDelay"] = general?["hoverDelay"] ?? secondaryBar["hoverDelay"] ?? 0.25
    json["secondaryBar"] = secondaryBar
    var shelf = json["shelf"] as? ConfigJSON ?? [:]
    shelf.removeValue(forKey: "hidesItems")
    json["shelf"] = shelf
    json["profiles"] = (json["profiles"] as? [ConfigJSON] ?? []).map { profile -> ConfigJSON in
      var profile = profile
      profile.removeValue(forKey: "layout")
      return profile
    }
    json["triggers"] = (json["triggers"] as? [ConfigJSON] ?? []).map { trigger -> ConfigJSON in
      var trigger = trigger
      trigger["actions"] = (trigger["actions"] as? [ConfigJSON] ?? []).filter { $0["profile"] != nil }
      return trigger
    }
  }

  /// Version 8 adds the switch for taking items out of the bar. It starts off: from now on
  /// Bareto leaves the bar alone unless asked.
  static let v7ToV8 = ConfigMigration(fromVersion: 7) { json in
    var shelf = json["shelf"] as? ConfigJSON ?? [:]
    shelf["hidesItems"] = shelf["hidesItems"] ?? false
    json["shelf"] = shelf
  }

  /// Version 7 adds the Shelf and its groups.
  static let v6ToV7 = ConfigMigration(fromVersion: 6) { json in
    json["shelf"] = json["shelf"] ?? ["openOnIconClick": true, "groups": [Any]()] as ConfigJSON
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

  /// Version 3 adds the Secondary Bar settings (and Command Bar settings, dropped in version 14).
  static let v2ToV3 = ConfigMigration(fromVersion: 2) { json in
    json["secondaryBar"] = json["secondaryBar"] ?? defaults(SecondaryBarSettings())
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
    let moved = [
      "revealOnClick", "revealOnHover", "hoverDelay", "revealOnScroll", "autoRehide", "autoRehideDelay",
      "newItemPlacement",
    ]
    for key in moved {
      if let value = json.removeValue(forKey: key) ?? general[key] { general[key] = value }
    }
    json["general"] = general
    json["hasCompletedOnboarding"] = json["hasCompletedOnboarding"] ?? false
  }
}
