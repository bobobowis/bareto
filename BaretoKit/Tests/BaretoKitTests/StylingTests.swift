import CoreGraphics
import Foundation
import Testing

@testable import BaretoKit

@Suite struct BarStyleGeometryTests {
  private let bar = CGSize(width: 1512, height: 33)
  private let items = [CGRect(x: 1300, y: 4, width: 30, height: 24), CGRect(x: 1400, y: 4, width: 60, height: 24)]

  private func shapes(_ style: BarStyle, dark: Bool = false) -> [StyleShape] {
    BarStyleGeometry.shapes(for: style, barSize: bar, itemFrames: items, dark: dark)
  }

  @Test func systemDefaultDrawsNothing() {
    #expect(shapes(BarStyle(kind: .none)).isEmpty)
  }

  @Test(arguments: [BarStyleKind.glass, .outline, .gradient, .solid])
  func fullBarStylesCoverTheWholeBar(kind: BarStyleKind) {
    let result = shapes(BarStyle(kind: kind))
    #expect(result.count == 1)
    #expect(result[0].rect == CGRect(origin: .zero, size: bar))
  }

  @Test func fillsMatchTheirKindAndTheColorScheme() {
    let style = BarStyle(kind: .solid)
    #expect(shapes(style)[0].fill == .solid(BarStyle.defaultLight.tint))
    #expect(shapes(style, dark: true)[0].fill == .solid(BarStyle.defaultDark.tint))
    var gradient = style
    gradient.kind = .gradient
    #expect(shapes(gradient)[0].fill == .gradient(BarStyle.defaultLight.tint, BarStyle.defaultLight.secondary))
    var glass = style
    glass.kind = .glass
    #expect(shapes(glass, dark: true)[0].fill == .glass(BarStyle.defaultDark.tint))
  }

  @Test func outlineAlwaysHasAVisibleStrokeAndNoFill() {
    let shape = shapes(BarStyle(kind: .outline, borderWidth: 0))[0]
    #expect(shape.fill == .none)
    #expect(shape.strokeWidth == 1)
    #expect(shape.stroke == BarStyle.defaultLight.border)
    #expect(shapes(BarStyle(kind: .outline, borderWidth: 3))[0].strokeWidth == 3)
  }

  @Test func borderIsOptionalOnFilledStyles() {
    #expect(shapes(BarStyle(kind: .solid))[0].stroke == nil)
    let bordered = shapes(BarStyle(kind: .solid, borderWidth: 2))[0]
    #expect(bordered.stroke == BarStyle.defaultLight.border)
    #expect(bordered.strokeWidth == 2)
  }

  @Test func insetPullsTheBarInFromTheEdges() {
    let shape = shapes(BarStyle(kind: .solid, cornerRadius: 10, inset: true))[0]
    #expect(shape.rect == CGRect(x: 6, y: 3, width: 1500, height: 27))
    #expect(shape.cornerRadius == 10)
  }

  @Test func cornerRadiusIsCappedAtHalfTheHeight() {
    #expect(shapes(BarStyle(kind: .solid, cornerRadius: 400))[0].cornerRadius == 16.5)
    #expect(shapes(BarStyle(kind: .solid, cornerRadius: 400, inset: true))[0].cornerRadius == 13.5)
  }

  @Test func pillsWrapEachItem() {
    let result = shapes(BarStyle(kind: .pills, shadow: true))
    #expect(result.count == 2)
    #expect(result[0].rect == CGRect(x: 1297, y: 4, width: 36, height: 25))
    #expect(result[0].cornerRadius == 12.5)
    #expect(result[1].rect.width == 66)
    #expect(result.allSatisfy { $0.shadow })
  }

  @Test func pillsSkipItemsOutsideTheBarAndNeedFrames() {
    let offBar = [CGRect(x: -500, y: 4, width: 30, height: 24), CGRect(x: 100, y: 4, width: 0, height: 24)]
    let result = BarStyleGeometry.shapes(for: BarStyle(kind: .pills), barSize: bar, itemFrames: offBar, dark: false)
    #expect(result.isEmpty)
    #expect(BarStyleGeometry.shapes(for: BarStyle(kind: .pills), barSize: bar, itemFrames: [], dark: false).isEmpty)
  }

  @Test func stylesSurviveEncoding() throws {
    let style = BarStyle(kind: .gradient, borderWidth: 1.5, shadow: true, cornerRadius: 8, inset: true)
    #expect(try JSONDecoder().decode(BarStyle.self, from: JSONEncoder().encode(style)) == style)
  }
}

@Suite struct SpacingControllerTests {
  @Test func noOverrideMeansTheStandardPreset() {
    #expect(SpacingController(defaults: FakeHostDefaults()).current == .standard)
  }

  @Test func applyingAPresetWritesBothKeys() {
    let defaults = FakeHostDefaults()
    let controller = SpacingController(defaults: defaults)
    #expect(controller.apply(.tiny))
    #expect(defaults.values == [SpacingController.spacingKey: 6, SpacingController.paddingKey: 4])
    #expect(controller.current == .tiny)
  }

  @Test func applyingTheCurrentPresetWritesNothing() {
    let defaults = FakeHostDefaults()
    let controller = SpacingController(defaults: defaults)
    controller.apply(.small)
    #expect(!controller.apply(.small))
  }

  @Test func standardRemovesTheOverrides() {
    let defaults = FakeHostDefaults()
    let controller = SpacingController(defaults: defaults)
    controller.apply(.small)
    controller.restoreSystemDefault()
    #expect(defaults.values.isEmpty)
  }

  @Test func valuesSetByAnotherToolAreReportedAsUnknownNotOverwrittenSilently() {
    let defaults = FakeHostDefaults()
    defaults.values = [SpacingController.spacingKey: 12, SpacingController.paddingKey: 3]
    #expect(SpacingController(defaults: defaults).current == nil)
  }

  @Test func tighterPresetsUseSmallerValues() throws {
    let small = try #require(SpacingPreset.small.values)
    let tiny = try #require(SpacingPreset.tiny.values)
    #expect(tiny.spacing < small.spacing)
    #expect(tiny.padding < small.padding)
    #expect(SpacingPreset.standard.values == nil)
  }
}
