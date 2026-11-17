import Foundation

/// Subsequence matching with scores, for the Command Bar. Every query character must appear in
/// the candidate in order; runs of adjacent matches and matches at word starts score higher,
/// so "wf" finds "Wi-Fi" before "Workflow".
public enum FuzzyMatcher {
  public static func score(query: String, candidate: String) -> Int? {
    let needle = fold(query)
    guard !needle.isEmpty else { return 0 }
    let haystack = fold(candidate)
    guard needle.count <= haystack.count else { return nil }

    var total = 0
    var searchFrom = haystack.startIndex
    var previousMatch: Int?
    for character in needle {
      guard let found = haystack[searchFrom...].firstIndex(of: character) else { return nil }
      var points = 1
      if found == 0 {
        points += 8
      } else if !isWordCharacter(haystack[found - 1]) {
        points += 6
      }
      if let previousMatch, found == previousMatch + 1 { points += 5 }
      // Skipped characters cost a little, so tighter matches win.
      points -= min(found - (previousMatch.map { $0 + 1 } ?? 0), 3)
      total += points
      previousMatch = found
      searchFrom = found + 1
    }
    if haystack.count == needle.count { total += 10 }
    return total
  }

  /// Ranks `candidates` against `query`, best first. Ties keep their original order.
  public static func rank<Element>(
    _ candidates: [Element],
    query: String,
    by text: (Element) -> [String]
  ) -> [Element] {
    guard !fold(query).isEmpty else { return candidates }
    let scored = candidates.enumerated().compactMap { index, candidate -> (Int, Int, Element)? in
      let best = text(candidate).compactMap { score(query: query, candidate: $0) }.max()
      return best.map { ($0, index, candidate) }
    }
    return scored.sorted { $0.0 != $1.0 ? $0.0 > $1.0 : $0.1 < $1.1 }.map(\.2)
  }

  private static func fold(_ text: String) -> [Character] {
    Array(
      text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        .filter { !$0.isWhitespace }
    )
  }

  private static func isWordCharacter(_ character: Character) -> Bool {
    character.isLetter || character.isNumber
  }
}
