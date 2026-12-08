# Third-party notices

FilterLab's original implementation, examples, documentation and assets are available under the [MIT License](LICENSE). `vendor/miniz` supplies the DEFLATE decoder for compressed MAT data. Its upstream copyright and terms accompany both the source and the Windows distribution in [`vendor/miniz/LICENSE`](vendor/miniz/LICENSE). File-level notices are retained in the vendored sources.

The tone implementation is native C++17. Building the desktop application requires MSVC and a Windows SDK. Runtime image decoding uses Windows Imaging Component. The optional MATLAB replay and draft-import scripts are original FilterLab user files. They use a separately licensed MATLAB installation.

See [`assets/README.md`](assets/README.md) for the origin of sample images and course fixtures.

The offline photo classifier uses SqueezeNet 1.1 from the ONNX Model Zoo. The unmodified weights are distributed under Apache License 2.0. The [model card](assets/vision/README.md) records the source and checksum. The [license](assets/vision/LICENSE-Apache-2.0.txt) accompanies the weights. Attribution and individual licenses for classification test photos are in [tests/scene/README.md](tests/scene/README.md).

The optional photo conversation feature installs Qwen3-VL-2B-Instruct and llama.cpp separately. Their source, licenses, pinned versions and local storage location are recorded in the [photo model notes](assets/chat/MODEL-NOTICES.md).
