# Changelog

## 0.2.0

The window can now answer the host's takes by itself. A take recorded in
GarageBand on iPad then holds every control's value from its first bar, has an
automation point at each bar even when no control moves, and starts where the
take starts even when it has notes. Measured in GarageBand 2.3.19 on iPad.

### Added

- `AudioUnitHostRender`, a new C module and product for the renderer, called
  on the render thread without a lock, an allocation or a retain.
  `AudioUnitHost` re-exports it, and a renderer that is not written in Swift
  can link it alone.
  - `HostTake` follows the host's transport. It counts takes and their bars,
    from any thread with `HostTakeStarted` and `HostTakeBars`. A take counts
    once the host keeps what it hears: half a second after recording starts,
    or at the end of a count-in.
  - An Objective-C or Objective-C++ renderer embeds a zeroed `HostTake`, never
    copies it, and gives it the unit's blocks with `HostTakeConnect` in
    `allocateRenderResources`, then `nil` in `deallocateRenderResources` and
    in `dealloc`. Once per render cycle it calls `HostTakeFollowTheHost`,
    which returns a `HostTakeMoment`: the end of a count-in, or the moment the
    host starts keeping a take that began from a stop, for a plugin that
    restarts something of its own then.
  - A renderer in plain C or C++ reads the host itself and passes a
    `HostSongPosition` to `HostTakeFollow`.
  - `HostTakeIsMarker` tells the renderer that a note-on is the marker, so the
    renderer skips it. Any note-on at velocity 1 on channel 16 is skipped,
    whatever its key, including a real one such as from an MPE zone. The
    marker's note-off is an ordinary one.
- `HostTakeStorage` holds a `HostTake` for a renderer written in Swift.
- `HostTakeWatch` looks at the take from the window every 30 ms while it is
  kept alive. As a take starts it sends the marker, runs its `onTake`, and
  presses (0.1.0's `show`) the given parameters where they stand. At each bar
  line after the first it presses one stepped parameter, one whose
  `valueBeside` is `nil`, so the press does not move it. `onTake` runs on
  every take, whether the window is shown or not.
- `HostTakeMarker` sends a note-on of key 0 at velocity 1 on channel 16 to
  "GarageBand Virtual In", and its note-off 150 ms later. It is sent only while
  the window is shown, because GarageBand starts a take that has notes at the
  bar of its first note and drops the automation before it. Without that
  destination it sends nothing. Its CoreMIDI output port is named
  "<name> recording marker", and its init throws a `Failure` that names the
  refused step.

  ```swift
  // take is the renderer's HostTakeStorage; keep watch for as long as the window.
  watch = HostTakeWatch(
      automation: automation,
      take: { [take] in (take.started, take.bars) },
      shown: MyParameter.allCases,
      pressedEachBar: .waveform,
      marker: try? HostTakeMarker(name: "My Synth", onFailure: { log($0) }),
      isWindowShown: { [weak self] in self?.isShown ?? false })
  ```

### Known limits

- The marker stays in the person's region. Another instrument moved onto the
  track plays it.
- GarageBand's recording flag is also set while another track records, and
  the presses made then are not recorded on this one.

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
