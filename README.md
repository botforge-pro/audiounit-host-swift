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
  every parameter a point where it stands.

`HostTiming.measured` holds these numbers, and `HostTiming.immediate` waits for
nothing, for tests.

## Installation

```swift
dependencies: [
    .package(url: "https://github.com/botforge-pro/audiounit-host-swift", from: "0.1.0")
]
```

iOS 17 or macOS 14. The API is on the main actor, where a plugin's window lives.

## Development

```sh
make install-tools  # swiftlint, swift-format, commentcensor
make build          # lint, tests, documentation
```

## License

MIT
