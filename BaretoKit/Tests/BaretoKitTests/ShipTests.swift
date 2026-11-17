import CoreGraphics
import Foundation
import Testing

@testable import BaretoKit

@Suite struct UpdateDetectorTests {
  private func item(_ key: String, title: String, width: CGFloat = 24, onScreen: Bool = true) -> MenuBarItem {
    MenuBarItem(
      id: MenuItemID(bundleID: "com.example", key: key), title: title, ownerName: "Example", pid: 1,
      frame: CGRect(x: 0, y: 0, width: width, height: 24), isOnScreen: onScreen)
  }

  @Test func theFirstSightingIsNeverAChange() {
    var detector = UpdateDetector()
    let sync = item("sync", title: "Up to date")
    #expect(detector.changedItems(in: [sync], watching: [sync.id]).isEmpty)
    #expect(detector.changedItems(in: [sync], watching: [sync.id]).isEmpty)
  }

  @Test func aNewTitleOrWidthIsAChange() {
    var detector = UpdateDetector()
    let before = item("sync", title: "Up to date")
    _ = detector.changedItems(in: [before], watching: [before.id])
    let retitled = item("sync", title: "Syncing 3 files")
    #expect(detector.changedItems(in: [retitled], watching: [before.id]).map(\.id) == [before.id])
    let wider = item("sync", title: "Syncing 3 files", width: 40)
    #expect(detector.changedItems(in: [wider], watching: [before.id]).map(\.id) == [before.id])
  }

  @Test func unwatchedItemsAreIgnored() {
    var detector = UpdateDetector()
    _ = detector.changedItems(in: [item("a", title: "1")], watching: [])
    #expect(detector.changedItems(in: [item("a", title: "2")], watching: []).isEmpty)
  }

  @Test func leavingTheBarIsNotAChange() {
    var detector = UpdateDetector()
    let visible = item("sync", title: "Up to date", width: 24)
    _ = detector.changedItems(in: [visible], watching: [visible.id])
    let overflowed = item("sync", title: "Up to date", width: 0, onScreen: false)
    #expect(detector.changedItems(in: [overflowed], watching: [visible.id]).isEmpty)
    #expect(detector.changedItems(in: [visible], watching: [visible.id]).isEmpty)
  }
}

@MainActor
@Suite struct UpdateControllerTests {
  @Test func updatesNeedAnHTTPSFeedAndASigningKey() {
    #expect(!UpdateController.isConfigured([:]))
    #expect(!UpdateController.isConfigured(["SUFeedURL": "https://example.com/appcast.xml"]))
    #expect(!UpdateController.isConfigured(["SUFeedURL": "https://example.com/appcast.xml", "SUPublicEDKey": ""]))
    #expect(!UpdateController.isConfigured(["SUFeedURL": "http://example.com/appcast.xml", "SUPublicEDKey": "k"]))
    #expect(UpdateController.isConfigured(["SUFeedURL": "https://example.com/appcast.xml", "SUPublicEDKey": "k"]))
  }

  @Test func anUnconfiguredBuildNeverStartsTheUpdater() {
    let controller = UpdateController(info: [:])
    #expect(!controller.isAvailable)
    #expect(!controller.automaticallyChecks)
    controller.checkForUpdates()
  }
}

@Suite struct CrashReportsTests {
  @Test func reportsAreWrittenAndCounted() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("bareto-crash-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: directory) }
    #expect(CrashReports.count(in: directory) == 0)
    CrashReports.store(Data("{}".utf8), stamp: Date(timeIntervalSince1970: 100), directory: directory)
    CrashReports.store(Data("{}".utf8), stamp: Date(timeIntervalSince1970: 200), directory: directory)
    #expect(CrashReports.count(in: directory) == 2)
    #expect(FileManager.default.fileExists(atPath: directory.appendingPathComponent("diagnostic-100.json").path))
  }
}
