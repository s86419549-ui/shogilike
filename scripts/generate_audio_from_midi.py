#!/usr/bin/env python3
"""
ShogiLike 3-Stage MIDI-First Audio Pipeline
===========================================
Stage A: Generate multi-track GM Standard MIDI (.mid) in assets_src/midi/
Stage B: Render 44.1 kHz stereo WAV via FluidSynth + GM SoundFont
Stage C: Master & convert to 192 kbps MP3 (loudnorm) in Sources/ShogiLikeApp/Audio/

Usage:
    python scripts/generate_audio_from_midi.py
    python scripts/generate_audio_from_midi.py --check
    python scripts/generate_audio_from_midi.py --soundfont /path/to/soundfont.sf2
"""

from __future__ import annotations

import argparse
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Callable, Dict, List, Optional, Sequence, Tuple

try:
    import mido
    from mido import Message, MetaMessage, MidiFile, MidiTrack
except ImportError as exc:
    raise SystemExit(
        "Missing dependency 'mido'. Install with: pip install mido"
    ) from exc

REPO_ROOT = Path(__file__).resolve().parent.parent
MIDI_DIR = REPO_ROOT / "assets_src" / "midi"
OUT_DIR = REPO_ROOT / "Sources" / "ShogiLikeApp" / "Audio"

DEFAULT_SOUNDFONTS = [
    Path("/usr/share/sounds/sf2/FluidR3_GM.sf2"),
    Path("/usr/share/sounds/sf2/GeneralUser_GS.sf2"),
    Path("/usr/share/sounds/sf2/default-GM.sf2"),
    Path("/usr/share/sounds/sf2/TimGM6mb.sf2"),
    Path(r"C:\Users\shoma\midiGood\assets\soundfonts\GeneralUser_GS.sf2"),
    Path(r"C:\Users\shoma\Downloads\_Sorted\Media_3D\MuseScore_General.sf2"),
]

DEFAULT_FLUIDSYNTHS = [
    Path(r"C:\msys64\ucrt64\bin\fluidsynth.exe"),
]

TPB = 480  # ticks per quarter note

# GM Program numbers (0-indexed)
GM_PIANO = 0
GM_BRIGHT_PIANO = 1
GM_HARPSICHORD = 6
GM_CELESTA = 8
GM_GLOCK = 9
GM_MARIMBA = 12
GM_TUBULAR_BELLS = 14
GM_CLEAN_GTR = 27
GM_OVERDRIVE_GTR = 29
GM_FINGER_BASS = 33
GM_PICK_BASS = 34
GM_SYNTH_BASS = 38
GM_CELLO = 42
GM_CONTRABASS = 43
GM_TREMOLO_STR = 44
GM_PIZZ_STR = 45
GM_HARP = 46
GM_TIMPANI = 47
GM_STRINGS = 48
GM_WARM_STR = 49
GM_CHOIR = 52
GM_ORCH_HIT = 55
GM_TRUMPET = 56
GM_FRENCH_HORN = 60
GM_BRASS = 61
GM_SYNTH_BRASS = 62
GM_FLUTE = 73
GM_SHAKUHACHI = 77
GM_SQUARE_LEAD = 80
GM_SAW_LEAD = 81
GM_ATMOSPHERE = 99
GM_SHAMISEN = 106
GM_KOTO = 107
GM_WOODBLOCK = 115
GM_TAIKO = 116

# GM Drum notes (channel 9, 0-indexed)
DR_KICK = 36
DR_RIM = 37
DR_SNARE = 38
DR_CLAP = 39
DR_LOW_TOM = 45
DR_CHH = 42
DR_OHH = 46
DR_CRASH = 49
DR_MID_TOM = 47
DR_HI_TOM = 50
DR_RIDE = 51
DR_TAMB = 54
DR_AGOGO_HI = 67
DR_AGOGO_LO = 68
DR_CLAVES = 75
DR_HI_WOOD = 76
DR_LO_WOOD = 77


# ---------------------------------------------------------------------------
# MIDI Composition Helpers
# ---------------------------------------------------------------------------

class TrackBuilder:
    """Collects absolute-time MIDI events and converts them to delta-time."""

    def __init__(
        self,
        name: str,
        channel: int,
        program: Optional[int] = None,
        volume: int = 100,
        pan: int = 64,
        reverb: int = 40,
        chorus: int = 10,
    ) -> None:
        self.name = name
        self.channel = channel
        self.events: List[Tuple[int, int, Message]] = []
        self._seq = 0
        if program is not None and channel != 9:
            self.cc(0, 7, volume)
            self.cc(0, 10, pan)
            self.cc(0, 91, reverb)
            self.cc(0, 93, chorus)
            self.add_msg(0, Message("program_change", channel=channel, program=program, time=0))
        elif channel == 9:
            self.cc(0, 7, volume)
            self.cc(0, 91, reverb)

    def add_msg(self, tick: int, msg: Message) -> None:
        self.events.append((max(0, int(tick)), self._seq, msg))
        self._seq += 1

    def cc(self, tick: int, control: int, value: int) -> None:
        val = max(0, min(127, int(value)))
        self.add_msg(tick, Message("control_change", channel=self.channel, control=control, value=val, time=0))

    def note(self, start_beat: float, dur_beat: float, pitch: int, vel: int = 90) -> None:
        p = max(0, min(127, int(pitch)))
        v = max(1, min(127, int(vel)))
        s = int(round(start_beat * TPB))
        e = int(round((start_beat + max(0.03, dur_beat)) * TPB))
        self.add_msg(s, Message("note_on", channel=self.channel, note=p, velocity=v, time=0))
        self.add_msg(e, Message("note_off", channel=self.channel, note=p, velocity=0, time=0))

    def chord(self, start_beat: float, dur_beat: float, pitches: Sequence[int], vel: int = 75, strum: float = 0.0) -> None:
        for i, p in enumerate(pitches):
            self.note(start_beat + i * strum, max(0.05, dur_beat - i * strum * 0.5), p, vel)

    def arp(
        self,
        start_beat: float,
        step_beat: float,
        pitches: Sequence[int],
        vel: int = 78,
        dur_ratio: float = 0.92,
    ) -> None:
        for i, p in enumerate(pitches):
            self.note(start_beat + i * step_beat, step_beat * dur_ratio, p, vel)

    def pedal(self, start_beat: float, end_beat: float) -> None:
        self.cc(int(round(start_beat * TPB)), 64, 127)
        self.cc(int(round(end_beat * TPB)) - 4, 64, 0)

    def pitch_bend(self, beat: float, value: int) -> None:
        val = max(-8192, min(8191, int(value)))
        self.add_msg(int(round(beat * TPB)), Message("pitchwheel", channel=self.channel, pitch=val, time=0))

    def to_midi_track(self) -> MidiTrack:
        tr = MidiTrack()
        tr.append(MetaMessage("track_name", name=self.name, time=0))
        # Sort by tick, ensuring note_off precedes note_on at same tick
        def sort_key(item: Tuple[int, int, Message]) -> Tuple[int, int, int]:
            t, seq, msg = item
            prio = 0 if msg.type == "note_off" else (1 if msg.type in ("program_change", "control_change") else 2)
            return (t, prio, seq)

        ordered = sorted(self.events, key=sort_key)
        last_tick = 0
        for t, _, msg in ordered:
            delta = max(0, t - last_tick)
            tr.append(msg.copy(time=delta))
            last_tick = t
        tr.append(MetaMessage("end_of_track", time=0))
        return tr


def make_midi(bpm: float, tracks: Sequence[TrackBuilder], end_beat: Optional[float] = None) -> MidiFile:
    mid = MidiFile(type=1, ticks_per_beat=TPB)
    meta = MidiTrack()
    meta.append(MetaMessage("set_tempo", tempo=mido.bpm2tempo(bpm), time=0))
    meta.append(MetaMessage("time_signature", numerator=4, denominator=4, time=0))
    if end_beat is not None:
        meta.append(MetaMessage("end_of_track", time=int(round(end_beat * TPB))))
    else:
        meta.append(MetaMessage("end_of_track", time=0))
    mid.tracks.append(meta)
    for tb in tracks:
        mid.tracks.append(tb.to_midi_track())
    return mid


# ---------------------------------------------------------------------------
# BGM Compositions (11 tracks)
# ---------------------------------------------------------------------------

def compose_bgm_title() -> MidiFile:
    """穏やかで期待感のある和風タイトル曲 (D Yo/Miyako-bushi blend, 100 BPM, 8 bars)."""
    bpm = 100
    koto = TrackBuilder("Koto", 0, GM_KOTO, volume=102, pan=44, reverb=62)
    shaku = TrackBuilder("Shakuhachi", 1, GM_SHAKUHACHI, volume=92, pan=74, reverb=78)
    strings = TrackBuilder("WarmStrings", 2, GM_WARM_STR, volume=68, pan=64, reverb=82)
    harp = TrackBuilder("Harp", 3, GM_HARP, volume=74, pan=84, reverb=70)
    taiko = TrackBuilder("Taiko", 4, GM_TAIKO, volume=95, pan=64, reverb=55)
    drums = TrackBuilder("Perc", 9, volume=72, reverb=45)

    # Chord roots: Dm - C - Bb - A - Dm - F - G - A
    prog = [
        [50, 57, 62, 65],
        [48, 55, 60, 64],
        [46, 53, 58, 62],
        [45, 52, 57, 61],
        [50, 57, 62, 65],
        [53, 60, 65, 69],
        [55, 62, 67, 71],
        [45, 52, 57, 64],
    ]
    for bar, ch in enumerate(prog):
        b = bar * 4.0
        strings.chord(b, 3.9, ch, vel=58 if bar < 4 else 68)
        harp.arp(b, 0.5, ch + [ch[2] + 12, ch[1] + 12, ch[0] + 12, ch[1] + 12], vel=62)
        # Koto flowing pattern
        pat = [ch[0] + 12, ch[2] + 12, ch[3] + 12, ch[2] + 12, ch[1] + 12, ch[3] + 12, ch[2] + 12, ch[1] + 12]
        for i, n in enumerate(pat):
            vel = 84 if i % 4 == 0 else (72 if i % 2 == 0 else 62)
            koto.note(b + i * 0.5, 0.44, n, vel)
        # Taiko dignified heartbeat
        taiko.note(b, 0.8, 45, 88 if bar % 2 == 0 else 76)
        taiko.note(b + 2.5, 0.5, 45, 68)
        if bar in (3, 7):
            taiko.note(b + 3.0, 0.3, 48, 72)
            taiko.note(b + 3.5, 0.3, 50, 82)
        drums.note(b + 1.0, 0.15, DR_HI_WOOD, 48)
        drums.note(b + 3.0, 0.15, DR_LO_WOOD, 46)

    melody = [
        (0.0, 1.5, 74), (1.5, 0.5, 77), (2.0, 1.5, 79), (3.5, 0.5, 77),
        (4.0, 1.5, 76), (5.5, 0.5, 74), (6.0, 2.0, 72),
        (8.0, 1.0, 70), (9.0, 1.0, 74), (10.0, 1.5, 77), (11.5, 0.5, 74),
        (12.0, 2.5, 73), (14.5, 0.5, 74), (15.0, 1.0, 76),
        (16.0, 1.5, 74), (17.5, 0.5, 77), (18.0, 1.0, 81), (19.0, 1.0, 79),
        (20.0, 1.5, 77), (21.5, 0.5, 76), (22.0, 2.0, 74),
        (24.0, 1.0, 79), (25.0, 1.0, 81), (26.0, 1.5, 83), (27.5, 0.5, 81),
        (28.0, 2.5, 76), (30.5, 1.5, 73),
    ]
    for s, d, p in melody:
        shaku.note(s, d * 0.96, p, 84)

    return make_midi(bpm, [koto, shaku, strings, harp, taiko, drums], end_beat=32.0)


def compose_bgm_battle_early() -> MidiFile:
    """軽快な和風ロック (Lv1-5, 132 BPM, 8 bars)."""
    bpm = 132
    shamisen = TrackBuilder("Shamisen", 0, GM_SHAMISEN, volume=106, pan=50, reverb=38)
    koto = TrackBuilder("Koto", 1, GM_KOTO, volume=86, pan=84, reverb=45)
    bass = TrackBuilder("Bass", 2, GM_PICK_BASS, volume=102, pan=64, reverb=20)
    taiko = TrackBuilder("Taiko", 3, GM_TAIKO, volume=92, pan=64, reverb=42)
    drums = TrackBuilder("Drums", 9, volume=96, reverb=32)

    roots = [38, 38, 41, 43, 38, 38, 43, 45]  # D D F G D D G A
    for bar, r in enumerate(roots):
        b = bar * 4.0
        for i in range(8):
            off = 0 if i % 2 == 0 else (12 if i % 4 == 1 else 7)
            bass.note(b + i * 0.5, 0.42, r + (off if i > 0 else 0), 96 if i % 2 == 0 else 80)
        # Shamisen crisp riff
        riff = [r + 24, r + 24, r + 29, r + 27, r + 24, r + 22, r + 24, r + 29]
        for i, p in enumerate(riff):
            shamisen.note(b + i * 0.5, 0.36, p, 100 if i in (0, 2, 4, 7) else 78)
        # Koto upbeat off-beat chords
        koto.chord(b + 0.5, 0.35, [r + 24, r + 29, r + 31], vel=66)
        koto.chord(b + 1.5, 0.35, [r + 24, r + 29, r + 31], vel=64)
        koto.chord(b + 2.5, 0.35, [r + 24, r + 29, r + 31], vel=68)
        koto.chord(b + 3.5, 0.35, [r + 24, r + 29, r + 34], vel=72)
        # Taiko & rock drums
        taiko.note(b, 0.45, 45, 92)
        taiko.note(b + 2.0, 0.45, 48, 86)
        for i in range(8):
            drums.note(b + i * 0.5, 0.1, DR_CHH if i % 2 == 0 else DR_OHH, 72 if i % 2 == 0 else 58)
        drums.note(b, 0.2, DR_KICK, 106)
        drums.note(b + 1.0, 0.2, DR_SNARE, 96)
        drums.note(b + 1.5, 0.2, DR_KICK, 84)
        drums.note(b + 2.0, 0.2, DR_KICK, 100)
        drums.note(b + 3.0, 0.2, DR_SNARE, 102)
        if bar == 0:
            drums.note(b, 0.4, DR_CRASH, 92)
        if bar == 7:
            for k in range(4):
                drums.note(b + 2.5 + k * 0.375, 0.15, DR_MID_TOM + (k % 2) * 3, 92)

    return make_midi(bpm, [shamisen, koto, bass, taiko, drums], end_beat=32.0)


def compose_bgm_battle_mid() -> MidiFile:
    """疾走感ある中盤戦 (Lv6-13, 146 BPM, 8 bars, E minor)."""
    bpm = 146
    shamisen = TrackBuilder("Shamisen", 0, GM_SHAMISEN, volume=104, pan=42, reverb=40)
    strings = TrackBuilder("Strings", 1, GM_STRINGS, volume=84, pan=84, reverb=62)
    gtr = TrackBuilder("OverdriveGtr", 2, GM_OVERDRIVE_GTR, volume=78, pan=34, reverb=32)
    bass = TrackBuilder("Bass", 3, GM_FINGER_BASS, volume=102, pan=64, reverb=22)
    drums = TrackBuilder("Drums", 9, volume=100, reverb=35)

    roots = [40, 40, 36, 38, 40, 43, 45, 47]  # Em Em C D Em G A B
    lead_bars = [
        [64, 67, 71, 69, 67, 64, 62, 64],
        [64, 71, 74, 72, 71, 67, 69, 71],
        [60, 64, 67, 72, 71, 67, 64, 60],
        [62, 66, 69, 74, 71, 69, 66, 69],
        [64, 67, 71, 76, 74, 71, 67, 64],
        [67, 71, 74, 79, 76, 74, 71, 67],
        [69, 72, 76, 79, 76, 72, 71, 69],
        [71, 74, 78, 79, 78, 74, 71, 66],
    ]
    for bar, r in enumerate(roots):
        b = bar * 4.0
        for i in range(8):
            bass.note(b + i * 0.5, 0.42, r + (12 if i % 4 == 3 else 0), 96)
            gtr.chord(b + i * 0.5, 0.35, [r + 12, r + 19], vel=72 if i % 2 == 0 else 58)
            shamisen.note(b + i * 0.5, 0.38, lead_bars[bar][i], 96 if i in (0, 3, 6) else 80)
        strings.chord(b, 3.85, [r + 12, r + 15 + (1 if bar in (2, 3, 5, 7) else 0), r + 19, r + 24], vel=74)
        for i in range(8):
            drums.note(b + i * 0.5, 0.1, DR_CHH, 76 if i % 2 == 0 else 60)
        drums.note(b, 0.15, DR_KICK, 110)
        drums.note(b + 0.5, 0.15, DR_KICK, 86)
        drums.note(b + 1.0, 0.15, DR_SNARE, 102)
        drums.note(b + 2.0, 0.15, DR_KICK, 106)
        drums.note(b + 2.5, 0.15, DR_KICK, 90)
        drums.note(b + 3.0, 0.15, DR_SNARE, 106)
        if bar in (0, 4):
            drums.note(b, 0.4, DR_CRASH, 96)

    return make_midi(bpm, [shamisen, strings, gtr, bass, drums], end_beat=32.0)


def compose_bgm_battle_boss() -> MidiFile:
    """深紅ボス戦・重厚で緊迫した戦闘曲 (Lv14-16, 156 BPM, 8 bars, C# minor)."""
    bpm = 156
    brass = TrackBuilder("Brass", 0, GM_BRASS, volume=102, pan=64, reverb=60)
    shamisen = TrackBuilder("FastShamisen", 1, GM_SHAMISEN, volume=104, pan=38, reverb=38)
    trem = TrackBuilder("TremStrings", 2, GM_TREMOLO_STR, volume=86, pan=86, reverb=68)
    timp = TrackBuilder("Timpani", 3, GM_TIMPANI, volume=102, pan=56, reverb=55)
    taiko = TrackBuilder("Taiko", 4, GM_TAIKO, volume=108, pan=68, reverb=50)
    drums = TrackBuilder("Drums", 9, volume=106, reverb=36)

    roots = [37, 37, 35, 33, 37, 35, 33, 32]  # C#m C#m B A C#m B A G#
    for bar, r in enumerate(roots):
        b = bar * 4.0
        # Brass hits
        brass.chord(b, 1.4, [r + 24, r + 27, r + 31], vel=106)
        brass.chord(b + 1.5, 0.9, [r + 24, r + 27, r + 31], vel=96)
        brass.chord(b + 2.5, 1.3, [r + 24, r + 28, r + 31], vel=104)
        trem.chord(b, 3.85, [r + 12, r + 15, r + 19, r + 24], vel=82)
        # Fast shamisen 16th-ish ostinato
        for i in range(16):
            pat = [0, 7, 12, 7, 3, 7, 12, 10]
            shamisen.note(b + i * 0.25, 0.21, r + 24 + pat[i % 8], 96 if i % 4 == 0 else 72)
        # Timpani & Taiko war drums
        for i in range(4):
            timp.note(b + i, 0.45, r + 12 if i % 2 == 0 else r + 19, 102 if i == 0 else 86)
        taiko.note(b, 0.35, 43, 112)
        taiko.note(b + 0.75, 0.25, 43, 90)
        taiko.note(b + 1.5, 0.35, 45, 104)
        taiko.note(b + 2.0, 0.3, 43, 98)
        taiko.note(b + 3.0, 0.25, 48, 104)
        taiko.note(b + 3.5, 0.25, 50, 108)
        for i in range(8):
            drums.note(b + i * 0.5, 0.1, DR_KICK if i % 2 == 0 else DR_OHH, 108 if i % 2 == 0 else 66)
        drums.note(b + 1.0, 0.15, DR_SNARE, 108)
        drums.note(b + 3.0, 0.15, DR_SNARE, 110)
        if bar in (0, 4):
            drums.note(b, 0.4, DR_CRASH, 108)

    return make_midi(bpm, [brass, shamisen, trem, timp, taiko, drums], end_beat=32.0)


def compose_bgm_battle_endgame() -> MidiFile:
    """荘厳な最終戦「終末」(D minor, 112 BPM, 8 bars)."""
    bpm = 112
    choir = TrackBuilder("Choir", 0, GM_CHOIR, volume=92, pan=64, reverb=92)
    piano = TrackBuilder("GrandPiano", 1, GM_PIANO, volume=96, pan=48, reverb=68)
    cello = TrackBuilder("Cello", 2, GM_CELLO, volume=92, pan=74, reverb=72)
    contra = TrackBuilder("Contrabass", 3, GM_CONTRABASS, volume=94, pan=64, reverb=58)
    timp = TrackBuilder("Timpani", 4, GM_TIMPANI, volume=98, pan=56, reverb=68)
    bells = TrackBuilder("TubularBells", 5, GM_TUBULAR_BELLS, volume=86, pan=86, reverb=84)
    taiko = TrackBuilder("Taiko", 6, GM_TAIKO, volume=96, pan=64, reverb=64)

    prog = [
        (38, [50, 53, 57, 62]),  # Dm
        (34, [46, 50, 53, 58]),  # Bb
        (31, [43, 46, 50, 55]),  # Gm
        (33, [45, 49, 52, 57]),  # A
        (38, [50, 53, 57, 62]),  # Dm
        (36, [48, 52, 55, 60]),  # C
        (34, [46, 50, 53, 58]),  # Bb
        (33, [45, 49, 52, 57]),  # A
    ]
    for bar, (root, ch) in enumerate(prog):
        b = bar * 4.0
        choir.chord(b, 3.9, [n + 12 for n in ch], vel=76 if bar < 4 else 88)
        contra.note(b, 3.85, root, 92)
        cello.note(b, 2.0, ch[0], 86)
        cello.note(b + 2.0, 1.9, ch[2], 82)
        piano.pedal(b, b + 3.9)
        piano.arp(b, 0.25, ch + [n + 12 for n in ch] + [n + 12 for n in reversed(ch)], vel=74)
        bells.note(b, 3.2, ch[3] + 12, 82 if bar % 2 == 0 else 68)
        timp.note(b, 0.6, root + 12, 96)
        timp.note(b + 2.0, 0.6, root + 12, 82)
        taiko.note(b, 0.5, 43, 94)
        taiko.note(b + 1.5, 0.4, 43, 76)
        taiko.note(b + 3.0, 0.4, 45, 86)

    return make_midi(bpm, [choir, piano, cello, contra, timp, bells, taiko], end_beat=32.0)


def compose_bgm_override_shining_star() -> MidiFile:
    """爽快で煌びやかな「輝星」BGM (A major, 152 BPM, 8 bars)."""
    bpm = 152
    lead = TrackBuilder("SquareLead", 0, GM_SAW_LEAD, volume=92, pan=64, reverb=54)
    piano = TrackBuilder("BrightPiano", 1, GM_BRIGHT_PIANO, volume=92, pan=44, reverb=42)
    celesta = TrackBuilder("Celesta", 2, GM_CELESTA, volume=86, pan=86, reverb=68)
    gtr = TrackBuilder("CleanGtr", 3, GM_CLEAN_GTR, volume=80, pan=34, reverb=40)
    bass = TrackBuilder("SynthBass", 4, GM_SYNTH_BASS, volume=102, pan=64, reverb=22)
    drums = TrackBuilder("Drums", 9, volume=98, reverb=32)

    prog = [
        (45, [57, 61, 64]),  # A
        (40, [52, 56, 59]),  # E
        (42, [54, 57, 61]),  # F#m
        (38, [50, 54, 57]),  # D
        (45, [57, 61, 64]),  # A
        (40, [52, 56, 59]),  # E
        (38, [50, 54, 57]),  # D
        (40, [52, 56, 59]),  # E
    ]
    mel = [
        [76, 73, 76, 81, 80, 76, 73, 76],
        [76, 71, 76, 80, 78, 76, 71, 73],
        [73, 76, 78, 81, 80, 78, 76, 73],
        [74, 78, 81, 85, 81, 78, 76, 74],
        [76, 81, 85, 83, 81, 76, 73, 76],
        [80, 76, 71, 76, 80, 83, 80, 76],
        [74, 78, 81, 85, 83, 81, 78, 76],
        [80, 83, 85, 88, 85, 83, 80, 76],
    ]
    for bar, (r, ch) in enumerate(prog):
        b = bar * 4.0
        for i in range(8):
            bass.note(b + i * 0.5, 0.42, r + (12 if i % 2 == 1 else 0), 96)
            lead.note(b + i * 0.5, 0.42, mel[bar][i], 96 if i in (0, 3, 6) else 82)
            celesta.note(b + i * 0.5, 0.35, mel[bar][i] + 12 if i % 2 == 0 else ch[i % 3] + 24, 68)
            piano.chord(b + i * 0.5, 0.36, [n + 12 for n in ch], vel=72 if i % 2 == 0 else 58)
        gtr.arp(b, 0.5, [ch[0] + 12, ch[1] + 12, ch[2] + 12, ch[1] + 12] * 2, vel=68)
        for i in range(8):
            drums.note(b + i * 0.5, 0.1, DR_OHH if i % 2 == 1 else DR_CHH, 74)
        drums.note(b, 0.15, DR_KICK, 108)
        drums.note(b + 1.0, 0.15, DR_SNARE, 98)
        drums.note(b + 2.0, 0.15, DR_KICK, 104)
        drums.note(b + 3.0, 0.15, DR_SNARE, 102)
        if bar in (0, 4):
            drums.note(b, 0.35, DR_CRASH, 94)

    return make_midi(bpm, [lead, piano, celesta, gtr, bass, drums], end_beat=32.0)


def compose_bgm_override_hoshi_mari() -> MidiFile:
    """アップテンポ・ファンタジー「星鞠」BGM (F major, 160 BPM, 8 bars)."""
    bpm = 160
    glock = TrackBuilder("Glockenspiel", 0, GM_GLOCK, volume=92, pan=78, reverb=62)
    flute = TrackBuilder("Flute", 1, GM_FLUTE, volume=96, pan=50, reverb=58)
    pizz = TrackBuilder("Pizzicato", 2, GM_PIZZ_STR, volume=90, pan=40, reverb=45)
    harpsi = TrackBuilder("Harpsichord", 3, GM_HARPSICHORD, volume=76, pan=88, reverb=48)
    strings = TrackBuilder("Strings", 4, GM_STRINGS, volume=70, pan=64, reverb=68)
    bass = TrackBuilder("Bass", 5, GM_FINGER_BASS, volume=96, pan=64, reverb=22)
    drums = TrackBuilder("Drums", 9, volume=86, reverb=34)

    prog = [
        (41, [53, 57, 60]),  # F
        (48, [60, 64, 67]),  # C
        (46, [58, 62, 65]),  # Bb
        (48, [60, 64, 67]),  # C
        (41, [53, 57, 60]),  # F
        (45, [57, 60, 64]),  # Am
        (46, [58, 62, 65]),  # Bb
        (48, [60, 64, 67]),  # C
    ]
    for bar, (r, ch) in enumerate(prog):
        b = bar * 4.0
        strings.chord(b, 3.85, [n + 12 for n in ch], vel=62)
        for i in range(4):
            bass.note(b + i, 0.45, r + (7 if i == 2 else 0), 92)
            pizz.chord(b + i + 0.5, 0.25, [n + 12 for n in ch], vel=76)
        arp_notes = ch + [ch[2] + 12, ch[1] + 12, ch[0] + 12, ch[1] + 12, ch[2] + 12]
        harpsi.arp(b, 0.5, [n + 12 for n in arp_notes], vel=68)
        glock.arp(b, 0.5, [n + 24 for n in arp_notes], vel=72)
        flute_line = [ch[0] + 24, ch[1] + 24, ch[2] + 24, ch[0] + 36, ch[2] + 24, ch[1] + 24]
        flute.note(b, 0.75, flute_line[0], 92)
        flute.note(b + 0.75, 0.75, flute_line[1], 88)
        flute.note(b + 1.5, 0.5, flute_line[2], 90)
        flute.note(b + 2.0, 1.0, flute_line[3], 96)
        flute.note(b + 3.0, 0.5, flute_line[4], 88)
        flute.note(b + 3.5, 0.5, flute_line[5], 84)
        for i in range(8):
            drums.note(b + i * 0.5, 0.1, DR_TAMB if i % 2 == 1 else DR_CHH, 68)
        drums.note(b, 0.15, DR_KICK, 96)
        drums.note(b + 1.0, 0.15, DR_SNARE, 82)
        drums.note(b + 2.0, 0.15, DR_KICK, 92)
        drums.note(b + 3.0, 0.15, DR_SNARE, 86)

    return make_midi(bpm, [glock, flute, pizz, harpsi, strings, bass, drums], end_beat=32.0)


def compose_bgm_override_hope() -> MidiFile:
    """劇的逆転ヒーローテーマ「希望」 (C major -> D major uplift, 138 BPM, 8 bars)."""
    bpm = 138
    horn = TrackBuilder("FrenchHorn", 0, GM_FRENCH_HORN, volume=102, pan=48, reverb=72)
    trumpet = TrackBuilder("Trumpet", 1, GM_TRUMPET, volume=96, pan=74, reverb=62)
    strings = TrackBuilder("Strings", 2, GM_STRINGS, volume=90, pan=64, reverb=74)
    piano = TrackBuilder("Piano", 3, GM_PIANO, volume=86, pan=36, reverb=54)
    timp = TrackBuilder("Timpani", 4, GM_TIMPANI, volume=100, pan=60, reverb=62)
    taiko = TrackBuilder("Taiko", 5, GM_TAIKO, volume=102, pan=68, reverb=54)
    drums = TrackBuilder("Drums", 9, volume=96, reverb=42)

    prog = [
        (48, [60, 64, 67]),  # C
        (43, [55, 59, 62]),  # G
        (45, [57, 60, 64]),  # Am
        (41, [53, 57, 60]),  # F
        (50, [62, 66, 69]),  # D (key lift!)
        (45, [57, 61, 64]),  # A
        (47, [59, 62, 66]),  # Bm
        (43, [55, 59, 62]),  # G
    ]
    hero_mel = [
        [(0.0, 1.0, 72), (1.0, 0.5, 74), (1.5, 0.5, 76), (2.0, 2.0, 79)],
        [(0.0, 1.5, 74), (1.5, 0.5, 76), (2.0, 2.0, 79)],
        [(0.0, 1.0, 81), (1.0, 1.0, 79), (2.0, 1.0, 76), (3.0, 1.0, 72)],
        [(0.0, 2.0, 77), (2.0, 1.0, 76), (3.0, 1.0, 74)],
        [(0.0, 1.0, 74), (1.0, 0.5, 76), (1.5, 0.5, 78), (2.0, 2.0, 81)],
        [(0.0, 1.5, 76), (1.5, 0.5, 78), (2.0, 2.0, 81)],
        [(0.0, 1.0, 83), (1.0, 1.0, 81), (2.0, 1.0, 78), (3.0, 1.0, 74)],
        [(0.0, 2.0, 79), (2.0, 2.0, 81)],
    ]
    for bar, (r, ch) in enumerate(prog):
        b = bar * 4.0
        strings.chord(b, 3.88, [n + 12 for n in ch], vel=82 if bar < 4 else 94)
        horn.chord(b, 1.9, ch, vel=88)
        horn.chord(b + 2.0, 1.9, ch, vel=94)
        piano.pedal(b, b + 3.85)
        piano.arp(b, 0.5, [n for n in ch] + [n + 12 for n in ch] + [ch[1] + 12, ch[0] + 12], vel=76)
        for off, dur, pitch in hero_mel[bar]:
            trumpet.note(b + off, dur * 0.94, pitch, 102 if bar >= 4 else 92)
        timp.note(b, 0.6, r, 98)
        timp.note(b + 2.0, 0.6, r + 7, 90)
        taiko.note(b, 0.4, 45, 98)
        taiko.note(b + 1.5, 0.35, 45, 82)
        taiko.note(b + 2.5, 0.35, 48, 92)
        for i in range(8):
            drums.note(b + i * 0.5, 0.1, DR_RIDE if bar >= 4 else DR_CHH, 74)
        drums.note(b, 0.15, DR_KICK, 106)
        drums.note(b + 1.0, 0.15, DR_SNARE, 96)
        drums.note(b + 2.0, 0.15, DR_KICK, 104)
        drums.note(b + 3.0, 0.15, DR_SNARE, 104)
        if bar in (0, 4):
            drums.note(b, 0.5, DR_CRASH, 108)

    return make_midi(bpm, [horn, trumpet, strings, piano, timp, taiko, drums], end_beat=32.0)


def compose_bgm_victory() -> MidiFile:
    """短尺勝利ファンファーレ (~4.2s, 136 BPM)."""
    bpm = 136
    brass = TrackBuilder("Brass", 0, GM_BRASS, volume=106, pan=64, reverb=68)
    trumpet = TrackBuilder("Trumpet", 1, GM_TRUMPET, volume=104, pan=74, reverb=62)
    koto = TrackBuilder("Koto", 2, GM_KOTO, volume=96, pan=44, reverb=65)
    timp = TrackBuilder("Timpani", 3, GM_TIMPANI, volume=104, pan=56, reverb=60)
    drums = TrackBuilder("Drums", 9, volume=100, reverb=45)

    # Classic victorious fanfare
    trumpet.note(0.0, 0.32, 74, 102)
    trumpet.note(0.35, 0.32, 74, 100)
    trumpet.note(0.7, 0.32, 74, 104)
    trumpet.note(1.05, 1.05, 78, 110)
    trumpet.note(2.15, 0.65, 76, 104)
    trumpet.note(2.85, 0.65, 79, 108)
    trumpet.note(3.55, 4.2, 81, 112)

    brass.chord(0.0, 0.9, [50, 57, 62], vel=96)
    brass.chord(1.05, 1.0, [54, 57, 62], vel=102)
    brass.chord(2.15, 0.65, [52, 55, 59], vel=96)
    brass.chord(2.85, 0.65, [55, 59, 62], vel=102)
    brass.chord(3.55, 4.2, [50, 57, 62, 66, 69], vel=110)

    koto.arp(0.0, 0.12, [62, 66, 69, 74, 78, 81, 86], vel=92)
    koto.arp(3.55, 0.08, [62, 66, 69, 74, 78, 81, 86, 90], vel=96)

    timp.note(0.0, 0.4, 38, 100)
    timp.note(1.05, 0.5, 45, 102)
    timp.note(3.55, 1.5, 38, 112)
    drums.note(0.0, 0.3, DR_SNARE, 88)
    drums.note(1.05, 0.4, DR_CRASH, 98)
    drums.note(3.55, 0.8, DR_CRASH, 112)
    drums.note(3.55, 0.4, DR_KICK, 110)

    return make_midi(bpm, [brass, trumpet, koto, timp, drums], end_beat=8.5)


def compose_bgm_defeat() -> MidiFile:
    """短尺敗北ジングル (~4.5s, 82 BPM)."""
    bpm = 82
    strings = TrackBuilder("LowStrings", 0, GM_WARM_STR, volume=96, pan=64, reverb=84)
    cello = TrackBuilder("Cello", 1, GM_CELLO, volume=98, pan=52, reverb=78)
    shaku = TrackBuilder("Shakuhachi", 2, GM_SHAKUHACHI, volume=92, pan=74, reverb=86)
    taiko = TrackBuilder("Taiko", 3, GM_TAIKO, volume=102, pan=64, reverb=72)
    timp = TrackBuilder("Timpani", 4, GM_TIMPANI, volume=104, pan=56, reverb=70)

    strings.chord(0.0, 1.8, [50, 53, 57], vel=86)
    strings.chord(1.85, 1.8, [46, 50, 53], vel=80)
    strings.chord(3.7, 2.5, [45, 48, 52, 57], vel=72)

    cello.note(0.0, 1.75, 50, 92)
    cello.note(1.85, 1.75, 46, 86)
    cello.note(3.7, 2.4, 45, 80)

    shaku.note(0.2, 1.2, 69, 86)
    shaku.note(1.5, 1.0, 65, 82)
    shaku.note(2.6, 1.0, 62, 76)
    shaku.note(3.7, 2.2, 57, 72)

    taiko.note(0.0, 1.0, 41, 102)
    taiko.note(3.7, 1.8, 38, 96)

    timp.note(0.0, 0.85, 38, 104)
    timp.note(1.85, 0.75, 34, 96)
    timp.note(3.7, 1.6, 33, 106)

    return make_midi(bpm, [strings, cello, shaku, taiko, timp], end_beat=6.2)


def compose_bgm_credits() -> MidiFile:
    """感動的な和風エンディング曲「完全制覇」 (G major, 92 BPM, 8 bars)."""
    bpm = 92
    piano = TrackBuilder("GrandPiano", 0, GM_PIANO, volume=96, pan=48, reverb=76)
    koto = TrackBuilder("Koto", 1, GM_KOTO, volume=88, pan=84, reverb=74)
    shaku = TrackBuilder("Shakuhachi", 2, GM_SHAKUHACHI, volume=94, pan=64, reverb=84)
    strings = TrackBuilder("WarmStrings", 3, GM_WARM_STR, volume=78, pan=64, reverb=88)
    harp = TrackBuilder("Harp", 4, GM_HARP, volume=76, pan=36, reverb=78)

    prog = [
        [43, 50, 55, 59],  # G
        [42, 50, 54, 57],  # D/F#
        [40, 47, 52, 55],  # Em
        [38, 45, 50, 55],  # G/D
        [36, 48, 52, 55],  # C
        [43, 47, 50, 55],  # G/B
        [45, 48, 52, 55],  # Am7
        [38, 45, 50, 54],  # D
    ]
    mel = [
        (0.0, 1.5, 79), (1.5, 0.5, 78), (2.0, 2.0, 76),
        (4.0, 1.5, 74), (5.5, 0.5, 76), (6.0, 2.0, 78),
        (8.0, 1.5, 79), (9.5, 0.5, 81), (10.0, 2.0, 83),
        (12.0, 3.5, 79),
        (16.0, 1.5, 76), (17.5, 0.5, 79), (18.0, 2.0, 81),
        (20.0, 1.5, 79), (21.5, 0.5, 76), (22.0, 2.0, 74),
        (24.0, 1.0, 72), (25.0, 1.0, 74), (26.0, 2.0, 76),
        (28.0, 3.8, 74),
    ]
    for bar, ch in enumerate(prog):
        b = bar * 4.0
        piano.pedal(b, b + 3.9)
        piano.chord(b, 3.8, ch, vel=68)
        piano.arp(b + 0.5, 0.5, [ch[2] + 12, ch[1] + 12, ch[3] + 12, ch[2] + 12, ch[1] + 12, ch[0] + 12], vel=62)
        strings.chord(b, 3.9, [n + 12 for n in ch[1:]], vel=66 if bar < 4 else 78)
        harp.arp(b, 0.5, [n + 12 for n in ch] + [n + 24 for n in ch], vel=58)
        koto.note(b + 0.0, 0.8, ch[2] + 12, 74)
        koto.note(b + 2.0, 0.8, ch[3] + 12, 72)

    for s, d, p in mel:
        shaku.note(s, d * 0.96, p, 88)

    return make_midi(bpm, [piano, koto, shaku, strings, harp], end_beat=32.0)


# ---------------------------------------------------------------------------
# SE Compositions (12 short multi-track MIDI sound effects)
# ---------------------------------------------------------------------------

def compose_se_fusuma_open() -> MidiFile:
    wood = TrackBuilder("Wood", 0, GM_WOODBLOCK, volume=110, reverb=32)
    taiko = TrackBuilder("Taiko", 1, GM_TAIKO, volume=106, reverb=45)
    shaku = TrackBuilder("Breath", 2, GM_SHAKUHACHI, volume=92, reverb=62)
    wood.note(0.0, 0.08, 74, 112)
    for i in range(10):
        wood.note(0.08 + i * 0.09, 0.06, 52 + i, 58 + i * 4)
    taiko.note(0.0, 0.35, 48, 96)
    taiko.note(0.65, 0.5, 43, 108)
    shaku.pitch_bend(0.0, -2400)
    shaku.note(0.05, 0.9, 62, 82)
    for step in range(1, 10):
        shaku.pitch_bend(0.05 + step * 0.08, -2400 + step * 320)
    shaku.pitch_bend(0.95, 0)
    return make_midi(120, [wood, taiko, shaku], end_beat=2.0)


def compose_se_select() -> MidiFile:
    koto = TrackBuilder("Koto", 0, GM_KOTO, volume=112, reverb=28)
    glock = TrackBuilder("Glockenspiel", 1, GM_GLOCK, volume=96, reverb=36)
    wood = TrackBuilder("Wood", 2, GM_WOODBLOCK, volume=92, reverb=20)
    koto.note(0.0, 0.22, 81, 108)
    koto.note(0.04, 0.18, 86, 86)
    glock.note(0.0, 0.24, 93, 94)
    wood.note(0.0, 0.06, 84, 88)
    return make_midi(120, [koto, glock, wood], end_beat=0.6)


def compose_se_move() -> MidiFile:
    """将棋駒のパチッとした打音 (Woodblock + Rimshot + Taiko)."""
    wood = TrackBuilder("Wood", 0, GM_WOODBLOCK, volume=120, reverb=16)
    taiko = TrackBuilder("Taiko", 1, GM_TAIKO, volume=110, reverb=12)
    drums = TrackBuilder("Clack", 9, volume=118, reverb=14)
    wood.note(0.0, 0.06, 78, 126)
    wood.note(0.015, 0.07, 66, 112)
    taiko.note(0.0, 0.08, 60, 114)
    drums.note(0.0, 0.06, DR_HI_WOOD, 124)
    drums.note(0.008, 0.06, DR_CLAVES, 116)
    drums.note(0.012, 0.06, DR_RIM, 118)
    return make_midi(120, [wood, taiko, drums], end_beat=0.5)


def compose_se_attack_hit() -> MidiFile:
    hit = TrackBuilder("OrchHit", 0, GM_ORCH_HIT, volume=118, reverb=32)
    taiko = TrackBuilder("Taiko", 1, GM_TAIKO, volume=116, reverb=30)
    koto = TrackBuilder("Koto", 2, GM_KOTO, volume=102, reverb=26)
    drums = TrackBuilder("Drums", 9, volume=114, reverb=28)
    hit.note(0.0, 0.28, 55, 118)
    taiko.note(0.0, 0.22, 43, 120)
    koto.chord(0.0, 0.18, [74, 81, 86], vel=106, strum=0.015)
    drums.note(0.0, 0.14, DR_SNARE, 124)
    drums.note(0.0, 0.16, DR_KICK, 116)
    drums.note(0.0, 0.28, DR_CRASH, 86)
    return make_midi(120, [hit, taiko, koto, drums], end_beat=0.8)


def compose_se_destroy() -> MidiFile:
    taiko = TrackBuilder("Taiko", 0, GM_TAIKO, volume=122, reverb=50)
    timp = TrackBuilder("Timpani", 1, GM_TIMPANI, volume=118, reverb=48)
    drums = TrackBuilder("Boom", 9, volume=120, reverb=42)
    taiko.note(0.0, 0.55, 36, 126)
    taiko.note(0.08, 0.45, 41, 112)
    timp.note(0.0, 0.65, 36, 120)
    drums.note(0.0, 0.25, DR_KICK, 126)
    drums.note(0.0, 0.55, DR_CRASH, 114)
    drums.note(0.05, 0.2, DR_LOW_TOM, 116)
    drums.note(0.14, 0.22, DR_SNARE, 108)
    return make_midi(120, [taiko, timp, drums], end_beat=1.4)


def compose_se_beam_fire() -> MidiFile:
    sbrass = TrackBuilder("SynthBrass", 0, GM_SYNTH_BRASS, volume=120, reverb=58)
    atm = TrackBuilder("Atmos", 1, GM_ATMOSPHERE, volume=106, reverb=78)
    hit = TrackBuilder("OrchHit", 2, GM_ORCH_HIT, volume=116, reverb=42)
    timp = TrackBuilder("Timpani", 3, GM_TIMPANI, volume=116, reverb=55)
    drums = TrackBuilder("Cymbal", 9, volume=110, reverb=48)
    hit.note(0.0, 0.45, 50, 122)
    sbrass.chord(0.0, 1.05, [50, 57, 62, 69, 74], vel=118)
    atm.chord(0.0, 1.15, [62, 69, 74, 81], vel=106)
    timp.note(0.0, 0.65, 38, 122)
    timp.note(0.25, 0.55, 38, 102)
    drums.note(0.0, 0.9, DR_CRASH, 116)
    drums.note(0.0, 0.25, DR_KICK, 120)
    return make_midi(120, [sbrass, atm, hit, timp, drums], end_beat=2.0)


def compose_se_promote() -> MidiFile:
    koto = TrackBuilder("Koto", 0, GM_KOTO, volume=110, reverb=48)
    bells = TrackBuilder("Bells", 1, GM_TUBULAR_BELLS, volume=98, reverb=62)
    cel = TrackBuilder("Celesta", 2, GM_CELESTA, volume=106, reverb=64)
    koto.arp(0.0, 0.08, [62, 66, 69, 74, 78, 86], vel=104)
    cel.arp(0.06, 0.09, [74, 78, 81, 86, 90], vel=98)
    bells.note(0.32, 0.9, 74, 108)
    return make_midi(120, [koto, bells, cel], end_beat=1.6)


def compose_se_transform() -> MidiFile:
    harp = TrackBuilder("Harp", 0, GM_HARP, volume=108, reverb=68)
    cel = TrackBuilder("Celesta", 1, GM_CELESTA, volume=100, reverb=72)
    harp.arp(0.0, 0.07, [60, 64, 67, 71, 74, 79, 83], vel=96)
    cel.arp(0.08, 0.08, [72, 76, 79, 84], vel=90)
    return make_midi(120, [harp, cel], end_beat=1.3)


def compose_se_guts() -> MidiFile:
    brass = TrackBuilder("Brass", 0, GM_BRASS, volume=120, reverb=54)
    timp = TrackBuilder("Timpani", 1, GM_TIMPANI, volume=116, reverb=48)
    bells = TrackBuilder("Bells", 2, GM_TUBULAR_BELLS, volume=94, reverb=64)
    brass.chord(0.0, 0.72, [45, 52, 57, 64], vel=118)
    timp.note(0.0, 0.5, 45, 118)
    bells.note(0.05, 0.8, 69, 102)
    return make_midi(120, [brass, timp, bells], end_beat=1.4)


def compose_se_evade() -> MidiFile:
    flute = TrackBuilder("Flute", 0, GM_FLUTE, volume=106, reverb=44)
    harp = TrackBuilder("Harp", 1, GM_HARP, volume=104, reverb=48)
    shaku = TrackBuilder("Shaku", 2, GM_SHAKUHACHI, volume=90, reverb=48)
    for i, p in enumerate([72, 76, 79, 84, 88]):
        flute.note(i * 0.05, 0.08, p, 92 + i * 5)
    harp.arp(0.0, 0.04, [67, 72, 76, 79, 84, 88, 91], vel=100, dur_ratio=0.95)
    shaku.note(0.0, 0.28, 79, 88)
    return make_midi(120, [flute, harp, shaku], end_beat=0.8)


def compose_se_warning() -> MidiFile:
    bells = TrackBuilder("Bells", 0, GM_TUBULAR_BELLS, volume=112, reverb=62)
    timp = TrackBuilder("Timpani", 1, GM_TIMPANI, volume=112, reverb=52)
    drums = TrackBuilder("Agogo", 9, volume=106, reverb=40)
    bells.note(0.0, 0.35, 73, 110)
    bells.note(0.32, 0.48, 70, 114)
    timp.note(0.0, 0.35, 45, 110)
    timp.note(0.32, 0.45, 42, 116)
    drums.note(0.0, 0.14, DR_AGOGO_HI, 108)
    drums.note(0.32, 0.16, DR_AGOGO_LO, 112)
    return make_midi(120, [bells, timp, drums], end_beat=1.2)


def compose_se_blocked() -> MidiFile:
    wood = TrackBuilder("Wood", 0, GM_WOODBLOCK, volume=118, reverb=18)
    drums = TrackBuilder("LowWood", 9, volume=118, reverb=18)
    wood.note(0.0, 0.11, 52, 118)
    wood.note(0.16, 0.14, 48, 122)
    drums.note(0.0, 0.08, DR_LO_WOOD, 118)
    drums.note(0.16, 0.09, DR_LO_WOOD, 122)
    return make_midi(120, [wood, drums], end_beat=0.7)


# Slot registry: (slot_id, is_bgm, composer_fn)
SLOTS: List[Tuple[str, bool, Callable[[], MidiFile]]] = [
    # BGM (11)
    ("bgm_title", True, compose_bgm_title),
    ("bgm_battle_early", True, compose_bgm_battle_early),
    ("bgm_battle_mid", True, compose_bgm_battle_mid),
    ("bgm_battle_boss", True, compose_bgm_battle_boss),
    ("bgm_battle_endgame", True, compose_bgm_battle_endgame),
    ("bgm_override_shining_star", True, compose_bgm_override_shining_star),
    ("bgm_override_hoshi_mari", True, compose_bgm_override_hoshi_mari),
    ("bgm_override_hope", True, compose_bgm_override_hope),
    ("bgm_victory", True, compose_bgm_victory),
    ("bgm_defeat", True, compose_bgm_defeat),
    ("bgm_credits", True, compose_bgm_credits),
    # SE (12)
    ("se_fusuma_open", False, compose_se_fusuma_open),
    ("se_select", False, compose_se_select),
    ("se_move", False, compose_se_move),
    ("se_attack_hit", False, compose_se_attack_hit),
    ("se_destroy", False, compose_se_destroy),
    ("se_beam_fire", False, compose_se_beam_fire),
    ("se_promote", False, compose_se_promote),
    ("se_transform", False, compose_se_transform),
    ("se_guts", False, compose_se_guts),
    ("se_evade", False, compose_se_evade),
    ("se_warning", False, compose_se_warning),
    ("se_blocked", False, compose_se_blocked),
]


# ---------------------------------------------------------------------------
# Tool Resolution & Rendering Pipeline
# ---------------------------------------------------------------------------

def resolve_fluidsynth() -> Optional[Path]:
    found = shutil.which("fluidsynth")
    if found:
        return Path(found)
    for cand in DEFAULT_FLUIDSYNTHS:
        if cand.is_file():
            return cand
    return None


def resolve_ffmpeg() -> Optional[Path]:
    found = shutil.which("ffmpeg")
    return Path(found) if found else None


def resolve_ffprobe() -> Optional[Path]:
    found = shutil.which("ffprobe")
    return Path(found) if found else None


def resolve_soundfont(explicit: Optional[str]) -> Optional[Path]:
    if explicit:
        p = Path(explicit)
        if p.is_file():
            return p
        return None
    env_sf = os.environ.get("SOUNDFONT_PATH")
    if env_sf and Path(env_sf).is_file():
        return Path(env_sf)
    for cand in DEFAULT_SOUNDFONTS:
        if cand.is_file():
            return cand
    return None


def detect_max_volume_db(ffmpeg: Path, audio_path: Path) -> Optional[float]:
    proc = subprocess.run(
        [
            str(ffmpeg),
            "-hide_banner",
            "-i", str(audio_path),
            "-af", "volumedetect",
            "-f", "null",
            "-",
        ],
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    m = re.search(r"max_volume:\s*([-\d.]+)\s*dB", proc.stderr)
    return float(m.group(1)) if m else None


def render_slot(
    slot_id: str,
    is_bgm: bool,
    composer: Callable[[], MidiFile],
    fluidsynth: Path,
    ffmpeg: Path,
    soundfont: Path,
    tmp_dir: Path,
) -> None:
    midi_path = MIDI_DIR / f"{slot_id}.mid"
    wav_path = tmp_dir / f"{slot_id}.wav"
    mp3_path = OUT_DIR / f"{slot_id}.mp3"

    # Stage A: Save multi-track Standard MIDI
    mid = composer()
    mid.save(str(midi_path))

    # Stage B: Render 44.1 kHz WAV via FluidSynth + GM SoundFont
    fs_cmd = [
        str(fluidsynth),
        "-ni",
        "-F", str(wav_path),
        "-r", "44100",
        "-g", "0.85",
        str(soundfont),
        str(midi_path),
    ]
    res = subprocess.run(fs_cmd, capture_output=True, text=True, encoding="utf-8", errors="replace")
    if res.returncode != 0 or not wav_path.is_file() or wav_path.stat().st_size < 1000:
        raise RuntimeError(
            f"FluidSynth failed for {slot_id} (rc={res.returncode}): {res.stderr.strip()}"
        )

    # Stage C: Master & convert WAV -> 192kbps MP3 with loudnorm + clean tail trimming
    # Keep BGM loops tight (exact musical end) and SE clips snappy (no 30s reverb tails).
    se_max_durs = {
        "se_fusuma_open": 1.35,
        "se_select": 0.40,
        "se_move": 0.30,
        "se_attack_hit": 0.55,
        "se_destroy": 1.10,
        "se_beam_fire": 1.25,
        "se_promote": 1.05,
        "se_transform": 0.90,
        "se_guts": 0.95,
        "se_evade": 0.55,
        "se_warning": 0.90,
        "se_blocked": 0.60,
    }
    if is_bgm:
        if slot_id in ("bgm_victory", "bgm_defeat"):
            fade_dur = 0.6
            max_dur = 4.6
            fade_start = max_dur - fade_dur
            af = (
                f"silenceremove=start_periods=1:start_silence=0.02:start_threshold=-55dB,"
                f"atrim=0:{max_dur:.2f},afade=t=out:st={fade_start:.2f}:d={fade_dur:.2f},"
                f"loudnorm=I=-16:TP=-1.5:LRA=11"
            )
        else:
            # Trim long trailing reverb silence while preserving exact musical length
            af = (
                "silenceremove=start_periods=1:start_silence=0.02:start_threshold=-55dB,"
                "areverse,silenceremove=start_periods=1:start_silence=0.15:start_threshold=-42dB,areverse,"
                "loudnorm=I=-16:TP=-1.5:LRA=11"
            )
    else:
        max_dur = se_max_durs.get(slot_id, 0.9)
        fade_dur = min(0.18, max_dur * 0.25)
        fade_start = max(0.05, max_dur - fade_dur)
        af = (
            f"silenceremove=start_periods=1:start_silence=0.005:start_threshold=-55dB,"
            f"atrim=0:{max_dur:.2f},afade=t=out:st={fade_start:.2f}:d={fade_dur:.2f},"
            f"loudnorm=I=-14:TP=-1.5:LRA=11"
        )

    ff_cmd = [
        str(ffmpeg),
        "-y",
        "-hide_banner",
        "-loglevel", "error",
        "-i", str(wav_path),
        "-af", af,
        "-codec:a", "libmp3lame",
        "-b:a", "192k",
        "-ar", "44100",
        "-ac", "2",
        str(mp3_path),
    ]
    ff_res = subprocess.run(ff_cmd, capture_output=True, text=True, encoding="utf-8", errors="replace")
    if ff_res.returncode != 0 or not mp3_path.is_file():
        raise RuntimeError(f"ffmpeg failed for {slot_id}: {ff_res.stderr.strip()}")

    # Very short SE clips can sometimes be attenuated too aggressively by loudnorm.
    max_db = detect_max_volume_db(ffmpeg, mp3_path)
    if max_db is None or max_db < -24.0:
        raw_db = detect_max_volume_db(ffmpeg, wav_path)
        gain_db = 0.0 if raw_db is None else min(18.0, -1.5 - raw_db)
        if is_bgm:
            fallback_af = f"silenceremove=start_periods=1:start_silence=0.02:start_threshold=-55dB,volume={gain_db:.2f}dB,alimiter=limit=0.89"
        else:
            max_dur = se_max_durs.get(slot_id, 0.9)
            fade_dur = min(0.18, max_dur * 0.25)
            fade_start = max(0.05, max_dur - fade_dur)
            fallback_af = (
                f"silenceremove=start_periods=1:start_silence=0.005:start_threshold=-55dB,"
                f"atrim=0:{max_dur:.2f},afade=t=out:st={fade_start:.2f}:d={fade_dur:.2f},"
                f"volume={gain_db:.2f}dB,alimiter=limit=0.89"
            )
        subprocess.run(
            [
                str(ffmpeg),
                "-y",
                "-hide_banner",
                "-loglevel", "error",
                "-i", str(wav_path),
                "-af", fallback_af,
                "-codec:a", "libmp3lame",
                "-b:a", "192k",
                "-ar", "44100",
                "-ac", "2",
                str(mp3_path),
            ],
            check=True,
        )


def verify_all(ffmpeg: Optional[Path], ffprobe: Optional[Path]) -> int:
    errors: List[str] = []
    for slot_id, is_bgm, _ in SLOTS:
        midi_path = MIDI_DIR / f"{slot_id}.mid"
        mp3_path = OUT_DIR / f"{slot_id}.mp3"
        if not midi_path.is_file() or midi_path.stat().st_size < 100:
            errors.append(f"Missing/tiny MIDI: {midi_path}")
        if not mp3_path.is_file() or mp3_path.stat().st_size < 2048:
            errors.append(f"Missing/tiny MP3: {mp3_path}")
            continue
        if ffprobe is not None:
            pr = subprocess.run(
                [
                    str(ffprobe),
                    "-v", "error",
                    "-show_entries", "format=format_name,duration,bit_rate",
                    "-of", "default=noprint_wrappers=1",
                    str(mp3_path),
                ],
                capture_output=True,
                text=True,
                encoding="utf-8",
                errors="replace",
            )
            if pr.returncode != 0 or "mp3" not in pr.stdout:
                errors.append(f"Invalid MP3 format for {slot_id}: {pr.stdout} {pr.stderr}")
        if ffmpeg is not None:
            max_db = detect_max_volume_db(ffmpeg, mp3_path)
            if max_db is None or max_db < -35.0:
                errors.append(f"Silent/low volume MP3 for {slot_id}: max_volume={max_db} dB")
        kind = "BGM" if is_bgm else "SE "
        print(f"  [OK] {kind} {slot_id}: midi={midi_path.stat().st_size}B mp3={mp3_path.stat().st_size}B")

    if errors:
        print("\n[ERROR] Verification failed:", file=sys.stderr)
        for e in errors:
            print(f"  - {e}", file=sys.stderr)
        return 1
    print(f"\n[OK] Verified all {len(SLOTS)} MIDI -> MP3 audio slots (errors=0)")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Generate ShogiLike BGM/SE via MIDI -> FluidSynth -> FFmpeg MP3.")
    parser.add_argument("--soundfont", help="Path to GM SoundFont (.sf2)")
    parser.add_argument("--check", action="store_true", help="Verify existing .mid/.mp3 assets without regenerating")
    args = parser.parse_args()

    ffmpeg = resolve_ffmpeg()
    ffprobe = resolve_ffprobe()

    if args.check:
        return verify_all(ffmpeg, ffprobe)

    fluidsynth = resolve_fluidsynth()
    soundfont = resolve_soundfont(args.soundfont)

    if fluidsynth is None:
        print("[ERROR] FluidSynth executable not found.", file=sys.stderr)
        return 1
    if ffmpeg is None:
        print("[ERROR] ffmpeg executable not found.", file=sys.stderr)
        return 1
    if soundfont is None:
        print("[ERROR] GM SoundFont (.sf2) not found. Specify --soundfont or SOUNDFONT_PATH.", file=sys.stderr)
        return 1

    print(f"Using FluidSynth : {fluidsynth}")
    print(f"Using SoundFont  : {soundfont}")
    print(f"Using ffmpeg     : {ffmpeg}")

    MIDI_DIR.mkdir(parents=True, exist_ok=True)
    OUT_DIR.mkdir(parents=True, exist_ok=True)

    with tempfile.TemporaryDirectory(prefix="shogilike_midi_") as tmp_str:
        tmp_dir = Path(tmp_str)
        for idx, (slot_id, is_bgm, composer) in enumerate(SLOTS, 1):
            print(f"[{idx:02d}/{len(SLOTS)}] Generating {slot_id} ({'BGM' if is_bgm else 'SE'})...")
            render_slot(slot_id, is_bgm, composer, fluidsynth, ffmpeg, soundfont, tmp_dir)

    print("\nVerifying generated assets...")
    return verify_all(ffmpeg, ffprobe)


if __name__ == "__main__":
    raise SystemExit(main())
