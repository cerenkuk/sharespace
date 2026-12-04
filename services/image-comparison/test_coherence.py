"""False-candidate filtering must preserve new energy and uncertainty."""
import unittest
from unittest.mock import patch

import cv2
import numpy as np

from app import compare_images
from photometry import coherent_candidates, surface_difference


class CoherenceTests(unittest.TestCase):
    def test_new_strong_line_is_not_removed_as_same_phase(self):
        before = np.full((240, 320), 120, np.uint8)
        after = before.copy()
        cv2.line(before, (100, 100), (180, 140), 117, 3)
        cv2.line(after, (100, 100), (180, 140), 5, 3)
        valid = np.ones(before.shape, bool)
        _, raw = surface_difference(before, after, valid)
        result = coherent_candidates(before, after, valid, raw)
        self.assertGreater(np.count_nonzero(raw[115:125, 135:145]), 0)
        self.assertGreater(np.count_nonzero(result[115:125, 135:145]), 0)

    def test_unobserved_border_is_never_suppressed(self):
        image = np.random.default_rng(37).integers(40, 180, (240, 320), dtype=np.uint8)
        valid = np.ones(image.shape, bool)
        raw = np.zeros_like(image)
        raw[0:10, 50:70] = 255
        raw[100:120, 150:170] = 255
        result = coherent_candidates(image, image, valid, raw)
        np.testing.assert_array_equal(result[0:10, 50:70], raw[0:10, 50:70])
        self.assertEqual(np.count_nonzero(result[100:120, 150:170]), 0)
        self.assertTrue(np.all(result <= raw))

    def test_filter_cannot_hide_whole_scene_uncertainty(self):
        before = np.random.default_rng(42).integers(0, 256, (400, 400, 3), dtype=np.uint8)
        after = before.copy()
        after[80:330, 80:330] = 255
        with patch('app.coherent_candidates', return_value=np.zeros((400, 400), np.uint8)):
            result = compare_images(before, after)
        self.assertEqual(result['status'], 'inconclusive')
        self.assertNotIn('boxes', result)

    def test_small_comparison_does_not_claim_an_unobserved_surface_is_clean(self):
        image = np.random.default_rng(22).integers(0, 256, (80, 80, 3), dtype=np.uint8)
        def identity(before, after, allow_area=False):
            return np.eye(3), 'fixture', None
        result = compare_images(image, image, alignment_estimator=identity)
        self.assertEqual(result['status'], 'inconclusive')
        self.assertEqual(result['reason'], 'insufficient_comparison_area')

    def test_border_mark_remains_visible_as_uncertain_instead_of_disappearing(self):
        image = np.random.default_rng(42).integers(40, 190, (400, 400, 3), dtype=np.uint8)
        changed = image.copy()
        cv2.line(changed, (12, 160), (12, 210), (5, 5, 5), 4)
        result = compare_images(image, changed)
        self.assertEqual(result['status'], 'review_required')
        self.assertTrue(any(b['x'] <= 12 <= b['x'] + b['width'] and
                            b['y'] <= 185 <= b['y'] + b['height'] for b in result['uncertainBoxes']))
        self.assertLess(result['evaluatedCoverage'], result['coverage'])


if __name__ == '__main__':
    unittest.main()
