import AppKit
import Testing

@testable import BaretoKit

private let hiddenDivider = BaretoItems.hiddenDivider
private func id(_ key: String) -> MenuItemID { SimulatedBar.id(key) }

@MainActor
@Suite struct LayoutEditorTests {
  private func make(
    _ order: [MenuItemID],
    capture: FakeScreenRegionCapture = FakeScreenRegionCapture()
  ) -> (LayoutEditorModel, SimulatedBar, AppModel, MenuBarItemStore) {
    let bar = SimulatedBar(order)
    let store = bar.makeStore()
    let model = AppModel(
      environment: AppEnvironment(
        configStore: InMemoryConfigStore(),
        permissions: FakePermissions(granted: [.accessibility]),
        loginItem: FakeLoginItem()
      )
    )
    let reveal = RevealController(
      dividers: FakeSectionDividers(),
      timer: ManualRehideTimer(),
      settings: GeneralSettings(autoRehide: false)
    )
    let coordinator = LayoutCoordinator(
      store: store,
      mover: DragItemMover(pointer: bar.pointer, eventInterval: .zero),
      reveal: reveal,
      settle: .zero
    )
    let images = ItemImageProvider(capture: capture, appIcon: { _ in nil })
    let editor = LayoutEditorModel(model: model, store: store, coordinator: coordinator, images: images)
    store.refresh()
    return (editor, bar, model, store)
  }

  @Test func movingAnItemHidesItAndSavesTheProfile() async {
    let (editor, bar, model, _) = make([hiddenDivider, id("a"), id("b")])
    await editor.move(id("a"), to: .hidden)
    #expect(bar.order == [id("a"), hiddenDivider, id("b")])
    #expect(model.config.activeProfile.layout.hidden == [id("a")])
    #expect(model.config.activeProfile.layout.shown == [id("b")])
    #expect(editor.message == nil)
    #expect(!editor.isApplying)
  }

  @Test func aMoveThatDoesNotLandIsReportedWithARetryNotTheShelf() async {
    let (editor, bar, _, _) = make([hiddenDivider, id("a"), id("b")])
    bar.stuck = [id("a"), id("b"), hiddenDivider]
    await editor.move(id("a"), to: .hidden)
    #expect(editor.message?.contains("Could not move") == true)
    #expect(!editor.messageOffersShelf)
  }

  @Test func usingTheShelfInsteadStopsHidingAndClearsTheNotice() async {
    let (editor, bar, model, _) = make([hiddenDivider, id("a"), id("b")])
    model.config.shelf.hidesItems = true
    bar.stuck = [id("a"), id("b"), hiddenDivider]
    await editor.move(id("a"), to: .hidden)
    editor.useShelfInstead()
    #expect(!model.config.shelf.hidesItems)
    #expect(editor.message == nil)
    #expect(!editor.messageOffersShelf)
  }

  @Test func nudgeReordersWithinASection() async {
    let (editor, bar, _, _) = make([hiddenDivider, id("a"), id("b"), id("c")])
    await editor.nudge(id("a"), by: 1)
    #expect(bar.order == [hiddenDivider, id("b"), id("a"), id("c")])
    await editor.nudge(id("a"), by: -1)
    #expect(bar.order == [hiddenDivider, id("a"), id("b"), id("c")])
  }

  @Test func aFailedMoveExplainsTheManualWayAndStillSavesTheTruth() async {
    let (editor, bar, model, _) = make([hiddenDivider, id("a"), id("stuck"), id("b")])
    bar.stuck = [id("stuck")]
    await editor.move(id("stuck"), to: .hidden)
    // The simulated items carry no label, so they are named after their app.
    #expect(editor.message?.contains("Could not move Example") == true)
    #expect(model.config.activeProfile.layout.hidden.isEmpty)
    #expect(model.config.activeProfile.layout.shown == [id("a"), id("stuck"), id("b")])
  }

  @Test func imagesFallBackWhenCaptureIsUnavailable() async {
    let (editor, _, _, store) = make([hiddenDivider, id("a")])
    await editor.refresh()
    let image = editor.images.image(for: store.items[1])
    #expect(image.source == .placeholder)
  }

  @Test func liveImagesAreUsedWhenCaptureWorks() async {
    let context = CGContext(
      data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    let capture = FakeScreenRegionCapture(image: context?.makeImage())
    let (editor, _, _, store) = make([hiddenDivider, id("a")], capture: capture)
    await editor.refresh()
    #expect(editor.images.image(for: store.items[1]).source == .live)
    #expect(capture.requested.count == 2)
  }

  @Test func itemOptionsRoundTripThroughTheConfig() {
    let (editor, _, model, _) = make([hiddenDivider, id("a")])
    var options = editor.options(for: id("a"))
    options.showOnUpdate = true
    editor.setOptions(options)
    #expect(model.config.itemOptions == [ItemOptions(id: id("a"), showOnUpdate: true)])
  }
}
