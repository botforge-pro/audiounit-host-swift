[![Tests](https://github.com/botforge-pro/audiounit-host-swift/actions/workflows/tests.yml/badge.svg)](https://github.com/botforge-pro/audiounit-host-swift/actions/workflows/tests.yml)
[![Documentation](https://github.com/botforge-pro/audiounit-host-swift/actions/workflows/documentation.yml/badge.svg)](https://botforge-pro.github.io/audiounit-host-swift/documentation/audiounithost/)

# audiounit-host-swift

Lets a host record what an AUv3 plugin's window changes. A host that records a
track keeps its notes and automation, not its sound, and the plugin plays the
sound again from them. A knob turned during a recording is therefore heard on
playback only if the host recorded it as automation — and GarageBand records a
change only when it comes as a gesture: a touch, the values, and a release, each
far enough from the last.

```swift
import AudioUnitHost

let automation = HostAutomation<MyParameter>(
    currentValue: { renderer.value(of: $0) },
    valueBeside: { parameter, value in
        parameter.isStepped ? nil : HostAutomation<MyParameter>.valueBeside(value, in: parameter.range)
    },
    node: { tree.parameter(withAddress: $0.address)! })

// A finger on a knob.
automation.grab(.cutoff)
automation.set(.cutoff, to: 0.4)
automation.release(.cutoff)

// A tap on a switch.
automation.press([(.waveform, 2)])

// A recording starts: give the host every value the plugin plays.
automation.show(MyParameter.allCases)

// The window shows where a gesture is heading, not the value the host has not set yet.
let shown = automation.value(for: .cutoff)
```

## Following the host's takes

The window can do the start-of-take presses by itself. The renderer follows the
host's transport through the C module `AudioUnitHostRender` without locks,
allocation or retains, and the window answers each take. An Objective-C renderer
connects the unit's blocks with `HostTakeConnect`; a Swift one keeps a
`HostTakeStorage`; a plain C or C++ one reads the host itself and passes a
`HostSongPosition` to `HostTakeFollow`.

```objc
// Renderer, Objective-C++: a zeroed HostTake, connected outside rendering.
HostTakeConnect(&_take, transportStateBlock, musicalContextBlock);  // in allocateRenderResources
HostTakeConnect(&_take, nil, nil);                                  // in deallocateRenderResources and dealloc
HostTakeFollowTheHost(&_take);                                      // once per render cycle
if (HostTakeIsMarker(status, velocity)) { continue; }               // a note-on, in the MIDI branch
```

```swift
// Window. A Swift renderer keeps a HostTakeStorage instead of the struct.
let watch = HostTakeWatch(
    automation: automation,
    take: { [take] in (take.started, take.bars) },
    shown: MyParameter.allCases,                // pressed where they stand as a take starts
    pressedEachBar: .waveform,                  // a stepped parameter, pressed at each bar
    marker: try HostTakeMarker(name: "My Synth", onFailure: { log($0) }),
    isWindowShown: { [weak self] in self?.isShown ?? false })
```

## What the host needs

Measured in GarageBand 2.3.19 on iPad; other hosts have not been checked.

- Without `touch` and `release` nothing is recorded. Setting `AUParameter.value`
  sends neither, so the events go through
  `setValue(_:originator:atHostTime:eventType:)`.
- Two points that arrive together become one: a value sent right after its touch
  slid to the new value from the previous point. A press waits
  `longestStepAHostMerges` (60 ms) between them.
- The values of a slide reach the plugin out of order, and a late one could stay
  last, leaving the knob in the middle of its travel. So a gesture ends with a
  step beside its value and back before the release, which keeps the error under
  one step. Parameters with `Indexed` or `Boolean` units change in steps, and
  `valueBeside` answers `nil` for them.
- Values are recorded in about 127 steps, so the step beside is 1.2 % of the
  range.
- Before its first point a recording plays that point's value, and a take ends
  at the bar of its last event. `show(_:)` at the start of a recording gives
  every parameter a point where it stands, and `HostTakeWatch` presses one
  stepped parameter at each bar.
- A take with notes starts at the bar of its first note and keeps no automation
  before it; a press at the start of the take does not move that bar, a note
  does. So `HostTakeMarker` sends key 0 at velocity 1 on channel 16 to
  "GarageBand Virtual In" as a take starts, while the window is shown: the
  host's input feeds the recording track, and the shown window is the selected
  track's, the one that records. The note stays in the region, and another
  instrument moved onto the track plays it; a real note-on at velocity 1 on
  channel 16, such as one of an MPE zone, is skipped like the marker.
- The host's Recording flag is set while any track records and during a
  count-in. Presses sent while another track records are not recorded on this
  one. A take counts once the host keeps what it hears, half a second after it
  starts or after its count-in; presses before that are not recorded.

`HostTiming.measured` holds these numbers, and `HostTiming.immediate` waits for
nothing, for tests.

## Installation

```swift
dependencies: [
    .package(url: "https://github.com/botforge-pro/audiounit-host-swift", from: "0.2.0")
]
```

iOS 17 or macOS 14. The Swift API is on the main actor, where a plugin's window
lives, except `HostTakeStorage`, which the render thread calls. A renderer
outside Swift links the `AudioUnitHostRender` product alone.

## Development

```sh
make install-tools  # swiftlint, swift-format, commentcensor
make build          # lint, tests, documentation
```

## License

MIT
