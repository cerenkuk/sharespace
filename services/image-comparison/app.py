"""Visual difference prototype; results require human review, not damage adjudication."""
import base64
import io
import json
import math
import cv2
import numpy as np
from PIL import Image, UnidentifiedImageError
from fastapi import FastAPI, Form, HTTPException, UploadFile
from skimage.metrics import structural_similarity
from photometry import surface_difference, coherent_candidates, coherence_support
from alignment import estimate_alignment, area_alignment

app = FastAPI(title="ShareSpace image comparison")
MAX_BYTES = 10 * 1024 * 1024


async def decode(upload: UploadFile):
    raw = await upload.read(MAX_BYTES + 1)
    if not raw or len(raw) > MAX_BYTES:
        raise HTTPException(413, "Image exceeds limit or is empty")
    try:
        with Image.open(io.BytesIO(raw)) as header:
            width, height = header.size
            if min(width, height) < 64 or width * height > 30_000_000:
                raise HTTPException(422, "Unsupported image dimensions")
            if header.format not in ("JPEG", "PNG"):
                raise HTTPException(422, "Only JPEG and PNG images are accepted")
            header.verify()
    except (UnidentifiedImageError, OSError, Image.DecompressionBombError):
        raise HTTPException(422, "Invalid image")
    image = cv2.imdecode(np.frombuffer(raw, np.uint8), cv2.IMREAD_COLOR)
    if image is None:
        raise HTTPException(422, "Invalid image")
    h, w = image.shape[:2]
    if min(h, w) < 64 or h * w > 30_000_000:
        raise HTTPException(422, "Unsupported image dimensions")
    scale = min(1, 1200 / max(h, w))
    return cv2.resize(image, (int(w * scale), int(h * scale)))


def crop_region(image, region):
    """Normalized coordinates refer to the decoded image, never the screen."""
    if region is None:
        return image
    if not isinstance(region, dict) or set(region) != {"x", "y", "width", "height"}:
        raise HTTPException(422, "Invalid comparison region")
    values = [region[key] for key in ("x", "y", "width", "height")]
    if any(isinstance(v, bool) or not isinstance(v, (int, float)) or not math.isfinite(v) for v in values):
        raise HTTPException(422, "Invalid comparison region")
    x, y, width, height = values
    if x < 0 or y < 0 or width <= 0 or height <= 0 or x + width > 1.000001 or y + height > 1.000001:
        raise HTTPException(422, "Comparison region is outside image")
    h, w = image.shape[:2]
    left, top = round(x * w), round(y * h)
    right, bottom = min(w, round((x + width) * w)), min(h, round((y + height) * h))
    if min(right - left, bottom - top) < 64:
        raise HTTPException(422, "Select a larger object region (minimum 64 pixels)")
    return image[top:bottom, left:right].copy()


def difference_boxes(mask):
    h, w = mask.shape
    boxes = []
    _, _, stats, _ = cv2.connectedComponentsWithStats(mask, connectivity=8)
    for x, y, bw, bh, area in stats[1:]:
        if area >= max(30, h * w * 0.0003):
            boxes.append({"x": int(x), "y": int(y), "width": int(bw), "height": int(bh)})
    return boxes


def compare_images(before, after, before_region=None, after_region=None, *, alignment_estimator=None):
    if (before_region is None) != (after_region is None):
        raise HTTPException(422, "Select regions in both photos")
    before = crop_region(before, before_region)
    after = crop_region(after, after_region)
    gray_before = cv2.cvtColor(before, cv2.COLOR_BGR2GRAY)
    gray_after = cv2.cvtColor(after, cv2.COLOR_BGR2GRAY)
    clipped_before = float(((gray_before <= 4) | (gray_before >= 251)).mean())
    clipped_after = float(((gray_after <= 4) | (gray_after >= 251)).mean())
    if max(clipped_before, clipped_after) > 0.25 and abs(clipped_after - clipped_before) > 0.20:
        return {"status": "inconclusive", "reason": "lost_surface_detail", "requiresHumanReview": True}
    estimator = alignment_estimator or estimate_alignment
    matrix, alignment_method, reason = estimator(gray_before, gray_after, allow_area=before_region is not None)
    if matrix is None:
        return {"status": "inconclusive", "reason": reason, "requiresHumanReview": True}
    h, w = gray_before.shape
    ah, aw = gray_after.shape
    corners = np.float32([[0, 0], [aw - 1, 0], [aw - 1, ah - 1], [0, ah - 1]]).reshape(-1, 1, 2)
    projected = cv2.perspectiveTransform(corners, matrix)
    projected_area = abs(cv2.contourArea(projected))
    if not np.isfinite(projected).all() or not cv2.isContourConvex(projected) or not 0.4 < projected_area / (h * w) < 2.5:
        return {"status": "inconclusive", "reason": "implausible_alignment", "requiresHumanReview": True}
    aligned = cv2.warpPerspective(after, matrix, (w, h))
    valid = cv2.warpPerspective(np.full(gray_after.shape, 255, np.uint8), matrix, (w, h))
    valid = cv2.erode(valid, np.ones((11, 11), np.uint8)) > 250
    coverage = float(valid.mean())
    if coverage < 0.6:
        return {"status": "inconclusive", "reason": "insufficient_overlap", "requiresHumanReview": True}
    aligned_gray = cv2.cvtColor(aligned, cv2.COLOR_BGR2GRAY)
    a = cv2.GaussianBlur(gray_before, (5, 5), 0)
    b = cv2.GaussianBlur(aligned_gray, (5, 5), 0)
    _, raw_similarity = structural_similarity(a, b, full=True, data_range=255)
    similarity, mask = surface_difference(gray_before, aligned_gray, valid)
    if alignment_method == 'ecc_affine' and float(similarity[valid].mean()) < .96:
        return {"status": "inconclusive", "reason": "surface_alignment_uncertain",
                "alignmentMethod": alignment_method, "overallAppearance": "similar",
                "requiresHumanReview": True}
    changed_fraction = float(np.count_nonzero(mask) / np.count_nonzero(valid))
    if changed_fraction > 0.35:
        return {"status": "inconclusive", "reason": "large_scene_change", "requiresHumanReview": True}
    # Pixel area preserves thin scratches that contourArea/opening removed.
    boxes = difference_boxes(mask)
    # Thin contour/edge differences can enclose most of the object despite a
    # small changed-pixel fraction. Do not present that as a localized finding.
    # Likewise, widespread differences may be lighting, parallax, or extensive
    # damage: none can be ruled out by this single-homography prototype.
    broad_box = any(box["width"] * box["height"] > h * w * 0.6 for box in boxes)
    active_cells = 0
    for rows in np.array_split(np.arange(h), 3):
        for columns in np.array_split(np.arange(w), 3):
            cell_valid = valid[np.ix_(rows, columns)]
            cell_mask = mask[np.ix_(rows, columns)] > 0
            count = np.count_nonzero(cell_valid)
            if count and np.count_nonzero(cell_mask & cell_valid) / count > 0.1:
                active_cells += 1
    if broad_box or (boxes and active_cells >= 6):
        appearance_match = before_region is not None and area_alignment(gray_before, gray_after) is not None
        return {"status": "inconclusive", "reason": "distributed_differences",
                "alignmentMethod": alignment_method,
                "overallAppearance": "similar" if appearance_match else None,
                "appearanceMethod": "ecc_affine" if appearance_match else None,
                "requiresHumanReview": True,
                "notice": "Widespread differences cannot be separated reliably from lighting, viewpoint or extensive damage. Inspect both photos manually."}
    # Keep every uncertainty guard above based on the original evidence.
    # Filtering must never turn distributed/poorly registered changes into
    # a successful comparison just by deleting their pixels.
    raw_changed_fraction = changed_fraction
    support = coherence_support(valid)
    if float(support.mean()) < .25:
        return {"status": "inconclusive", "reason": "insufficient_comparison_area",
                "requiresHumanReview": True}
    mask = coherent_candidates(gray_before, aligned_gray, valid, mask)
    changed_fraction = float(np.count_nonzero(mask[support]) / np.count_nonzero(valid))
    uncertain_fraction = float(np.count_nonzero(mask[~support]) / np.count_nonzero(valid))
    boxes = difference_boxes(np.where(support, mask, 0).astype(np.uint8))
    uncertain_boxes = difference_boxes(np.where(support, 0, mask).astype(np.uint8))
    annotated = aligned.copy()
    for items, color in ((uncertain_boxes, (0, 165, 255)), (boxes, (0, 0, 255))):
        for box in items:
            x, y, bw, bh = (box[key] for key in ("x", "y", "width", "height"))
            cv2.rectangle(annotated, (x, y), (x + bw, y + bh), color, 2)
    ok, encoded = cv2.imencode(".jpg", annotated)
    return {"status": "review_required", "similarity": float(similarity[valid].mean()),
            "rawSimilarity": float(raw_similarity[valid].mean()),
            "comparisonMethod": "multiscale_log_coherence_v2",
            "alignmentMethod": alignment_method,
            "coverage": coverage, "changedFraction": changed_fraction,
            "rawChangedFraction": raw_changed_fraction,
            "uncertainChangedFraction": uncertain_fraction,
            "evaluatedCoverage": float(support.mean()),
            "comparisonScope": "selected_regions" if before_region is not None else "full_image",
            "boxes": boxes, "uncertainBoxes": uncertain_boxes, "imageWidth": w, "imageHeight": h,
            "annotatedImageBase64": base64.b64encode(encoded).decode() if ok else None,
            "requiresHumanReview": True,
            "notice": "Lighting, angle and background changes can cause differences. This is not a damage decision."}


@app.get("/health")
def health():
    return {"status": "ok"}


@app.post("/compare")
async def compare(before: UploadFile, after: UploadFile,
                  before_region: str | None = Form(None), after_region: str | None = Form(None)):
    try:
        regions = [json.loads(value) if value is not None else None for value in (before_region, after_region)]
    except (ValueError, TypeError):
        raise HTTPException(422, "Invalid comparison region JSON")
    first, second = await decode(before), await decode(after)
    # Keep CPU work outside the asynchronous request loop.
    from starlette.concurrency import run_in_threadpool
    return await run_in_threadpool(compare_images, first, second, *regions)


@app.post("/validate")
async def validate(image: UploadFile):
    decoded = await decode(image)
    height, width = decoded.shape[:2]
    return {"valid": True, "width": width, "height": height}
