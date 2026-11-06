import unittest
import io
import cv2
import numpy as np
from fastapi import HTTPException, UploadFile
from app import compare_images, decode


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
