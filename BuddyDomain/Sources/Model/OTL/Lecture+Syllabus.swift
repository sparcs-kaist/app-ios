//
//  Lecture+Syllabus.swift
//  BuddyDomain
//

import Foundation

extension Lecture {
  /// KAIST's own course listing, filled in to find this lecture, where its syllabus is. It's the
  /// page OTL's website opens, and needs no sign-in. `nil` only if the link can't be made.
  ///
  /// It lists every section of the course: a link can't say which one to open.
  ///
  /// A lecture doesn't know its semester, so whatever shows it has to say.
  public func syllabusURL(year: Int, semester: SemesterType) -> URL? {
    let query = [
      "syy": String(year),
      "smtDivCd": String(semester.intValue),
      "subjtCd": code,
      "syllabusOpenYn": "0"
    ]
    guard let json = try? JSONSerialization.data(withJSONObject: query, options: .sortedKeys),
          // Base64's `+`, `/` and `=` all mean something else in a query.
          let params = json.base64EncodedString().addingPercentEncoding(withAllowedCharacters: .alphanumerics)
    else { return nil }
    return URL(string: "https://erp.kaist.ac.kr/com/lgin/SsoCtr/initExtPageWork.do?link=estblSubjt&params=\(params)")
  }

  /// The website in a syllabus, which professors type by hand: mostly without `https://`, as the
  /// form has it in front already, and sometimes among other words. `nil` if there's none in it.
  public static func syllabusWebsite(in text: String) -> URL? {
    guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
    for match in detector.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
      guard let url = match.url, let range = Range(match.range, in: text) else { continue }
      switch url.scheme?.lowercased() {
      case "https": return url
      case "http":
        // The detector's own guess where none was typed.
        let isTyped = text[range].lowercased().hasPrefix("http://")
        return isTyped ? url : URL(string: "https://\(text[range])") ?? url
      default: continue
      }
    }
    return nil
  }
}
