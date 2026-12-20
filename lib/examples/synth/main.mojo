"""A small synthesiser: notes played on the keyboard, over a bass line that
keeps time on the audio clock.

The keys A to K play a scale, each note held for as long as its key is. Move
the mouse up and down to open and close the filter on every note. B starts
and stops the bass line.
"""

from create import *

comptime NOTE = Color.BLUE
comptime BEAT = Color.MAGENTA
comptime KEY = ColorRole.SURFACE_CONTAINER_HIGH
comptime HINT = ColorRole.ON_SURFACE_VARIANT
comptime MIDDLE_C = 261.63
"""The scale's first note, in hertz."""
comptime LOW_C = 65.41
"""The bass line's first note, two octaves below middle C."""
comptime BEAT_SECONDS = 0.25
"""The time from one bass note to the next: 240 a minute."""
comptime LOOKAHEAD = 0.1
"""How far ahead of the audio clock the bass notes are scheduled, in
seconds: more than a frame, so none is scheduled late."""
comptime KEY_WIDTH = 80.0
comptime KEY_HEIGHT = 200.0


struct Synthesiser(Program):
    var audio: Audio
    var keys: List[Key]
    var notes: List[Playback]
    """The note each key is playing, or `Playback.NONE`."""
    var bass_playing: Bool
    var next_beat: Float64
    """When the next bass note starts, on the audio clock."""
    var step: Int
    """How many bass notes have played."""

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.audio = Audio()
        self.keys = [Key.A, Key.S, Key.D, Key.F, Key.G, Key.H, Key.J, Key.K]
        self.notes = List[Playback](length=len(self.keys), fill=Playback.NONE)
        self.bass_playing = True
        self.next_beat = self.audio.time() + LOOKAHEAD
        self.step = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        # The mouse's height opens the filter, from muffled to bright.
        var cutoff = map(
            app.input.mouse_position.y, canvas.bottom(), canvas.top(), 300, 6000
        )
        var filter = Filter.low_pass(clamp(cutoff, 100, 12000), resonance=3)

        # A major scale's steps from its first note, in semitones: each is
        # 2 to the power of a twelfth higher than the one below.
        var scale: List[Int] = [0, 2, 4, 5, 7, 9, 11, 12]
        for i in range(len(self.keys)):
            if app.input.just_pressed(self.keys[i]):
                var pitch = MIDDLE_C * pow(2.0, Float64(scale[i]) / 12.0)
                self.notes[i] = self.audio.play(
                    Synth(
                        Oscillator.sawtooth(pitch),
                        Envelope(
                            attack=0.02, decay=0.3, sustain=0.6, release=0.4
                        ),
                        filter,
                    ),
                    volume=0.2,
                )
            if app.input.just_released(self.keys[i]):
                self.audio.release(self.notes[i])
            self.audio.set_filter(self.notes[i], filter)

        if app.input.just_pressed(Key.B):
            self.bass_playing = not self.bass_playing
            self.next_beat = self.audio.time() + LOOKAHEAD

        # Schedule every bass note due before the audio clock is a little
        # further on, so each starts on its beat to the sample.
        var bass_line: List[Int] = [0, 0, 12, 0, 7, 0, 10, 12]
        while (
            self.bass_playing and self.next_beat < self.audio.time() + LOOKAHEAD
        ):
            var semitones = bass_line[self.step % len(bass_line)]
            _ = self.audio.play(
                Synth(
                    Oscillator.square(
                        LOW_C * pow(2.0, Float64(semitones) / 12.0)
                    ),
                    Envelope(attack=0.005, decay=0.2, sustain=0),
                    Filter.low_pass(600),
                ),
                volume=0.3,
                at=self.next_beat,
            )
            self.next_beat += BEAT_SECONDS
            self.step += 1

        # The keys, each lit while its note sounds, its release included.
        var left = -KEY_WIDTH * Float64(len(self.keys) - 1) / 2
        var letters = "ASDFGHJK"
        for i in range(len(self.keys)):
            var position = Point(left + KEY_WIDTH * Float64(i), 0)
            if self.audio.is_playing(self.notes[i]):
                canvas.fill(NOTE)
            else:
                canvas.fill(KEY)
            canvas.rectangle(position, KEY_WIDTH - 10, KEY_HEIGHT)
            canvas.fill(HINT)
            canvas.text(
                String(letters[byte=i]),
                position - Vector(0, KEY_HEIGHT / 2 - 20),
            )

        # A dot that flashes on each bass note, by the audio clock.
        var since_beat = self.audio.time() - (self.next_beat - BEAT_SECONDS)
        if self.bass_playing and since_beat >= 0 and since_beat < 0.08:
            canvas.fill(BEAT)
            canvas.circle((0, KEY_HEIGHT / 2 + 60), 16)

        canvas.fill(HINT)
        canvas.text(
            (
                "A to K play notes, the mouse's height opens the filter, B bass"
                " on or off"
            ),
            (0, canvas.bottom() + 30),
        )


def main() raises:
    run[Synthesiser]("Synth")
