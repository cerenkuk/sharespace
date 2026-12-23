"""Offline learned-matcher experiment. Never enabled by the HTTP endpoint.

Download weights separately. Optional libraries belong in an experiment
environment, not requirements.txt. Geometry and surface guards stay unchanged.
"""
import argparse
import asyncio
import hashlib
import json
from pathlib import Path

import cv2
import numpy as np

from alignment import fit_features
from evaluate import evaluate

MODELS = {
    'lightglue': {
        'sha256': 'fdf01edce8d12078e974d6b37e170307871c074573193a1a52e0f8ab28f3aaac',
        'source': 'https://github.com/fabio-sim/LightGlue-ONNX/releases/tag/v0.1.0',
        'filename': 'superpoint_512_lightglue_end2end.onnx',
        'threshold': .25,
    },
    'loftr': {
        'sha256': '21f5bec5968178e8bc8b7633441836fe5de4f47d861dd2cd7dc38e271b0479ec',
        'source': 'https://huggingface.co/kornia/loftr/tree/0fb3b456cf176746709c38fa9cf80695a1c82dac',
        'filename': 'loftr_outdoor.ckpt',
        'threshold': .5,
    },
}


def prepare(gray):
    h, w = gray.shape
    scale = min(1, 640 / max(h, w))
    nw, nh = max(8, int(w * scale) // 8 * 8), max(8, int(h * scale) // 8 * 8)
    image = cv2.resize(gray, (nw, nh))[None, None].astype(np.float32) / 255
    return image, np.float32([nw / w, nh / h])


class LearnedMatcher:
    def __init__(self, backend, model):
        self.backend = backend
        self.config = MODELS[backend]
        model = Path(model)
        with model.open('rb') as source:
            digest = hashlib.file_digest(source, 'sha256').hexdigest()
        if digest != self.config['sha256']:
            raise ValueError('Model SHA256 does not match the pinned experiment')
        self.metadata = dict(self.config, backend=backend, maxSide=640)
        if backend == 'lightglue':
            import onnxruntime as ort
            options = ort.SessionOptions()
            options.intra_op_num_threads = 4
            options.inter_op_num_threads = 1
            self.model = ort.InferenceSession(str(model), sess_options=options,
                                            providers=['CPUExecutionProvider'])
            self.metadata['runtime'] = f'onnxruntime {ort.__version__}'
        else:
            import torch
            from kornia.feature import LoFTR
            torch.set_num_threads(4)
            self.torch = torch
            self.model = LoFTR(pretrained=None).eval()
            self.model.load_state_dict(torch.load(str(model), map_location='cpu',
                                                  weights_only=True)['state_dict'])
            self.metadata['runtime'] = f'torch {torch.__version__}'

    def __call__(self, before, after, allow_area=False):
        first, scale0 = prepare(before)
        second, scale1 = prepare(after)
        if self.backend == 'lightglue':
            k0, k1, m0, _, scores, _ = self.model.run(None, {'image0': first, 'image1': second})
            valid = (m0[0] >= 0) & (scores[0] >= self.config['threshold'])
            points0 = k0[0][np.where(valid)[0]]
            points1 = k1[0][m0[0][valid]]
        else:
            with self.torch.inference_mode():
                matches = self.model({'image0': self.torch.from_numpy(first),
                                      'image1': self.torch.from_numpy(second)})
            valid = matches['confidence'].numpy() >= self.config['threshold']
            points0 = matches['keypoints0'].numpy()[valid]
            points1 = matches['keypoints1'].numpy()[valid]
        target = (points0 + .5) / scale0 - .5
        source = (points1 + .5) / scale1 - .5
        matrix, reason = fit_features(source, target, before.shape, after.shape)
        return matrix, self.backend if matrix is not None else None, reason


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--backend', choices=MODELS, required=True)
    parser.add_argument('--model', type=Path, required=True)
    parser.add_argument('--manifest', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    if args.output.exists():
        parser.error('Output already exists; preserve earlier experiment reports')
    try:
        matcher = LearnedMatcher(args.backend, args.model)
        report = asyncio.run(evaluate(args.manifest, alignment_estimator=matcher))
    except (ImportError, OSError, ValueError) as error:
        parser.error(str(error))
    report['experiment'] = matcher.metadata
    with args.output.open('x', encoding='utf-8') as output:
        json.dump(report, output, ensure_ascii=False, indent=2)
        output.write('\n')
    print(json.dumps(report['groups'], indent=2))
    return 1 if report['summary']['errors'] else 0


if __name__ == '__main__':
    raise SystemExit(main())
