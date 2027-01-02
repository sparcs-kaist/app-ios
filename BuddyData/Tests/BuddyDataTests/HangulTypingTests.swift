import Foundation
import Testing
import BuddyDomain

@Suite("Korean being typed")
struct HangulTypingTests {
  /// Every step of typing 도서관, from its first key.
  @Test(arguments: ["ㄷ", "도", "돗", "도서", "도석", "도서ㄱ", "도서고", "도서과", "도서관"])
  func matchesEveryStepOfAWord(_ query: String) {
    #expect("도서관".containsHangul(beingTyped: query))
    #expect("중앙 도서관".containsHangul(beingTyped: query))
  }

  @Test func splitsCompoundFinals() {
    #expect("닭장".containsHangul(beingTyped: "달"))
    #expect("달걀".containsHangul(beingTyped: "닭"))
    #expect("의무실".containsHangul(beingTyped: "으"))
  }

  @Test func matchesDecomposedTextAndMixedScripts() {
    #expect("도서관".decomposedStringWithCanonicalMapping.containsHangul(beingTyped: "도서고"))
    #expect("KI빌딩".containsHangul(beingTyped: "ki비"))
  }

  @Test(arguments: ["도서거", "도사", "도서관이", "서도", "ㅗ", "", "N1"])
  func rejectsWhatCannotBecomeTheWord(_ query: String) {
    #expect(!"도서관".containsHangul(beingTyped: query))
  }

  @Test func leavesOtherScriptsAlone() {
    #expect(!"N10".containsHangul(beingTyped: "N1"))
  }
}
