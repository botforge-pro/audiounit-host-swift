import AudioToolbox
import CoreMIDI
import Testing

@testable import AudioUnitHost

@MainActor
struct HostTakeWatchTests {
  private final class Take {
    var started: UInt64 = 0
    var bars: UInt64 = 0
  }

  private let host = Host()
  private let take = Take()
  private let automation: HostAutomation<String>

  init() {
    let host = host
    automation = HostAutomation(
      timing: .immediate, currentValue: host.current, valueBeside: Host.slideBesideItsValue,
      send: host.receive)
  }

  @MainActor
  private final class Notes {
    var sent: [UInt32] = []
    var onSend: () -> Void = {}

    func marker(input: MIDIEndpointRef? = 1, status: OSStatus = noErr) -> HostTakeMarker {
      HostTakeMarker(
        port: MIDIPortRef(), onFailure: { _ in }, hostInput: { input },
        send: { word, _ in
          self.onSend()
          self.sent.append(word)
          return status
        })
    }
  }

  private func watch(
    marker: HostTakeMarker? = nil, isWindowShown: Bool = true, onTake: @escaping () -> Void = {}
  ) -> HostTakeWatch<String> {
    let take = take
    return HostTakeWatch(
      automation: automation, take: { (take.started, take.bars) }, shown: ["a", "b"],
      pressedEachBar: "step", marker: marker, isWindowShown: { isWindowShown }, onTake: onTake)
  }

  @Test func aWindowOpenedDuringATakeDoesNotShowItAgain() {
    take.started = 3
    take.bars = 7
    watch().look()
    #expect(host.sent.isEmpty)
  }

  @Test func aTakeTouchesEveryShownParameterWhereItStands() {
    host.values = ["a": 1, "b": 5]
    let watch = watch()
    take.started = 1
    watch.look()
    #expect(host.sent == ["touch a 1", "touch b 5"])
  }

  @Test func eachBarOfTheSameTakePressesTheSteppedParameter() {
    let watch = watch()
    take.started = 1
    watch.look()
    take.bars = 1
    watch.look()
    #expect(host.sent(about: "step") == ["touch step 0"])
  }

  @Test func theFirstBarOfANewTakeIsTheTakesOwn() {
    let watch = watch()
    take.started = 1
    take.bars = 1
    watch.look()
    #expect(host.sent(about: "step").isEmpty)
  }

  @Test func thePluginActsOnATakeBeforeItIsPressed() {
    var sentBefore: [String] = []
    let host = host
    let watch = watch(onTake: { sentBefore = host.sent })
    take.started = 1
    watch.look()
    #expect(sentBefore.isEmpty)
    #expect(!host.sent.isEmpty)
  }

  @Test(arguments: [true, false])
  func theMarkerIsSentOnlyWhileTheWindowIsShown(isWindowShown: Bool) {
    let notes = Notes()
    let watch = watch(marker: notes.marker(), isWindowShown: isWindowShown)
    take.started = 1
    watch.look()
    #expect(notes.sent == (isWindowShown ? [HostTakeMarker.word(0x90)] : []))
  }

  @Test func theMarkerGoesBeforeThePresses() {
    let notes = Notes()
    let host = host
    var sentBeforeTheMarker: [String]?
    notes.onSend = { sentBeforeTheMarker = host.sent }
    let watch = watch(marker: notes.marker())
    take.started = 1
    watch.look()
    #expect(sentBeforeTheMarker == [])
    #expect(!host.sent.isEmpty)
  }
}

@MainActor
struct HostTakeMarkerTests {
  @Test func theMarkerIsANoteOfKey0AtVelocity1OnChannel16WhoseNoteOnItsRendererSkips() {
    let noteOn = HostTakeMarker.word(0x90)
    let noteOff = HostTakeMarker.word(0x80)
    #expect(noteOn == 0x209F_0001)
    #expect(noteOff == 0x208F_0001)
    #expect(HostTakeIsMarker(UInt8(noteOn >> 16 & 0xFF), UInt8(noteOn & 0xFF)))
    #expect(!HostTakeIsMarker(UInt8(noteOff >> 16 & 0xFF), UInt8(noteOff & 0xFF)))
  }

  @Test func theNoteOffFollowsToTheSameInputAndAFailureOfEitherIsReported() async throws {
    var sent: [(word: UInt32, input: MIDIEndpointRef)] = []
    var failures: [HostTakeMarker.Failure] = []
    var input: MIDIEndpointRef? = 7
    let marker = HostTakeMarker(
      port: MIDIPortRef(), onFailure: { failures.append($0) }, hostInput: { input },
      send: { word, input in
        sent.append((word, input))
        return -1
      })
    marker.mark()
    input = 8
    try await Task.sleep(for: HostTakeMarker.lengthOfTheNote * 2)
    #expect(sent.map(\.word) == [HostTakeMarker.word(0x90), HostTakeMarker.word(0x80)])
    #expect(sent.map(\.input) == [7, 7])
    #expect(failures.map(\.step) == [.noteOn, .noteOff])
  }

  @Test func withoutTheHostsInputNothingIsSent() async throws {
    var sent: [UInt32] = []
    let marker = HostTakeMarker(
      port: MIDIPortRef(), onFailure: { _ in }, hostInput: { nil },
      send: { word, _ in
        sent.append(word)
        return noErr
      })
    marker.mark()
    try await Task.sleep(for: HostTakeMarker.lengthOfTheNote * 2)
    #expect(sent.isEmpty)
  }
}
