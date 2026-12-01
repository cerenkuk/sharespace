"""Build reproducible local controls from photos, without committing private data.

Synthetic controls test invariances and candidate presence, not real damage
accuracy. Independent captures are deliberately kept in a separate group.
"""
import argparse
import asyncio
import json
from pathlib import Path

import cv2
import numpy as np

from app import crop_region
from evaluate import load


def controls(image, region):
    """Return deterministic variants; unchanged controls contain no added mark."""
    crop_region(image, region)  # Validate using the service coordinate contract.
    pixels = image.astype(np.float32) / 255.0
    h, w = image.shape[:2]
    y, x = np.mgrid[:h, :w].astype(np.float32)
    shade = .65 + .3 * x / max(w - 1, 1)
    encode = lambda values: np.clip(values * 255, 0, 255).astype(np.uint8)
    variants = [
        ('identity', 'unchanged', image.copy()),
        ('exposure', 'unchanged', encode(pixels * .75)),
        ('gamma', 'unchanged', encode(pixels ** 1.25)),
        ('smooth-shading', 'unchanged', encode(pixels * shade[..., None])),
        ('mild-blur', 'unchanged', cv2.GaussianBlur(image, (3, 3), .7)),
        ('translation', 'unchanged', cv2.warpAffine(
            image, np.float32([[1, 0, 4], [0, 1, -3]]), (w, h),
            borderMode=cv2.BORDER_REFLECT_101)),
    ]
    # Different positions and widths prevent a single convenient mark from
    # representing all positive controls. These are artificial ink-like lines.
    r = region or dict(x=0, y=0, width=1, height=1)
    for position, width in ((.3, 2), (.5, 3), (.7, 5)):
        start = (round((r['x'] + r['width'] * position) * (w - 1)),
                 round((r['y'] + r['height'] * .4) * (h - 1)))
        end = (round((r['x'] + r['width'] * (position + .08)) * (w - 1)),
               round((r['y'] + r['height'] * .5) * (h - 1)))
        for lighting, base in (('normal', image), ('shaded', encode(pixels * shade[..., None]))):
            marked = base.copy()
            cv2.line(marked, start, end, (8, 8, 8), width, cv2.LINE_AA)
            variants.append((f'mark-{width}px-{lighting}', 'changed', marked))
    return variants


async def build_set(delivery, returned, output, before_region=None,
                    after_region=None, pair_label='unlabeled'):
    if pair_label not in ('unlabeled', 'unchanged', 'changed'):
        raise ValueError('Invalid independent-capture label')
    if (before_region is None) != (after_region is None):
        raise ValueError('Provide regions for both photos, or neither')
    # Decode both inputs before writing any output. Existing output is never
    # overwritten, including a partially generated dataset from an earlier run.
    photos = [await load(Path(path)) for path in (delivery, returned)]
    regions = [before_region, after_region]
    for photo, region in zip(photos, regions):
        crop_region(photo, region)
    output = Path(output)
    output.mkdir(parents=True, exist_ok=False)
    cases = []
    for index, (photo, region) in enumerate(zip(photos, regions)):
        source = f'source-{index}.png'
        if not cv2.imwrite(str(output / source), photo):
            raise OSError('Could not write source image')
        for name, label, variant in controls(photo, region):
            filename = f'source-{index}-{name}.png'
            if not cv2.imwrite(str(output / filename), variant):
                raise OSError('Could not write control image')
            cases.append(dict(id=f'source-{index}-{name}', label=label,
                              group='synthetic_controls', before=source,
                              after=filename, beforeRegion=region,
                              afterRegion=region))
    cases.append(dict(id='independent-captures', label=pair_label,
                      group='independent_captures', before='source-0.png',
                      after='source-1.png', beforeRegion=before_region,
                      afterRegion=after_region))
    manifest = dict(
        description='Local regression controls; synthetic marks are not real damage.',
        independentCaptureLabelBasis='unlabeled' if pair_label == 'unlabeled' else 'operator_supplied',
        cases=cases)
    path = output / 'cases.json'
    path.write_text(json.dumps(manifest, indent=2) + '\n', encoding='utf-8')
    return path


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--delivery', required=True, type=Path)
    parser.add_argument('--return-photo', required=True, type=Path)
    parser.add_argument('--output', required=True, type=Path)
    parser.add_argument('--before-region', type=json.loads)
    parser.add_argument('--after-region', type=json.loads)
    parser.add_argument('--pair-label', choices=['unlabeled', 'unchanged', 'changed'], default='unlabeled')
    args = parser.parse_args()
    path = asyncio.run(build_set(args.delivery, args.return_photo, args.output,
                                args.before_region, args.after_region, args.pair_label))
    print(path)


if __name__ == '__main__':
    main()
