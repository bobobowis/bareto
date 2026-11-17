import AppKit
import Testing

@testable import BaretoKit

@Suite struct CPUMathTests {
  @Test func usageIsTheNonIdleShareOfTheDelta() {
    let usage = CPUMath.usage(previous: [100, 50, 800, 0], current: [130, 60, 860, 0])
    #expect(usage == 0.4)
  }

  @Test func noElapsedTicksGivesNoReading() {
    #expect(CPUMath.usage(previous: [1, 1, 1, 1], current: [1, 1, 1, 1]) == nil)
    #expect(CPUMath.usage(previous: [], current: [1, 2, 3, 4]) == nil)
  }

  @Test func counterWrapDoesNotProduceNonsense() {
    let usage = CPUMath.usage(previous: [UInt32.max - 5, 0, 0, 0], current: [4, 0, 10, 0])
    #expect(usage == 0.5)
  }
}

@MainActor
@Suite struct SystemWidgetSamplerTests {
  private let sampler = SystemWidgetSampler(focus: FocusFactSource())

  @Test func memoryAndDiskReportPlausibleValues() async throws {
    let memory = await sampler.values(for: .builtin(.memory, option: ""))
    let percent = try #require(memory["percent"].flatMap(Int.init))
    #expect((1...100).contains(percent))
    #expect(memory["total"]?.hasSuffix("GB") == true)
    let disk = await sampler.values(for: .builtin(.disk, option: ""))
    #expect(disk["free"] != nil)
    #expect(try #require(disk["percent"].flatMap(Int.init)) <= 100)
  }

  @Test func ratesNeedTwoSamples() async throws {
    let first = await sampler.values(for: .builtin(.cpu, option: ""))
    #expect(first.isEmpty)
    try await Task.sleep(for: .milliseconds(300))
    let second = await sampler.values(for: .builtin(.cpu, option: ""))
    let percent = try #require(second["percent"].flatMap(Int.init))
    #expect((0...100).contains(percent))
    _ = await sampler.values(for: .builtin(.network, option: ""))
    try await Task.sleep(for: .milliseconds(200))
    let network = await sampler.values(for: .builtin(.network, option: ""))
    #expect(network["down"]?.hasSuffix("/s") == true)
  }

  @Test func clockHonoursATimeZoneAndFocusFollowsItsSource() async {
    let local = await sampler.values(for: .builtin(.clock, option: ""))
    #expect(local["time"]?.isEmpty == false)
    #expect(local["date"]?.isEmpty == false)
    let tokyo = await sampler.values(for: .builtin(.clock, option: "Asia/Tokyo"))
    #expect(tokyo["time"]?.isEmpty == false)
    let focus = await sampler.values(for: .builtin(.focus, option: ""))
    #expect(focus == ["state": "Off"])
  }

  @Test func scriptsProvideTheirFirstLine() async {
    let values = await sampler.values(for: .script(command: "printf 'first\\nsecond\\n'"))
    #expect(values == ["output": "first"])
  }
}

@MainActor
@Suite struct WidgetControllerTests {
  @Test func widgetsRenderTheirTemplateAndFollowTheConfig() async {
    let sampler = FakeWidgetSampler(values: ["percent": "37"])
    let controller = WidgetController(sampler: sampler)
    let cpu = Widget(builtin: .cpu)
    controller.sync([cpu])
    await controller.refresh(cpu.id)
    #expect(controller.currentTexts == ["CPU": "37%"])

    var renamed = cpu
    renamed.name = "Load"
    renamed.template = "load {percent}"
    controller.sync([renamed])
    await controller.refresh(cpu.id)
    #expect(controller.currentTexts == ["Load": "load 37"])

    controller.sync([])
    #expect(controller.currentTexts.isEmpty)
  }

  @Test func aSourceThatIsNotReadyShowsADash() async {
    let controller = WidgetController(sampler: FakeWidgetSampler())
    let widget = Widget(builtin: .nowPlaying)
    controller.sync([widget])
    await controller.refresh(widget.id)
    #expect(controller.currentTexts == ["Now Playing": "– – –"])
    controller.sync([])
  }

  @Test func shortcutNamesAreQuotedForTheShell() {
    #expect(WidgetController.shellQuoted("Morning routine") == "'Morning routine'")
    #expect(WidgetController.shellQuoted("it's; rm -rf ~") == "'it'\\''s; rm -rf ~'")
  }

  @Test func graphicsProduceTemplateImagesOfTheAskedSize() {
    let sparkline = WidgetGraphics.sparkline([0.1, 0.5, 0.9])
    #expect(sparkline.size == NSSize(width: 34, height: 14))
    #expect(sparkline.isTemplate)
    let ring = WidgetGraphics.ring(0.4)
    #expect(ring.size == NSSize(width: 16, height: 16))
    #expect(ring.isTemplate)
  }
}
