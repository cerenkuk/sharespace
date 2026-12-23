import unittest
import io
import asyncio
import cv2
import numpy as np
from fastapi import HTTPException, UploadFile
from app import compare, compare_images, crop_region, decode


class ComparisonTests(unittest.TestCase):
    def test_featureless_images_are_inconclusive(self):
        image = np.zeros((300, 300, 3), dtype=np.uint8)
        self.assertEqual(compare_images(image, image)["status"], "inconclusive")

    def test_identical_textured_images_have_high_similarity(self):
        rng = np.random.default_rng(42)
        image = rng.integers(0, 256, (400, 400, 3), dtype=np.uint8)
        result = compare_images(image, image.copy())
        self.assertEqual(result["status"], "review_required")
        self.assertGreater(result["similarity"], 0.99)
        self.assertEqual(result["boxes"], [])

    def test_visible_change_is_marked(self):
        rng = np.random.default_rng(42)
        image = rng.integers(0, 256, (400, 400, 3), dtype=np.uint8)
        changed = image.copy()
        cv2.rectangle(changed, (140, 140), (240, 240), (255, 255, 255), -1)
        result = compare_images(image, changed)
        self.assertEqual(result["status"], "review_required")
        self.assertTrue(result["boxes"])
        self.assertTrue(result["requiresHumanReview"])

    def test_thin_boundary_change_is_not_reported_as_whole_object_damage(self):
        rng = np.random.default_rng(42)
        before = rng.integers(0, 256, (400, 400, 3), dtype=np.uint8)
        after = before.copy()
        cv2.rectangle(after, (10, 10), (390, 390), (255, 255, 255), 8)
        result = compare_images(before, after)
        self.assertEqual(result['status'], 'inconclusive')
        self.assertEqual(result['reason'], 'distributed_differences')
        self.assertNotIn('boxes', result)
        self.assertNotIn('annotatedImageBase64', result)
        self.assertTrue(result['requiresHumanReview'])

    def test_distributed_changes_require_review_not_a_clean_bill(self):
        rng = np.random.default_rng(42)
        before = rng.integers(0, 256, (600, 600, 3), dtype=np.uint8)
        after = before.copy()
        for x in (60, 260, 460):
            for y in (60, 260, 460):
                cv2.rectangle(after, (x, y), (x + 80, y + 80), (255, 255, 255), -1)
        result = compare_images(before, after)
        self.assertEqual(result['status'], 'inconclusive')
        self.assertEqual(result['reason'], 'distributed_differences')
        self.assertNotIn('boxes', result)
        self.assertTrue(result['requiresHumanReview'])

    def scene_pair(self):
        rng = np.random.default_rng(7)
        before = rng.integers(0, 256, (600, 600, 3), dtype=np.uint8)
        after = rng.integers(0, 256, (600, 600, 3), dtype=np.uint8)
        after[150:450, 150:450] = before[150:450, 150:450]
        region = {"x": 0.25, "y": 0.25, "width": 0.5, "height": 0.5}
        return before, after, region

    def test_selected_object_ignores_changed_background(self):
        before, after, region = self.scene_pair()
        result = compare_images(before, after, region, region)
        self.assertEqual(result["status"], "review_required")
        self.assertEqual(result["comparisonScope"], "selected_regions")
        self.assertEqual(result["boxes"], [])
        self.assertGreater(result["similarity"], 0.99)

    def test_object_damage_is_retained_despite_changed_background(self):
        before, after, region = self.scene_pair()
        cv2.rectangle(after, (240, 240), (300, 300), (255, 255, 255), -1)
        result = compare_images(before, after, region, region)
        self.assertEqual(result["status"], "review_required")
        self.assertTrue(result["boxes"])
        self.assertTrue(any(b["x"] <= 120 <= b["x"] + b["width"] and
                            b["y"] <= 120 <= b["y"] + b["height"] for b in result["boxes"]))

    def test_object_translation_with_independent_regions(self):
        before, after, region = self.scene_pair()
        after[90:390, 210:510] = before[150:450, 150:450]
        second = {"x": 0.35, "y": 0.15, "width": 0.5, "height": 0.5}
        result = compare_images(before, after, region, second)
        self.assertEqual(result["boxes"], [])
        self.assertGreater(result["similarity"], 0.99)

    def test_mild_exposure_shift_does_not_mark_damage(self):
        rng = np.random.default_rng(42)
        before = rng.integers(20, 220, (400, 400, 3), dtype=np.uint8)
        after = (before.astype(np.int16) + 15).astype(np.uint8)
        result = compare_images(before, after)
        self.assertEqual(result["status"], "review_required")
        self.assertEqual(result["boxes"], [])

    def test_large_change_is_inconclusive_instead_of_large_damage_box(self):
        rng = np.random.default_rng(42)
        before = rng.integers(0, 256, (400, 400, 3), dtype=np.uint8)
        after = before.copy()
        after[80:330, 80:330] = 255
        result = compare_images(before, after)
        self.assertEqual(result["status"], "inconclusive")
        self.assertNotIn("boxes", result)

    def test_invalid_and_too_small_regions_are_rejected(self):
        image = np.zeros((400, 400, 3), dtype=np.uint8)
        for region in [[], {}, {"x": -0.1, "y": 0, "width": 1, "height": 1},
                       {"x": 0.5, "y": 0, "width": 1, "height": 1},
                       {"x": 0, "y": 0, "width": float("nan"), "height": 1},
                       {"x": 0, "y": 0, "width": 0.05, "height": 1}]:
            with self.subTest(region=region), self.assertRaises(HTTPException):
                crop_region(image, region)

    def test_region_pair_is_required(self):
        before, after, region = self.scene_pair()
        with self.assertRaises(HTTPException):
            compare_images(before, after, region, None)

    def test_upload_regions_reach_comparison(self):
        import json
        before, after, region = self.scene_pair()
        files = {name: UploadFile(filename=name + '.png', file=io.BytesIO(cv2.imencode('.png', image)[1].tobytes()))
                 for name, image in [('before', before), ('after', after)]}
        result = asyncio.run(compare(files['before'], files['after'], json.dumps(region), json.dumps(region)))
        self.assertEqual(result['comparisonScope'], 'selected_regions')
        self.assertEqual(result['boxes'], [])


class UploadTests(unittest.IsolatedAsyncioTestCase):
    async def test_corrupt_upload_is_rejected(self):
        with self.assertRaises(HTTPException) as error:
            await decode(UploadFile(file=io.BytesIO(b'not an image')))
        self.assertEqual(error.exception.status_code, 422)

    async def test_valid_png_is_decoded(self):
        ok, encoded = cv2.imencode('.png', np.zeros((100, 100, 3), dtype=np.uint8))
        self.assertTrue(ok)
        image = await decode(UploadFile(file=io.BytesIO(encoded.tobytes())))
        self.assertEqual(image.shape, (100, 100, 3))


if __name__ == '__main__':
    unittest.main()
