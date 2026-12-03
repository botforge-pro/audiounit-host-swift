import AudioToolbox
import AudioUnitHost
import Testing

@MainActor
struct HostAutomationTests {
  private let host = Host()
  private let automation: HostAutomation<String>

  init() {
    let host = host
    automation = HostAutomation(
      timing: .immediate, currentValue: host.current, valueBeside: Host.slideBesideItsValue,
      send: host.receive)
  }

  @Test func aPressSendsATouchAtOnceAndTheRestAfterTheHostCanTellThemApart() async {
    let press = automation.press([("a", 2)])
    #expect(host.sent == ["touch a 0"])
    await press.value
    #expect(host.sent == ["touch a 0", "value a 2", "release a 2"])
  }

  @Test func aDragTouchesMovesAndSettlesBeforeItIsLetGo() async {
    automation.grab("slide")
    automation.set("slide", to: 3)
    await automation.release("slide").value
    #expect(
      host.sent == [
        "touch slide 0", "value slide 3", "value slide 4", "value slide 3", "release slide 3",
      ])
  }

  @Test func aShowGivesEveryControlAPointWhereItStands() async {
    host.values = ["a": 1, "b": 5]
    await automation.show(["a", "b"]).value
    #expect(host.sent(about: "a") == ["touch a 1", "value a 1", "release a 1"])
    #expect(host.sent(about: "b") == ["touch b 5", "value b 5", "release b 5"])
  }

  @Test func aPressTakesTwoMergesAndOneDelay() {
    let timing = HostTiming(
      longestStepAHostMerges: .milliseconds(60), longestDelayOfAHost: .milliseconds(100))
    let ignore: (AUParameterAutomationEventType, String, Double) -> Void = { _, _, _ in }
    let measured = HostAutomation<String>(
      timing: timing, currentValue: { _ in 0 }, valueBeside: { _, _ in nil }, send: ignore)
    #expect(measured.lengthOfAPress == .milliseconds(220))
  }

  @Test func theValueBesideStaysInsideTheRange() {
    #expect(HostAutomation<String>.valueBeside(0.5, in: 0...1) == 0.512)
    #expect(HostAutomation<String>.valueBeside(1, in: 0...1) == 0.988)
    #expect(HostAutomation<String>.valueBeside(0, in: -1...1) == 0.024)
  }

  @Test(.timeLimit(.minutes(1)))
  func theNodeInitialiserSendsEachEventToTheParametersNode() async {
    let node = AUParameterTree.createParameter(
      withIdentifier: "gain", name: "Gain", address: 0, min: 0, max: 1, unit: .generic,
      unitName: nil,
      flags: [.flag_IsReadable, .flag_IsWritable], valueStrings: nil, dependentParameters: nil)
    let tree = AUParameterTree.createTree(withChildren: [node])
    let (events, token) = Self.observeAutomation(of: tree)
    let automation = HostAutomation<String>(
      timing: .immediate, currentValue: { _ in Double(node.value) }, valueBeside: { _, _ in nil },
      node: { _ in node })
    await automation.press([("gain", 0.25)]).value
    var received: [String] = []
    for await event in events {
      received.append(event)
      if received.count == 3 { break }
    }
    tree.removeParameterObserver(token)
    #expect(received == ["touch 0.0", "value 0.25", "release 0.25"])
  }

  private nonisolated static func observeAutomation(
    of tree: AUParameterTree
  ) -> (AsyncStream<String>, AUParameterObserverToken) {
    let (events, arrived) = AsyncStream.makeStream(of: String.self)
    let token = tree.token(byAddingParameterAutomationObserver: { count, list in
      for event in UnsafeBufferPointer(start: list, count: count) {
        arrived.yield("\(name(of: event.eventType)) \(event.value)")
      }
    })
    return (events, token)
  }

  private nonisolated static func name(of type: AUParameterAutomationEventType) -> String {
    switch type {
    case .touch: "touch"
    case .release: "release"
    default: "value"
    }
  }
}
