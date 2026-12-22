"""Drawing: `Canvas`, `Drawable`, `Drawing` (vector art from an SVG file), `Text`, `Style`, and the type of its `fill=`
keyword (`OptionalFill`), `Gradient` and its `GradientStop`, `Pattern`, `Camera`, and the
settings that shape a frame (`Antialiasing`, `Autoscale`, `StrokeCap`,
`StrokeJoin`, `StrokeDash`, `StrokeAlign`, `RenderBackend`), and
how a capture's file is named (`FileNaming`).
"""
from .render_backend import RenderBackend
from .antialiasing import Antialiasing
from .stroke_align import StrokeAlign
from .stroke_cap import StrokeCap
from .stroke_join import StrokeJoin
from .stroke_dash import StrokeDash
from .file_naming import FileNaming
from .autoscale import Autoscale
from .gradient import Gradient
from .gradient_stop import GradientStop
from .pattern import Pattern
from .style import Style
from .optional_fill import OptionalFill
from .camera import Camera
from .canvas import Canvas
from .drawable import Drawable
from .text import Text
from .drawing import Drawing
