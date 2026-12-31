"""Prints the text of a 16 kHz WAV file: transcribe.py <data folder> <wav> <language>"""
import sys

data, wav, language = sys.argv[1:]
sys.path.insert(0, data)
from tinyasr import TinyAsr, read_wav  # noqa: E402  downloaded by setup.sh

asr = TinyAsr(f"{data}/en-es-it-pt")
print(" ".join(text for text, *_ in asr.transcribe(read_wav(wav), language)))
