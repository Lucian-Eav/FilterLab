# 离线图像识别模型

`squeezenet1.1-7.onnx` 是 ONNX Model Zoo 发布的 SqueezeNet 1.1 图像分类模型，使用 ImageNet 的 1,000 个类别。权重按 Apache License 2.0 分发，协议全文见同目录 `LICENSE-Apache-2.0.txt`。FilterLab 原样分发 ONNX 模型。

- 上游 [ONNX Model Zoo 模型卡](https://github.com/onnx/models/tree/main/validated/vision/classification/squeezenet) 的 License 一节列明 Apache 2.0。[该权重的模型卡](https://huggingface.co/onnxmodelzoo/squeezenet1.1-7/blob/61e525224ad479521059f4586bcacf50ad3627ca/README.md) 同样标注 `apache-2.0`。
- 文件共 4,956,208 字节。SHA-256 为 `1eeff551a67ae8d565ca33b572fc4b66e3ef357b0eb2863bb9ff47a918cc4088`。
- 来源为 [ONNX Model Zoo 权重](https://huggingface.co/onnxmodelzoo/squeezenet1.1-7/resolve/61e525224ad479521059f4586bcacf50ad3627ca/squeezenet1.1-7.onnx)。[上游类别表](https://github.com/onnx/models/blob/main/validated/vision/classification/synset.txt) 给出分类编号与英文标签的对应关系。

Windows x64 使用系统的 `Windows.AI.MachineLearning` 在 CPU 上执行。模型随软件分发。识别过程只读取本地图片与权重，可在断网环境运行。系统人脸检测组件可用时，占画面至少 2.2% 的人脸可触发人像建议。组件不可用时继续运行 SqueezeNet。

程序把中央区域缩放、裁剪为 224 × 224，按 ImageNet 的 RGB 均值及标准差归一化。权重输出的标签归入动物、食物、城市与建筑、自然及人像五组。最高分类概率至少为 0.10、且所属组的总概率至少为 0.43 时，才采用相应建议。未覆盖的物体、低置信度和很小的图像返回 `unknown`。一张照片只输出一个主要题材，边缘和小尺寸主体可能被漏识别。结果用于推荐色调。

MATLAB 在 Windows 上优先调用同目录中的 `FilterLabScene.exe`。其他平台或辅助程序不可用时，`app/core/fl_scene_native.m` 直接读取这份 ONNX 权重，用基础 MATLAB 完成卷积、池化和分类，无需另外的工具箱。这个后备路径没有 Windows 人脸检测，普通人像可能显示为「主体不确定」。
