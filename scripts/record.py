"""Records the microphone on macOS: record.py <wav> <max seconds>

Ends on SIGTERM, at the time limit, or when the script that started it is gone.
Exits with 6 when only digital silence came in: macOS hands that to a terminal
that has no permission to use the microphone.
"""
import os
import signal
import sys
import threading
import time
import wave

import sounddevice

path, limit = sys.argv[1], float(sys.argv[2])
parent = os.getppid()
ended = threading.Event()
heard = False
signal.signal(signal.SIGTERM, lambda *_: ended.set())

with wave.open(path, "wb") as out:
    out.setnchannels(1)
    out.setsampwidth(2)
    out.setframerate(16000)

    def write(data, frames, when, status):
        global heard
        sound = bytes(data)
        heard = heard or any(sound)
        out.writeframes(sound)

    with sounddevice.RawInputStream(samplerate=16000, channels=1, dtype="int16", callback=write):
        print("recording", file=sys.stderr, flush=True)
        end = time.monotonic() + limit
        while not ended.wait(0.2) and time.monotonic() < end and os.getppid() == parent:
            pass

sys.exit(0 if heard else 6)
