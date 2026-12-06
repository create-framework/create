from std.memory import ArcPointer
from std.os import listdir

from create.math import Number
from create._path import _caller_relative
from create._stop import _stop
from std.reflection import SourceLocation, call_location
from create.image.image import Image
from create.image.pixel_buffer import PixelBuffer


struct Animation(Copyable, ImplicitlyCopyable, Movable):
    """An ordered sequence of frames and the rate they play at.

    An `Animation` is the asset, not the playhead: it holds the frames
    and how fast they are meant to run, and never mutates. `Animator`
    walks it. The rate lives here because it is a property of the artwork: a
    run cycle and an idle cycle are rendered for different speeds.

    Frames are cut into owned `Image`s at construction, so a sheet or a folder
    is paid for once and every render afterwards is a plain blit.

    Copying one is cheap, like copying an `Image`: the copies share the
    frames, so several animators can hold the same animation.
    """

    var _frames: ArcPointer[List[Image]]
    var _fps: Float64

    @always_inline
    def __init__(out self, var frames: List[Image], fps: Number = 12.0):
        """Build an animation from frames already in memory.

        An empty frame list stops the program: an animation with no frames
        has no frame to show. So does an `fps` that isn't more than 0.
        """
        if len(frames) == 0:
            _stop("Animation", "frames must not be empty", call_location())
        _check_fps("Animation", Float64(fps), call_location())
        self = Self(_frames=frames^, _fps=Float64(fps))

    def __init__(out self, *, var _frames: List[Image], _fps: Float64):
        """An animation of frames and a frame rate already checked, for the
        library's own use."""
        self._frames = ArcPointer(_frames^)
        self._fps = _fps

    def __init__(out self, *, _frames: ArcPointer[List[Image]], _fps: Float64):
        """An animation sharing frames another holds, at a frame rate
        already checked, for the library's own use."""
        self._frames = _frames
        self._fps = _fps

    def frame_count(self) -> Int:
        """The number of frames."""
        return len(self._frames[])

    @always_inline
    def frame(self, index: Int) -> Image:
        """Frame `index`, from 0 to `frame_count() - 1`. Cheap: an `Image` copy
        shares its pixels. An index outside that range stops the program."""
        var last = len(self._frames[]) - 1
        if index < 0 or index > last:
            _stop(
                "Animation.frame",
                String("index must be from 0 to ", last, ", got ", index),
                call_location(),
            )
        return self._frames[][index]

    def _is(self, other: Animation) -> Bool:
        """Whether both share the same frames and frame rate."""
        return (
            self._frames.ptr() == other._frames.ptr()
            and self._fps == other._fps
        )

    def fps(self) -> Float64:
        """The frames shown each second."""
        return self._fps

    @always_inline
    def with_fps(self, fps: Number) -> Self:
        """This animation at another frame rate: the same frames, shared
        rather than copied, shown `fps` times a second. An `fps` that isn't
        more than 0 stops the program."""
        _check_fps("Animation.with_fps", Float64(fps), call_location())
        return Self(_frames=self._frames, _fps=Float64(fps))

    def frame_duration(self) -> Float64:
        """Seconds each frame is held."""
        return 1.0 / self._fps

    @staticmethod
    @always_inline
    def from_sheet(
        sheet: Image,
        frame_width: Int,
        frame_height: Int,
        start: Int = 0,
        count: Int = 0,
        fps: Number = 12.0,
    ) raises -> Animation:
        """Cut frames out of a sprite sheet, left to right then top to bottom.

        Cells are numbered row-major from zero, so one sheet holding idle on
        row 0 and run on row 1 yields two animations without a sheet type:

        ```mojo
        var idle = Animation.from_sheet(sheet, 32, 32, start=0, count=4)
        var run = Animation.from_sheet(sheet, 32, 32, start=4, count=6)
        ```

        `count = 0` means every remaining cell. A frame size that isn't more
        than 0, a negative `start` or `count`, or an `fps` that isn't more
        than 0 stops the program. Raises when the sheet is not a whole number
        of cells wide or tall, or when the frames asked for run past the last
        cell, since both depend on the image: a silently truncated animation
        is harder to notice than a failed load.
        """
        if frame_width <= 0 or frame_height <= 0:
            _stop(
                "Animation.from_sheet",
                String(
                    (
                        "frame_width and frame_height must be more than 0, got"
                        " frame_width="
                    ),
                    frame_width,
                    ", frame_height=",
                    frame_height,
                ),
                call_location(),
            )
        if start < 0 or count < 0:
            _stop(
                "Animation.from_sheet",
                String(
                    "start and count must be 0 or more, got start=",
                    start,
                    ", count=",
                    count,
                ),
                call_location(),
            )
        _check_fps("Animation.from_sheet", Float64(fps), call_location())
        try:
            return Animation._from_sheet(
                sheet, frame_width, frame_height, start, count, Float64(fps)
            )
        except e:
            raise Error("Animation.from_sheet: ", e)

    @staticmethod
    def _from_sheet(
        sheet: Image,
        frame_width: Int,
        frame_height: Int,
        start: Int,
        count: Int,
        fps: Float64,
    ) raises -> Animation:
        """`from_sheet`, with its arguments checked."""
        if (
            sheet.width() % frame_width != 0
            or sheet.height() % frame_height != 0
        ):
            raise Error(
                String(
                    "the sheet must be a whole number of frames, got a ",
                    sheet.width(),
                    " by ",
                    sheet.height(),
                    " sheet of ",
                    frame_width,
                    " by ",
                    frame_height,
                    " frames",
                )
            )
        var cols = sheet.width() // frame_width
        var total = cols * (sheet.height() // frame_height)
        var take = total - start if count == 0 else count
        if start >= total or take > total - start:
            raise Error(
                String(
                    "the frames must be on the sheet, got start=",
                    start,
                    ", count=",
                    count,
                    " on a sheet of ",
                    total,
                    " frames",
                )
            )

        var frames = List[Image]()
        for index in range(start, start + take):
            frames.append(
                Animation._cut(
                    sheet,
                    (index % cols) * frame_width,
                    (index // cols) * frame_height,
                    frame_width,
                    frame_height,
                )
            )
        return Animation(_frames=frames^, _fps=fps)

    @staticmethod
    @always_inline
    def from_folder(path: String, fps: Number = 12.0) raises -> Animation:
        """Load every image in a directory as a frame, in natural number order.

        ```mojo
        var run = Animation.from_folder("assets/run")
        ```

        A relative `path` is resolved against the directory of the calling
        source file, as `Image.load`'s is.

        Names are ordered by the number they end in, not by string comparison,
        so `frame_2` comes before `frame_10`: the ordering an author means
        and the one zero-padding is usually a workaround for. Files that are
        not BMP, PNG or JPEG are skipped; a directory with no images at all
        raises rather than yielding an empty animation. An `fps` that isn't
        more than 0 stops the program.
        """
        _check_fps("Animation.from_folder", Float64(fps), call_location())
        try:
            return Animation._from_folder(_caller_relative(path), Float64(fps))
        except e:
            raise Error("Animation.from_folder: ", e)

    @staticmethod
    def _from_folder(path: String, fps: Float64) raises -> Animation:
        """`from_folder`, from a path already resolved."""
        var names = List[String]()
        for entry in listdir(path):
            var ext = Image._extension(entry)
            if Image._supports_extension(ext):
                names.append(entry)
        if len(names) == 0:
            raise Error("the folder has no BMP, PNG or JPEG files: ", path)
        _sort_frame_names(names)

        var frames = List[Image]()
        for name in names:
            frames.append(Image._load(path + "/" + name))
        return Animation(_frames=frames^, _fps=fps)

    @staticmethod
    def _cut(sheet: Image, x: Int, y: Int, w: Int, h: Int) raises -> Image:
        """Copy one w x h cell at (x, y) out of the sheet, RGBA row by row."""
        var frame = PixelBuffer(w, h)
        var src = sheet._pixels[].unsafe_ptr()
        var dst = frame._data.unsafe_ptr()
        for row in range(h):
            var s = ((y + row) * sheet.width() + x) * 4
            var d = row * w * 4
            for i in range(w * 4):
                dst[unsafe_offset=d + i] = src[unsafe_offset=s + i]
        return Image(frame^)


def _frame_number(name: String) -> Int:
    """The integer a file's stem ends in, or -1 when it ends in no digits."""
    var bytes = name.as_bytes()
    var end = Image._stem_end(name)
    var start = end
    while start > 0 and bytes[start - 1] >= 48 and bytes[start - 1] <= 57:
        start -= 1
    if start == end:
        return -1
    var value = 0
    for i in range(start, end):
        value = value * 10 + Int(bytes[i]) - 48
    return value


def _precedes(a: String, b: String) -> Bool:
    """Natural order: by trailing number first, then by name to break ties."""
    var na = _frame_number(a)
    var nb = _frame_number(b)
    if na != nb:
        return na < nb
    return a < b


def _sort_frame_names(mut names: List[String]):
    """Insertion sort: the lists are frame counts, not data sets."""
    for i in range(1, len(names)):
        var j = i
        while j > 0 and _precedes(names[j], names[j - 1]):
            var earlier = names[j - 1]
            names[j - 1] = names[j]
            names[j] = earlier
            j -= 1


@always_inline
def _check_fps(subject: StaticString, fps: Float64, at: SourceLocation):
    """Stop the program unless `fps` is more than 0."""
    if not fps > 0.0:  # NaN included
        _stop(subject, String("fps must be more than 0, got ", fps), at)
