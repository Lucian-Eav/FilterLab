# 离线分类照片和使用授权

在 C++ 源码目录构建后运行下列命令即可检查这五个类别。脚本还会验证未知画面与模型缺失时的返回值。

```powershell
.\tests\scene\verify.ps1 -Exe .\build\Release\FilterLabScene.exe
```

| 文件 | 期望结果 | 图片来源与授权 |
|---|---|---|
| `chelsea.jpg` | `animal` | Stefan van der Walt 拍摄，CC0，PNG 转成 JPEG。[scikit-image 图片资料](https://scikit-image.org/docs/stable/api/skimage.data.html#skimage.data.chelsea) |
| `coffee.jpg` | `food` | Rachel Michetti 摄于 Pikolo Espresso Bar，CC0，PNG 转成 JPEG。[scikit-image 图片资料](https://scikit-image.org/docs/stable/api/skimage.data.html#skimage.data.coffee) |
| `astronaut.jpg` | `portrait` | NASA 宇航员 Eileen Collins 官方照片，公有领域，PNG 转成 JPEG。该案例测试系统人脸检测组件。[scikit-image 图片资料](https://scikit-image.org/docs/stable/api/skimage.data.html#skimage.data.astronaut) |
| `eiffel.jpg` | `city` | Benh LIEU SONG 拍摄，公有领域，缩至长边 640 像素并重新编码。[原始照片和授权](https://commons.wikimedia.org/wiki/File:Tour_Eiffel_Wikimedia_Commons.jpg) |
| `everest.jpg` | `nature` | shrimpo1967 拍摄，Papa Lima Whiskey 2 处理原图，FilterLab 缩至长边 640 像素并重新编码。本照片采用相同的 [CC BY-SA 2.0 协议](https://creativecommons.org/licenses/by-sa/2.0/)。[原始照片和授权](https://commons.wikimedia.org/wiki/File:Mount_Everest_as_seen_from_Drukair2_PLW_edit.jpg) |

安装可选的本地看图模型后，从 C++ 源码目录运行 `.\tests\scene\test_photo_chat.ps1` 可另行验证自然语言对话。脚本向两张不同照片提出相同问题，检查模型是否分别看见杯子和猫，再验证连续两轮关于黑白风格、强度和曝光的编辑。照片和测试对话仅传给本机服务。
