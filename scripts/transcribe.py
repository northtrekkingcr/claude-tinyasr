"""Prints the text of a 16 kHz WAV file: transcribe.py <data folder> <wav> <language>"""
import os
import sys

data, wav, language = sys.argv[1:]
data = os.path.abspath(data)
sys.path.insert(0, data)
from tinyasr import TinyAsr, read_wav  # noqa: E402  downloaded by setup.sh

wav = os.path.abspath(wav)
# A relative path: on Windows the runtime cannot open one with accents.
os.chdir(data)
asr = TinyAsr("en-es-it-pt")
print(" ".join(text for text, *_ in asr.transcribe(read_wav(wav), language)))
