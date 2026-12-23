"""Run labeled, local image-pair regressions without embedding private photos.

This measures pair-level candidate presence, not damage adjudication or precise
localization accuracy. Abstentions and errors are reported independently.
"""
import argparse
import asyncio
import io
import json
from pathlib import Path
from fastapi import HTTPException, UploadFile
from app import compare_images, decode, MAX_BYTES

LABELS = {'unchanged', 'changed', 'unlabeled'}


def summarize(results):
    summary = dict(total=len(results), unchanged=0, changed=0, unlabeled=0,
                   compared=0, inconclusive=0, errors=0, unchangedWithCandidate=0,
                   unchangedWithoutCandidate=0, changedWithCandidate=0,
                   changedWithoutCandidate=0, uncertainOnly=0)
    for result in results:
        summary[result['label']] += 1
        if result['status'] == 'error':
            summary['errors'] += 1
        elif result['status'] == 'inconclusive':
            summary['inconclusive'] += 1
        else:
            summary['compared'] += 1
            if not result['candidateCount'] and result.get('uncertainCandidateCount', 0):
                summary['uncertainOnly'] += 1
                continue
            if result['label'] != 'unlabeled':
                summary[result['label'] + ('WithCandidate' if result['candidateCount'] else 'WithoutCandidate')] += 1
    return summary


async def load(path):
    # Reuse the service's byte/dimension/orientation/resize contract.
    with path.open('rb') as source:
        raw = source.read(MAX_BYTES + 1)
    return await decode(UploadFile(filename=path.name, file=io.BytesIO(raw)))


async def evaluate(manifest_path, *, alignment_estimator=None):
    manifest_path = Path(manifest_path).resolve()
    manifest = json.loads(manifest_path.read_text(encoding='utf-8-sig'))
    cases = manifest.get('cases')
    if not isinstance(cases, list) or not cases:
        raise ValueError('Manifest must contain a non-empty cases list')
    identifiers = set()
    for case in cases:
        if not isinstance(case, dict) or not isinstance(case.get('id'), str) or not case['id'] or case['id'] in identifiers:
            raise ValueError('Each case needs a unique, non-empty string id')
        if case.get('label') not in LABELS:
            raise ValueError('Labels must be unchanged, changed or unlabeled')
        if not all(isinstance(case.get(key), str) and case[key] for key in ('before', 'after')):
            raise ValueError('Each case needs before and after file paths')
        if 'group' in case and (not isinstance(case['group'], str) or not case['group'].strip()):
            raise ValueError('Group must be a non-empty string')
        identifiers.add(case['id'])
    results = []
    for case in cases:
        record = {'id': case['id'], 'label': case['label'], 'group': case.get('group', 'unspecified')}
        try:
            before = await load(manifest_path.parent / case['before'])
            after = await load(manifest_path.parent / case['after'])
            result = compare_images(before, after, case.get('beforeRegion'), case.get('afterRegion'),
                                    alignment_estimator=alignment_estimator)
            record.update(status=result['status'], reason=result.get('reason'),
                          candidateCount=len(result.get('boxes', [])),
                          uncertainCandidateCount=len(result.get('uncertainBoxes', [])),
                          evaluatedCoverage=result.get('evaluatedCoverage'),
                          comparisonMethod=result.get('comparisonMethod'),
                          alignmentMethod=result.get('alignmentMethod'),
                          overallAppearance=result.get('overallAppearance'))
        except (OSError, HTTPException) as error:
            record.update(status='error', reason='file_unavailable' if isinstance(error, OSError) else str(error.detail))
        results.append(record)
    groups = {group: summarize([r for r in results if r['group'] == group])
              for group in sorted({r['group'] for r in results})}
    return {'summary': summarize(results), 'groups': groups, 'results': results,
            'notice': 'Pair-level candidate presence only. Inconclusive/error cases are not successful comparisons. Real-world damage accuracy and localization are not measured.'}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--manifest', required=True, type=Path)
    parser.add_argument('--output', type=Path)
    args = parser.parse_args()
    try:
        report = asyncio.run(evaluate(args.manifest))
    except (ValueError, OSError) as error:
        parser.error(str(error))
    content = json.dumps(report, ensure_ascii=False, indent=2)
    if args.output:
        args.output.write_text(content + '\n', encoding='utf-8')
    else:
        print(content)
    return 1 if report['summary']['errors'] else 0


if __name__ == '__main__':
    raise SystemExit(main())
