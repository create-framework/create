"""Sound: `Sound` (the asset), `Audio` (the playback device), `Playback` (one
playback), `Microphone` (the recording device), `SoundMeter` (what measures
sound), and the parts a sound is synthesised from: `Synth` and its
`Oscillator`, `Filter`, and `Envelope`, with `note_frequency` for the pitch.
"""
from .sound import Sound
from .audio import Audio
from .playback import Playback
from .oscillator import Oscillator
from .note_frequency import note_frequency
from .synth import Synth
from .envelope import Envelope
from .filter import Filter
from .microphone import Microphone
from .sound_meter import SoundMeter
