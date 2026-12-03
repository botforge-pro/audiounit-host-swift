# ``AudioUnitHost``

Lets a host record what an AUv3 plugin's window changes.

## Overview

A host that records a track keeps its notes and automation, and the plugin makes
the sound again from them on playback. A control moved on the plugin's window
during a recording is heard on playback only if the host recorded it, and a host
records a change that comes as a gesture: a touch, the values, and a release.

``HostAutomation`` sends each change on the window as such a gesture, with the
pauses a host needs to keep its events apart, and tells the window which value
to show while a gesture is under way.

```swift
let automation = HostAutomation<MyParameter>(
    currentValue: { renderer.value(of: $0) },
    valueBeside: { parameter, value in
        parameter.isStepped ? nil : HostAutomation<MyParameter>.valueBeside(value, in: parameter.range)
    },
    node: { tree.parameter(withAddress: $0.address)! })

automation.grab(.cutoff)
automation.set(.cutoff, to: 0.4)
automation.release(.cutoff)
```

## Topics

### Sending gestures

- ``HostAutomation``

### Timing

- ``HostTiming``
