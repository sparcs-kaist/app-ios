import Testing
import Foundation
import Moya
import BuddyDomain
@testable import BuddyDataCore

@Suite("Notification inbox")
struct NotificationInboxRepositoryTests {
  @Test func fetchesAPageOfFeedAndAraNotifications() async throws {
    let stub = InboxAPIStub { _ in
      (200, #"""
      {"items":[
        {"id":"n3","category":"ara_reply","title":null,"body":"Thanks!",
         "title_loc_key":null,"title_loc_args":[],"subtitle_loc_key":"ARA_REPLY","subtitle_loc_args":["Alice"],"body_loc_key":null,"body_loc_args":[],
         "data":{"category":"ara_reply","article_id":"42","article_title":"Shuttle times?","comment_id":"7"},
         "is_read":false,"created_at":"2026-12-04T10:00:00.123000Z"},
        {"id":"n2","category":"ara_comment","title":null,"body":"Hi",
         "title_loc_key":null,"title_loc_args":[],"subtitle_loc_key":"ARA_COMMENT_ANONYMOUS","subtitle_loc_args":[],"body_loc_key":null,"body_loc_args":[],
         "data":{"article_id":"42"},"is_read":true,"created_at":"2026-12-04T09:00:00Z"},
        {"id":"n1","category":"feed_comment","title":null,"body":"Nice",
         "title_loc_key":null,"title_loc_args":[],"subtitle_loc_key":"FEED_COMMENT","subtitle_loc_args":["Mina"],"body_loc_key":null,"body_loc_args":[],
         "data":{"post_id":"post-1","comment_id":"c1","post_preview":"Anyone up for\nbadminton?"},"is_read":false,"created_at":"2026-12-04T08:00:00Z"},
        {"id":"n0","category":"something_new","title":"Hello","body":null,
         "title_loc_key":null,"title_loc_args":[],"body_loc_key":null,"body_loc_args":[],
         "data":{},"is_read":false,"created_at":"2026-12-04T07:00:00Z"}
      ],"next_cursor":"n0","has_next":true}
      """#)
    }

    let page = try await stub.repository.fetchNotifications(cursor: "n9", limit: 20)

    #expect(page.nextCursor == "n0")
    #expect(page.hasNext)
    #expect(page.items.map(\.id) == ["n3", "n2", "n1", "n0"])
    #expect(page.items[0].kind == .araReply(name: "Alice"))
    #expect(page.items[0].destination == .araPost(id: 42, commentID: 7))
    #expect(page.items[0].body == "Thanks!")
    #expect(page.items[0].postTitle == "Shuttle times?")
    #expect(page.items[1].postTitle == nil)
    #expect(page.items[2].postTitle == "Anyone up for badminton?")
    #expect(!page.items[0].isRead)
    #expect(page.items[1].kind == .araComment(name: nil))
    #expect(page.items[1].isRead)
    #expect(page.items[2].kind == .feedComment(name: "Mina"))
    #expect(page.items[2].destination == .feedPost(id: "post-1", commentID: "c1"))
    #expect(page.items[3].kind == .other)
    #expect(page.items[3].title == "Hello")
    #expect(page.items[3].destination == nil)
    #expect(abs(page.items[0].createdAt.timeIntervalSince1970 - 1_796_378_400.123) < 0.001)

    let request = try #require(stub.targets.first)
    #expect(request.path == "/notifications")
    #expect(request.method == .get)
    guard case .requestParameters(let parameters, let encoding) = request.task else {
      Issue.record("Expected the page in the query")
      return
    }
    #expect(encoding is URLEncoding)
    #expect(parameters["cursor"] as? String == "n9")
    #expect(parameters["limit"] as? Int == 20)
  }

  @Test func firstPageSendsNoCursor() async throws {
    let stub = InboxAPIStub { _ in (200, #"{"items":[],"next_cursor":null,"has_next":false}"#) }

    let page = try await stub.repository.fetchNotifications(cursor: nil, limit: 20)

    #expect(page.items.isEmpty)
    #expect(!page.hasNext)
    guard case .requestParameters(let parameters, _) = try #require(stub.targets.first).task else {
      Issue.record("Expected the page in the query")
      return
    }
    #expect(parameters["cursor"] == nil)
  }

  @Test func fetchesTheUnreadCount() async throws {
    let stub = InboxAPIStub { _ in (200, #"{"count":3}"#) }

    #expect(try await stub.repository.fetchUnreadCount() == 3)
    #expect(stub.targets.first?.path == "/notifications/unread_count")
  }

  @Test func marksOneAndAllRead() async throws {
    let stub = InboxAPIStub { _ in (204, "") }

    try await stub.repository.markRead(id: "n1")
    try await stub.repository.markAllRead()

    #expect(stub.targets.map(\.path) == ["/notifications/n1/read", "/notifications/read_all"])
    #expect(stub.targets.allSatisfy { $0.method == .post })
  }

  @Test func failedReadThrows() async {
    let stub = InboxAPIStub { _ in (404, "") }

    await #expect(throws: (any Error).self) {
      try await stub.repository.markRead(id: "someone-elses")
    }
  }
}

@Suite("Notification destinations")
struct InboxNotificationDestinationTests {
  @Test func feedAndAraPushesLeadToTheirPosts() {
    #expect(InboxNotification.Destination(category: "feed_reply", data: ["post_id": "p"]) == .feedPost(id: "p"))
    #expect(InboxNotification.Destination(category: "ara_comment", data: ["article_id": "5"]) == .araPost(id: 5))
  }

  @Test func theyLeadToTheirCommentWhenTheServerNamesIt() {
    #expect(InboxNotification.Destination(category: "feed_reply", data: ["post_id": "p", "comment_id": "c"]) == .feedPost(id: "p", commentID: "c"))
    #expect(InboxNotification.Destination(category: "ara_reply", data: ["article_id": "5", "comment_id": "7"]) == .araPost(id: 5, commentID: 7))
  }

  @Test func anUnusableCommentStillLeadsToThePost() {
    #expect(InboxNotification.Destination(category: "feed_comment", data: ["post_id": "p", "comment_id": ""]) == .feedPost(id: "p"))
    #expect(InboxNotification.Destination(category: "ara_comment", data: ["article_id": "5", "comment_id": "x"]) == .araPost(id: 5))
  }

  @Test func otherPushesLeadNowhere() {
    #expect(InboxNotification.Destination(category: "taxi_chat", data: ["room_id": "r"]) == nil)
    #expect(InboxNotification.Destination(category: nil, data: ["post_id": "p"]) == nil)
    #expect(InboxNotification.Destination(category: "ara_reply", data: ["article_id": "x"]) == nil)
  }
}

private final class InboxAPIStub: @unchecked Sendable {
  private let lock = NSLock()
  private var recorded: [NotificationInboxTarget] = []
  let response: @Sendable (NotificationInboxTarget) -> (Int, String)
  var targets: [NotificationInboxTarget] { lock.withLock { recorded } }

  init(response: @escaping @Sendable (NotificationInboxTarget) -> (Int, String)) { self.response = response }

  var repository: NotificationInboxRepository {
    let provider = MoyaProvider<NotificationInboxTarget>(endpointClosure: { target in
      self.lock.withLock { self.recorded.append(target) }
      let (status, body) = self.response(target)
      return Endpoint(url: target.baseURL.absoluteString + target.path,
        sampleResponseClosure: { .networkResponse(status, Data(body.utf8)) },
        method: target.method, task: target.task, httpHeaderFields: target.headers)
    }, stubClosure: MoyaProvider.immediatelyStub)
    return NotificationInboxRepository(provider: provider)
  }
}
