"""Photo-relative feedback shared by the live app and offline imports."""
import math

VIEWS = ("A", "B")
TONES = ("positive", "negative", "neutral")


def checked_boxes(items):
    if not isinstance(items, list) or len(items) > 64:
        raise ValueError("Expected up to 64 feature boxes")
    boxes = []
    for item in items:
        if not isinstance(item, dict):
            raise ValueError("Invalid box")
        view, tone = item.get("view"), item.get("sentiment")
        note, rect = item.get("note", ""), item.get("rect")
        if view not in VIEWS or tone not in TONES or not isinstance(note, str) or len(note) > 1500:
            raise ValueError("Invalid image, sentiment or note")
        if not isinstance(rect, list) or len(rect) != 4 or not all(
            type(n) in (float, int) and 0 <= n <= 1 and math.isfinite(n) for n in rect
        ):
            raise ValueError("Expected four normalized coordinates")
        x, y, w, h = rect
        if w <= 0 or h <= 0 or x+w > 1+1e-9 or y+h > 1+1e-9:
            raise ValueError("Box must fit within the image")
        boxes.append(dict(view=view, sentiment=tone, rect=rect, note=note))
    return boxes
