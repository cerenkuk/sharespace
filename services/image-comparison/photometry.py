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


def coherence_support(valid):
    # Largest Gabor radius (lambda=16, sigma=6.4), plus pooling radius.
    radius = int(np.ceil(16 * .4 * 3)) + 12
    return cv2.erode(valid.astype(np.uint8), np.ones((2 * radius + 1,) * 2, np.uint8),
                     borderType=cv2.BORDER_CONSTANT, borderValue=0) > 0


def coherent_candidates(before, after, valid, candidates):
    """Remove candidates only where local phase AND energy remain consistent.

    This is an extra false-candidate filter, not a registration or damage model.
    It never creates candidates or changes whole-scene uncertainty decisions.
    Local energy agreement protects new marks that a phase-only test can erase.
    Unobserved neighborhoods near crop/warp boundaries remain unfiltered.
    """
    if not np.any(candidates):
        return candidates.copy()
    first, second = reflectance_detail(before, valid), reflectance_detail(after, valid)
    scores = np.zeros(first.shape, np.float32)
    balances = np.zeros(first.shape, np.float32)
    weights = np.zeros(first.shape, np.float32)
    for wavelength in (8., 16.):
        sigma = wavelength * .4
        half_size = int(np.ceil(sigma * 3))
        for theta in (0, np.pi / 4, np.pi / 2, 3 * np.pi / 4):
            kernels = []
            for phase in (0, np.pi / 2):
                kernel = cv2.getGaborKernel((2 * half_size + 1,) * 2, sigma,
                                           theta, wavelength, .7, phase, ktype=cv2.CV_32F)
                kernel -= kernel.mean()
                kernel /= np.abs(kernel).sum()
                kernels.append(kernel)
            ar, ai = [cv2.filter2D(first, -1, kernel) for kernel in kernels]
            br, bi = [cv2.filter2D(second, -1, kernel) for kernel in kernels]
            def pool(values):
                return cv2.GaussianBlur(values, (25, 25), 3)
            e1, e2 = pool(ar * ar + ai * ai), pool(br * br + bi * bi)
            cross = cv2.magnitude(pool(ar * br + ai * bi), pool(ai * br - ar * bi))
            agreement = np.minimum(1, cross / (np.sqrt(e1 * e2) + 1e-9))
            weight = np.maximum(e1, e2)
            scores += agreement * weight
            balances += (2 * np.sqrt(e1 * e2) / (e1 + e2 + 1e-9)) * weight
            weights += weight
    # Include the pooling radius: reflected/padded pixels are not evidence.
    support = coherence_support(valid)
    agreement = scores / (weights + 1e-9)
    energy_balance = balances / (weights + 1e-9)
    result = candidates.copy()
    result[(agreement >= .8) & (energy_balance >= .8) & support] = 0
    return result
