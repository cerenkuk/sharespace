import asyncio
import json
import tempfile
import unittest
from pathlib import Path

import cv2
import numpy as np

from build_evaluation_set import build_set, controls
from evaluate import evaluate


class LocalDatasetTests(unittest.TestCase):
    def test_controls_are_repeatable_and_do_not_modify_source(self):
        image = np.full((120, 160, 3), 150, np.uint8)
        original = image.copy()
        first, second = controls(image, None), controls(image, None)
        self.assertEqual(len(first), 12)
        for (name, label, photo), (other_name, other_label, other) in zip(first, second):
            self.assertEqual((name, label), (other_name, other_label))
            np.testing.assert_array_equal(photo, other)
        np.testing.assert_array_equal(image, original)
        for name, label, photo in first:
            if label == 'changed':
                # Every positive control really adds a dark mark in the center.
                self.assertLess(int(photo[48:65, 40:130].min()), 20, name)

    def test_build_keeps_real_captures_unlabeled_and_refuses_overwrite(self):
        with tempfile.TemporaryDirectory() as root:
            source = Path(root) / 'input.png'
            cv2.imwrite(str(source), np.full((120, 160, 3), 150, np.uint8))
            output = Path(root) / 'dataset'
            path = asyncio.run(build_set(source, source, output))
            manifest = json.loads(path.read_text())
            self.assertEqual(len(manifest['cases']), 25)
            real = manifest['cases'][-1]
            self.assertEqual(real['label'], 'unlabeled')
            self.assertEqual(real['group'], 'independent_captures')
            self.assertTrue(all((output / c['after']).exists() for c in manifest['cases']))
            saved = path.read_bytes()
            with self.assertRaises(FileExistsError):
                asyncio.run(build_set(source, source, output))
            self.assertEqual(path.read_bytes(), saved)

    def test_invalid_regions_do_not_create_partial_dataset(self):
        with tempfile.TemporaryDirectory() as root:
            source = Path(root) / 'input.png'
            output = Path(root) / 'dataset'
            cv2.imwrite(str(source), np.full((120, 160, 3), 150, np.uint8))
            with self.assertRaisesRegex(ValueError, 'both'):
                asyncio.run(build_set(source, source, output,
                                     dict(x=0, y=0, width=1, height=1)))
            self.assertFalse(output.exists())

    def test_report_separates_synthetic_controls_from_independent_captures(self):
        with tempfile.TemporaryDirectory() as root:
            root = Path(root)
            manifest = root / 'cases.json'
            manifest.write_text(json.dumps({'cases': [
                dict(id='control', label='changed', group='synthetic_controls',
                     before='missing.png', after='missing.png'),
                dict(id='real', label='unlabeled', group='independent_captures',
                     before='missing.png', after='missing.png')]}))
            report = asyncio.run(evaluate(manifest))
            self.assertEqual(report['groups']['synthetic_controls']['changed'], 1)
            self.assertEqual(report['groups']['independent_captures']['unlabeled'], 1)
            self.assertEqual(report['groups']['independent_captures']['errors'], 1)
            self.assertEqual(report['groups']['independent_captures']['compared'], 0)


if __name__ == '__main__':
    unittest.main()
