"""Illumination-resistant surface comparison; not a material/damage classifier.

Smooth multiplicative shading is reduced in log intensity at two scales.
Sharp local structure remains available for comparison. A smooth stain and
smooth shading can be indistinguishable: this cannot certify absence of damage.
"""
import cv2
import numpy as np
from skimage.metrics import structural_similarity


def reflectance_detail(gray, valid):
    gray = cv2.GaussianBlur(gray.astype(np.float32), (5, 5), 0)
    log_image = np.log(gray + 8.0)
    # Fixed relative spatial scales, independent of the particular test object.
    scale = max(6.0, min(gray.shape) * 0.04)
    weights = valid.astype(np.float32)
    detail = sum(log_image - cv2.GaussianBlur(log_image * weights, (0, 0), sigma) /
                 np.maximum(cv2.GaussianBlur(weights, (0, 0), sigma), 1e-6)
                 for sigma in (scale, scale * 2)) / 2
    return detail


def surface_difference(before, after, valid):
    first, second = reflectance_detail(before, valid), reflectance_detail(after, valid)
    # Gamma/exposure can also rescale contrast. A single robust global scale
    # preserves sparse defects instead of fitting them away pixel by pixel.
    first_scale = float(np.median(np.abs(first[valid] - np.median(first[valid]))))
    second_scale = float(np.median(np.abs(second[valid] - np.median(second[valid]))))
    if min(first_scale, second_scale) > 0.003:
        second = second * np.clip(first_scale / second_scale, 0.5, 2.0)
    a = np.clip(128 + 100 * first, 0, 255).astype(np.uint8)
    b = np.clip(128 + 100 * second, 0, 255).astype(np.uint8)
    _, similarity = structural_similarity(a, b, full=True, data_range=255)
    residual = np.abs(first - second)
    # Require both changed structure and sufficient local contrast. Merely
    # raising brightness no longer changes the score like a surface defect.
    mask = ((similarity < 0.7) & (residual > 0.10) & valid).astype(np.uint8) * 255
    mask = cv2.morphologyEx(mask, cv2.MORPH_CLOSE, np.ones((3, 3), np.uint8))
    mask[~valid] = 0
    return similarity, mask
