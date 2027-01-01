from create.math import Number


trait SoundMeter:
    """Something that measures sound as it is heard: `Audio`, for what plays,
    and `Microphone`, for what it hears.

    Write a function over it to draw either the same way:

    ```mojo
    def draw_level[M: SoundMeter](mut canvas: Canvas, mut meter: M):
        canvas.circle((0, 0), 20 + meter.level() * 300)
    ```
    """

    def level(mut self) -> Float64:
        """How loud the sound is, from `0.0`, silent, to `1.0`."""
        ...

    def spectrum(mut self, bands: Int = 64) -> List[Float64]:
        """How strong each pitch is, in `bands` numbers from the lowest to the
        highest, each from `0.0` to `1.0`."""
        ...

    def smoothing(self) -> Float64:
        """How smoothly `level` and `spectrum` follow the sound: the seconds a
        reading takes to move half way to a new one."""
        ...

    def set_smoothing(mut self, half_life: Number):
        """Set how smoothly `level` and `spectrum` follow the sound."""
        ...
