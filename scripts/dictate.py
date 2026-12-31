"""Records the microphone and prints what was said. Windows.

  dictate.py record <es|en|it|pt>   records until `stop`, then prints the text
  dictate.py stop                   ends the recording under way

Same exit codes as dictate.sh. One program does all the work, so that the
microphone opens soon and the model loads while the person speaks.
"""
import ctypes
import os
import shutil
import sys
import tempfile
import threading
import time
import traceback
import wave
from ctypes import wintypes

MAX_SECONDS = 600
STOP = "Local\\claude-tinyasr-stop"
SYNCHRONIZE, EVENT_MODIFY_STATE, ERROR_ALREADY_EXISTS = 0x100000, 2, 183

kernel = ctypes.WinDLL("kernel32", use_last_error=True)
for name, arguments in {
    "CreateEventW": [wintypes.LPVOID, wintypes.BOOL, wintypes.BOOL, wintypes.LPCWSTR],
    "OpenEventW": [wintypes.DWORD, wintypes.BOOL, wintypes.LPCWSTR],
    "OpenProcess": [wintypes.DWORD, wintypes.BOOL, wintypes.DWORD],
    "CreateToolhelp32Snapshot": [wintypes.DWORD, wintypes.DWORD],
}.items():
    getattr(kernel, name).argtypes = arguments
    getattr(kernel, name).restype = wintypes.HANDLE
kernel.SetEvent.argtypes = kernel.CloseHandle.argtypes = [wintypes.HANDLE]
kernel.WaitForMultipleObjects.argtypes = [
    wintypes.DWORD, ctypes.POINTER(wintypes.HANDLE), wintypes.BOOL, wintypes.DWORD]
kernel.WaitForMultipleObjects.restype = wintypes.DWORD


class Process(ctypes.Structure):  # PROCESSENTRY32W
    _fields_ = [
        ("size", wintypes.DWORD), ("usage", wintypes.DWORD), ("pid", wintypes.DWORD),
        ("heap", ctypes.c_size_t), ("module", wintypes.DWORD), ("threads", wintypes.DWORD),
        ("parent", wintypes.DWORD), ("priority", wintypes.LONG), ("flags", wintypes.DWORD),
        ("name", wintypes.WCHAR * 260)]


kernel.Process32FirstW.argtypes = kernel.Process32NextW.argtypes = [
    wintypes.HANDLE, ctypes.POINTER(Process)]


def claude_code():
    """The pid of the program that started this one.

    Not getppid(): the python.exe of a venv is a launcher that starts another.
    """
    snapshot = kernel.CreateToolhelp32Snapshot(2, 0)
    entry = Process(size=ctypes.sizeof(Process))
    parents = {}
    more = kernel.Process32FirstW(snapshot, ctypes.byref(entry))
    while more:
        parents[entry.pid] = entry.parent, entry.name.lower()
        more = kernel.Process32NextW(snapshot, ctypes.byref(entry))
    kernel.CloseHandle(snapshot)
    pid = os.getppid()
    while pid in parents and parents[pid][1].startswith("python"):
        pid = parents[pid][0]
    return pid


def stop():
    event = kernel.OpenEventW(EVENT_MODIFY_STATE, False, STOP)
    if event:
        kernel.SetEvent(event)
    return 0


def record(data, folder, language):
    # Windows removes the event with its last owner, so a crash leaves nothing behind.
    ended = kernel.CreateEventW(None, True, False, STOP)
    if ctypes.get_last_error() == ERROR_ALREADY_EXISTS:
        return 5
    if not ended:
        raise ctypes.WinError(ctypes.get_last_error())
    # A closed Claude Code does not close what it started.
    owner = kernel.OpenProcess(SYNCHRONIZE, False, claude_code())
    if not owner:
        raise OSError("the program that asked for the recording is gone")

    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    from microphone import Microphone

    microphone = Microphone()
    print("recording", file=sys.stderr, flush=True)

    model, problem = [], []

    def load():
        try:
            sys.path.insert(0, data)
            from tinyasr import TinyAsr, read_wav  # downloaded by setup.ps1

            # A relative path: the runtime cannot open one with accents.
            os.chdir(data)
            model.extend((TinyAsr("en-es-it-pt"), read_wav))
        except BaseException:
            problem.append(traceback.format_exc())

    loading = threading.Thread(target=load, daemon=True)
    loading.start()

    path = os.path.join(folder, "voice.wav")
    heard = False
    event = None
    end = time.monotonic() + MAX_SECONDS
    handles = (wintypes.HANDLE * 3)(ended, owner, microphone.filled)
    with wave.open(path, "wb") as out:
        out.setnchannels(1)
        out.setsampwidth(2)
        out.setframerate(16000)
        while (left := end - time.monotonic()) > 0:
            event = kernel.WaitForMultipleObjects(3, handles, False, int(left * 1000))
            if event != 2:
                break
            sound = microphone.read()
            heard = heard or any(sound)
            out.writeframes(sound)
        sound = microphone.close()
        heard = heard or any(sound)
        out.writeframes(sound)
    kernel.CloseHandle(ended)  # from here on another recording can start

    if event == 1:
        return 1
    if not heard:
        return 6
    loading.join()
    if problem:
        print(problem[0], file=sys.stderr)
        return 1
    asr, read_wav = model
    text = " ".join(text for text, *_ in asr.transcribe(read_wav(path), language)).strip()
    if not text:
        return 4
    print(text)
    return 0


def main():
    if sys.argv[1:] == ["stop"]:
        return stop()
    if len(sys.argv) != 3 or sys.argv[1] != "record" or sys.argv[2] not in ("es", "en", "it", "pt"):
        print("usage: dictate.py record <language> | stop", file=sys.stderr)
        return 2
    share = os.environ.get("XDG_DATA_HOME") or os.path.join(os.environ["USERPROFILE"], ".local", "share")
    data = os.path.join(os.path.abspath(share), "claude-tinyasr")
    if not os.path.exists(os.path.join(data, ".ready")):
        return 3

    # Recordings left by a run that was killed; newer ones may be in use.
    for entry in os.scandir(tempfile.gettempdir()):
        if entry.name.startswith("claude-tinyasr.") and entry.stat().st_mtime < time.time() - 900:
            shutil.rmtree(entry.path, ignore_errors=True)
    folder = tempfile.mkdtemp(prefix="claude-tinyasr.")
    try:
        return record(data, folder, sys.argv[2])
    finally:
        shutil.rmtree(folder, ignore_errors=True)


try:
    code = main()
except BaseException:
    traceback.print_exc()
    code = 1
sys.stdout.flush()
sys.stderr.flush()
os._exit(code)  # without waiting for a model that is still loading
