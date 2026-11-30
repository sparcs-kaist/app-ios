//
//  LectureSearchRequest.swift
//  soap
//
//  Created by Soongyu Kwon on 30/09/2025.
//

import Foundation

public struct LectureSearchRequest: Sendable {
  public let semester: Semester
  public let keyword: String
  public let filter: LectureSearchFilter
  public let time: LectureTimeFilter
  public let order: LectureSearchOrder
  public let limit: Int
  public let offset: Int

  public init(
    semester: Semester,
    keyword: String,
    filter: LectureSearchFilter = LectureSearchFilter(),
    time: LectureTimeFilter = LectureTimeFilter(),
    order: LectureSearchOrder = .code,
    limit: Int,
    offset: Int
  ) {
    self.semester = semester
    self.keyword = keyword
    self.filter = filter
    self.time = time
    self.order = order
    self.limit = limit
    self.offset = offset
  }
}

/// How the server orders lecture search results. The raw value is the `order` the OTL API takes.
public enum LectureSearchOrder: String, CaseIterable, Identifiable, Sendable {
  /// Newest semester first, then by course code and section, as OTL has always listed them.
  case code
  /// Most reviewed courses first.
  case popular
  /// Most enrolled lectures first.
  case studentCount

  public var id: String { rawValue }
}
