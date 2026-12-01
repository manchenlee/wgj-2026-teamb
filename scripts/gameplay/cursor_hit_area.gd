class_name CursorHitArea
extends RefCounted

# The native gameplay cursor is 104 x 104 design pixels. Its hotspot is at the
# tentacle tip; note hit areas are measured from that mouse position.
const SIZE := Vector2(104.0, 104.0)
const DIAMETER: float = SIZE.x
const NOTE_HIT_MARGIN: float = 8.0

