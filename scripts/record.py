"""Records the microphone on macOS and Windows: record.py <wav> <max seconds> [parent pid]

Ends when asked to (SIGTERM on macOS, a named event on Windows), at the time
limit, or when the script that started it is gone. Exits with 6 when only
digital silence came in, which is what a terminal that has no permission to use
the microphone gets, and on Windows with 5 when a recording is already under way.
"""
import os
import signal
import sys
import threading
import time
import wave

import sounddevice

path, limit = sys.argv[1], float(sys.argv[2])
heard = False

if sys.platform == "win32":
    import ctypes
    from ctypes import wintypes

    kernel = ctypes.WinDLL("kernel32", use_last_error=True)
    kernel.CreateEventW.restype = kernel.OpenProcess.restype = wintypes.HANDLE
    kernel.CreateEventW.argtypes = [wintypes.LPVOID, wintypes.BOOL, wintypes.BOOL, wintypes.LPCWSTR]
    kernel.OpenProcess.argtypes = [wintypes.DWORD, wintypes.BOOL, wintypes.DWORD]
    kernel.WaitForMultipleObjects.argtypes = [
        wintypes.DWORD, ctypes.POINTER(wintypes.HANDLE), wintypes.BOOL, wintypes.DWORD]
    kernel.WaitForMultipleObjects.restype = wintypes.DWORD
    ERROR_ALREADY_EXISTS, SYNCHRONIZE = 183, 0x00100000

    # Windows removes the event with its last owner, so a crash leaves nothing behind.
    stop = kernel.CreateEventW(None, True, False, "Local\\claude-tinyasr-stop")
    if not stop:
        raise ctypes.WinError(ctypes.get_last_error())
    if ctypes.get_last_error() == ERROR_ALREADY_EXISTS:
        sys.exit(5)
    # Not getppid(): in a venv that is the launcher, which outlives the script.
    parent = kernel.OpenProcess(SYNCHRONIZE, False, int(sys.argv[3]))
    if not parent:
        raise ctypes.WinError(ctypes.get_last_error())

    def wait():
        handles = (wintypes.HANDLE * 2)(stop, parent)
        kernel.WaitForMultipleObjects(2, handles, False, int(limit * 1000))
else:
    parent = os.getppid()
    ended = threading.Event()
    signal.signal(signal.SIGTERM, lambda *_: ended.set())

    def wait():
        end = time.monotonic() + limit
        while not ended.wait(0.2) and time.monotonic() < end and os.getppid() == parent:
            pass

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
        wait()

sys.exit(0 if heard else 6)
