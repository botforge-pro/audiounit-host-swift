import AudioToolbox
import AudioUnitHost
import Testing

struct HostTakeStorageTests {
  private final class Song {
    var beat = 0.0
    var tempo = 120.0
    var numerator = 4.0
    var denominator = 4
    var flags: AUHostTransportStateFlags = []
    var isKnown = true

    var transport: AUHostTransportStateBlock {
      { [unowned self] flags, _, _, _ in
        flags?.pointee = self.flags
        return isKnown
      }
    }

    var context: AUHostMusicalContextBlock {
      { [unowned self] tempo, numerator, denominator, beat, _, _ in
        tempo?.pointee = self.tempo
        numerator?.pointee = self.numerator
        denominator?.pointee = self.denominator
        beat?.pointee = self.beat
        return isKnown
      }
    }

    func record(_ take: HostTakeStorage, from start: Double, to end: Double) {
      flags = [.moving, .recording]
      for beat in stride(from: start, to: end, by: 0.02) {
        self.beat = beat
        take.followTheHost()
      }
    }
  }

  private let song = Song()
  private let take = HostTakeStorage()

  @Test func aTakeIsReadFromTheHostsBlocks() {
    take.connect(transport: song.transport, context: song.context)
    take.followTheHost()
    song.record(take, from: 0, to: 4.1)
    #expect(take.started == 1)
    #expect(take.bars == 1)
  }

  @Test func withoutBlocksNothingIsFollowed() {
    song.record(take, from: 0, to: 4.1)
    take.connect(transport: song.transport, context: nil)
    song.record(take, from: 4.1, to: 8.1)
    #expect(take.started == 0)
  }

  @Test func aDisconnectedTakeKeepsItsCounts() {
    take.connect(transport: song.transport, context: song.context)
    song.record(take, from: 0, to: 4.1)
    take.connect(transport: nil, context: nil)
    song.flags = []
    take.followTheHost()
    song.record(take, from: 0, to: 4.1)
    #expect(take.started == 1)
  }

  @Test func anUnknownPositionEndsTheTake() {
    take.connect(transport: song.transport, context: song.context)
    song.record(take, from: 0, to: 2)
    song.isKnown = false
    take.followTheHost()
    song.isKnown = true
    song.record(take, from: 2, to: 4)
    #expect(take.started == 2)
  }

  @Test func aBeatThatIsNotFiniteEndsTheTake() {
    take.connect(transport: song.transport, context: song.context)
    song.record(take, from: 0, to: 2)
    song.beat = .nan
    take.followTheHost()
    song.record(take, from: 2, to: 4)
    #expect(take.started == 2)
  }

  @Test func theTimeSignatureSetsTheLengthOfABar() {
    take.connect(transport: song.transport, context: song.context)
    song.numerator = 6
    song.denominator = 8
    song.record(take, from: 0, to: 9.1)
    #expect(take.bars == 3)
  }
}
