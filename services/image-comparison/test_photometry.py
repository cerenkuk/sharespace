"""Controlled lighting/defect regressions; these are not real-world accuracy estimates."""
import unittest
import cv2
import numpy as np
from app import compare_images


def surface(seed=9):
    rng = np.random.default_rng(seed)
    image = rng.integers(40, 190, (480, 480, 3), dtype=np.uint8)
    # Add stable larger features alongside the fine material texture.
    for position in ((80, 80), (400, 80), (80, 400), (400, 400)):
        cv2.circle(image, position, 18, (70, 70, 70), 4)
    return image


def relight(image, kind):
    height, width = image.shape[:2]
    y, x = np.mgrid[0:height, 0:width].astype(np.float32)
    value = image.astype(np.float32)
    if kind == 'exposure':
        value = value * 0.55
    elif kind == 'gradient':
        value = value * (0.45 + 0.7 * x / width)[..., None]
    elif kind == 'hotspot':
        field = 0.6 + 0.6 * np.exp(-((x - width * .7)**2 + (y - height * .3)**2) / (width * .35)**2)
        value = value * field[..., None]
    elif kind == 'gamma':
        value = 255 * (value / 255) ** 1.4
    return np.clip(value, 0, 255).astype(np.uint8)


class LightingRegressionTests(unittest.TestCase):
    def test_smooth_lighting_changes_do_not_create_defect_boxes(self):
        for seed in (9, 17):
            before = surface(seed)
            for kind in ('exposure', 'gradient', 'hotspot', 'gamma'):
                with self.subTest(seed=seed, lighting=kind):
                    result = compare_images(before, relight(before, kind))
                    self.assertEqual(result['status'], 'review_required')
                    self.assertEqual(result['boxes'], [])
                    self.assertEqual(result['comparisonMethod'], 'multiscale_log_coherence_v2')

    def test_thin_scratch_survives_lighting_correction(self):
        for kind in ('exposure', 'gradient', 'hotspot', 'gamma'):
            with self.subTest(lighting=kind):
                before = surface()
                changed = before.copy()
                cv2.line(changed, (200, 200), (280, 260), (5, 5, 5), 3)
                result = compare_images(before, relight(changed, kind))
                self.assertEqual(result['status'], 'review_required')
                self.assertTrue(any(box['x'] <= 240 <= box['x'] + box['width'] and
                                    box['y'] <= 230 <= box['y'] + box['height']
                                    for box in result['boxes']))

    def test_small_dark_patch_survives_lighting_correction(self):
        for kind in ('exposure', 'gradient', 'hotspot', 'gamma'):
            with self.subTest(lighting=kind):
                before = surface()
                changed = before.copy()
                cv2.rectangle(changed, (220, 220), (245, 245), (10, 10, 10), -1)
                result = compare_images(before, relight(changed, kind))
                self.assertEqual(result['status'], 'review_required')
                self.assertTrue(any(box['x'] <= 232 <= box['x'] + box['width'] and
                                    box['y'] <= 232 <= box['y'] + box['height']
                                    for box in result['boxes']))

    def test_lost_detail_in_extreme_exposure_requires_review(self):
        before = surface()
        result = compare_images(before, np.full_like(before, 255))
        self.assertEqual(result['status'], 'inconclusive')
        self.assertEqual(result['reason'], 'lost_surface_detail')
        self.assertTrue(result['requiresHumanReview'])

    def test_scratch_without_lighting_change_is_still_marked(self):
        before = surface()
        after = before.copy()
        cv2.line(after, (200, 200), (280, 260), (5, 5, 5), 2)
        result = compare_images(before, after)
        self.assertEqual(result['status'], 'review_required')
        self.assertTrue(any(box['x'] <= 240 <= box['x'] + box['width'] and
                            box['y'] <= 230 <= box['y'] + box['height'] for box in result['boxes']))
