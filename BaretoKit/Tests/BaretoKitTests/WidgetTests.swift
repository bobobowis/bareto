import Foundation
import Testing

@testable import BaretoKit

@Suite struct WidgetTemplateTests {
  @Test func tokensAreReplaced() {
    #expect(WidgetTemplate.render("{percent}%", values: ["percent": "42"]) == "42%")
    #expect(
      WidgetTemplate.render("↓{down} ↑{up}", values: ["down": "1.2 MB/s", "up": "40 KB/s"]) == "↓1.2 MB/s ↑40 KB/s")
  }

  @Test func whitespaceInsideBracesIsIgnored() {
    #expect(WidgetTemplate.render("{ percent }", values: ["percent": "7"]) == "7")
  }

  @Test func missingValuesShowADashNotRawBraces() {
    #expect(WidgetTemplate.render("{title} – {artist}", values: ["title": "Song"]) == "Song – –")
  }

  @Test func doubledBracesAreLiteral() {
    #expect(WidgetTemplate.render("{{x}} {x}", values: ["x": "1"]) == "{x} 1")
  }

  @Test func unbalancedBracesAreLeftAlone() {
    #expect(WidgetTemplate.render("load {percent", values: ["percent": "9"]) == "load {percent")
    #expect(WidgetTemplate.render("a } b", values: [:]) == "a } b")
    #expect(WidgetTemplate.render("{}", values: [:]) == "{}")
  }

  @Test func plainTextPassesThrough() {
    #expect(WidgetTemplate.render("Hello 👋", values: [:]) == "Hello 👋")
    #expect(WidgetTemplate.render("", values: ["x": "1"]) == "")
  }

  @Test func tokensInATemplateAreListedOnce() {
    #expect(WidgetTemplate.tokens(in: "{used} / {total} ({used})") == ["used", "total"])
    #expect(WidgetTemplate.tokens(in: "no tokens").isEmpty)
  }

  @Test func everyBuiltinDefaultTemplateUsesOnlyItsOwnTokens() {
    for source in BuiltinSource.allCases {
      let used = WidgetTemplate.tokens(in: source.defaultTemplate)
      #expect(!used.isEmpty, "\(source) has an empty default template")
      #expect(used.allSatisfy(source.tokens.contains), "\(source) default template uses an unknown token")
      if let gauge = source.gaugeToken { #expect(source.tokens.contains(gauge)) }
    }
  }
}

@Suite struct ScriptMenuParserTests {
  @Test func titleThenMenuEntries() {
    let output = """
      3 builds
      ---
      Open dashboard | href=https://example.com/ci
      Rerun failed | shell="make retry all"
      ---
      Plain line
      """
    let parsed = ScriptMenuParser.parse(output)
    #expect(parsed.title == "3 builds")
    #expect(
      parsed.entries == [
        ScriptMenuEntry(title: "Open dashboard", action: .open("https://example.com/ci"), isSeparator: false),
        ScriptMenuEntry(title: "Rerun failed", action: .shell("make retry all"), isSeparator: false),
        .separator,
        ScriptMenuEntry(title: "Plain line", action: .none, isSeparator: false),
      ]
    )
  }

  @Test func outputWithoutASeparatorIsOnlyATitle() {
    let parsed = ScriptMenuParser.parse("just a title\nsecond line ignored")
    #expect(parsed == ScriptMenuOutput(title: "just a title", entries: []))
  }

  @Test func emptyOutputYieldsNothing() {
    #expect(ScriptMenuParser.parse("") == ScriptMenuOutput(title: "", entries: []))
  }

  @Test func bashIsAcceptedAsAnAliasAndUnknownParametersAreIgnored() {
    let parsed = ScriptMenuParser.parse("t\n---\nRun | color=red bash=/usr/bin/true size=12")
    #expect(parsed.entries == [ScriptMenuEntry(title: "Run", action: .shell("/usr/bin/true"), isSeparator: false)])
  }
}

@Suite struct WidgetFormatTests {
  @Test func bytesUseTheLargestSensibleUnit() {
    #expect(WidgetFormat.bytes(512) == "512 B")
    #expect(WidgetFormat.bytes(1536) == "1.5 KB")
    #expect(WidgetFormat.bytes(8 * 1024 * 1024 * 1024) == "8.0 GB")
    #expect(WidgetFormat.bytes(250 * 1024 * 1024) == "250 MB")
  }

  @Test func ratesAndPercents() {
    #expect(WidgetFormat.rate(2048) == "2.0 KB/s")
    #expect(WidgetFormat.rate(-5) == "0 B/s")
    #expect(WidgetFormat.percent(0.426) == "43")
    #expect(WidgetFormat.percent(1.7) == "100")
    #expect(WidgetFormat.percent(-1) == "0")
  }
}

@Suite struct WidgetModelTests {
  @Test func builtinWidgetsStartWithSensibleDefaults() {
    let widget = Widget(builtin: .cpu)
    #expect(widget.name == "CPU")
    #expect(widget.template == "{percent}%")
    #expect(widget.gaugeToken == "percent")
    #expect(widget.refresh >= Widget.minimumRefresh)
  }

  @Test func widgetsSurviveEncoding() throws {
    let widgets = [
      Widget(builtin: .clock),
      Widget(
        name: "CI", source: .script(command: "ci-status"), template: "{output}", symbol: "hammer", refresh: 30,
        display: .ring, clickAction: .scriptMenu(command: "ci-menu")),
      Widget(
        name: "Site", source: .builtin(.network, option: ""), template: "{down}", display: .sparkline,
        clickAction: .openURL("https://example.com")),
    ]
    let decoded = try JSONDecoder().decode([Widget].self, from: JSONEncoder().encode(widgets))
    #expect(decoded == widgets)
  }
}
