//
//  CampusMapTarget.swift
//  BuddyData
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import Foundation
import Moya

/// The campus map Buddy's backend serves: the map release, its places, the shuttle and the menus.
public enum CampusMapTarget: Sendable {
  case manifest
  case places
  case place(id: String)
  case busRoutes
  case cafeteriaMenus(date: Date)
}

extension CampusMapTarget: TargetType {
  public var baseURL: URL {
    BackendURL.feedBackendURL
  }

  public var path: String {
    switch self {
    case .manifest:
      "/map/manifest"
    case .places:
      "/locations"
    case .place(let id):
      "/locations/\(id)"
    case .busRoutes:
      "/bus/routes"
    case .cafeteriaMenus:
      "/cafeterias/menus"
    }
  }

  public var method: Moya.Method {
    .get
  }

  public var task: Moya.Task {
    switch self {
    case .places:
      // GeoJSON is the list that says which places are cafeterias.
      .requestParameters(parameters: ["format": "geojson"], encoding: URLEncoding.queryString)
    case .cafeteriaMenus(let date):
      .requestParameters(
        parameters: ["date": date.formatted(Date.ISO8601FormatStyle(timeZone: Calendar.kaist.timeZone).year().month().day())],
        encoding: URLEncoding.queryString
      )
    case .manifest, .place, .busRoutes:
      .requestPlain
    }
  }

  public var headers: [String: String]? {
    [
      "Origin": "sparcsapp",
      "Content-Type": "application/json",
      // Menus come in this language.
      "Accept-Language": Bundle.main.preferredLocalizations.first ?? "ko"
    ]
  }
}
