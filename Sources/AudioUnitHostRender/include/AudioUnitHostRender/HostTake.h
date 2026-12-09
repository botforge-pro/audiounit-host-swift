#pragma once

#include <stdbool.h>
#include <stdint.h>

#ifdef __OBJC__
#import <AudioToolbox/AudioToolbox.h>
#endif

#ifdef __cplusplus
extern "C" {
#endif

/// Where the host's song is, as its transport and musical context report it.
typedef struct HostSongPosition {
    bool isMoving, isRecording;
    double beat, tempo, beatsPerBar;
} HostSongPosition;

/// What following the host learned in one render cycle, besides the counts.
typedef enum __attribute__((enum_extensibility(closed))) HostTakeMoment {
    /// Nothing a plugin restarts on.
    HostTakeMomentOther,
    /// The count-in before a take ended: this cycle plays the take's first beat.
    HostTakeMomentEndOfCountIn,
    /// The host starts keeping what it hears, in a take that started from a stop.
    HostTakeMomentHostListensFromStop,
} HostTakeMoment;

/// Follows the host's takes on the render thread. All zero is the state before any take, with no host,
/// so a renderer embeds one zeroed. The fields are the library's own, and a connected take is not copied:
/// both copies would release the same blocks.
typedef struct HostTake {
    const void *_Nullable _transport, *_Nullable _context;
    bool _wasRecording, _isWaitingToCount, _countsIn, _startedMoving;
    double _stoppedAtBeat, _startBeat, _lastBeat, _nextBarAtBeat;
    uint64_t _started, _bars;
} HostTake;

/// The note a plugin's window sends to the host as a take starts, so that the host starts a take with notes
/// where the take starts: key 0 at velocity 1 on channel 16.
enum { HostTakeMarkerChannel = 15, HostTakeMarkerKey = 0, HostTakeMarkerVelocity = 1 };

#ifdef __OBJC__
/// Gives the take the host's blocks: in `allocateRenderResources` the unit's, in `deallocateRenderResources`
/// and before the take's memory goes `nil`. Copies the blocks it is given and releases the previous ones, so
/// it runs only while the unit does not render.
void HostTakeConnect(HostTake *_Nonnull take, AUHostTransportStateBlock _Nullable transport,
                     AUHostMusicalContextBlock _Nullable context);
#endif

/// Once per render cycle, on the render thread: reads the host's blocks and follows its takes. It takes no
/// lock, allocates nothing and retains nothing. Without both blocks it does nothing; a block that fails, or a
/// beat or tempo that is not finite, ends the take under way.
HostTakeMoment HostTakeFollowTheHost(HostTake *_Nonnull take);

/// What `HostTakeFollowTheHost` does with a position it has read: for a renderer that reads the host itself.
HostTakeMoment HostTakeFollow(HostTake *_Nonnull take, HostSongPosition position);

/// The takes counted so far, from any thread. A take counts once the host keeps what it hears.
uint64_t HostTakeStarted(const HostTake *_Nonnull take);

/// The bars of takes counted so far, from any thread: one at each bar line after a take's first bar.
uint64_t HostTakeBars(const HostTake *_Nonnull take);

/// Whether a note-on is the marker, by its status byte and velocity. Any key, since a host may transpose a
/// region. The marker's note-off is an ordinary one: its note never sounded, and a note-off with that
/// release velocity may end a real note.
bool HostTakeIsMarker(uint8_t status, uint8_t velocity);

#ifdef __cplusplus
}
#endif
