import Foundation

public protocol ConfigPersisting: Sendable {
  func load() -> AppConfig
  func save(_ config: AppConfig) throws
}

/// Stores the config as versioned JSON. A file that cannot be read or migrated is set aside,
/// never overwritten, so a bad upgrade or a downgrade cannot destroy the user's setup.
public struct FileConfigStore: ConfigPersisting {
  public let directory: URL
  public let migrator: ConfigMigrator

  public var fileURL: URL { directory.appendingPathComponent("config.json") }

  public init(directory: URL, migrator: ConfigMigrator = .standard) {
    self.directory = directory
    self.migrator = migrator
  }

  public static func defaultDirectory() -> URL {
    let base =
      FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
      ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
    return base.appendingPathComponent("Bareto", isDirectory: true)
  }

  public func load() -> AppConfig {
    guard let data = try? Data(contentsOf: fileURL) else { return AppConfig() }
    do {
      return try Self.decode(data, migrator: migrator)
    } catch {
      setAside(reason: error)
      return AppConfig()
    }
  }

  public func save(_ config: AppConfig) throws {
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    try Self.encode(config).write(to: fileURL, options: .atomic)
  }

  public static func decode(_ data: Data, migrator: ConfigMigrator = .standard) throws -> AppConfig {
    guard let json = try? JSONSerialization.jsonObject(with: data) as? ConfigJSON else {
      throw ConfigError.malformed
    }
    let migrated = try migrator.migrate(json)
    let migratedData = try JSONSerialization.data(withJSONObject: migrated)
    do {
      return try JSONDecoder().decode(AppConfig.self, from: migratedData)
    } catch {
      throw ConfigError.malformed
    }
  }

  public static func encode(_ config: AppConfig) throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    return try encoder.encode(config)
  }

  private func setAside(reason: Error) {
    let label: String
    if case ConfigError.newerSchema(let found) = reason {
      label = "newer-v\(found)"
    } else {
      label = "unreadable"
    }
    let stamp = Int(Date().timeIntervalSince1970)
    let backup = directory.appendingPathComponent("config.\(label).\(stamp).json")
    try? FileManager.default.moveItem(at: fileURL, to: backup)
    Log.app.error("Config set aside as \(backup.lastPathComponent, privacy: .public): \(String(describing: reason))")
  }
}

public final class InMemoryConfigStore: ConfigPersisting, @unchecked Sendable {
  private let lock = NSLock()
  private var stored: AppConfig

  public init(_ config: AppConfig = AppConfig()) { stored = config }

  public func load() -> AppConfig { lock.withLock { stored } }

  public func save(_ config: AppConfig) throws { lock.withLock { stored = config } }
}
