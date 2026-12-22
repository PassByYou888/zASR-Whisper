# Third-Party Notices

zASR-Whisper original code and documentation are released under the Apache License 2.0 (see `LICENSE`). The project uses or references the following third-party components. Third-party components remain under their own licenses.

## Vendored source

### LingoFuse Python binding, HTTP Bridge, and Pascal binding helpers

- Location: `vendor/lingofuse/`, `clients/pascal/lingofuse_import.pas`, `clients/pascal/lingofuse_helper.pas`
- Copyright: LingoFuse authors
- License: MIT
- License text: `LICENSES/lingofuse-MIT.txt`
- Notes: The Python binding and Bridge are vendored so the service and demos can call the native LingoFuse runtime without a separate pip package. Native shared libraries are not included in this repository and must be supplied by the user.

## Model weights and upstream code

### Whisper large-v3-turbo model (faster-whisper format)

- Model family: OpenAI Whisper large-v3-turbo, https://github.com/openai/whisper
- Faster-whisper conversion: `pengzhendong/faster-whisper-large-v3-turbo`, https://huggingface.co/pengzhendong/faster-whisper-large-v3-turbo
- Default download mirror: https://www.modelscope.cn/models/PassByYou888/faster-whisper-large-v3-turbo
- Model license: MIT, as declared on the model card; copy in `LICENSES/whisper-large-v3-turbo-MIT.txt`.
- OpenAI Whisper code license: MIT; copy in `LICENSES/whisper-MIT.txt`.
- Notes: Model weights are not included in the Git repository. They are downloaded by the user from ModelScope or Hugging Face. The ModelScope mirror is provided only for convenient download access and claims no new copyright over the weights.

### faster-whisper

- Upstream: https://github.com/SYSTRAN/faster-whisper
- License: MIT
- License text: `LICENSES/faster-whisper-MIT.txt`
- Notes: Installed as a Python dependency in the worker environment; source is not vendored into this repository.

### CTranslate2

- Upstream: https://github.com/OpenNMT/CTranslate2
- License: MIT
- License text: `LICENSES/ctranslate2-MIT.txt`
- Notes: Installed as a Python dependency in the worker environment; source is not vendored into this repository.

## Python dependencies installed by the user

The worker and bridge environments install third-party packages from PyPI. These packages are not redistributed by this repository. Their licenses remain with their respective authors, including but not limited to:

- faster-whisper (MIT)
- CTranslate2 (MIT)
- NumPy (BSD-3-Clause)
- SciPy (BSD-3-Clause)
- soundfile and its libsndfile dependency (BSD-3-Clause; libsndfile is LGPL-2.1)
- Flask (BSD-3-Clause)
- requests (Apache-2.0)
- modelscope (Apache-2.0)
- Optional torchaudio, if the user installs it for additional audio formats (BSD-style license)

Review each package's license before redistribution in commercial or regulated environments. The repository does not bundle any of these packages.

## Demo audio

`samples/en.mp3` and `samples/zh.mp3` are small demo input clips included to make the examples and screenshots reproducible. They are not part of the zASR-Whisper source license. If you republish or redistribute these clips outside this demo context, confirm their provenance and terms for your use.