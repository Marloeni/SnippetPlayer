import SwiftUI

// MARK: - HoldMenu

/// Opens a menu while a finger rests on the view, and closes it as soon as the finger moves, so the
/// system's reordering can take over in any direction.
///
/// `contextMenu` can't do that: it takes the finger over when it opens. Moving towards the menu then
/// picks an item, even Delete, or pulls the preview down instead of starting the drag.
struct HoldMenu: UIGestureRecognizerRepresentable {
  let actions: () -> [UIAction]

  func makeUIGestureRecognizer(context _: Context) -> HoldMenuRecognizer {
    HoldMenuRecognizer(actions: actions)
  }

  func updateUIGestureRecognizer(_ recognizer: HoldMenuRecognizer, context _: Context) {
    recognizer.actions = actions
  }
}

// MARK: - HoldMenuRecognizer

/// Only watches the finger and neither blocks nor waits for other gestures. A long press recognizer
/// would have to wait for the drag, which starts from the same press.
final class HoldMenuRecognizer: UIGestureRecognizer {

  // MARK: Lifecycle

  init(actions: @escaping () -> [UIAction]) {
    self.actions = actions
    super.init(target: nil, action: nil)
  }

  // MARK: Internal

  /// Whether the latest touch only closed an open menu. The system also passes it on as a tap.
  private(set) static var isTouchClosingMenu = false

  var actions: () -> [UIAction]

  override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
    Self.isTouchClosingMenu = Self.openMenu != nil

    guard opening == nil, event.allTouches?.count == 1, let touch = touches.first else {
      stop()
      return
    }

    start = touch.location(in: view)

    opening = Task { [weak self] in
      try? await Task.sleep(for: Self.holdDuration)
      guard !Task.isCancelled else { return }
      self?.open()
    }
  }

  override func touchesMoved(_ touches: Set<UITouch>, with _: UIEvent) {
    guard let point = touches.first?.location(in: view) else { return }

    if hypot(point.x - start.x, point.y - start.y) > Self.allowedMovement {
      stop()
    }
  }

  override func touchesEnded(_: Set<UITouch>, with _: UIEvent) {
    // The menu stays open, and its items can be tapped.
    state = .failed
  }

  override func touchesCancelled(_: Set<UITouch>, with _: UIEvent) {
    stop()
  }

  override func reset() {
    super.reset()
    opening?.cancel()
    opening = nil
  }

  override func canPrevent(_: UIGestureRecognizer) -> Bool {
    false
  }

  override func canBePrevented(by _: UIGestureRecognizer) -> Bool {
    false
  }

  // MARK: Fileprivate

  /// Only one can be open. It is set until the closing animation ends.
  fileprivate static weak var openMenu: UIEditMenuInteraction?

  // MARK: Private

  /// As long as the system takes to lift the view for dragging.
  private static let holdDuration = Duration.milliseconds(500)

  /// Less than the system needs to start the drag, but more than a resting finger trembles.
  private static let allowedMovement = 5.0

  private var start = CGPoint.zero
  private var opening: Task<Void, Never>?
  private weak var menu: UIEditMenuInteraction?

  private func open() {
    let menu = UIEditMenuInteraction(delegate: self)
    self.menu = menu
    Self.openMenu = menu
    view?.addInteraction(menu)
    menu.presentEditMenu(with: UIEditMenuConfiguration(identifier: nil, sourcePoint: start))
  }

  private func stop() {
    opening?.cancel()
    menu?.dismissMenu()
    state = .failed
  }

}

// MARK: UIEditMenuInteractionDelegate

extension HoldMenuRecognizer: UIEditMenuInteractionDelegate {
  func editMenuInteraction(
    _: UIEditMenuInteraction,
    menuFor _: UIEditMenuConfiguration,
    suggestedActions _: [UIMenuElement],
  ) -> UIMenu? {
    UIMenu(children: actions())
  }

  func editMenuInteraction(
    _ interaction: UIEditMenuInteraction,
    willDismissMenuFor _: UIEditMenuConfiguration,
    animator: any UIEditMenuInteractionAnimating,
  ) {
    animator.addCompletion {
      if Self.openMenu === interaction {
        Self.openMenu = nil
      }

      // All tiles share the view, so nothing may stay behind on it.
      interaction.view?.removeInteraction(interaction)
    }
  }
}
