import Testing

@testable import AudioUnitHost

@MainActor
struct HostGesturesTests {
  private let host = Host()
  private let gestures: HostGestures<String>

  init() {
    let host = host
    gestures = HostGestures(
      currentValue: host.current, valueBeside: Host.slideBesideItsValue, send: host.receive)
  }

  private func complete(_ press: Int) {
    gestures.setPressed(press)
    gestures.finishPress(press)
  }

  @Test func aPressTouchesSetsAndLetsGo() {
    let press = gestures.startPress([("a", 2)])
    #expect(host.sent == ["touch a 0"])
    complete(press)
    #expect(host.sent == ["touch a 0", "value a 2", "release a 2"])
  }

  @Test func aPressWhereItStandsKeepsAWaitingPress() {
    let station = gestures.startPress([("a", 2)])
    let bar = gestures.startPress([("a", nil)])
    complete(station)
    complete(bar)
    #expect(host.sent == ["touch a 0", "value a 2", "release a 2"])
  }

  @Test func theLastOfTwoPressesWins() {
    let first = gestures.startPress([("a", 1)])
    let second = gestures.startPress([("a", 2)])
    complete(first)
    complete(second)
    #expect(host.sent == ["touch a 0", "value a 2", "release a 2"])
  }

  @Test func aDragThatStartsWhileAPressWaitsTakesItsTouch() {
    let press = gestures.startPress([("a", 1)])
    gestures.grab("a")
    gestures.set("a", to: 5)
    complete(press)
    gestures.finishPress(gestures.startRelease("a"))
    #expect(host.sent == ["touch a 0", "value a 5", "release a 5"])
  }

  @Test func aPressDuringADragLeavesTheTouch() {
    gestures.grab("a")
    complete(gestures.startPress([("a", nil)]))
    complete(gestures.startPress([("a", 3)]))
    gestures.finishPress(gestures.startRelease("a"))
    #expect(host.sent == ["touch a 0", "value a 3", "release a 3"])
  }

  @Test func aPressWaitsItsOwnTime() {
    let first = gestures.startPress([("a", 1)])
    gestures.grab("a")
    gestures.finishPress(gestures.startRelease("a"))
    let second = gestures.startPress([("a", 2)])
    complete(first)
    #expect(host.sent == ["touch a 0", "release a 0", "touch a 0"])
    complete(second)
  }

  @Test func aShowTakesOverAWaitingPress() {
    let press = gestures.startPress([("a", 2)])
    let show = gestures.startShowing(["a", "b"])
    complete(press)
    #expect(host.sent == ["touch a 0", "touch b 0", "touch a 0"])
    complete(show)
    #expect(host.values == ["a": 2, "b": 0])
    #expect(host.sent.filter { $0.hasPrefix("release") }.count == 2)
  }

  @Test func theSecondPressStartsFromTheValueOfTheFirst() {
    let first = gestures.startPress([("a", 2)])
    gestures.setPressed(first)
    let second = gestures.startPress([("a", 3)])
    gestures.finishPress(first)
    #expect(host.sent == ["touch a 0", "value a 2", "value a 2"])
    complete(second)
    #expect(host.sent == ["touch a 0", "value a 2", "value a 2", "value a 3", "release a 3"])
  }

  @Test func aSlidingControlSettlesBesideItsValueAndASteppedOneDoesNot() {
    let press = gestures.startPress([("slide", 4), ("a", 2)])
    gestures.setPressed(press)
    gestures.settlePressed(press)
    #expect(gestures.value(for: "slide") == 4)
    gestures.finishPress(press)
    #expect(
      host.sent(about: "slide") == [
        "touch slide 0", "value slide 4", "value slide 5", "value slide 4", "release slide 4",
      ])
    #expect(host.sent(about: "a") == ["touch a 0", "value a 2", "release a 2"])
  }

  @Test func aGrabWhileADragSettlesBesideItsValueTakesItBackToTheValue() {
    gestures.grab("slide")
    gestures.set("slide", to: 5)
    let release = gestures.startRelease("slide")
    gestures.settlePressed(release)
    gestures.grab("slide")
    gestures.finishPress(release)
    #expect(host.values == ["slide": 5])
    #expect(host.sent == ["touch slide 0", "value slide 5", "value slide 6", "value slide 5"])
  }

  @Test func aPressLeavesWhatAutomationSetAfterIt() {
    let press = gestures.startPress([("slide", nil), ("a", 2)])
    gestures.setPressed(press)
    host.values = ["slide": 7, "a": 5]
    gestures.settlePressed(press)
    gestures.finishPress(press)
    #expect(host.values == ["slide": 7, "a": 5])
  }

  @Test func aShowDoesNotRepeatASetPress() {
    let press = gestures.startPress([("a", 2)])
    #expect(gestures.isWaitingToBeSet("a"))
    gestures.setPressed(press)
    #expect(!gestures.isWaitingToBeSet("a"))
    gestures.set("a", to: 1)
    complete(gestures.startShowing(["a"]))
    #expect(host.values == ["a": 1])
  }

  @Test func theWindowShowsWhereAPressIsHeading() {
    let press = gestures.startPress([("a", 4), ("b", nil)])
    #expect(gestures.value(for: "a") == 4)
    #expect(gestures.value(for: "b") == 0)
    complete(press)
    #expect(gestures.value(for: "a") == 4)
  }
}
