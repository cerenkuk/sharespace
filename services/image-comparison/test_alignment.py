import unittest
import cv2
import numpy as np
from alignment import area_alignment, feature_alignment, scale_alignment, fit_features
from app import compare_images


def smooth_object():
    gray = np.full((400, 500), 225, np.uint8)
    cv2.ellipse(gray, (250, 200), (190, 145), 0, 0, 360, 70, -1)
    gray = cv2.GaussianBlur(gray, (21, 21), 5)
    cv2.putText(gray, 'AB', (228, 205), cv2.FONT_HERSHEY_SIMPLEX, .55, 190, 2)
    return cv2.cvtColor(gray, cv2.COLOR_GRAY2BGR)


FULL = {'x': 0, 'y': 0, 'width': 1, 'height': 1}


class ScaleAlignmentTests(unittest.TestCase):
    @staticmethod
    def textured_plane():
        rng = np.random.default_rng(29)
        gray = np.full((400, 400), 180, np.uint8)
        for _ in range(180):
            center = tuple(int(v) for v in rng.integers(15, 385, 2))
            cv2.circle(gray, center, int(rng.integers(2, 9)), int(rng.integers(15, 240)), -1)
        return cv2.GaussianBlur(gray, (3, 3), .6)

    def test_scale_and_rotation_recover_known_coordinates(self):
        before = self.textured_plane()
        for scale, angle in ((.55, 30), (1.7, -35)):
            with self.subTest(scale=scale, angle=angle):
                size = round(400 * scale)
                transform = cv2.getRotationMatrix2D((200, 200), angle, scale)
                transform[:, 2] += (size - 400) / 2
                after = cv2.warpAffine(before, transform, (size, size), borderValue=180)
                matrix, reason = scale_alignment(before, after)
                self.assertIsNone(reason)
                self.assertIsNotNone(matrix)
                points = np.float32([[140, 140], [260, 140], [140, 260], [260, 260]]).reshape(-1, 1, 2)
                observed = cv2.transform(points, transform)
                restored = cv2.perspectiveTransform(observed, matrix)
                self.assertLess(float(np.max(np.linalg.norm(restored - points, axis=2))), 1.5)

    def test_new_mark_survives_scale_alignment(self):
        before = self.textured_plane()
        marked = before.copy()
        cv2.line(marked, (215, 215), (255, 240), 0, 4)
        after = cv2.resize(marked, (680, 680))
        result = compare_images(cv2.cvtColor(before, cv2.COLOR_GRAY2BGR),
                                cv2.cvtColor(after, cv2.COLOR_GRAY2BGR))
        self.assertEqual(result['status'], 'review_required')
        self.assertTrue(any(b['x'] <= 235 <= b['x'] + b['width'] and
                            b['y'] <= 228 <= b['y'] + b['height'] for b in result['boxes']))

    def test_fallback_handles_large_scale_rotation_without_hiding_a_mark(self):
        before = self.textured_plane()
        transform = cv2.getRotationMatrix2D((200, 200), 40, .35)
        transform[:, 2] += (140 - 400) / 2
        for marked in (False, True):
            with self.subTest(marked=marked):
                after = before.copy()
                if marked:
                    cv2.line(after, (215, 215), (255, 240), 0, 6)
                after = cv2.warpAffine(after, transform, (140, 140), borderValue=180)
                result = compare_images(cv2.cvtColor(before, cv2.COLOR_GRAY2BGR),
                                        cv2.cvtColor(after, cv2.COLOR_GRAY2BGR))
                self.assertEqual(result['status'], 'review_required')
                self.assertEqual(result['alignmentMethod'], 'sift_homography')
                if marked:
                    self.assertTrue(any(b['x'] <= 235 <= b['x'] + b['width'] and
                                        b['y'] <= 228 <= b['y'] + b['height'] for b in result['boxes']))
                else:
                    self.assertEqual(result['boxes'], [])

    def test_source_localization_is_rejected_even_when_target_spreads(self):
        points = np.float32([(x, y) for x in range(30, 370, 60) for y in range(30, 370, 60)])
        # Perfect correspondences cover the small target but only a tiny corner
        # of the much larger input. A target-only hull check accepts this.
        matrix, reason = fit_features(points, points, (400, 400), (2000, 2000))
        self.assertIsNone(matrix)
        self.assertEqual(reason, 'localized_matches')

    def test_unrelated_and_logo_only_inputs_are_not_promoted(self):
        before = self.textured_plane()
        unrelated = np.random.default_rng(14).integers(0, 256, before.shape, dtype=np.uint8)
        self.assertIsNone(scale_alignment(before, unrelated)[0])
        logo = cv2.cvtColor(smooth_object(), cv2.COLOR_BGR2GRAY)
        self.assertIsNone(scale_alignment(logo, logo)[0])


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
