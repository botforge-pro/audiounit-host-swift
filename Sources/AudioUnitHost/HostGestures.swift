import AudioToolbox

@MainActor
final class HostGestures<Parameter: Hashable> {
  private struct Waiting {
    let press: Int
    let value: Double?
    var shown: Double?
    var sent: Double?
    var isSet: Bool { shown != nil }
  }

  private let currentValue: (Parameter) -> Double
  private let valueBeside: (Parameter, Double) -> Double?
  private let send: (AUParameterAutomationEventType, Parameter, Double) -> Void
  private var dragged: Set<Parameter> = []
  private var waiting: [Parameter: Waiting] = [:]
  private var presses = 0

  init(
    currentValue: @escaping (Parameter) -> Double,
    valueBeside: @escaping (Parameter, Double) -> Double?,
    send: @escaping (AUParameterAutomationEventType, Parameter, Double) -> Void
  ) {
    self.currentValue = currentValue
    self.valueBeside = valueBeside
    self.send = send
  }

  func value(for parameter: Parameter) -> Double {
    guard let held = waiting[parameter] else { return currentValue(parameter) }
    return held.shown ?? held.value ?? currentValue(parameter)
  }

  func isWaitingToBeSet(_ parameter: Parameter) -> Bool {
    waiting[parameter].map { !$0.isSet } ?? false
  }

  func set(_ parameter: Parameter, to value: Double) { send(.value, parameter, value) }

  func grab(_ parameter: Parameter) {
    dragged.insert(parameter)
    guard let held = waiting.removeValue(forKey: parameter) else { return touch(parameter) }
    if let shown = held.shown, shown != held.sent, isHeld(parameter, at: held.sent) {
      set(parameter, to: shown)
    }
  }

  func startRelease(_ parameter: Parameter) -> Int {
    dragged.remove(parameter)
    presses += 1
    let value = currentValue(parameter)
    waiting[parameter] = Waiting(press: presses, value: value, shown: value, sent: value)
    return presses
  }

  func startPress(_ changes: [(parameter: Parameter, value: Double?)]) -> Int {
    presses += 1
    for (parameter, value) in changes {
      if dragged.contains(parameter) {
        if let value { set(parameter, to: value) }
      } else if let held = waiting[parameter] {
        guard let value else { continue }
        if held.isSet { set(parameter, to: currentValue(parameter)) }
        waiting[parameter] = Waiting(press: held.isSet ? presses : held.press, value: value)
      } else {
        waiting[parameter] = Waiting(press: presses, value: value)
        touch(parameter)
      }
    }
    return presses
  }

  func startShowing(_ parameters: [Parameter]) -> Int {
    let press = startPress(parameters.filter { waiting[$0] == nil }.map { ($0, nil) })
    for parameter in parameters {
      guard let held = waiting[parameter], held.press != press else { continue }
      let value = held.isSet ? (isHeld(parameter, at: held.sent) ? held.shown : nil) : held.value
      waiting[parameter] = Waiting(press: press, value: value)
      touch(parameter)
    }
    return press
  }

  func setPressed(_ press: Int) {
    for (parameter, held) in waiting where held.press == press {
      let value = held.value ?? currentValue(parameter)
      waiting[parameter]?.shown = value
      hold(parameter, at: value)
    }
  }

  func settlePressed(_ press: Int) {
    for (parameter, held) in waiting where held.press == press {
      guard let shown = held.shown, isHeld(parameter, at: held.sent),
        let beside = valueBeside(parameter, shown)
      else { continue }
      hold(parameter, at: beside)
    }
  }

  func finishPress(_ press: Int) {
    for (parameter, held) in waiting where held.press == press {
      waiting[parameter] = nil
      if let shown = held.shown, shown != held.sent, isHeld(parameter, at: held.sent) {
        set(parameter, to: shown)
      }
      send(.release, parameter, currentValue(parameter))
    }
  }

  private func hold(_ parameter: Parameter, at value: Double) {
    waiting[parameter]?.sent = value
    set(parameter, to: value)
  }

  private func isHeld(_ parameter: Parameter, at sent: Double?) -> Bool {
    sent.map { AUValue($0) == AUValue(currentValue(parameter)) } ?? false
  }

  private func touch(_ parameter: Parameter) { send(.touch, parameter, currentValue(parameter)) }
}
