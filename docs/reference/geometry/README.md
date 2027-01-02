# create.geometry

Shapes and curves, the traits they share, and the collision tests: `intersects`, between any two of them, and each shape's `contains`. Also `Align`, which point of a box a position names. How they are drawn is `drawing`'s.

## Types

| Type | Description |
|---|---|
| [`Rectangle`](rectangle.md) | A rectangle, upright unless turned by `rotation`: `center`, `area`, `bounds`, `left`/`right`/`bottom`/`top`, `closest_point`, `contains`, `move_to`, `move_by`, `rotate`, `scale`, `with`. |
| [`Circle`](circle.md) | A circle: `center`, `area`, `diameter`, `closest_point`, `contains`, `move_to`, `move_by`, `rotate`, `scale`, `with`. |
| [`Ellipse`](ellipse.md) | An ellipse, upright unless turned by `rotation`: `center`, `area`, `bounds`, `closest_point`, `contains`, `move_to`, `move_by`, `rotate`, `scale`, `with`. |
| [`Capsule`](capsule.md) | A capsule: every point within `radius` of the segment from `start` to `end`: a rectangle along the segment, capped by a half disc at each end. `center`, `area`, `bounds`, `closest_point`, `contains`, `move_to`, `move_by`, `rotate`, `scale`, `with`. |
| [`Line`](line.md) | A line segment from `start` to `end`: `length`, `at`, `tangent`, `at_distance`, `split`, `midpoint`, `bounds`, `to_points`, `to_beziers`, `closest_point`, `intersects`, `center`, `move_to`, `move_by`, `rotate`, `scale`. |
| [`Triangle`](triangle.md) | A triangle defined by its three vertices `a`, `b`, `c`: `center`, `area`, `closest_point`, `contains`, `move_to`, `move_by`, `rotate`, `scale`, `with`. |
| [`Arc`](arc.md) | A circular arc: part of the circle around `position` with `radius`, from `start_angle` round by `sweep_angle`. `end_angle`, `at`, `tangent`, `length`, `at_distance`, `split`, `bounds`, `to_points`, `to_beziers`, `closest_point`, `intersects`, `center`, `move_to`, `move_by`, `rotate`, `scale`. |
| [`Sector`](sector.md) | A sector, a slice of pie: the region between two radii of the circle around `position` with radius `radius`, from `start_angle` round by `sweep_angle`. `end_angle`, `center`, `area`, `arc`, `bounds`, `closest_point`, `contains`, `move_to`, `move_by`, `rotate`, `scale`, `with`. |
| [`Polygon`](polygon.md) | A polygon through `vertices`, in order, closed back to the first: `regular`, `star`, `center`, `area`, `bounds`, `closest_point`, `contains`, `move_to`, `move_by`, `rotate`, `scale`, `with`. |
| [`Path`](path.md) | An open line of straight lines and curves, one after another: a wave, a signature, a road on a map. `line_to`, `quadratic_to`, `bezier_to`, `arc_to`, `lines_to`, `beziers_to`, `close`, `at`, `tangent`, `length`, `at_distance`, `bounds`, `to_points`, `to_beziers`, `closest_point`, `intersects`, `center`, `move_to`, `move_by`, `rotate`, `scale`. |
| [`Shape`](shape.md) | The free-form shape, whose outlines mix straight lines and curves, and may have holes: a letter, a keyhole, a ring with a cut-out. `add`, `with`, `outlines`, `pieces`, `is_empty`, `merge`, `xor`, `subtract`, `clip`, `cut`, `area`, `bounds`, `center`, `closest_point`, `contains`, `intersects`, `move_to`, `move_by`, `rotate`, `scale`. |
| [`FillRule`](fillrule.md) | How a `Shape` decides what its outlines enclose, where they overlap or cross: which places are inside and which are holes. |
| [`Bezier`](bezier.md) | A cubic Bézier curve from `start` to `end`, shaped by `control1` and `control2`: `at`, `tangent`, `split`, `bounds`, `to_points`, `to_beziers`, `closest_point`, `intersects`, `center`, `move_to`, `move_by`, `rotate`, `scale`. |
| [`Spline`](spline.md) | A smooth curve through every one of `points`, in order: `at`, `tangent`, `length`, `at_distance`, `bounds`, `to_points`, `to_beziers`, `closest_point`, `intersects`, `center`, `move_to`, `move_by`, `rotate`, `scale`. |
| [`Align`](align.md) | Which point of a box a position names: one value for both axes. |

## Traits

| Trait | Description |
|---|---|
| [`Curve`](curve.md) | Geometry with no inside, traced from one end to the other: `Line`, `Arc`, `Bezier`, and `Spline`. A straight line is a curve too, as in mathematics. |
| [`Geometry`](geometry.md) | A piece of geometry: a `Region` or a `Curve`. What every one of them answers, whichever it is, and a plain value generic code can keep, copy, and drop. `contains`, which only a shape answers, is `Region`'s for a point, and a method of each shape for the rest. |
| [`Region`](region.md) | Geometry with an inside: `Rectangle`, `Circle`, `Ellipse`, `Capsule`, `Triangle`, `Sector`, `Polygon`, and `Shape`: what can `contains` a point or another piece of geometry, and what `canvas.clip` takes. A curve has no inside, so it is not one. |
