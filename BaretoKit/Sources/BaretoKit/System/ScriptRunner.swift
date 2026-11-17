import Foundation

public struct ScriptResult: Equatable, Sendable {
  public var exitCode: Int32
  public var output: String
  public var timedOut: Bool
}

/// Runs a user's shell command off the main thread, with a time limit so a hung script cannot
/// pile up processes.
public enum ScriptRunner {
  public static let defaultTimeout: TimeInterval = 10
  static let maxOutputBytes = 64 * 1024

  public static func run(
    _ command: String,
    shell: String = "/bin/sh",
    timeout: TimeInterval = defaultTimeout
  ) async -> ScriptResult {
    await withCheckedContinuation { continuation in
      DispatchQueue.global(qos: .utility).async {
        continuation.resume(returning: runBlocking(command, shell: shell, timeout: timeout))
      }
    }
  }

  static func runBlocking(_ command: String, shell: String, timeout: TimeInterval) -> ScriptResult {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: shell)
    process.arguments = ["-c", command]
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = FileHandle.nullDevice
    process.standardInput = FileHandle.nullDevice
    do {
      try process.run()
    } catch {
      return ScriptResult(exitCode: 127, output: "", timedOut: false)
    }
    let finished = DispatchSemaphore(value: 0)
    // Read on another queue: a script that fills the pipe would otherwise block forever.
    let collected = OutputBox()
    DispatchQueue.global(qos: .utility).async {
      collected.data = pipe.fileHandleForReading.readDataToEndOfFile()
      finished.signal()
    }
    var timedOut = false
    if finished.wait(timeout: .now() + timeout) == .timedOut {
      timedOut = true
      process.terminate()
      _ = finished.wait(timeout: .now() + 2)
    }
    process.waitUntilExit()
    let data = collected.data.prefix(maxOutputBytes)
    let output = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    return ScriptResult(exitCode: timedOut ? 124 : process.terminationStatus, output: output, timedOut: timedOut)
  }

  private final class OutputBox: @unchecked Sendable {
    var data = Data()
  }
}
