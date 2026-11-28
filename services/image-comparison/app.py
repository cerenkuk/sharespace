"""Visual difference prototype; results require human review, not damage adjudication."""
import base64
import io
import cv2
import numpy as np
from PIL import Image, UnidentifiedImageError
from fastapi import FastAPI, HTTPException, UploadFile
from skimage.metrics import structural_similarity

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


def compare_images(before, after):
    gray_before = cv2.cvtColor(before, cv2.COLOR_BGR2GRAY)
    gray_after = cv2.cvtColor(after, cv2.COLOR_BGR2GRAY)
    orb = cv2.ORB_create(3000)
    kp1, des1 = orb.detectAndCompute(gray_before, None)
    kp2, des2 = orb.detectAndCompute(gray_after, None)
    if des1 is None or des2 is None:
        return {"status": "inconclusive", "reason": "insufficient_features", "requiresHumanReview": True}
    pairs = cv2.BFMatcher(cv2.NORM_HAMMING).knnMatch(des2, des1, k=2)
    matches = [p[0] for p in pairs if len(p) == 2 and p[0].distance < 0.75 * p[1].distance]
    if len(matches) < 12:
        return {"status": "inconclusive", "reason": "insufficient_matches", "requiresHumanReview": True}
    src = np.float32([kp2[m.queryIdx].pt for m in matches]).reshape(-1, 1, 2)
    dst = np.float32([kp1[m.trainIdx].pt for m in matches]).reshape(-1, 1, 2)
    matrix, inliers = cv2.findHomography(src, dst, cv2.RANSAC, 4)
    if matrix is None or inliers is None or float(inliers.mean()) < 0.4:
        return {"status": "inconclusive", "reason": "alignment_failed", "requiresHumanReview": True}
    h, w = gray_before.shape
    aligned = cv2.warpPerspective(after, matrix, (w, h))
    valid = cv2.warpPerspective(np.full(gray_after.shape, 255, np.uint8), matrix, (w, h))
    valid = cv2.erode(valid, np.ones((11, 11), np.uint8)) > 250
    coverage = float(valid.mean())
    if coverage < 0.6:
        return {"status": "inconclusive", "reason": "insufficient_overlap", "requiresHumanReview": True}
    a = cv2.GaussianBlur(gray_before, (5, 5), 0)
    b = cv2.GaussianBlur(cv2.cvtColor(aligned, cv2.COLOR_BGR2GRAY), (5, 5), 0)
    _, similarity = structural_similarity(a, b, full=True, data_range=255)
    mask = ((similarity < 0.65) & valid).astype(np.uint8) * 255
    mask = cv2.morphologyEx(mask, cv2.MORPH_OPEN, np.ones((3, 3), np.uint8))
    contours, _ = cv2.findContours(mask, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
    boxes = []
    annotated = aligned.copy()
    for contour in contours:
        if cv2.contourArea(contour) < max(100, h * w * 0.001):
            continue
        x, y, bw, bh = cv2.boundingRect(contour)
        boxes.append({"x": x, "y": y, "width": bw, "height": bh})
        cv2.rectangle(annotated, (x, y), (x + bw, y + bh), (0, 0, 255), 2)
    ok, encoded = cv2.imencode(".jpg", annotated)
    return {"status": "review_required", "similarity": float(similarity[valid].mean()),
            "coverage": coverage, "boxes": boxes, "imageWidth": w, "imageHeight": h,
            "annotatedImageBase64": base64.b64encode(encoded).decode() if ok else None,
            "requiresHumanReview": True,
            "notice": "Lighting, angle and background changes can cause differences. This is not a damage decision."}


@app.get("/health")
def health():
    return {"status": "ok"}


@app.post("/compare")
async def compare(before: UploadFile, after: UploadFile):
    first, second = await decode(before), await decode(after)
    # Keep CPU work outside the asynchronous request loop.
    from starlette.concurrency import run_in_threadpool
    return await run_in_threadpool(compare_images, first, second)


@app.post("/validate")
async def validate(image: UploadFile):
    decoded = await decode(image)
    height, width = decoded.shape[:2]
    return {"valid": True, "width": width, "height": height}
