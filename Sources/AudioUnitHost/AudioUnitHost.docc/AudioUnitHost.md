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

## Following the host's takes

A take plays the value of its first automation point before that point, and a
take without notes ends at the bar of its last event. So as a take starts the
window presses every control where it stands, and at each bar it presses one
stepped control, which the press does not move. A take with notes starts at the
bar of its first note, so the window also sends the host a quiet marker note as
the take starts.

The renderer follows the host's transport with the C API of the
`AudioUnitHostRender` module. `HostTake` is a struct that is all zero before any
take and is never copied. In an Objective-C renderer, `HostTakeConnect` gives it
the host's blocks outside rendering and takes them back with `nil`, and
`HostTakeFollowTheHost` reads them once per render cycle without a lock, an
allocation or a retain. It returns a `HostTakeMoment`, the end of a count-in or
the moment the host starts keeping a take, for a plugin that restarts something
of its own then. `HostTakeIsMarker` tells the renderer which note-on to skip.

```objc
@implementation MyRenderer {
    HostTake _take;
}

// From allocateRenderResources with the unit's blocks, and with nil from deallocateRenderResources.
- (void)connectHostTransport:(AUHostTransportStateBlock)transport context:(AUHostMusicalContextBlock)context {
    HostTakeConnect(&_take, transport, context);
}

- (void)dealloc { HostTakeConnect(&_take, nil, nil); }

// In the render block, once per cycle.
HostTakeFollowTheHost(&_take);
```

A Swift renderer keeps a ``HostTakeStorage``; a plain C or C++ renderer reads
the host itself and passes a `HostSongPosition` to `HostTakeFollow`. The window answers the take with
``HostTakeWatch``, which sends the ``HostTakeMarker`` while the window is shown.

```swift
watch = HostTakeWatch(
    automation: automation,
    take: { [take] in (take.started, take.bars) },
    shown: MyParameter.allCases,
    pressedEachBar: .waveform,
    marker: marker,
    isWindowShown: { [weak self] in self?.isShown ?? false })
```

## Topics

### Sending gestures

- ``HostAutomation``

### Following takes

- ``HostTakeWatch``
- ``HostTakeStorage``
- ``HostTakeMarker``

### Timing

- ``HostTiming``
