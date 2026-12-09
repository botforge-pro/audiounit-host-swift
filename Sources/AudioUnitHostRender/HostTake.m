#import "AudioUnitHostRender/HostTake.h"

#include <math.h>

static const double longestCountInBars = 2;
static const double longestStepInBeats = 1;
static const double secondsBeforeTheHostListens = 0.5;
static const double tempoUntilTheHostSays = 120;
static const double beatsPerBarUntilTheHostSays = 4;
static const uint8_t noteOn = 0x90;

static double nextBarAfter(double beat, double bar) { return (floor(beat / bar) + 1) * bar; }

static void forget(HostTake *take) { take->_wasRecording = false; }

void HostTakeConnect(HostTake *take, AUHostTransportStateBlock transport, AUHostMusicalContextBlock context) {
    const void *previousTransport = take->_transport;
    const void *previousContext = take->_context;
    take->_transport = transport == nil ? NULL : CFBridgingRetain([transport copy]);
    take->_context = context == nil ? NULL : CFBridgingRetain([context copy]);
    if (previousTransport != NULL) { CFRelease(previousTransport); }
    if (previousContext != NULL) { CFRelease(previousContext); }
}

HostTakeMoment HostTakeFollowTheHost(HostTake *take) {
    if (take->_transport == NULL || take->_context == NULL) { return HostTakeMomentOther; }
    const __unsafe_unretained AUHostTransportStateBlock transport = (__bridge AUHostTransportStateBlock)take->_transport;
    const __unsafe_unretained AUHostMusicalContextBlock context = (__bridge AUHostMusicalContextBlock)take->_context;
    AUHostTransportStateFlags flags = 0;
    HostSongPosition song = {.tempo = tempoUntilTheHostSays, .beatsPerBar = beatsPerBarUntilTheHostSays};
    double numerator = 0;
    NSInteger denominator = 0;
    const bool isKnown = transport(&flags, NULL, NULL, NULL)
        && context(&song.tempo, &numerator, &denominator, &song.beat, NULL, NULL);
    if (!isKnown || !isfinite(song.beat) || !isfinite(song.tempo)) {
        forget(take);
        return HostTakeMomentOther;
    }
    if (numerator > 0 && denominator > 0) { song.beatsPerBar = numerator * 4 / (double)denominator; }
    song.isMoving = (flags & AUHostTransportStateMoving) != 0;
    song.isRecording = (flags & AUHostTransportStateRecording) != 0;
    return HostTakeFollow(take, song);
}

HostTakeMoment HostTakeFollow(HostTake *take, HostSongPosition song) {
    const bool isRecording = song.isMoving && song.isRecording;
    const double bar = fmax(1.0, song.beatsPerBar);
    if (!song.isMoving) { take->_stoppedAtBeat = song.beat; }
    if (!isRecording) { take->_startedMoving = song.isMoving; }
    const bool startsFromAStop = !take->_startedMoving;
    const bool jumped = song.beat < take->_lastBeat || song.beat > take->_lastBeat + longestStepInBeats;
    if (isRecording && (!take->_wasRecording || (jumped && take->_isWaitingToCount))) {
        const double startOfItsBar = floor(take->_stoppedAtBeat / bar) * bar;
        const double before = startOfItsBar - song.beat;
        const bool countsIn = startsFromAStop && before > 0 && before <= longestCountInBars * bar;
        take->_startBeat = countsIn ? startOfItsBar : song.beat;
        take->_countsIn = countsIn;
        take->_isWaitingToCount = true;
    }
    bool hostListens = false;
    const bool endsItsCountIn = isRecording && take->_countsIn && song.beat >= take->_startBeat;
    if (endsItsCountIn) { take->_countsIn = false; }
    const bool isCounted = !take->_isWaitingToCount;
    if (isRecording && isCounted && jumped) { take->_nextBarAtBeat = nextBarAfter(song.beat, bar); }
    if (isRecording && isCounted && song.beat >= take->_nextBarAtBeat) {
        take->_nextBarAtBeat = nextBarAfter(song.beat, bar);
        __atomic_add_fetch(&take->_bars, 1, __ATOMIC_RELEASE);
    }
    const double listensAtBeat = fmax(0.0, take->_startBeat) + secondsBeforeTheHostListens * song.tempo / 60;
    if (isRecording && !isCounted && song.beat >= listensAtBeat) {
        take->_isWaitingToCount = false;
        hostListens = startsFromAStop;
        take->_nextBarAtBeat = nextBarAfter(song.beat, bar);
        __atomic_add_fetch(&take->_started, 1, __ATOMIC_RELEASE);
    }
    take->_wasRecording = isRecording;
    take->_lastBeat = song.beat;
    if (endsItsCountIn) { return HostTakeMomentEndOfCountIn; }
    return hostListens ? HostTakeMomentHostListensFromStop : HostTakeMomentOther;
}

uint64_t HostTakeStarted(const HostTake *take) { return __atomic_load_n(&take->_started, __ATOMIC_ACQUIRE); }

uint64_t HostTakeBars(const HostTake *take) { return __atomic_load_n(&take->_bars, __ATOMIC_ACQUIRE); }

bool HostTakeIsMarker(uint8_t status, uint8_t velocity) {
    return (status & 0xF0) == noteOn && (status & 0x0F) == HostTakeMarkerChannel && velocity == HostTakeMarkerVelocity;
}
