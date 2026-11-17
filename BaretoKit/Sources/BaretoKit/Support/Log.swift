import os

public enum Log {
  public static let subsystem = "dev.bareto.Bareto"

  public static let app = Logger(subsystem: subsystem, category: "app")
  public static let menuBar = Logger(subsystem: subsystem, category: "menubar")
  public static let automation = Logger(subsystem: subsystem, category: "automation")
}
