//
//  PushOverTabBar.swift
//  BuddyFeature
//

import SwiftUI

public extension View {
  /// Pushes a screen over the tab bar, which stays where it is, behind it.
  ///
  /// A screen pushed on a tab's own stack has to hide the tab bar instead, and the bar can stay
  /// hidden after going back. This one is pushed on a stack of its own, in a clear cover over the
  /// tabs, so it slides in and swipes back like any other.
  ///
  /// An item with the same id as the open one takes its place at once; one with another id slides in
  /// after the open one has slid out.
  ///
  /// - Parameter cover: The screen in a ``PushOverTabBarStack``, and anything to go over that stack.
  func pushOverTabBar<Item: Identifiable, Cover: View>(
    item: Binding<Item?>,
    onDismiss: @escaping () -> Void = { },
    @ViewBuilder cover: @escaping (Item) -> Cover
  ) -> some View {
    modifier(PushOverTabBar(item: item, onDismiss: onDismiss, cover: cover))
  }

  /// On a screen of a ``PushOverTabBarStack``, tells when it starts to slide out to the tabs behind,
  /// and when it is back in place because the swipe was let go.
  func onLeavingForTabs(perform action: @escaping (_ isLeaving: Bool) -> Void) -> some View {
    background {
      AppearanceReader(didAppear: { action(false) }, willLeaveForRoot: { action(true) })
        .accessibilityHidden(true)
    }
  }
}

private struct PushOverTabBar<Item: Identifiable, Cover: View>: ViewModifier {
  @Binding var item: Item?
  let onDismiss: () -> Void
  @ViewBuilder let cover: (Item) -> Cover
  /// The item whose cover is up, from before its screen slides in until after it has slid out.
  @State private var covering: Item?
  /// Set while the screen slides out because the item went, rather than by swiping back.
  @State private var isClosing = false

  func body(content: Content) -> some View {
    content
      .fullScreenCover(item: $covering) {
        isClosing = false
        onDismiss()
        // Another may have been opened while this one slid out.
        show(item)
      } content: { covering in
        cover(covering)
          .environment(\.isPushedOverTabBar, !isClosing)
          .environment(\.coverDidEmpty, CoverDidEmpty {
            if !isClosing { item = nil }
            show(nil)
          })
          .presentationBackground(.clear)
      }
      .onChange(of: item?.id, initial: true) {
        if let covering {
          if item?.id != covering.id { isClosing = true }
        } else {
          show(item)
        }
      }
  }

  /// At once, as only the screen in the cover is to be seen moving.
  private func show(_ item: Item?) {
    var transaction = Transaction()
    transaction.disablesAnimations = true
    withTransaction(transaction) { covering = item }
  }
}

/// The navigation stack of a screen pushed with `pushOverTabBar`. The screen is the first thing on
/// its path, over a clear root that shows the tabs behind.
public struct PushOverTabBarStack<Screen: View>: View {
  @Binding private var path: NavigationPath
  private let backTitle: Text
  private let screen: Screen
  @State private var hasPushed = false
  @Environment(\.isPushedOverTabBar) private var isPushed
  @Environment(\.coverDidEmpty) private var didEmpty

  /// - Parameter backTitle: The name of the screen it was opened from, for the back button.
  public init(path: Binding<NavigationPath>, backTitle: Text, @ViewBuilder screen: () -> Screen) {
    _path = path
    self.backTitle = backTitle
    self.screen = screen()
  }

  public var body: some View {
    NavigationStack(path: $path) {
      AppearanceReader(isClear: true, didAppear: {
        if hasPushed {
          didEmpty.action()
        } else {
          hasPushed = true
          path.append(PushedScreen())
        }
      })
      .ignoresSafeArea()
      .navigationTitle(backTitle)
      .navigationBarTitleDisplayMode(.inline)
      // An empty bar rather than a hidden one: that slides away apart from the screen, whose back
      // button and title would jump on a quick swipe.
      .toolbar(removing: .title)
      .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
      .containerBackground(.clear, for: .navigation)
      .navigationDestination(for: PushedScreen.self) { _ in screen }
    }
    .onChange(of: isPushed) {
      if !isPushed { path = NavigationPath() }
    }
  }
}

private struct PushedScreen: Hashable { }

private struct CoverDidEmpty {
  var action: @MainActor () -> Void = { }
}

private extension EnvironmentValues {
  @Entry var isPushedOverTabBar = true
  @Entry var coverDidEmpty = CoverDidEmpty()
}

/// Reports each time it is fully on screen, and when it starts to go for the stack's root. SwiftUI's
/// `onAppear` comes as a swipe back starts, even one that is then let go.
private struct AppearanceReader: UIViewControllerRepresentable {
  /// Whether its screen shows what is behind the stack.
  var isClear = false
  let didAppear: () -> Void
  var willLeaveForRoot: () -> Void = { }

  func makeUIViewController(context: Context) -> Controller { Controller() }

  func updateUIViewController(_ controller: Controller, context: Context) {
    controller.isClear = isClear
    controller.didAppear = didAppear
    controller.willLeaveForRoot = willLeaveForRoot
  }

  final class Controller: UIViewController {
    var isClear = false
    var didAppear: () -> Void = { }
    var willLeaveForRoot: () -> Void = { }
    private var displayLink: CADisplayLink?

    override func viewWillAppear(_ animated: Bool) {
      super.viewWillAppear(animated)
      hideShadowDuringTransition()
    }

    override func viewDidAppear(_ animated: Bool) {
      super.viewDidAppear(animated)
      endTransition()
      didAppear()
    }

    override func viewWillDisappear(_ animated: Bool) {
      super.viewWillDisappear(animated)
      hideShadowDuringTransition()
      if let next = transitionCoordinator?.viewController(forKey: .to),
         next.navigationController?.viewControllers.first === next {
        willLeaveForRoot()
      }
    }

    override func viewDidDisappear(_ animated: Bool) {
      super.viewDidDisappear(animated)
      endTransition()
    }

    /// Screens sliding in and out cast a faint shadow, and so does the one they slide over. That one
    /// is clear here, so its shadow would show through it, as a tint over the tabs.
    private func hideShadowDuringTransition() {
      guard isClear, displayLink == nil else { return }
      let displayLink = CADisplayLink(target: self, selector: #selector(hideShadow))
      displayLink.add(to: .main, forMode: .common)
      self.displayLink = displayLink
    }

    @objc private func hideShadow() {
      // Gone without having finished its transition.
      guard view.window != nil else { return endTransition() }
      for view in sequence(first: view!, next: \.superview) where view.layer.shadowOpacity != 0 {
        view.layer.removeAnimation(forKey: "shadowOpacity")
        view.layer.shadowOpacity = 0
      }
    }

    private func endTransition() {
      displayLink?.invalidate()
      displayLink = nil
    }
  }
}
