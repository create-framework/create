"""The cache of upright images' blurred shadows, which the CPU replay keeps as
masks and the frame planner as textures."""

from ._blur import SHADOW_MASK_LIMIT, ShadowPart


@fieldwise_init
struct CachedShadow[T: ImplicitlyCopyable & Deinitable](
    ImplicitlyCopyable, Movable
):
    """An upright image's blurred silhouette, or the part of it near the
    surface."""

    var mask: Self.T
    """The blurred mask, in the form its cache's owner draws it from."""
    var part: ShadowPart
    """What of the silhouette `mask` holds."""
    var last_used: Int
    """The cache's frame that last drew it."""


struct ShadowCache[T: ImplicitlyCopyable & Deinitable](Movable):
    """Blurred image silhouettes, keyed by `shadow_mask_key`: an image's
    shadow is blurred once per image, device size, and blur, not per frame.

    A key holds several parts of a silhouette far larger than the surface, so
    an image drawn at two places in a frame keeps the part each needs. Making
    another part drops those of its key that neither this frame nor the last
    drew, so an image that moves leaves none behind.
    """

    var shadows: Dict[Int, List[CachedShadow[Self.T]]]
    var count: Int
    """How many shadows every key holds together."""
    var frame: Int
    """Counts the frames, for `CachedShadow.last_used`."""

    def __init__(out self):
        self.shadows = Dict[Int, List[CachedShadow[Self.T]]]()
        self.count = 0
        self.frame = 0

    def begin_frame(mut self):
        self.frame += 1

    def find(
        mut self, key: Int, needed: ShadowPart
    ) raises -> Optional[CachedShadow[Self.T]]:
        """The shadow of `key` that can be drawn where `needed` is needed,
        marked as drawn this frame; `None` when it has to be made."""
        if key not in self.shadows:
            return None
        for ref shadow in self.shadows[key]:
            if shadow.part.serves(needed):
                shadow.last_used = self.frame
                return shadow
        return None

    def add(
        mut self, key: Int, part: ShadowPart, mask: Self.T
    ) raises -> List[Self.T]:
        """Keep `mask`, made from `part`, for `key`, and return the masks
        dropped for it: its key's unused ones, or every one when the cache is
        full. This frame may already have drawn some of them."""
        var dropped = List[Self.T]()
        var kept = List[CachedShadow[Self.T]]()
        if self.count >= SHADOW_MASK_LIMIT:
            for ref entry in self.shadows.items():
                for ref shadow in entry.value:
                    dropped.append(shadow.mask)
            self.shadows.clear()
        elif key in self.shadows:
            for ref shadow in self.shadows[key]:
                if shadow.last_used >= self.frame - 1:
                    kept.append(shadow)
                else:
                    dropped.append(shadow.mask)
        kept.append(CachedShadow(mask, part, self.frame))
        self.shadows[key] = kept^
        self.count += 1 - len(dropped)
        return dropped^
