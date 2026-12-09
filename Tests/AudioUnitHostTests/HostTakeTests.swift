import AudioUnitHost
import Testing

struct HostTakeTests {
  private static let beatsPerBlock = 0.02

  private var take = HostTake()

  private static func at(_ beat: Double, isMoving: Bool, isRecording: Bool) -> HostSongPosition {
    HostSongPosition(
      isMoving: isMoving, isRecording: isRecording, beat: beat, tempo: 120, beatsPerBar: 4)
  }

  @discardableResult
  private mutating func follow(
    _ beat: Double, isMoving: Bool, isRecording: Bool
  ) -> HostTakeMoment {
    HostTakeFollow(&take, Self.at(beat, isMoving: isMoving, isRecording: isRecording))
  }

  private mutating func stop(at beat: Double) { follow(beat, isMoving: false, isRecording: false) }

  private mutating func play(from start: Double, to end: Double) {
    for beat in stride(from: start, to: end, by: Self.beatsPerBlock) {
      follow(beat, isMoving: true, isRecording: false)
    }
  }

  @discardableResult
  private mutating func record(from start: Double, to end: Double) -> [HostTakeMoment] {
    stride(from: start, to: end, by: Self.beatsPerBlock).map {
      follow($0, isMoving: true, isRecording: true)
    }
    .filter { $0 != .other }
  }

  private var started: UInt64 { withUnsafePointer(to: take) { HostTakeStarted($0) } }
  private var bars: UInt64 { withUnsafePointer(to: take) { HostTakeBars($0) } }

  @Test mutating func aTakeCountsOnceTheHostListens() {
    stop(at: 0)
    record(from: 0, to: 0.9)
    #expect(started == 0)
    record(from: 0.9, to: 1.2)
    #expect(started == 1)
    record(from: 1.2, to: 3.9)
    #expect(started == 1)
  }

  @Test mutating func aCountInIsNotTheTake() {
    stop(at: 0)
    #expect(!record(from: -4, to: -0.1).contains(.endOfCountIn))
    #expect(started == 0)
    #expect(record(from: -0.1, to: 0.9).filter { $0 == .endOfCountIn }.count == 1)
    #expect(started == 0)
    record(from: 0.9, to: 1.2)
    #expect(started == 1)
  }

  @Test(arguments: [234.5, -40.0])
  func aStalePositionInTheFirstBlockIsForgotten(stale: Double) {
    var test = HostTakeTests()
    test.stop(at: 0)
    test.follow(stale, isMoving: true, isRecording: true)
    #expect(test.record(from: -4, to: 1.2).filter { $0 == .endOfCountIn }.count == 1)
    #expect(test.started == 1)
  }

  @Test mutating func aTakeInTheMiddleOfASongCountsInToTheBarOfThePlayhead() {
    stop(at: 17)
    #expect(record(from: 12, to: 17.2).filter { $0 == .endOfCountIn }.count == 1)
    #expect(started == 1)
  }

  @Test mutating func aCountInIsKnownWithoutABlockBeforeTheTake() {
    #expect(record(from: -4, to: 1.2).filter { $0 == .endOfCountIn }.count == 1)
    #expect(started == 1)
  }

  @Test mutating func theHostListensToATakeFromAStopOnce() {
    stop(at: 0)
    #expect(record(from: 0, to: 8).filter { $0 == .hostListensFromStop }.count == 1)
  }

  @Test mutating func aPunchInHasNoCountInAndNoStartFromAStop() {
    stop(at: 0)
    play(from: 0, to: 9)
    #expect(record(from: 9, to: 10.2).isEmpty)
    #expect(started == 1)
  }

  @Test mutating func aPunchInBeforeTheBarOfTheLastStopHasNoCountIn() {
    stop(at: 12)
    play(from: 4, to: 9)
    #expect(record(from: 9, to: 12.5).isEmpty)
    #expect(started == 1)
  }

  @Test mutating func barsAreAsLongAsTheHostSays() {
    stop(at: 0)
    for beat in stride(from: 0, to: 9.1, by: Self.beatsPerBlock) {
      var song = Self.at(beat, isMoving: true, isRecording: true)
      song.beatsPerBar = 3
      HostTakeFollow(&take, song)
    }
    #expect(bars == 3)
  }

  @Test mutating func everyBarOfATakeAfterTheFirstIsCountedAndPlayedBarsAreNot() {
    stop(at: 0)
    record(from: 0, to: 12.1)
    #expect(bars == 3)
    play(from: 12.1, to: 20)
    #expect(bars == 3)
  }

  @Test mutating func aCycleGoesOnCountingBarsOfTheSameTake() {
    stop(at: 0)
    record(from: 0, to: 8)
    record(from: 0, to: 4.1)
    #expect(started == 1)
    #expect(bars == 2)
  }

  @Test func theMarkerIsANoteOnOnChannel16AtVelocity1OfAnyKey() {
    #expect(HostTakeIsMarker(0x9F, 1))
    #expect(!HostTakeIsMarker(0x8F, 1))
    #expect(!HostTakeIsMarker(0x9F, 2))
    #expect(!HostTakeIsMarker(0x90, 1))
    #expect(!HostTakeIsMarker(0xBF, 1))
  }
}
