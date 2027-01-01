"""A music visualiser: a circle that swells with the loudness of what plays,
and bars that show how strong each pitch in it is.

A loop of synthesised bass, melody, and hi-hat plays on the audio clock. Press
M to measure the microphone instead, and M again to go back to the loop.
"""

from create import *

comptime BARS = Color.BLUE
comptime PULSE = Color.CYAN
comptime HINT = ColorRole.ON_SURFACE_VARIANT
comptime BAND_COUNT = 64
comptime BAR_GAP = 2.0
comptime SMALLEST_RADIUS = 30.0
comptime GROWTH = 300.0
"""How far the circle's radius grows at full loudness, in pixels."""
comptime STEP_SECONDS = 0.15
"""The time from one step of the loop to the next."""
comptime LOOKAHEAD = 0.1
"""How far ahead of the audio clock the loop's notes are scheduled, in
seconds: more than a frame, so none is scheduled late."""
comptime ROOT = 45
"""The loop's lowest note, as a note number, which counts semitones: the A
two octaves below the one orchestras tune to."""


struct Visualiser(Program):
    var audio: Audio
    var microphone: Optional[Microphone]
    """Opened the first time M is pressed, so a program that never listens
    never asks for the microphone."""
    var listening: Bool
    var next_step: Float64
    """When the loop's next step starts, on the audio clock."""
    var step: Int

    def __init__(out self, mut app: App, mut canvas: Canvas) raises:
        self.audio = Audio()
        self.microphone = None
        self.listening = False
        self.next_step = self.audio.time() + LOOKAHEAD
        self.step = 0

    def update(mut self, mut app: App, mut canvas: Canvas) raises:
        if app.input.just_pressed(Key.M):
            self.listening = not self.listening
            if self.listening and not self.microphone:
                self.microphone = Microphone()

        # Schedule every step due before the audio clock is a little further
        # on, so each note starts on its step to the sample.
        var bass_line: List[Int] = [0, 0, 12, 0, 7, 0, 10, 12]
        var melody: List[Int] = [24, 31, 27, 34, 24, 36, 31, 29]
        while self.next_step < self.audio.time() + LOOKAHEAD:
            var semitones = bass_line[self.step % len(bass_line)]
            if self.step % 2 == 0:
                _ = self.audio.play(
                    Synth(
                        Oscillator.sawtooth(note_frequency(ROOT + semitones)),
                        Filter.low_pass(800, resonance=3),
                        Envelope(attack=0.005, decay=0.25, sustain=0),
                    ),
                    volume=0.4,
                    at=self.next_step,
                )
            semitones = melody[self.step % len(melody)]
            _ = self.audio.play(
                Synth(
                    Oscillator.square(note_frequency(ROOT + semitones)),
                    Filter.low_pass(3000),
                    Envelope(attack=0.01, decay=0.12, sustain=0),
                ),
                volume=0.12,
                at=self.next_step,
            )
            _ = self.audio.play(
                Synth(
                    Oscillator.white_noise(),
                    Filter.high_pass(7000),
                    Envelope(attack=0.001, decay=0.04, sustain=0),
                ),
                volume=0.15,
                at=self.next_step,
            )
            self.next_step += STEP_SECONDS
            self.step += 1

        # Measure what is heard: everything playing, or the microphone.
        var source: String
        if self.listening:
            draw_sound(canvas, self.microphone.value())
            source = "the microphone"
            if not self.microphone.value().is_connected():
                source = "no microphone (none was found)"
        else:
            draw_sound(canvas, self.audio)
            source = "the loop"

        canvas.fill(HINT)
        canvas.text(
            String("Measuring ", source, ": M switches"),
            (0, canvas.top() - 30),
        )


def draw_sound[M: SoundMeter](mut canvas: Canvas, mut meter: M):
    """Draw how loud `meter`'s sound is, and how strong each pitch in it."""
    canvas.fill(PULSE)
    canvas.circle(
        (0, canvas.height() / 6), SMALLEST_RADIUS + meter.level() * GROWTH
    )

    # The bars, the lowest pitches on the left, each standing on the bottom
    # edge.
    var bands = meter.spectrum(bands=BAND_COUNT)
    var width = canvas.width() / Float64(BAND_COUNT)
    var tallest = canvas.height() / 2
    canvas.fill(BARS)
    for i in range(BAND_COUNT):
        var height = bands[i] * tallest
        var x = canvas.left() + width * (Float64(i) + 0.5)
        canvas.rectangle(
            (x, canvas.bottom() + height / 2), width - BAR_GAP, height
        )


def main() raises:
    run[Visualiser]("Visualiser")
