//
//  APIErrorCodeDTO.swift
//  BuddyData
//

import Foundation

/// The machine-readable `code` some otlplus-server errors carry, such as
/// `SELF_FRIENDSHIP`. Absent from most of them.
///
/// The server's exception filter wraps what the handler threw in `message`:
/// `{"message":{"code":"SELF_FRIENDSHIP","message":"…"},"statusCode":400,…}`. Elsewhere
/// `message` is a plain string. A top-level `code` is read too, in case the envelope changes.
struct APIErrorCodeDTO: Decodable {
  let code: String?

  private enum CodingKeys: String, CodingKey {
    case code, message
  }

  private struct Inner: Decodable {
    let code: String?
  }

  init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    let nested = (try? container.decodeIfPresent(Inner.self, forKey: .message))?.code
    code = nested ?? (try? container.decodeIfPresent(String.self, forKey: .code))
  }
}
