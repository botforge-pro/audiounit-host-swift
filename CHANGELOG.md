# Changelog

## 0.1.0

### Added

- `HostAutomation` sends a plugin window's changes to the host as gestures, so a
  host that records automation records them: `grab`, `set` and `release` for a
  finger on a control, `press` for a tap, and `show` to give every parameter a
  point as a recording starts. `value(for:)` is what the window shows while a
  gesture is under way.
- `HostTiming.measured` holds the pauses GarageBand on iPad needs between the
  events of a gesture, and `HostTiming.immediate` waits for nothing, for tests.
