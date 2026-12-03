# Changelog

## 0.1.0

The first release: a Swift package for the window of an AUv3 plugin on iOS or
macOS, so that a host recording automation, such as GarageBand on iPad, records
what the player changes on that window.

### Added

- `HostAutomation` sends each change on the plugin's window to its
  `AUParameter` as the host's automation events: a `touch`, the values, and a
  `release`. A host records a change only when it comes this way.
  - `grab`, `set` and `release` for a finger that holds a knob and moves it.
  - `press` for a change that happens at once, such as a tap on a switch: it
    sends the touch, the value and the release itself.
  - `show` at the start of a recording sends every parameter's current value,
    so the recording holds an automation point for each of them from its
    beginning.
  - `value(for:)` answers what the window should display for a parameter while
    such a change is still being sent.

  ```swift
  let automation = HostAutomation<MyParameter>(
      currentValue: { renderer.value(of: $0) },
      valueBeside: { parameter, value in
          parameter.isStepped ? nil : HostAutomation<MyParameter>.valueBeside(value, in: parameter.range)
      },
      node: { tree.parameter(withAddress: $0.address)! })
  ```

- `HostTiming.measured`, the default, waits 60 ms between the events of a
  change and 100 ms for a late value, as GarageBand 2.3.19 on iPad needs; other
  hosts were not measured. `HostTiming.immediate` waits for nothing and is
  meant for tests: a host would merge its events and record the wrong values.
