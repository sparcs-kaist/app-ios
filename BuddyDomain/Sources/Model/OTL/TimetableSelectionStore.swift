import Foundation

/// The iOS app's timetable selections, independent of widget and watch preferences:
/// the timetable last chosen in each semester, and the last selection overall.
///
/// Stored in the app group so widgets and App Intents, which run outside the app
/// process, resolve the same active timetable as the Timetable tab.
public struct TimetableSelectionStore {
  private let defaults: UserDefaults
  private static let key = "timetable.lastSelection"
  /// The timetable last chosen in each semester, keyed by `Selection.semesterKey`.
  private static let perSemesterKey = "timetable.selections"
  private static let appGroup = "group.org.sparcs.soap"

  public struct Selection: Codable, Equatable, Sendable {
    public let year: Int
    public let semester: SemesterType
    /// Nil represents My Table.
    public let timetableID: Int?

    public init(year: Int, semester: SemesterType, timetableID: Int?) {
      self.year = year
      self.semester = semester
      self.timetableID = timetableID
    }

    public func matches(_ semester: Semester) -> Bool {
      year == semester.year && self.semester == semester.semesterType
    }

    var semesterKey: String { Self.key(year: year, semester: semester) }

    static func key(year: Int, semester: SemesterType) -> String { "\(year)-\(semester.rawValue)" }
  }

  public init(defaults: UserDefaults) { self.defaults = defaults }

  /// The shared app-group store, carrying over a selection saved by older builds
  /// in the app's standard defaults.
  public init() { self.defaults = Self.shared }

  /// Created and migrated once per process; `static let` initialisation is
  /// thread-safe, and `UserDefaults` is documented as thread-safe though not
  /// marked `Sendable`.
  nonisolated(unsafe) private static let shared: UserDefaults = {
    let shared = UserDefaults(suiteName: appGroup) ?? .standard
    migrate(from: .standard, to: shared)
    return shared
  }()

  /// The last selection in any semester; the watch mirrors it.
  public var selection: Selection? {
    guard let data = defaults.data(forKey: Self.key) else { return nil }
    return try? JSONDecoder().decode(Selection.self, from: data)
  }

  /// The timetable last chosen in `semester`, or `nil` if it never was. A selection
  /// saved by builds that remembered only one semester counts for that semester.
  public func selection(for semester: Semester) -> Selection? {
    let key = Selection.key(year: semester.year, semester: semester.semesterType)
    if let saved = perSemester[key] { return saved }
    if let last = selection, last.matches(semester) { return last }
    return nil
  }

  public func save(semester: Semester, timetableID: Int?) {
    let selection = Selection(year: semester.year, semester: semester.semesterType, timetableID: timetableID)
    var all = perSemester
    all[selection.semesterKey] = selection
    let encoder = JSONEncoder()
    if let data = try? encoder.encode(all) { defaults.set(data, forKey: Self.perSemesterKey) }
    if let data = try? encoder.encode(selection) { defaults.set(data, forKey: Self.key) }
  }

  public func clear() {
    defaults.removeObject(forKey: Self.key)
    defaults.removeObject(forKey: Self.perSemesterKey)
  }

  private var perSemester: [String: Selection] {
    guard let data = defaults.data(forKey: Self.perSemesterKey) else { return [:] }
    return (try? JSONDecoder().decode([String: Selection].self, from: data)) ?? [:]
  }

  /// Moves a selection from `old` to `new` unless `new` already has one.
  public static func migrate(from old: UserDefaults, to new: UserDefaults) {
    guard old !== new, let data = old.data(forKey: key) else { return }
    if new.data(forKey: key) == nil {
      new.set(data, forKey: key)
    }
    old.removeObject(forKey: key)
  }
}
