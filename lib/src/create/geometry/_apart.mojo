"""Taking a `Shape` apart into the separate pieces it covers: what
`Shape.pieces` does."""

from create.math import Point
from .shape import Shape
from ._combine import _Op, _combine, _loops
from ._cut import _signed_area
from ._rings import _Rings, _contains_point


def _apart(shape: Shape) -> List[Shape]:
    """`shape` as one `Shape` for each piece of it, a piece with its holes."""
    # Merged with nothing, its outlines only touch: one counter-clockwise
    # round each piece, and one clockwise round each hole.
    var merged = _combine(shape, Shape(), _Op.MERGE)
    var rings = List[_Rings]()
    var areas = List[Float64]()
    for loop in _loops(merged._flat):
        var points = [merged._flat.points[i] for i in loop]
        areas.append(_signed_area(points))
        rings.append(_Rings([points^], even_odd=False))

    var pieces = List[Shape]()
    for i in range(len(rings)):
        if areas[i] <= 0.0:
            continue
        var piece = Shape()
        piece._add_outline(merged._outlines[i])
        for j in range(len(rings)):
            if areas[j] < 0.0 and _smallest_round(rings, areas, j) == i:
                piece._add_outline(merged._outlines[j])
        pieces.append(piece^)
    return pieces^


def _smallest_round(
    rings: List[_Rings], areas: List[Float64], hole: Int
) -> Int:
    """The smallest of `rings` that runs round a piece and has the hole
    `hole` inside it: the piece the hole is in, rather than one that piece
    lies in a hole of. -1 for none."""
    # The middle of an edge, since outlines may touch at their corners.
    var inside = rings[hole]._edge(0).midpoint()
    var best = -1
    for i in range(len(rings)):
        if areas[i] <= 0.0 or (best != -1 and areas[i] >= areas[best]):
            continue
        if _contains_point(rings[i], inside):
            best = i
    return best
