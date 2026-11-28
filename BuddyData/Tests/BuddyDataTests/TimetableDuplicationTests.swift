import Testing
import Foundation
import Moya
import BuddyDomain
@testable import BuddyDataCore

@Suite("Timetable duplication")
struct TimetableDuplicationTests {
  private let autumn = Semester(
    year: 2026, semesterType: .autumn, beginDate: .distantPast, endDate: .distantFuture,
    eventDate: SemesterEventDate(
      registrationPeriodStartDate: nil, registrationPeriodEndDate: nil, addDropPeriodEndDate: nil,
      dropDeadlineDate: nil, evaluationDeadlineDate: nil, gradePostingDate: nil
    )
  )

  @Test func copyAsksTheServerToCopyTheSource() throws {
    let request = try MoyaProvider<OTLTimetableTarget>
      .defaultEndpointMapping(for: .copyTable(sourceID: 42, year: 2026, semester: 3)).urlRequest()
    let data = try #require(request.httpBody)
    let body = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    #expect(request.url?.path == "/api/v2/timetables")
    #expect(request.httpMethod == "POST")
    #expect(body["sourceTimetableId"] as? Int == 42)
    #expect(body["year"] as? Int == 2026 && body["semester"] as? Int == 3)
    // The server takes exactly one of the two.
    #expect(body["lectureIds"] == nil)
  }

  @Test func duplicatingCopiesThenNamesTheCopy() async throws {
    let recorder = Recorder()
    let provider = MoyaProvider<OTLTimetableTarget>(endpointClosure: { target in
      recorder.append(target)
      let body = if case .copyTable = target { #"{"id":77}"# } else { "{}" }
      return Endpoint(url: target.baseURL.absoluteString + target.path,
        sampleResponseClosure: { .networkResponse(200, Data(body.utf8)) },
        method: target.method, task: target.task, httpHeaderFields: target.headers)
    }, stubClosure: MoyaProvider.immediatelyStub)
    let useCase = TimetableUseCase(otlTimetableRepository: OTLTimetableRepository(provider: provider))

    let duplication = try await useCase.duplicateTable(id: 42, semester: autumn, title: "Plan B Copy")

    #expect(duplication.id == 77)
    #expect(duplication.isComplete)
    let targets = recorder.targets
    #expect(targets.count == 2)
    guard targets.count == 2,
          case .copyTable(42, 2026, 3) = targets[0],
          case .renameTable(77, "Plan B Copy") = targets[1] else {
      Issue.record("Expected a copy of 42, then naming 77: \(targets)")
      return
    }
  }
}

private final class Recorder: @unchecked Sendable {
  private let lock = NSLock()
  private var recorded: [OTLTimetableTarget] = []
  var targets: [OTLTimetableTarget] { lock.withLock { recorded } }
  func append(_ target: OTLTimetableTarget) { lock.withLock { recorded.append(target) } }
}
