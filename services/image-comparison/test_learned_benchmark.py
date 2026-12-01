import tempfile
import unittest
from pathlib import Path

import numpy as np

from app import compare_images
from benchmark_learned import LearnedMatcher, prepare


class LearnedBenchmarkTests(unittest.TestCase):
    def test_bad_weights_are_rejected_before_importing_optional_runtimes(self):
        with tempfile.TemporaryDirectory() as root:
            model = Path(root) / 'model.bin'
            model.write_bytes(b'not approved weights')
            for backend in ('lightglue', 'loftr'):
                with self.subTest(backend=backend), self.assertRaisesRegex(ValueError, 'SHA256'):
                    LearnedMatcher(backend, model)

    def test_preparation_preserves_explicit_per_axis_scaling(self):
        image = np.full((567, 840), 128, np.uint8)
        tensor, scale = prepare(image)
        self.assertEqual(tensor.shape, (1, 1, 432, 640))
        np.testing.assert_allclose(scale, [640 / 840, 432 / 567])
        self.assertAlmostEqual(float(tensor.mean()), 128 / 255, places=5)

    def test_experimental_estimator_does_not_bypass_rejection_guards(self):
        image = np.random.default_rng(34).integers(0, 255, (200, 200, 3), dtype=np.uint8)
        def implausible(before, after, allow_area=False):
            return np.diag([20., 20., 1.]), 'experiment', None
        result = compare_images(image, image, alignment_estimator=implausible)
        self.assertEqual(result['status'], 'inconclusive')
        self.assertEqual(result['reason'], 'implausible_alignment')
        self.assertNotIn('boxes', result)


if __name__ == '__main__':
    unittest.main()
