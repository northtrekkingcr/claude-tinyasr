"""The default microphone of Windows, 16 kHz mono, with nothing to install.

sounddevice looks at every sound device before it opens one, which takes long
on some computers; the system's own waveIn functions open the default at once.
"""
import ctypes
from ctypes import wintypes

RATE = 16000
CHUNK = RATE // 10 * 2  # bytes in 0.1 s
CHUNKS = 100  # 10 s, in case loading the model keeps Python busy
DONE = 1  # WHDR_DONE


class Format(ctypes.Structure):  # WAVEFORMATEX
    _fields_ = [
        ("tag", wintypes.WORD), ("channels", wintypes.WORD), ("rate", wintypes.DWORD),
        ("bytes_per_second", wintypes.DWORD), ("block", wintypes.WORD), ("bits", wintypes.WORD),
        ("extra", wintypes.WORD)]


class Header(ctypes.Structure):  # WAVEHDR
    _fields_ = [
        ("data", ctypes.c_void_p), ("length", wintypes.DWORD), ("recorded", wintypes.DWORD),
        ("user", ctypes.c_size_t), ("flags", wintypes.DWORD), ("loops", wintypes.DWORD),
        ("next", ctypes.c_void_p), ("reserved", ctypes.c_size_t)]


class Microphone:
    """Records from the moment it is created. `filled` is an event: there is sound to read."""

    def __init__(self):
        self.api = ctypes.WinDLL("winmm")
        kernel = ctypes.WinDLL("kernel32")
        kernel.CreateEventW.restype = wintypes.HANDLE
        kernel.CreateEventW.argtypes = [
            wintypes.LPVOID, wintypes.BOOL, wintypes.BOOL, wintypes.LPCWSTR]
        self.filled = kernel.CreateEventW(None, False, False, None)

        self.device = wintypes.HANDLE()
        sound = Format(1, 1, RATE, RATE * 2, 2, 16, 0)
        default, tell_by_event = 0xFFFFFFFF, 0x50000
        self.check(self.api.waveInOpen(
            ctypes.byref(self.device), wintypes.UINT(default), ctypes.byref(sound),
            ctypes.c_size_t(self.filled), ctypes.c_size_t(0), wintypes.DWORD(tell_by_event)))

        self.buffers = [ctypes.create_string_buffer(CHUNK) for _ in range(CHUNKS)]
        self.headers = [Header(ctypes.addressof(one), CHUNK) for one in self.buffers]
        self.next = 0
        for header in self.headers:
            self.check(self.on_header("waveInPrepareHeader", header))
            self.check(self.on_header("waveInAddBuffer", header))
        self.check(self.api.waveInStart(self.device))

    def on_header(self, name, header):
        return getattr(self.api, name)(self.device, ctypes.byref(header), ctypes.sizeof(Header))

    def check(self, code):
        if code:
            text = ctypes.create_unicode_buffer(256)
            self.api.waveInGetErrorTextW(code, text, len(text))
            raise OSError(f"the microphone does not open: {text.value} ({code})")

    def read(self, again=True):
        """The sound that came in since the last time."""
        sound = b""
        for _ in range(CHUNKS):
            header = self.headers[self.next]
            if not header.flags & DONE:
                break
            sound += self.buffers[self.next].raw[:header.recorded]
            header.flags &= ~DONE
            if again:
                self.check(self.on_header("waveInAddBuffer", header))
            self.next = (self.next + 1) % CHUNKS
        return sound

    def close(self):
        """Closes the microphone and returns the sound that was left."""
        self.api.waveInReset(self.device)  # hands back every buffer, also half full ones
        sound = self.read(again=False)
        for header in self.headers:
            self.on_header("waveInUnprepareHeader", header)
        self.api.waveInClose(self.device)
        return sound
