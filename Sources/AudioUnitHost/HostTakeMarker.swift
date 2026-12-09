import AudioUnitHostRender
import CoreMIDI

/// Sends the host a quiet note as a take starts, so that a take with notes starts where the take starts.
///
/// GarageBand starts a take that has notes at the bar of its first note and keeps no automation before it;
/// a note at the start of the take moves that bar there. The note goes to the MIDI destination named
/// "GarageBand Virtual In", as a note-on and its note-off ``lengthOfTheNote`` later, both on channel 16
/// at velocity 1 and key 0. The plugin's renderer skips the note-on with `HostTakeIsMarker`.
///
/// The note stays in the person's region, and another instrument moved onto that track plays it. A real
/// note-on at velocity 1 on channel 16, such as one of an MPE zone, is skipped like the marker.
@MainActor
public final class HostTakeMarker {
  /// A step of sending the marker that CoreMIDI refused, with its status.
  public struct Failure: Error, Sendable, Equatable {
    public let step: Step
    public let status: OSStatus
  }

  /// What the marker was doing when CoreMIDI refused.
  public enum Step: Sendable, Equatable {
    case client, port, noteOn, noteOff
  }

  /// How long the note sounds.
  public nonisolated static var lengthOfTheNote: Duration { .milliseconds(150) }

  private static let hostInput = "GarageBand Virtual In"
  private static let midi1ChannelVoiceMessage: UInt32 = 0x2000_0000
  private static let noteOn: UInt32 = 0x90
  private static let noteOff: UInt32 = 0x80
  private static var client: MIDIClientRef?

  private let port: MIDIPortRef
  private let hostInput: () -> MIDIEndpointRef?
  private let send: (UInt32, MIDIEndpointRef) -> OSStatus
  private let onFailure: (Failure) -> Void

  /// - Parameters:
  ///   - name: the plugin's name, which names its MIDI output port.
  ///   - onFailure: a note CoreMIDI refused to send; the note-off is sent after ``mark()`` returns.
  public convenience init(
    name: String, onFailure: @escaping (Failure) -> Void
  ) throws(Failure) {
    var port = MIDIPortRef()
    let status = MIDIOutputPortCreate(
      try Self.connectedClient(), "\(name) recording marker" as CFString, &port)
    guard status == noErr else { throw Failure(step: .port, status: status) }
    self.init(
      port: port, onFailure: onFailure, hostInput: Self.hostInputEndpoint,
      send: { [port] word, input in Self.send(word, from: port, to: input) })
  }

  init(
    port: MIDIPortRef, onFailure: @escaping (Failure) -> Void,
    hostInput: @escaping () -> MIDIEndpointRef?,
    send: @escaping (UInt32, MIDIEndpointRef) -> OSStatus
  ) {
    self.port = port
    self.onFailure = onFailure
    self.hostInput = hostInput
    self.send = send
  }

  deinit {
    guard port != MIDIPortRef() else { return }
    MIDIPortDispose(port)
  }

  /// Sends the note-on now and the note-off ``lengthOfTheNote`` later. Without the host's input it sends
  /// nothing.
  public func mark() {
    guard let input = hostInput() else { return }
    deliver(Self.noteOn, to: input, .noteOn)
    Task {
      do {
        try await Task.sleep(for: Self.lengthOfTheNote)
      } catch {
        return
      }
      deliver(Self.noteOff, to: input, .noteOff)
    }
  }

  private func deliver(_ command: UInt32, to input: MIDIEndpointRef, _ step: Step) {
    let status = send(Self.word(command), input)
    guard status != noErr else { return }
    onFailure(Failure(step: step, status: status))
  }

  static func word(_ command: UInt32) -> UInt32 {
    midi1ChannelVoiceMessage | (command | UInt32(HostTakeMarkerChannel)) << 16
      | UInt32(HostTakeMarkerKey) << 8 | UInt32(HostTakeMarkerVelocity)
  }

  private static func connectedClient() throws(Failure) -> MIDIClientRef {
    if let client { return client }
    var made = MIDIClientRef()
    let status = MIDIClientCreateWithBlock("AudioUnitHost" as CFString, &made, nil)
    guard status == noErr else { throw Failure(step: .client, status: status) }
    client = made
    return made
  }

  private static func send(
    _ word: UInt32, from port: MIDIPortRef, to input: MIDIEndpointRef
  ) -> OSStatus {
    var word = word
    var list = MIDIEventList()
    return withUnsafeMutablePointer(to: &list) { list in
      let packet = MIDIEventListInit(list, ._1_0)
      MIDIEventListAdd(list, MemoryLayout<MIDIEventList>.size, packet, 0, 1, &word)
      return MIDISendEventList(port, input, list)
    }
  }

  private static func hostInputEndpoint() -> MIDIEndpointRef? {
    (0..<MIDIGetNumberOfDestinations()).map(MIDIGetDestination).first { name(of: $0) == hostInput }
  }

  private static func name(of endpoint: MIDIEndpointRef) -> String? {
    var name: Unmanaged<CFString>?
    guard MIDIObjectGetStringProperty(endpoint, kMIDIPropertyDisplayName, &name) == noErr else {
      return nil
    }
    return name?.takeRetainedValue() as String?
  }
}
