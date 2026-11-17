// Stand-in for Xcode's PreviewsMacros compiler plugin, which Command Line Tools do not ship.
// Dependencies that contain `#Preview` blocks (KeyboardShortcuts) otherwise fail to compile
// without Xcode. Every expansion is empty, so previews simply vanish from the build.
// Speaks the compiler plugin wire protocol: 8-byte little-endian length, then a JSON message.
import Foundation

func readMessage() -> [String: Any]? {
  let header = FileHandle.standardInput.readData(ofLength: 8)
  guard header.count == 8 else { return nil }
  let length = header.withUnsafeBytes { $0.loadUnaligned(as: UInt64.self) }
  var body = Data()
  while body.count < Int(length) {
    let chunk = FileHandle.standardInput.readData(ofLength: Int(length) - body.count)
    if chunk.isEmpty { return nil }
    body.append(chunk)
  }
  return (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
}

func writeMessage(_ message: [String: Any]) {
  guard let body = try? JSONSerialization.data(withJSONObject: message) else { return }
  var length = UInt64(body.count).littleEndian
  FileHandle.standardOutput.write(Data(bytes: &length, count: 8))
  FileHandle.standardOutput.write(body)
}

while let message = readMessage() {
  if message["getCapability"] != nil {
    writeMessage(["getCapabilityResult": ["capability": ["protocolVersion": 7, "features": [String]()]]])
  } else {
    writeMessage(["expandMacroResult": ["expandedSource": "", "diagnostics": [Any]()]])
  }
}
