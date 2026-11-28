import unittest
import cv2
import numpy as np
from alignment import area_alignment, feature_alignment
from app import compare_images


def smooth_object():
    gray = np.full((400, 500), 225, np.uint8)
    cv2.ellipse(gray, (250, 200), (190, 145), 0, 0, 360, 70, -1)
    gray = cv2.GaussianBlur(gray, (21, 21), 5)
    cv2.putText(gray, 'AB', (228, 205), cv2.FONT_HERSHEY_SIMPLEX, .55, 190, 2)
    return cv2.cvtColor(gray, cv2.COLOR_GRAY2BGR)


FULL = {'x': 0, 'y': 0, 'width': 1, 'height': 1}


class AreaAlignmentTests(unittest.TestCase):
    def test_identical_smooth_object_is_not_rejected_for_localized_logo(self):
        before = smooth_object()
        matrix, reason = feature_alignment(cv2.cvtColor(before, cv2.COLOR_BGR2GRAY), cv2.cvtColor(before, cv2.COLOR_BGR2GRAY))
        self.assertIsNone(matrix)
        self.assertIn(reason, ('localized_matches', 'insufficient_matches', 'insufficient_features'))
        result = compare_images(before, before.copy(), FULL, FULL)
        self.assertEqual(result['status'], 'review_required')
        self.assertEqual(result['alignmentMethod'], 'ecc_affine')
        self.assertEqual(result['boxes'], [])

    def test_translation_and_exposure_on_smooth_object(self):
        before = smooth_object()
        after = cv2.warpAffine(before, np.float32([[1, 0, 5], [0, 1, -4]]), (500, 400), borderValue=(225, 225, 225))
        after = (after.astype(np.float32) * .8).astype(np.uint8)
        result = compare_images(before, after, FULL, FULL)
        self.assertEqual(result['status'], 'review_required')
        self.assertEqual(result['alignmentMethod'], 'ecc_affine')
        self.assertEqual(result['boxes'], [])

    def test_new_mark_is_not_fitted_away_by_area_alignment(self):
        before = smooth_object()
        after = before.copy()
        cv2.line(after, (290, 230), (345, 260), (5, 5, 5), 3)
        result = compare_images(before, after, FULL, FULL)
        self.assertEqual(result['status'], 'review_required')
        self.assertEqual(result['alignmentMethod'], 'ecc_affine')
        self.assertTrue(any(b['x'] <= 318 <= b['x'] + b['width'] and
                            b['y'] <= 245 <= b['y'] + b['height'] for b in result['boxes']))

    def test_uniform_images_have_no_registration_evidence(self):
        gray = np.full((400, 500), 128, np.uint8)
        self.assertIsNone(area_alignment(gray, gray))

    def test_unrelated_image_is_not_accepted_by_fallback(self):
        before = cv2.cvtColor(smooth_object(), cv2.COLOR_BGR2GRAY)
        after = np.random.default_rng(12).integers(0, 255, before.shape, dtype=np.uint8)
        self.assertIsNone(area_alignment(before, after))
