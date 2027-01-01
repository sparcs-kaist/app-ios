//
//  String+Hangul.swift
//  BuddyDomain
//

import Foundation

public extension String {
  /// Whether typing `query` can go on to spell some of this text, from the start of a letter.
  ///
  /// A Korean syllable changes while it's typed: "도서관" goes through "도석", "도서고" and "도서과",
  /// none of which it contains. So this compares the keys pressed rather than the syllables.
  /// Queries that don't end in Korean are never half-typed, and give false.
  func containsHangul(beingTyped query: String) -> Bool {
    guard let last = query.precomposedStringWithCanonicalMapping.unicodeScalars.last, last.isHangul else { return false }

    let keys = query.keysByLetter.flatMap { $0 }
    let letters = keysByLetter
    return letters.indices.contains { letters[$0...].joined().starts(with: keys) }
  }

  /// The keys that type each letter on a Korean keyboard: "관" is ㄱ, ㅗ, ㅏ, ㄴ.
  private var keysByLetter: [[Character]] {
    folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: .current)
      .precomposedStringWithCanonicalMapping
      .map { letter in
        guard let scalar = letter.unicodeScalars.first, scalar.isHangul else { return [letter] }
        guard scalar.isHangulSyllable else { return Hangul.keys(of: letter) }

        let index = Int(scalar.value - 0xAC00)
        let final = index % 28
        return [Hangul.initials[index / 588]]
          + Hangul.keys(of: Hangul.vowels[index % 588 / 28])
          + (final == 0 ? [] : Hangul.keys(of: Hangul.finals[final - 1]))
      }
  }
}

private extension Unicode.Scalar {
  var isHangulSyllable: Bool { (0xAC00...0xD7A3).contains(value) }

  /// A syllable, or a consonant or vowel on its own.
  var isHangul: Bool { isHangulSyllable || (0x3131...0x3163).contains(value) }
}

private enum Hangul {
  // In Unicode's order, which a syllable's code point is worked out from.
  static let initials = Array("ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ")
  static let vowels = Array("ㅏㅐㅑㅒㅓㅔㅕㅖㅗㅘㅙㅚㅛㅜㅝㅞㅟㅠㅡㅢㅣ")
  static let finals = Array("ㄱㄲㄳㄴㄵㄶㄷㄹㄺㄻㄼㄽㄾㄿㅀㅁㅂㅄㅅㅆㅇㅈㅊㅋㅌㅍㅎ")

  /// The two keys that type a compound vowel or final; any other is a key of its own.
  static func keys(of jamo: Character) -> [Character] {
    compounds[jamo] ?? [jamo]
  }

  private static let compounds: [Character: [Character]] = [
    "ㅘ": ["ㅗ", "ㅏ"], "ㅙ": ["ㅗ", "ㅐ"], "ㅚ": ["ㅗ", "ㅣ"],
    "ㅝ": ["ㅜ", "ㅓ"], "ㅞ": ["ㅜ", "ㅔ"], "ㅟ": ["ㅜ", "ㅣ"], "ㅢ": ["ㅡ", "ㅣ"],
    "ㄳ": ["ㄱ", "ㅅ"], "ㄵ": ["ㄴ", "ㅈ"], "ㄶ": ["ㄴ", "ㅎ"], "ㅄ": ["ㅂ", "ㅅ"],
    "ㄺ": ["ㄹ", "ㄱ"], "ㄻ": ["ㄹ", "ㅁ"], "ㄼ": ["ㄹ", "ㅂ"], "ㄽ": ["ㄹ", "ㅅ"],
    "ㄾ": ["ㄹ", "ㅌ"], "ㄿ": ["ㄹ", "ㅍ"], "ㅀ": ["ㄹ", "ㅎ"],
  ]
}
