"""Render the audio of sample usage clips with the macOS system voices.

usage: python3 -I Scripts/make_audio.py [usage-file.json ...]   (from packages/ios)

For every usage item of kind "audio" (all of them under Fremd/Content when no file is
given), each transcript segment is spoken by the voice for its speaker, the segments are
joined with short pauses, and the result is written as AAC next to the JSON file under the
name in media.src. The segments' start and end times and media.duration are written back
into the JSON, so the app can highlight the transcript while it plays.

Real recordings can replace these files later: keep media.src and the segment times.
"""
import glob, json, os, subprocess, sys, tempfile, wave

HERE = os.path.dirname(os.path.abspath(__file__))
CONTENT = os.path.join(HERE, "..", "Fremd", "Content")

# The first voice of a language reads narration and the first speaker; the second voice
# reads the second speaker.
VOICES = {
    "es": ["Mónica", "Eddy (Spanish (Spain))"],
    "fr": ["Flo (French (France))", "Thomas"],
    "it": ["Alice", "Eddy (Italian (Italy))"],
}
RATE = 172          # words per minute: a little slower than the default
LEAD_IN = 0.35      # seconds of silence before the first segment
SAME_SPEAKER = 0.45
NEW_SPEAKER = 0.7
SAMPLE_RATE = 22050


def render(path):
    with open(path, encoding="utf-8") as f:
        item = json.load(f)
    if item.get("kind") != "audio" or "media" not in item:
        return
    voices = VOICES[item["language"]]
    speakers = []
    for segment in item["segments"]:
        speaker = segment.get("speaker", "")
        if speaker not in speakers:
            speakers.append(speaker)

    with tempfile.TemporaryDirectory() as tmp:
        frames, cursor, previous = [], LEAD_IN, None
        frames.append(silence(LEAD_IN))
        for i, segment in enumerate(item["segments"]):
            speaker = segment.get("speaker", "")
            voice = voices[min(speakers.index(speaker), len(voices) - 1)]
            if previous is not None:
                gap = SAME_SPEAKER if speaker == previous else NEW_SPEAKER
                frames.append(silence(gap))
                cursor += gap
            out = os.path.join(tmp, f"{i}.wav")
            subprocess.run(["say", "-v", voice, "-r", str(RATE), "-o", out, "--file-format=WAVE",
                            f"--data-format=LEI16@{SAMPLE_RATE}", segment["text"]], check=True)
            with wave.open(out) as w:
                data = w.readframes(w.getnframes())
                length = w.getnframes() / w.getframerate()
            frames.append(data)
            segment["start"] = round(cursor, 2)
            cursor += length
            segment["end"] = round(cursor, 2)
            previous = speaker
        frames.append(silence(0.6))
        cursor += 0.6

        joined = os.path.join(tmp, "joined.wav")
        with wave.open(joined, "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(SAMPLE_RATE)
            w.writeframes(b"".join(frames))
        target = os.path.join(os.path.dirname(path), item["media"]["src"])
        subprocess.run(["afconvert", "-f", "m4af", "-d", "aac", "-b", "48000", joined, target], check=True)

    item["media"]["duration"] = round(cursor, 2)
    with open(path, "w", encoding="utf-8") as f:
        json.dump(item, f, ensure_ascii=False, indent=2)
        f.write("\n")
    print(f"{os.path.basename(target)}: {cursor:.1f} s, {os.path.getsize(target) // 1024} KB", file=sys.stderr)


def silence(seconds):
    return b"\x00\x00" * int(seconds * SAMPLE_RATE)


files = sys.argv[1:] or sorted(glob.glob(os.path.join(CONTENT, "*", "usage-*.json")))
for path in files:
    render(path)
