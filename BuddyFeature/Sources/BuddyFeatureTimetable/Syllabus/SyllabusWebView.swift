//
//  SyllabusWebView.swift
//  BuddyFeature
//

import SwiftUI
import WebKit

/// KAIST's course listing, going straight on to the syllabus of one section.
///
/// The listing can open a syllabus by itself, but only that of the first section it finds, and its
/// list of sections is made for a desktop. So a script has it choose the right section instead. If
/// the listing changes and the script no longer fits, the listing is shown as it is, never
/// another section's syllabus.
struct SyllabusWebView: UIViewRepresentable {
  enum Event: Equatable {
    /// The syllabus is on screen.
    case opened
    /// The syllabus was closed from within the page.
    case closed
    /// The section wasn't found, so the page shows its list.
    case listed
    case failed(message: String)
    /// What the syllabus has for a website, as typed by the professor.
    case website(String)
    /// The names of the syllabus' attachments, for `Page.openAttachment(at:)`.
    case attachments([String])
    case downloaded(URL)
    case downloadFailed(message: String)
    /// A link out of the syllabus.
    case link(URL)
  }

  /// Reaches into the page from outside it.
  @MainActor
  final class Page {
    fileprivate weak var webView: WKWebView?

    /// Downloads one of `Event.attachments`.
    func openAttachment(at index: Int) {
      webView?.evaluateJavaScript("window.openSyllabusAttachment(\(index))")
    }
  }

  let url: URL
  /// As in `Lecture.section`; empty for the only section of a course.
  let section: String
  let page: Page
  let onEvent: (Event) -> Void

  @Environment(\.openURL) private var openURL

  private static let channel = "syllabus"

  func makeUIView(context: Context) -> WKWebView {
    let configuration = WKWebViewConfiguration()
    configuration.websiteDataStore = .nonPersistent()
    // The page opens the window for an attachment some time after the tap that asked for it.
    configuration.preferences.javaScriptCanOpenWindowsAutomatically = true
    let contentController = configuration.userContentController
    contentController.add(context.coordinator, name: Self.channel)
    contentController.addUserScript(WKUserScript(
      source: Self.script(choosing: section),
      injectionTime: .atDocumentEnd,
      forMainFrameOnly: true
    ))

    let webView = WKWebView(frame: .zero, configuration: configuration)
    webView.navigationDelegate = context.coordinator
    webView.uiDelegate = context.coordinator
    // The script makes room for the bar instead, as it's a panel within the page that scrolls.
    webView.scrollView.contentInsetAdjustmentBehavior = .never
    // SwiftUI's `scrollEdgeEffectStyle` doesn't reach a web view.
    webView.scrollView.topEdgeEffect.style = .soft
    page.webView = webView
    webView.load(URLRequest(url: url))
    return webView
  }

  func updateUIView(_ webView: WKWebView, context: Context) {
    context.coordinator.parent = self
  }

  static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
    webView.configuration.userContentController.removeAllScriptMessageHandlers()
  }

  func makeCoordinator() -> Coordinator {
    Coordinator(parent: self)
  }

  /// Runs before the page's own `doload()`, which starts it.
  ///
  /// `syllabusOpenYn` has the listing open the syllabus of its selected row once it has searched,
  /// and the script answers which row that is.
  static func script(choosing section: String) -> String {
    let trimmed = section.trimmingCharacters(in: .whitespaces)
    let literal = (try? JSONEncoder().encode(trimmed)).flatMap { String(data: $0, encoding: .utf8) } ?? "\"\""
    return """
    (function () {
      var section = \(literal);
      var post = function (event) { window.webkit.messageHandlers.\(channel).postMessage(event); };
      var load = window.doload;
      if (typeof load !== 'function') { post('listed'); return; }

      window.doload = function () {
        try {
          var platform = cpr.core.Platform.INSTANCE;
          var grid = cpr.controls.Grid.prototype;
          var initParameter = platform.initParameter, getSelectedRow = grid.getSelectedRow;
          if (typeof initParameter !== 'function' || typeof getSelectedRow !== 'function') throw new Error();

          var hasChosen = false;
          grid.getSelectedRow = function () {
            if (hasChosen || this.id !== 'grd_sles205') return getSelectedRow.apply(this, arguments);
            hasChosen = true;
            var matches = [];
            try {
              for (var i = 0; i < this.dataSet.getRowCount(); i++) {
                var row = this.dataSet.getRow(i);
                if (String(row.getValue('corseDvclsNo') || '').trim() === section) matches.push(row);
              }
            } catch (error) { matches = []; }
            if (matches.length === 1) return matches[0];
            post('listed');
            // Keeps the listing from opening the first section instead.
            throw new Error('Section not found');
          };

          platform.initParameter = function (parameters) {
            parameters.params.syllabusOpenYn = '1';
            return initParameter.apply(platform, arguments);
          };

          var find = function (name) {
            return platform.getAllRunningAppInstances().find(function (app) { return app.app.id.endsWith(name); });
          };
          // What the sheet already has, and a notice that would cover half of a phone's screen.
          var tidy = function (syllabus) {
            try { syllabus.getHost().headerVisible = false; } catch (error) {}
            try { syllabus.lookup('grp_comp').getLayout().setRowVisible(2, false); } catch (error) {}
            try {
              var notice = find('/notice');
              // Without this it unfolds again once its text has loaded.
              notice.setAppProperty('defaultFold', true);
              if (notice.lookup('grp_notice').visible) notice.lookup('btn_fold').click();
            } catch (error) {}
          };
          // Has the syllabus fill the page however that changes, as it keeps the size it opened with,
          // and starts the panel that scrolls below the bar, which it then passes under.
          var makeRoom = function (syllabus) {
            try {
              document.querySelector('meta[name=viewport]').content += ', viewport-fit=cover';
              var panel = '#uuid-' + syllabus.lookup('grp_body').uuid;
              var style = document.createElement('style');
              style.textContent = panel + ' > .cl-layout { padding-top: env(safe-area-inset-top) !important; }'
                + '.cl-dialog:has(' + panel + ') { inset: 0 !important; width: 100% !important; height: 100% !important; }';
              document.head.appendChild(style);
            } catch (error) {}
          };
          // The website and attachments, for the app to have buttons for. Attachments are listed and
          // downloaded as the page's own dialog for them does.
          var findLinks = function (syllabus) {
            try {
              var details = syllabus.lookup('dsSles300').getRowData(0);
              post({ website: String(details.hmpgUrl || '') });
              if (!details.attflUuid) return;
              var kit = createCommonUtil(syllabus);
              var files = new cpr.data.DataSet('dsCsys401');
              files.parseData({ columns: ['fileNm', 'attflUuid', 'attflSeqno', 'attflPhyscNm'].map(function (name) { return { name: name }; }) });
              syllabus.register(files);
              var search = new cpr.protocols.Submission('sms_syllabusAttachments');
              search.action = '/com/cmsv/FileCtr/findFileDetailList.do';
              search.addParameter('attflUuid', details.attflUuid);
              search.addResponseData(files, false);
              syllabus.register(search);
              window.openSyllabusAttachment = function (index) {
                var file = files.getRowData(index);
                kit.File.fileDownload(syllabus, file.attflUuid, file.attflSeqno, { attflPhyscNm: file.attflPhyscNm, fileValidReq: true });
              };
              kit.Submit.send(syllabus, { submission: search, callback: function () {
                post({ attachments: files.getRowDataRanged().map(function (file) { return String(file.fileNm); }) });
              } });
            } catch (error) {}
          };
          var isOpen = false;
          setInterval(function () {
            var syllabus = find('/slesse2000_pop02');
            if (!!syllabus === isOpen) return;
            if (syllabus && !syllabus.lookup('opb_subjtCd').value) return;
            isOpen = !!syllabus;
            if (isOpen) { tidy(syllabus); makeRoom(syllabus); }
            post(isOpen ? 'opened' : 'closed');
            if (isOpen) findLinks(syllabus);
          }, 100);
        } catch (error) { post('listed'); }
        load();
      };
    })();
    """
  }

  @MainActor
  final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate {
    var parent: SyllabusWebView
    private var downloads: [ObjectIdentifier: URL] = [:]
    private var popup: WKWebView?

    init(parent: SyllabusWebView) {
      self.parent = parent
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
      if let links = message.body as? [String: Any] {
        if let website = links["website"] as? String { parent.onEvent(.website(website)) }
        if let attachments = links["attachments"] as? [String] { parent.onEvent(.attachments(attachments)) }
        return
      }
      switch message.body as? String {
      case "opened": parent.onEvent(.opened)
      case "closed": parent.onEvent(.closed)
      case "listed": parent.onEvent(.listed)
      default: break
      }
    }

    // MARK: Loading

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
      fail(error, in: webView)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
      fail(error, in: webView)
    }

    private func fail(_ error: any Error, in webView: WKWebView) {
      // A navigation that turns into a download also ends here.
      let error = error as NSError
      guard webView !== popup, error.code != NSURLErrorCancelled, error.domain != "WebKitErrorDomain" else { return }
      parent.onEvent(.failed(message: error.localizedDescription))
    }

    // MARK: Links

    /// A new window: links to other sites open in a browser. KAIST's own are how it sends an
    /// attachment, by submitting a form to one, so those are kept, over the page.
    func webView(
      _ webView: WKWebView,
      createWebViewWith configuration: WKWebViewConfiguration,
      for navigationAction: WKNavigationAction,
      windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
      let url = navigationAction.request.url
      if let url, let host = url.host(), host != parent.url.host() {
        if ["http", "https"].contains(url.scheme) {
          parent.onEvent(.link(url))
        } else {
          parent.openURL(url)
        }
        return nil
      }
      popup?.removeFromSuperview()
      // The script is only for the listing.
      configuration.userContentController = WKUserContentController()
      let popup = WKWebView(frame: webView.bounds, configuration: configuration)
      popup.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      popup.navigationDelegate = self
      popup.uiDelegate = self
      // Shown once it has something to show, which an attachment never does.
      popup.isHidden = true
      webView.addSubview(popup)
      self.popup = popup
      return popup
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
      guard webView === popup, webView.url?.scheme?.hasPrefix("http") == true else { return }
      webView.isHidden = false
    }

    func webViewDidClose(_ webView: WKWebView) {
      guard webView === popup else { return }
      closePopup()
    }

    private func closePopup() {
      popup?.removeFromSuperview()
      popup = nil
    }

    // MARK: Attachments

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
      navigationAction.shouldPerformDownload ? .download : .allow
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse) async -> WKNavigationResponsePolicy {
      let disposition = (navigationResponse.response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Disposition")
      let isAttachment = disposition?.lowercased().hasPrefix("attachment") == true
      return isAttachment || !navigationResponse.canShowMIMEType ? .download : .allow
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
      download.delegate = self
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
      download.delegate = self
    }

    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String) async -> URL? {
      // A folder of its own, as a download fails if the file is already there.
      let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
      guard (try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)) != nil else { return nil }
      // KAIST sends Korean names percent-encoded.
      let name = suggestedFilename.removingPercentEncoding ?? suggestedFilename
      let file = folder.appending(path: (name as NSString).lastPathComponent)
      downloads[ObjectIdentifier(download)] = file
      return file
    }

    func download(_ download: WKDownload, didFailWithError error: any Error, resumeData: Data?) {
      downloads[ObjectIdentifier(download)] = nil
      if popup?.isHidden == true { closePopup() }
      parent.onEvent(.downloadFailed(message: error.localizedDescription))
    }

    func downloadDidFinish(_ download: WKDownload) {
      guard let file = downloads.removeValue(forKey: ObjectIdentifier(download)) else { return }
      if popup?.isHidden == true { closePopup() }
      parent.onEvent(.downloaded(file))
    }
  }
}
