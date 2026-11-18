import CoreGraphics
import Foundation
import Testing

@testable import BaretoKit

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
