import AudioToolbox
@_exported import AudioUnitHostRender

/// A ``HostTake`` for a renderer written in Swift: one place in memory that the render thread follows and
/// the window reads.
///
/// The render thread changes the take only through ``followTheHost()``, and other threads read only its
/// counters, which it writes atomically. ``connect(transport:context:)`` changes the blocks the render thread
/// calls, so it runs only while the unit does not render: in `allocateRenderResources` and
/// `deallocateRenderResources`, which `AUAudioUnit` says a host calls before and after rendering.
public final class HostTakeStorage: @unchecked Sendable {
  private let take: UnsafeMutablePointer<HostTake>

  public init() {
    take = .allocate(capacity: 1)
    take.initialize(to: HostTake())
  }

  deinit {
    HostTakeConnect(take, nil, nil)
    take.deinitialize(count: 1)
    take.deallocate()
  }

  /// Gives the take the unit's blocks, or `nil` when the unit stops rendering.
  public func connect(
    transport: AUHostTransportStateBlock?, context: AUHostMusicalContextBlock?
  ) {
    HostTakeConnect(take, transport, context)
  }

  /// Once per render cycle, on the render thread.
  @discardableResult
  public func followTheHost() -> HostTakeMoment { HostTakeFollowTheHost(take) }

  /// The takes counted so far.
  public var started: UInt64 { HostTakeStarted(take) }

  /// The bars of takes counted so far.
  public var bars: UInt64 { HostTakeBars(take) }
}
