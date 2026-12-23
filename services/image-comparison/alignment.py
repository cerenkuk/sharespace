"""Feature alignment with a bounded, explicitly selected-region ECC fallback."""
import cv2
import numpy as np


def distributed_support(points, shape):
    """A transform needs spatial evidence in each input, not only its target."""
    points = np.asarray(points, dtype=np.float32).reshape(-1, 2)
    return len(points) >= 4 and cv2.contourArea(cv2.convexHull(points)) / (shape[0] * shape[1]) >= .05


def fit_features(src, dst, before_shape, after_shape):
    if len(src) < 12:
        return None, 'insufficient_matches'
    src, dst = np.float32(src).reshape(-1, 1, 2), np.float32(dst).reshape(-1, 1, 2)
    matrix, inliers = cv2.findHomography(src, dst, cv2.RANSAC, 4)
    if matrix is None or not np.isfinite(matrix).all() or inliers is None or float(inliers.mean()) < .4:
        return None, 'alignment_failed'
    accepted = inliers.ravel().astype(bool)
    if accepted.sum() < 12:
        return None, 'insufficient_matches'
    if not (distributed_support(dst[accepted], before_shape) and
            distributed_support(src[accepted], after_shape)):
        return None, 'localized_matches'
    return matrix, None


def feature_alignment(before, after):
    orb = cv2.ORB_create(3000)
    clahe = cv2.createCLAHE(clipLimit=2.0, tileGridSize=(8, 8))
    kp1, des1 = orb.detectAndCompute(clahe.apply(before), None)
    kp2, des2 = orb.detectAndCompute(clahe.apply(after), None)
    if des1 is None or des2 is None:
        return None, 'insufficient_features'
    pairs = cv2.BFMatcher(cv2.NORM_HAMMING).knnMatch(des2, des1, k=2)
    matches = [p[0] for p in pairs if len(p) == 2 and p[0].distance < .75 * p[1].distance]
    return fit_features([kp2[m.queryIdx].pt for m in matches],
                        [kp1[m.trainIdx].pt for m in matches], before.shape, after.shape)


def scale_alignment(before, after):
    """Scale-space fallback with reciprocal ratio matches and global geometry.

    Uses one homography; it never warps local surface differences away.
    Low-texture/logo-only pairs must still be rejected.
    """
    detector = cv2.SIFT_create(nfeatures=3000)
    clahe = cv2.createCLAHE(clipLimit=2.0, tileGridSize=(8, 8))
    kp1, des1 = detector.detectAndCompute(clahe.apply(before), None)
    kp2, des2 = detector.detectAndCompute(clahe.apply(after), None)
    if des1 is None or des2 is None:
        return None, 'insufficient_features'
    matcher = cv2.BFMatcher(cv2.NORM_L2)
    def ratio_pairs(first, second):
        return {p[0].queryIdx: p[0].trainIdx
                for p in matcher.knnMatch(first, second, k=2)
                if len(p) == 2 and p[0].distance < .75 * p[1].distance}
    forward, reverse = ratio_pairs(des2, des1), ratio_pairs(des1, des2)
    pairs = [(i, j) for i, j in forward.items() if reverse.get(j) == i]
    return fit_features([kp2[i].pt for i, _ in pairs],
                        [kp1[j].pt for _, j in pairs], before.shape, after.shape)


def area_alignment(before, after):
    """Return after->before coordinates. Never locally deform/erase defects."""
    h, w = before.shape
    ah, aw = after.shape
    scale = min(1.0, 400 / max(h, w))
    size = (max(32, round(w * scale)), max(32, round(h * scale)))
    first, second = [cv2.GaussianBlur(cv2.resize(image, size).astype(np.float32) / 255,
                                    (7, 7), 0) for image in (before, after)]
    if min(float(first.std()), float(second.std())) < .025:
        return None
    try:
        correlation, warp = cv2.findTransformECC(first, second, np.eye(2, 3, dtype=np.float32),
            cv2.MOTION_AFFINE, (cv2.TERM_CRITERIA_COUNT | cv2.TERM_CRITERIA_EPS, 80, 1e-5), None, 5)
    except cv2.error:
        return None
    if not np.isfinite(warp).all() or not np.isfinite(correlation) or correlation < .97:
        return None
    singular = np.linalg.svd(warp[:, :2], compute_uv=False)
    if np.linalg.det(warp[:, :2]) <= 0 or singular.min() < .8 or singular.max() > 1.25:
        return None
    if abs(warp[0, 2]) > size[0] * .15 or abs(warp[1, 2]) > size[1] * .15:
        return None
    if max(abs(warp[0, 1]), abs(warp[1, 0])) > .2:
        return None
    reference_scale = np.diag([size[0] / w, size[1] / h, 1])
    input_scale = np.diag([size[0] / aw, size[1] / ah, 1])
    warp = np.vstack([warp, [0, 0, 1]])
    matrix = np.linalg.inv(reference_scale) @ np.linalg.inv(warp) @ input_scale
    return matrix


def estimate_alignment(before, after, allow_area=False):
    matrix, reason = feature_alignment(before, after)
    if matrix is not None:
        return matrix, 'orb_homography', None
    matrix, scale_reason = scale_alignment(before, after)
    if matrix is not None:
        return matrix, 'sift_homography', None
    if scale_reason == 'localized_matches':
        reason = scale_reason
    if allow_area:
        matrix = area_alignment(before, after)
        if matrix is not None:
            return matrix, 'ecc_affine', None
    return None, None, reason
