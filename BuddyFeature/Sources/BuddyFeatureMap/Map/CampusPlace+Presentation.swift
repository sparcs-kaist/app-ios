//
//  CampusPlace+Presentation.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 30/10/2026.
//

import SwiftUI
import CoreLocation
import BuddyDomain

extension CampusPlace {
  var coordinate: CLLocationCoordinate2D {
    CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
  }

  private static var prefersKorean: Bool {
    Locale.preferredLanguages.first?.hasPrefix("ko") ?? false
  }

  /// The name in the user's language: Korean users know places by their Korean names.
  var displayName: String {
    let localizedName = Self.prefersKorean ? nameKo : name
    let suffix = "정류장"
    guard category == .olevStop, localizedName.hasSuffix(suffix) else { return localizedName }
    return String(localizedName.dropLast(suffix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
  }

  /// The name after the building's code, "E9 학술문화관", as people on campus tell buildings apart.
  /// For the map and lists; a place's own page shows the code separately.
  var displayNameWithCode: String {
    switch category {
    case .building, .academicBuilding, .library: [code, displayName].compactMap { $0 }.joined(separator: " ")
    default: displayName
    }
  }

  /// What stands in for the category's symbol: a shuttle stop's "O1", numbered the way the bus goes.
  var iconText: String? {
    category == .olevStop ? code : nil
  }

  var displayFloor: String? {
    guard let floor = floor?.trimmingCharacters(in: .whitespacesAndNewlines), !floor.isEmpty else {
      return nil
    }
    for code in [buildingCode, code].compactMap({ $0 }) {
      let prefix = "\(code) "
      if floor.hasPrefix(prefix) {
        return String(floor.dropFirst(prefix.count))
      }
    }
    return floor
  }

  /// The spot in Apple Maps.
  var mapsURL: URL? {
    var components = URLComponents(string: "https://maps.apple.com/")
    components?.queryItems = [
      URLQueryItem(name: "ll", value: "\(latitude),\(longitude)"),
      URLQueryItem(name: "q", value: displayName)
    ]
    return components?.url
  }

  /// What the share sheet sends: the name and an Apple Maps link to the spot.
  var shareText: String {
    "\(displayName) — \(mapsURL?.absoluteString ?? "")"
  }

  /// Calls the first number of several, without an extension: "042-350-2114~5" or "042-350-2114, 2115".
  var phoneURL: URL? {
    guard let phoneNumber else { return nil }
    let number = phoneNumber
      .drop { !$0.isDialled }
      .prefix { $0.isDialled || "-. ()".contains($0) }
      .filter(\.isDialled)
    guard !number.isEmpty else { return nil }
    return URL(string: "tel:\(number)")
  }

  /// The website as people say it, "library.kaist.ac.kr", however long the address is.
  var websiteText: String? {
    guard let host = website?.host() else { return nil }
    return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
  }

  var issueReportURL: URL? {
    var components = URLComponents()
    components.scheme = "mailto"
    components.path = "buddy@sparcs.org"
    components.queryItems = [
      URLQueryItem(name: "subject", value: String(localized: "Map issue: \(displayName)", bundle: .module)),
      URLQueryItem(name: "body", value: "\(shareText)\n\n")
    ]
    return components.url
  }

  /// What sort of place it is: its own subtitle ("Mexican Restaurant") in the user's language, or else
  /// its category. Never the other language's subtitle.
  var kindTitle: String {
    let custom = (Self.prefersKorean ? customSubtitleKo : customSubtitle)?.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let custom, !custom.isEmpty else { return category.title }
    return custom
  }

  /// What sort of place it is. A shuttle stop adds its code ("OLEV · O1"), which other places show
  /// further down their page.
  var subtitle: String {
    guard category == .olevStop, let code else { return kindTitle }
    return "\(kindTitle) · \(code)"
  }
}

private extension Character {
  /// Whether it is part of a number to call, rather than of how the number is written.
  var isDialled: Bool { (isASCII && isNumber) || self == "+" }
}

extension CampusPlaceCategory {
  var title: String {
    switch self {
    case .building: String(localized: "Building", bundle: .module)
    case .academicBuilding: String(localized: "Academic Building", bundle: .module)
    case .parking: String(localized: "Parking", bundle: .module)
    case .cafe: String(localized: "Café", bundle: .module)
    case .cafeteria: String(localized: "Cafeteria", bundle: .module)
    case .restaurant: String(localized: "Restaurant", bundle: .module)
    case .dormitory: String(localized: "Residence Hall", bundle: .module)
    case .library: String(localized: "Library", bundle: .module)
    case .sportsField: String(localized: "Sports", bundle: .module)
    case .clinic: String(localized: "Clinic", bundle: .module)
    case .pharmacy: String(localized: "Pharmacy", bundle: .module)
    case .olevStop: String(localized: "OLEV Stop", bundle: .module)
    case .store: String(localized: "Store", bundle: .module)
    case .gate: String(localized: "Gate", bundle: .module)
    case .theater: String(localized: "Hall", bundle: .module)
    case .postOffice: String(localized: "Post Office", bundle: .module)
    case .printShop: String(localized: "Print Shop", bundle: .module)
    case .smokingArea: String(localized: "Smoking Area", bundle: .module)
    case .other: String(localized: "Place", bundle: .module)
    }
  }

  private var symbolName: String {
    switch self {
    case .building: "building.2.fill"
    case .academicBuilding: "graduationcap.fill"
    case .parking: "parkingsign"
    case .cafe: "cup.and.saucer.fill"
    case .cafeteria: "fork.knife"
    case .restaurant: "takeoutbag.and.cup.and.straw.fill"
    case .dormitory: "bed.double.fill"
    case .library: "book.fill"
    case .sportsField: "figure.run"
    case .clinic: "cross.fill"
    case .pharmacy: "pills.fill"
    case .olevStop: "bus.fill"
    case .store: "basket.fill"
    case .gate: "signpost.right.fill"
    case .theater: "theatermasks.fill"
    case .postOffice: "envelope.fill"
    case .printShop: "printer.fill"
    case .smokingArea: "cigarette"
    case .other: "mappin"
    }
  }

  /// SF Symbols has no cigarette, so that one comes with the app.
  private var hasOwnSymbol: Bool {
    self == .smokingArea
  }

  var symbol: Image {
    hasOwnSymbol ? Image(symbolName, bundle: .module) : Image(systemName: symbolName)
  }

  func symbolImage(with configuration: UIImage.Configuration) -> UIImage? {
    hasOwnSymbol
      ? UIImage(named: symbolName, in: .module, with: configuration)
      : UIImage(systemName: symbolName, withConfiguration: configuration)
  }

  var tint: Color {
    Color(palette.marker)
  }
}

/// The groups offered as filter chips; the backend's categories are too fine-grained to list.
enum CampusPlaceFilter: String, CaseIterable, Identifiable {
  /// The buildings the user's classes are in. Its title is the semester's name.
  case classes
  case dining
  case cafes
  case olev
  case stores
  case study
  case housing
  case health

  var id: String { rawValue }

  var title: String {
    switch self {
    case .classes: String(localized: "Classes", bundle: .module)
    case .dining: String(localized: "Dining", bundle: .module)
    case .cafes: String(localized: "Cafés", bundle: .module)
    case .olev: String(localized: "OLEV", bundle: .module)
    case .stores: String(localized: "Stores", bundle: .module)
    case .study: String(localized: "Study", bundle: .module)
    case .housing: String(localized: "Housing", bundle: .module)
    case .health: String(localized: "Health & Sports", bundle: .module)
    }
  }

  var symbolName: String {
    switch self {
    case .classes: "graduationcap.fill"
    case .dining: "fork.knife"
    case .cafes: "cup.and.saucer.fill"
    case .olev: "bus.fill"
    case .stores: "basket.fill"
    case .study: "book.fill"
    case .housing: "bed.double.fill"
    case .health: "figure.run"
    }
  }

  var tint: Color {
    let palette: PlacePalette = switch self {
    case .olev: .transit
    case .dining, .cafes: .food
    case .stores: .shop
    case .classes, .study: .education
    case .housing: .lodging
    case .health: .outdoors
    }
    return Color(palette.marker)
  }

  var categories: Set<CampusPlaceCategory> {
    switch self {
    // By timetable, not by category.
    case .classes: []
    case .dining: [.cafeteria, .restaurant]
    case .cafes: [.cafe]
    case .olev: [.olevStop]
    case .stores: [.store, .printShop, .postOffice]
    case .study: [.library, .academicBuilding, .building, .theater, .gate]
    case .housing: [.dormitory]
    case .health: [.clinic, .pharmacy, .sportsField]
    }
  }
}

extension MealKind {
  var title: String {
    switch self {
    case .breakfast: String(localized: "Breakfast", bundle: .module)
    case .lunch: String(localized: "Lunch", bundle: .module)
    case .dinner: String(localized: "Dinner", bundle: .module)
    }
  }

  var symbolName: String {
    switch self {
    case .breakfast: "sunrise.fill"
    case .lunch: "sun.max.fill"
    case .dinner: "moon.stars.fill"
    }
  }
}

// MARK: - Formatting

extension Int {
  /// Minutes since midnight as a time of day, honouring the system 12/24-hour setting.
  var minutesAsTimeText: String {
    let calendar = Calendar.kaist
    let date = calendar.startOfDay(for: .now).addingTimeInterval(TimeInterval(self * 60))
    return date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, timeZone: calendar.timeZone))
  }

  /// The weekday this many days from today on campus, such as "Mon".
  fileprivate var daysAheadAsWeekdayText: String {
    let calendar = Calendar.kaist
    let day = calendar.date(byAdding: .day, value: self, to: .now) ?? .now
    return day.formatted(Date.FormatStyle(timeZone: calendar.timeZone).weekday(.abbreviated))
  }

  var wonText: String {
    formatted(.currency(code: "KRW").presentation(.narrow))
  }
}

extension CLLocationDistance {
  /// "120 m" or "1.2 km".
  var distanceText: String {
    Measurement(value: self, unit: UnitLength.meters)
      .formatted(.measurement(width: .abbreviated, usage: .road, numberFormatStyle: .number.precision(.significantDigits(2))))
  }

  /// Walking time at a relaxed 75 m a minute.
  var walkingMinutes: Int {
    Swift.max(1, Int((self / 75).rounded()))
  }
}

extension OpeningStatus {
  var title: String {
    switch self {
    case .alwaysOpen: String(localized: "Open 24 hours", bundle: .module)
    case .open: String(localized: "Open", bundle: .module)
    case .closingSoon: String(localized: "Closing Soon", bundle: .module)
    case .openingSoon: String(localized: "Opening Soon", bundle: .module)
    // Between a cafeteria's meals, say: "Closed" would read as done for the day.
    case .closed(let opens?, 0): String(localized: "Opens at \(opens.minutesAsTimeText)", bundle: .module)
    case .closed: String(localized: "Closed", bundle: .module)
    }
  }

  var detail: String? {
    switch self {
    // One that opens later today says when in its title.
    case .alwaysOpen, .closed(_?, 0):
      return nil
    // Open all night and past tomorrow noon: the time alone would read as today's.
    case .open(let closes) where closes > 1440 + 720:
      return String(localized: "Closes \((closes / 1440).daysAheadAsWeekdayText) \(closes.minutesAsTimeText)", bundle: .module)
    case .open(let closes), .closingSoon(let closes):
      return String(localized: "Closes \(closes.minutesAsTimeText)", bundle: .module)
    case .openingSoon(let opens):
      return String(localized: "Opens \(opens.minutesAsTimeText)", bundle: .module)
    case .closed(let opens?, 1):
      return String(localized: "Opens tomorrow \(opens.minutesAsTimeText)", bundle: .module)
    case .closed(let opens?, let dayOffset):
      return String(localized: "Opens \(dayOffset.daysAheadAsWeekdayText) \(opens.minutesAsTimeText)", bundle: .module)
    case .closed(nil, _):
      return nil
    }
  }

  var tint: Color {
    switch self {
    case .alwaysOpen, .open: .green
    case .closingSoon, .openingSoon, .closed(_?, 0): .orange
    case .closed: .red
    }
  }
}

extension OpeningHours.SpecialDay {
  var title: String {
    name ?? (isHoliday ? String(localized: "Holiday hours", bundle: .module) : String(localized: "Special hours", bundle: .module))
  }
}

extension OpeningHours {
  /// Midnight of today and the six days after it, on campus.
  static func weekAhead(from date: Date) -> [Date] {
    let today = Calendar.kaist.startOfDay(for: date)
    return (0..<7).compactMap { Calendar.kaist.date(byAdding: .day, value: $0, to: today) }
  }

  /// Which of the coming seven days have other hours than usual; nil when none do.
  func specialHoursNotice(at date: Date) -> String? {
    let week = Self.weekAhead(from: date)
    let days = week.filter { specialDay(on: $0) != nil }
    guard let first = days.first, let special = specialDay(on: first) else { return nil }
    if days.count == week.count { return String(localized: "Special hours all week", bundle: .module) }
    if first == week.first { return String(localized: "Special hours today: \(special.title)", bundle: .module) }
    if days.count == 1 { return String(localized: "Special hours on \(first.campusDateText): \(special.title)", bundle: .module) }
    return String(localized: "Special hours on \(days.map(\.campusDateText).formatted(.list(type: .and)))", bundle: .module)
  }
}

extension Date {
  var campusWeekdayText: String { campusText(.dateTime.weekday(.wide)) }
  var campusDateText: String { campusText(.dateTime.month(.abbreviated).day()) }

  private func campusText(_ style: Date.FormatStyle) -> String {
    var style = style
    style.timeZone = Calendar.kaist.timeZone
    return formatted(style)
  }
}
