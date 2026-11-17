import SwiftUI

struct AppearancePane: View {
  @EnvironmentObject private var model: AppModel
  @EnvironmentObject private var store: MenuBarItemStore
  @Environment(\.colorScheme) private var colorScheme

  private var profileIndex: Int {
    model.config.profiles.firstIndex { $0.id == model.config.activeProfileID } ?? 0
  }

  var body: some View {
    let style = $model.config.profiles[profileIndex].menuBarStyle
    Form {
      Section("Menu bar") {
        Picker("Style", selection: style.kind) {
          ForEach(BarStyleKind.allCases, id: \.self) { kind in
            Text(kind.title).tag(kind)
          }
        }
        StylePreview(style: style.wrappedValue)
        if style.wrappedValue.kind != .none {
          StyleControls(style: style)
        }
        if style.wrappedValue.kind == .pills, store.items.isEmpty {
          Text("Pills are drawn around each item, so they appear once Bareto can see your menu bar items.")
            .font(.callout)
            .foregroundStyle(.secondary)
        }
      }
      Section("Secondary Bar") {
        Picker("Style", selection: $model.config.profiles[profileIndex].secondaryBarStyle.kind) {
          ForEach([BarStyleKind.glass, .solid, .gradient, .outline], id: \.self) { kind in
            Text(kind.title).tag(kind)
          }
        }
        if model.config.profiles[profileIndex].secondaryBarStyle.kind != .glass {
          StyleControls(style: $model.config.profiles[profileIndex].secondaryBarStyle, showsInset: false)
        }
      }
      Section("Spacers") {
        ForEach($model.config.spacers) { $spacer in
          HStack {
            TextField("Label or emoji", text: $spacer.label).frame(maxWidth: 150)
            TextField("SF Symbol name", text: $spacer.symbol).frame(maxWidth: 170)
            if spacer.isBlank {
              Stepper("\(Int(spacer.width)) pt", value: $spacer.width, in: 2...200, step: 2)
            }
            Spacer()
            Button("Remove spacer", systemImage: "minus.circle") {
              model.config.spacers.removeAll { $0.id == spacer.id }
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
          }
        }
        Button("Add Spacer") { model.config.spacers.append(SpacerItem()) }
        Text("A spacer appears at the left of the menu bar. Hold ⌘ and drag it where you want the gap or label.")
          .font(.callout)
          .foregroundStyle(.secondary)
      }
      Section("Groups") {
        ForEach($model.config.groups) { $group in
          GroupRow(group: $group) { model.config.groups.removeAll { $0.id == group.id } }
        }
        Button("Add Group") { model.config.groups.append(ItemGroup(name: "Group \(model.config.groups.count + 1)")) }
        Text("A group is one icon that opens a strip with its items. Keep those items in the always-hidden section.")
          .font(.callout)
          .foregroundStyle(.secondary)
      }
    }
    .formStyle(.grouped)
  }
}

private struct GroupRow: View {
  @EnvironmentObject private var store: MenuBarItemStore
  @Binding var group: ItemGroup
  let onRemove: () -> Void

  var body: some View {
    HStack {
      TextField("Name", text: $group.name).frame(maxWidth: 140)
      TextField("SF Symbol name", text: $group.symbol).frame(maxWidth: 170)
      Menu("\(group.members.count) item(s)") {
        let candidates = store.items.filter { $0.baretoKind == nil }
        if candidates.isEmpty { Text("No menu bar items found") }
        ForEach(candidates) { item in
          Toggle(
            item.title,
            isOn: Binding(
              get: { group.members.contains(item.id) },
              set: { isOn in
                if isOn { group.members.append(item.id) } else { group.members.removeAll { $0 == item.id } }
              }
            )
          )
        }
      }
      .fixedSize()
      Spacer()
      Button("Remove group", systemImage: "minus.circle", action: onRemove)
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
    }
  }
}

/// A scaled-down menu bar that shows the style as it will be drawn.
struct StylePreview: View {
  let style: BarStyle
  @Environment(\.colorScheme) private var colorScheme

  private static let sampleItems: [CGFloat] = [22, 22, 38, 22, 54]

  var body: some View {
    GeometryReader { proxy in
      let frames = sampleFrames(in: proxy.size)
      ZStack(alignment: .topLeading) {
        LinearGradient(
          colors: colorScheme == .dark
            ? [Color(white: 0.22), Color(white: 0.30)] : [Color(white: 0.70), Color(white: 0.82)],
          startPoint: .leading,
          endPoint: .trailing
        )
        StyleShapesView(
          shapes: BarStyleGeometry.shapes(
            for: style, barSize: proxy.size, itemFrames: frames, dark: colorScheme == .dark)
        )
        ForEach(Array(frames.enumerated()), id: \.offset) { _, frame in
          RoundedRectangle(cornerRadius: 3)
            .fill(.primary.opacity(0.75))
            .frame(width: frame.width - 8, height: 10)
            .offset(x: frame.minX + 4, y: (proxy.size.height - 10) / 2)
        }
      }
    }
    .frame(height: 30)
    .clipShape(RoundedRectangle(cornerRadius: 6))
    .accessibilityLabel("Preview of the \(style.kind.title) style")
  }

  private func sampleFrames(in size: CGSize) -> [CGRect] {
    var x = size.width - 14
    return Self.sampleItems.reversed().map { width in
      x -= width + 10
      return CGRect(x: x, y: 4, width: width, height: size.height - 8)
    }
  }
}

struct StyleControls: View {
  @Binding var style: BarStyle
  var showsInset = true
  @Environment(\.colorScheme) private var colorScheme

  private var colors: Binding<BarColors> { colorScheme == .dark ? $style.dark : $style.light }

  var body: some View {
    let schemeName = colorScheme == .dark ? "dark" : "light"
    if style.kind != .outline {
      ColorPicker("Tint (\(schemeName) appearance)", selection: color(colors.tint))
    }
    if style.kind == .gradient {
      ColorPicker("Gradient end", selection: color(colors.secondary))
    }
    LabeledContent("Border") {
      HStack {
        Slider(value: $style.borderWidth, in: 0...4, step: 0.5).frame(width: 140)
          .accessibilityLabel("Border width")
        Text(style.borderWidth == 0 ? "None" : "\(style.borderWidth, specifier: "%.1f") pt")
          .monospacedDigit()
          .frame(width: 52, alignment: .trailing)
      }
    }
    if style.borderWidth > 0 || style.kind == .outline {
      ColorPicker("Border color", selection: color(colors.border))
    }
    if style.kind != .pills {
      LabeledContent("Corner radius") {
        HStack {
          Slider(value: $style.cornerRadius, in: 0...16, step: 1).frame(width: 140)
            .accessibilityLabel("Corner radius")
          Text("\(Int(style.cornerRadius)) pt").monospacedDigit().frame(width: 52, alignment: .trailing)
        }
      }
      if showsInset {
        Toggle("Floating bar, pulled in from the screen edges", isOn: $style.inset)
      }
    }
    Toggle("Shadow", isOn: $style.shadow)
    Text("Light and dark appearances keep separate colors. Switch the system appearance to edit the other set.")
      .font(.caption)
      .foregroundStyle(.secondary)
  }

  private func color(_ binding: Binding<RGBA>) -> Binding<Color> {
    Binding(get: { Color(binding.wrappedValue) }, set: { binding.wrappedValue = RGBA($0) })
  }
}

struct SpacingPane: View {
  @EnvironmentObject private var model: AppModel
  @State private var systemPreset: SpacingPreset?
  @State private var changed = false

  private let controller = SpacingController(defaults: SystemHostDefaults())

  private var profileIndex: Int {
    model.config.profiles.firstIndex { $0.id == model.config.activeProfileID } ?? 0
  }

  var body: some View {
    Form {
      Section {
        Picker(
          "Space between menu bar items",
          selection: Binding(
            get: { model.config.profiles[profileIndex].spacing },
            set: { preset in
              model.config.profiles[profileIndex].spacing = preset
              changed = controller.apply(preset) || changed
              systemPreset = controller.current
            }
          )
        ) {
          ForEach(SpacingPreset.allCases, id: \.self) { preset in
            Text("\(preset.title) — \(preset.hint)").tag(preset)
          }
        }
        .pickerStyle(.radioGroup)
      }
      Section {
        LabeledContent("The system is set to", value: systemPreset?.title ?? "A custom value from another tool")
        if changed {
          Label(
            "Apps pick up the new spacing when they next start. Log out and back in to apply it everywhere.",
            systemImage: "arrow.clockwise.circle"
          )
        }
        Text(
          "Spacing is a system-wide setting stored outside Bareto. Choose Default to give it back to macOS before removing Bareto."
        )
        .font(.callout)
        .foregroundStyle(.secondary)
      }
    }
    .formStyle(.grouped)
    .onAppear { systemPreset = controller.current }
  }
}
