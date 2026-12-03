import AudioToolbox

/// How long the host needs between the events of one gesture.
public struct HostTiming: Sendable {
  /// Two events closer than this may be merged into one point by the host.
  public var longestStepAHostMerges: Duration
  /// The host may deliver a slide this much later than its events were sent.
  public var longestDelayOfAHost: Duration

  public init(longestStepAHostMerges: Duration, longestDelayOfAHost: Duration) {
    self.longestStepAHostMerges = longestStepAHostMerges
    self.longestDelayOfAHost = longestDelayOfAHost
  }

  /// Measured in GarageBand 2.3.19 on iPad.
  public static let measured = HostTiming(
    longestStepAHostMerges: .milliseconds(60), longestDelayOfAHost: .milliseconds(100))

  /// No waiting: for tests, where no host merges or delays anything.
  public static let immediate = HostTiming(
    longestStepAHostMerges: .zero, longestDelayOfAHost: .zero)
}

/// Tells the host which changes on a plugin's window are gestures, so that a host recording
/// automation records them, and keeps the window showing the value a gesture is heading to.
///
/// One instance serves one plugin instance's window, on the main actor. `Parameter` is whatever
/// the plugin calls its parameters; the instance learns their values, their neighbours and how
/// to reach the host through the closures it is built with.
@MainActor
public final class HostAutomation<Parameter: Hashable> {
  /// The share of a parameter's range a press settles beside its value; GarageBand records values in
  /// about 127 steps, so a smaller step may not reach the recording.
  public nonisolated static var smallestStepAHostRecords: Double { 0.012 }

  private let gestures: HostGestures<Parameter>
  private let timing: HostTiming

  /// - Parameters:
  ///   - timing: the pauses between the events of a gesture.
  ///   - currentValue: the value the plugin plays now, including what automation set.
  ///   - valueBeside: a value one recordable step from the given one, or `nil` for a parameter the host
  ///     changes in steps rather than sliding, such as an indexed or boolean one.
  ///     ``valueBeside(_:in:)`` gives it for a parameter that slides.
  ///   - send: hands the event to the host, usually through
  ///     `AUParameter.setValue(_:originator:atHostTime:eventType:)`.
  public init(
    timing: HostTiming = .measured,
    currentValue: @escaping (Parameter) -> Double,
    valueBeside: @escaping (Parameter, Double) -> Double?,
    send: @escaping (AUParameterAutomationEventType, Parameter, Double) -> Void
  ) {
    self.timing = timing
    gestures = HostGestures(currentValue: currentValue, valueBeside: valueBeside, send: send)
  }

  /// Sends the events to the parameter's node in the plugin's tree.
  ///
  /// - Parameters:
  ///   - timing: the pauses between the events of a gesture.
  ///   - currentValue: the value the plugin plays now, including what automation set.
  ///   - valueBeside: a value one recordable step from the given one, or `nil` for a stepped parameter.
  ///   - node: the parameter's node in the plugin's tree.
  public convenience init(
    timing: HostTiming = .measured,
    currentValue: @escaping (Parameter) -> Double,
    valueBeside: @escaping (Parameter, Double) -> Double?,
    node: @escaping (Parameter) -> AUParameter
  ) {
    self.init(
      timing: timing, currentValue: currentValue, valueBeside: valueBeside,
      send: Self.sending(to: node))
  }

  /// How long a ``press(_:)`` takes from its first event to its last.
  public var lengthOfAPress: Duration {
    timing.longestStepAHostMerges * 2 + timing.longestDelayOfAHost
  }

  /// The value the window shows: where a gesture under way is heading, or else the current value.
  public func value(for parameter: Parameter) -> Double { gestures.value(for: parameter) }

  /// Whether a press has touched the parameter and not yet sent its value.
  public func isWaitingToBeSet(_ parameter: Parameter) -> Bool {
    gestures.isWaitingToBeSet(parameter)
  }

  /// A finger takes the control: the host hears a touch.
  public func grab(_ parameter: Parameter) { gestures.grab(parameter) }

  /// The control the finger holds moves to `value`.
  public func set(_ parameter: Parameter, to value: Double) { gestures.set(parameter, to: value) }

  /// The finger lets the control go: it settles beside its value and back, then the host hears a release.
  @discardableResult
  public func release(_ parameter: Parameter) -> Task<Void, Never> {
    let press = gestures.startRelease(parameter)
    return Task { await settle(press) }
  }

  /// Changes controls in one gesture: a touch, the values, and a release. A `nil` value presses the
  /// control where it stands, which gives the host a point at its current value.
  @discardableResult
  public func press(_ changes: [(parameter: Parameter, value: Double?)]) -> Task<Void, Never> {
    finish(gestures.startPress(changes))
  }

  /// Presses every control where it stands, or where a press under way takes it: done as a recording
  /// starts, so that the recording begins with every value the plugin plays.
  @discardableResult
  public func show(_ parameters: [Parameter]) -> Task<Void, Never> {
    finish(gestures.startShowing(parameters))
  }

  /// One recordable step from `value` inside `range`: above it, or below it at the top of the range.
  public nonisolated static func valueBeside(
    _ value: Double, in range: ClosedRange<Double>
  ) -> Double {
    let step = (range.upperBound - range.lowerBound) * smallestStepAHostRecords
    return value + step <= range.upperBound ? value + step : value - step
  }

  private func finish(_ press: Int) -> Task<Void, Never> {
    Task {
      do {
        try await Task.sleep(for: timing.longestStepAHostMerges)
      } catch {
        return
      }
      gestures.setPressed(press)
      await settle(press)
    }
  }

  private func settle(_ press: Int) async {
    do {
      try await Task.sleep(for: timing.longestDelayOfAHost)
      gestures.settlePressed(press)
      try await Task.sleep(for: timing.longestStepAHostMerges)
    } catch {
      return
    }
    gestures.finishPress(press)
  }

  private static func sending(
    to node: @escaping (Parameter) -> AUParameter
  ) -> (AUParameterAutomationEventType, Parameter, Double) -> Void {
    { event, parameter, value in
      let time = mach_absolute_time()
      node(parameter).setValue(AUValue(value), originator: nil, atHostTime: time, eventType: event)
    }
  }
}
