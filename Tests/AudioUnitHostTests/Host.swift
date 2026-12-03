import AudioToolbox

@MainActor
final class Host {
  var values: [String: Double] = [:]
  var sent: [String] = []

  func receive(_ event: AUParameterAutomationEventType, _ parameter: String, _ value: Double) {
    values[parameter] = value
    let name =
      switch event {
      case .touch: "touch"
      case .release: "release"
      default: "value"
      }
    sent.append("\(name) \(parameter) \(Int(value))")
  }

  func current(_ parameter: String) -> Double { values[parameter] ?? 0 }

  func sent(about parameter: String) -> [String] {
    sent.filter { $0.split(separator: " ")[1] == parameter }
  }

  static func slideBesideItsValue(_ parameter: String, _ value: Double) -> Double? {
    parameter == "slide" ? value + 1 : nil
  }
}
