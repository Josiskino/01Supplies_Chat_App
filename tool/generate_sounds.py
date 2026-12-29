#!/usr/bin/env python3
"""Draws the short sounds of a discussion into assets/sounds, and the ringtone
of message notifications where Android and iOS look for it.

They are synthesized here, so 01 Chat owns them and needs no audio licence.
Standard library only: python3 tool/generate_sounds.py
"""

import array
import math
import pathlib
import wave

RATE = 44100
ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "sounds"


def tone(start, length, low, high=None, level=1.0, decay=5.0, body=0.18):
    """One soft note, sliding from [low] to [high] Hz over [length] seconds."""
    return (start, length, low, high or low, level, decay, body)


def render(notes, peak):
    total = max(start + length for start, length, *_ in notes)
    samples = [0.0] * int(RATE * (total + 0.01))
    for start, length, low, high, level, decay, body in notes:
        phase = 0.0
        count = int(RATE * length)
        for i in range(count):
            t = i / count
            # Pitch settles early: heard as a drop or a pop, not as a siren.
            phase += 2 * math.pi * (low + (high - low) * (1 - (1 - t) ** 2)) / RATE
            attack = min(1.0, i / (RATE * 0.004))
            release = min(1.0, (count - i) / (RATE * 0.012))
            envelope = attack * release * math.exp(-decay * t)
            wave_ = (
                math.sin(phase)
                + body * math.sin(2 * phase)
                + body * 0.4 * math.sin(3 * phase) * math.exp(-8 * t)
            )
            samples[int(start * RATE) + i] += level * envelope * wave_
    loudest = max(abs(s) for s in samples)
    return array.array("h", (int(s / loudest * peak * 32767) for s in samples))


SOUNDS = {
    # A message leaves: a drop going up.
    "sent": ([tone(0, 0.10, 520, 1040, decay=4)], 0.42),
    # A message arrives in the open discussion: two light notes going up.
    "received": ([tone(0, 0.09, 784, decay=4), tone(0.065, 0.16, 1175)], 0.42),
    # A message arrives elsewhere: three notes, a little longer.
    "notice": (
        [
            tone(0, 0.14, 659, decay=4),
            tone(0.10, 0.14, 880, decay=4),
            tone(0.20, 0.30, 1319),
        ],
        0.5,
    ),
    # The microphone opens: short, over before the recording starts.
    "record_start": ([tone(0, 0.07, 700, 880, decay=3)], 0.45),
    # A voice note leaves: the drop, then its answer.
    "voice_sent": ([tone(0, 0.09, 587, 740, decay=3), tone(0.075, 0.15, 988, 1175)], 0.45),
    # The voice note is thrown away: going down.
    "record_cancel": ([tone(0, 0.15, 620, 330, decay=3)], 0.4),
    # A message did not leave: two low notes.
    "failed": ([tone(0, 0.12, 415, decay=3, body=0.35), tone(0.12, 0.22, 311, body=0.35)], 0.5),
    # A voice note has been heard to the end.
    "voice_end": ([tone(0, 0.12, 880, 784)], 0.32),
    # A reaction is placed: a bubble.
    "reaction": ([tone(0, 0.06, 900, 1500, decay=3)], 0.35),
}


# The app is closed: heard from a pocket, and known as 01 Chat among the other
# apps. A quick call of three notes, then its answer, higher and left ringing.
# The phone plays it, not the app: Android keeps the sound of a channel for
# ever, so a new melody needs a new channel (push_local_notifications.dart).
RINGTONE = (
    [
        tone(0, 0.22, 784, decay=4, body=0.4),
        tone(0.11, 0.22, 1047, decay=4, body=0.4),
        tone(0.22, 0.42, 1319, decay=4, body=0.4),
        tone(0.52, 0.24, 1175, decay=4, body=0.4),
        tone(0.64, 0.85, 1568, decay=5, body=0.4),
        tone(0.64, 0.85, 784, level=0.35, decay=5, body=0.4),
    ],
    0.9,
)
RINGTONE_FILES = (
    ROOT / "android/app/src/main/res/raw/chat_message.wav",
    ROOT / "ios/Runner/chat_message.wav",
)


# A customer calls: the same phrase twice, then a breath. The application loops
# it on an iPhone. Closed, iOS plays one file, 30 seconds at most.
CALL_PHRASE = [(0, 659), (0.16, 831), (0.32, 988), (0.48, 1319), (0.80, 988), (0.96, 1319)]
CALL_LENGTH = 4.0
CALL_RATE = RATE // 2
CALL_FILES = {
    OUT / "incoming_call.wav": 1,
    ROOT / "ios/Runner/whatsapp_call.wav": 7,
}


def render_call():
    notes = [
        tone(turn + start, 0.9, pitch, decay=6, body=0.3)
        for turn in (0, 1.4)
        for start, pitch in CALL_PHRASE
    ]
    # Every other sample is enough for these notes, and half the size.
    samples = render(notes, 0.85)[:: RATE // CALL_RATE]
    samples.extend([0] * (int(CALL_RATE * CALL_LENGTH) - len(samples)))
    return samples


def save(path, samples, rate=RATE):
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as file:
        file.setnchannels(1)
        file.setsampwidth(2)
        file.setframerate(rate)
        file.writeframes(samples.tobytes())


def write(path, notes, peak):
    save(path, render(notes, peak))


def main():
    for name, (notes, peak) in SOUNDS.items():
        write(OUT / f"{name}.wav", notes, peak)
    for path in RINGTONE_FILES:
        write(path, *RINGTONE)
    call = render_call()
    for path, times in CALL_FILES.items():
        save(path, call * times, CALL_RATE)


if __name__ == "__main__":
    main()
