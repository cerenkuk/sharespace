import asyncio
import json
import tempfile
import unittest
from pathlib import Path
from evaluate import evaluate, summarize


class EvaluationTests(unittest.TestCase):
    def test_uncertain_only_regions_are_not_counted_as_clean_comparisons(self):
        result = summarize([dict(label='unchanged', status='review_required',
                                 candidateCount=0, uncertainCandidateCount=1)])
        self.assertEqual(result['uncertainOnly'], 1)
        self.assertEqual(result['unchangedWithoutCandidate'], 0)

    def test_abstentions_do_not_inflate_unchanged_successes_or_hide_misses(self):
        results = [
            {'label': 'unchanged', 'status': 'review_required', 'candidateCount': 0},
            {'label': 'unchanged', 'status': 'review_required', 'candidateCount': 2},
            {'label': 'unchanged', 'status': 'inconclusive'},
            {'label': 'changed', 'status': 'review_required', 'candidateCount': 1},
            {'label': 'changed', 'status': 'review_required', 'candidateCount': 0},
            {'label': 'changed', 'status': 'inconclusive'},
            {'label': 'unlabeled', 'status': 'error'},
        ]
        result = summarize(results)
        self.assertEqual(result['compared'], 4)
        self.assertEqual(result['inconclusive'], 2)
        self.assertEqual(result['errors'], 1)
        self.assertEqual(result['unchangedWithoutCandidate'], 1)
        self.assertEqual(result['unchangedWithCandidate'], 1)
        self.assertEqual(result['changedWithCandidate'], 1)
        self.assertEqual(result['changedWithoutCandidate'], 1)

    def test_manifest_rejects_unknown_ground_truth_before_running(self):
        with tempfile.TemporaryDirectory() as root:
            path = Path(root) / 'cases.json'
            path.write_text(json.dumps({'cases': [{'id': 'one', 'label': 'probably fine', 'before': 'a.png', 'after': 'b.png'}]}))
            with self.assertRaisesRegex(ValueError, 'Labels'):
                asyncio.run(evaluate(path))

    def test_missing_photos_are_reported_as_errors_not_clean_results(self):
        with tempfile.TemporaryDirectory() as root:
            path = Path(root) / 'cases.json'
            path.write_text(json.dumps({'cases': [{'id': 'one', 'label': 'unchanged', 'before': 'missing.png', 'after': 'missing2.png'}]}))
            report = asyncio.run(evaluate(path))
            self.assertEqual(report['summary']['errors'], 1)
            self.assertEqual(report['summary']['unchangedWithoutCandidate'], 0)


if __name__ == '__main__':
    unittest.main()
