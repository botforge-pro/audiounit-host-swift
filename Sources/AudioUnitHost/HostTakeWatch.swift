import AudioUnitHostRender

/// Answers the host's takes from a plugin's window, so that a take keeps the values it started with and
/// lasts as long as it was recorded.
///
/// Before its first automation point a take plays that point's value, and a take without notes ends at the
/// bar of its last event. So on every take the watch presses each of `shown` where it stands, and at each
/// following bar it presses `pressedEachBar`: a parameter the host changes in steps, which the press does
/// not move. While the window is shown it first sends the ``HostTakeMarker``.
///
/// It looks at the take every ``pauseBetweenLooks`` while it lives.
@MainActor
public final class HostTakeWatch<Parameter: Hashable> {
  /// How often the watch looks at the take.
  public nonisolated static var pauseBetweenLooks: Duration { .milliseconds(30) }

  private let automation: HostAutomation<Parameter>
  private let take: () -> (started: UInt64, bars: UInt64)
  private let shown: [Parameter]
  private let pressedEachBar: Parameter
  private let marker: HostTakeMarker?
  private let isWindowShown: () -> Bool
  private let onTake: () -> Void
  private var seen: (started: UInt64, bars: UInt64)
  private var loop: Task<Void, Never>?

  /// - Parameters:
  ///   - automation: the window's automation, which sends the presses.
  ///   - take: the counts of a ``HostTake``, as `HostTakeStarted` and `HostTakeBars` or
  ///     ``HostTakeStorage`` give them.
  ///   - shown: the parameters a take starts with.
  ///   - pressedEachBar: a stepped parameter pressed where it stands at each bar.
  ///   - marker: the note that makes a take with notes start where the take starts.
  ///   - isWindowShown: whether the window is on screen. In GarageBand the window of the selected track is
  ///     shown, and the selected track is the one that records, so the marker is sent only then: the host's
  ///     input feeds the recording track, whichever it is.
  ///   - onTake: what else the plugin does as a take starts, after the marker and before the presses; it
  ///     runs on every take, whether the window is shown or not.
  public init(
    automation: HostAutomation<Parameter>,
    take: @escaping () -> (started: UInt64, bars: UInt64),
    shown: [Parameter],
    pressedEachBar: Parameter,
    marker: HostTakeMarker?,
    isWindowShown: @escaping () -> Bool,
    onTake: @escaping () -> Void = {}
  ) {
    self.automation = automation
    self.take = take
    self.shown = shown
    self.pressedEachBar = pressedEachBar
    self.marker = marker
    self.isWindowShown = isWindowShown
    self.onTake = onTake
    seen = take()
    loop = Task { [weak self] in
      while !Task.isCancelled {
        self?.look()
        do {
          try await Task.sleep(for: Self.pauseBetweenLooks)
        } catch {
          return
        }
      }
    }
  }

  deinit { loop?.cancel() }

  func look() {
    let now = take()
    if now.started != seen.started {
      if isWindowShown() { marker?.mark() }
      onTake()
      automation.show(shown)
    } else if now.bars != seen.bars {
      automation.press([(parameter: pressedEachBar, value: nil)])
    }
    seen = now
  }
}
