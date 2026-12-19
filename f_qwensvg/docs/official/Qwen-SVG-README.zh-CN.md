<p align="center">
  <a href="https://ofasys-vgen-shanghai.oss-cn-shanghai.aliyuncs.com/qwen-svg/master/2b21ec2-20261209T183415Z/assets/Qwen-SVG-Banner-Loop_ZH.webp?OSSAccessKeyId=LTAI5t8TikiJXmb33ncSnHJz&amp;Expires=1828377255&amp;Signature=oSlkImHiD1Y3Ajbx4W1Y8b%2F2W9I%3D"><img src="https://ofasys-vgen-shanghai.oss-cn-shanghai.aliyuncs.com/qwen-svg/master/2b21ec2-20261209T183415Z/github-previews/Qwen-SVG-Banner-Loop_ZH.webp?OSSAccessKeyId=LTAI5t8TikiJXmb33ncSnHJz&amp;Expires=1828377255&amp;Signature=kf98Xru3SG0TrKgr8a%2BP4mFq1uY%3D" alt="Qwen-SVG，视觉、语言与音频的统一代码生成"></a>
</p>


<p align="center">
  📖 <a href="README.zh-CN.md">中文</a> &nbsp;|&nbsp;
  🌐 <a href="README.md">英文</a>
</p>

<p align="center">
  🏠 <a href="https://qwen.ai/blog?id=qwen-svg&show-html=home">主页</a> &nbsp;|&nbsp;
  📝 <a href="https://qwen.ai/blog?id=qwen-svg">博客</a> &nbsp;|&nbsp;
  📄 <a href="https://arxiv.org/abs/2612.15631">论文</a>
</p>

## 概要

**多模态智能的核心挑战在于模态间的语义对齐。** 语言以符号承载显式语义，视觉以像素记录时空变化，音频以波形刻画声学动态。视觉与音频通常需映射至隐空间以提取语义，但其表征往往隐式且难以解释。
要从根本上弥合模态间的语义鸿沟，就需要一种显式、统一且可解释的表征。基于此，我们提出：

**Qwen-SVG 以纯代码表征，实现视觉、语言与音频的统一生成。**

- **视觉｜以码绘形🎨**：以 `<path>` 绘制形状、`<linearGradient>` 刻画光影、`<animateTransform>` 驱动运动，支持图像和视频生成。
- **语言｜以码书文✍️**：以 `<text>` 排版多语种文字，以 `<path>` 勾勒艺术字形，兼顾标准排版与书法表达。
- **音频｜以码传声🎵**：以 `<cosine>` 量化余弦系数，以 `<band>` 表征低幅噪声，经 JavaScript 解码重建语音、音效和音乐。

## 一份代码，“写”出多种模态


<p align="center">
  <a href="https://ofasys-vgen-shanghai.oss-cn-shanghai.aliyuncs.com/qwen-svg/blog/ae59879-20261208T181805Z/assets/tea-scene.gif?OSSAccessKeyId=LTAI5t8TikiJXmb33ncSnHJz&amp;Expires=1828347212&amp;Signature=bxklzLtdYkQ%2BJFMTKBP7fDsEbjE%3D"><img src="https://ofasys-vgen-shanghai.oss-cn-shanghai.aliyuncs.com/qwen-svg/github/previews/fa222ed-20261209T103039Z/tea-scene.webp?OSSAccessKeyId=LTAI5t8TikiJXmb33ncSnHJz&amp;Expires=1828347212&amp;Signature=%2FIf%2BKJagmLShe9mH5IXEDmw4bIM%3D" alt="Qwen-SVG，左侧显示生成代码，右侧依次呈现角色动作、中文字幕与重建的语音波形。"></a>
</p>

在喝茶对白中，**CodeImage 写形态，CodeVideo 写动作，CodeLanguage 写字幕，CodeAudio 写声音**：
哆啦 A 梦与茶杯的外观由 CodeImage 描绘，举杯的动作由 CodeVideo 驱动，对白字幕由 CodeLanguage 呈现，角色语音由 CodeAudio 表征。
四类代码写入同一份SVG文件，经浏览器渲染与 JavaScript 音频解码，共同呈现完整的音画场景。
点击查看[渲染好的有声视频（MP4）](https://ofasys-vgen-shanghai.oss-cn-shanghai.aliyuncs.com/qwen-svg/blog/f135dd4-20261208T200926Z/assets/01doreamen.mp4?OSSAccessKeyId=LTAI5t8TikiJXmb33ncSnHJz&Expires=1828347212&Signature=eh6busEUAj1YoNiuHo1nseRh210%3D) ，或者点击查看[有声视频源码（SVG）](https://ofasys-vgen-shanghai.oss-cn-shanghai.aliyuncs.com/qwen-svg/github/main/2ab3fa0-20261209T101332Z/assets/01doreameng.svg?OSSAccessKeyId=LTAI5t8TikiJXmb33ncSnHJz&Expires=1828347212&Signature=WIV%2B1joU1HCve4IsQjgh8G27m5U%3D) ，下载到本地使用浏览器打开。（注意：由于部分浏览器对自动播放声音的限制，可能需要点击屏幕才能播放声音）


## 视觉｜以码绘形

### CodeImage · 以路径绘形，以渐变赋色

CodeImage 以 `<path>` 和基本图形构建物体，以 `<linearGradient>` 等渐变描述光影与材质，并通过 `<g>` 按物体或部件组织代码。基于此，图像不仅能被渲染，也能被轻松的按结构定位和修改。
紫花与茶杯的案例展示了从照片到代码的转换：路径勾勒轮廓，渐变表现花瓣与茶汤的层次，透明度呈现玻璃质感。
点击查看[渲染好的图像（PNG）](https://ofasys-vgen-shanghai.oss-cn-shanghai.aliyuncs.com/qwen-svg/blog/f135dd4-20261208T200926Z/assets/02lilac.png?OSSAccessKeyId=LTAI5t8TikiJXmb33ncSnHJz&Expires=1828347212&Signature=DL9nNUz1Ujs5%2FmoBtWpllS4FPgk%3D) ，或者点击查看[图像源码（SVG）](https://ofasys-vgen-shanghai.oss-cn-shanghai.aliyuncs.com/qwen-svg/add-project-page/97da417-20261208T181654Z/assets/lilac.svg?OSSAccessKeyId=LTAI5t8TikiJXmb33ncSnHJz&Expires=1828347212&Signature=0%2BKdR4J6u7zsiKVW2cnOTnw2Fck%3D) ，下载到本地使用浏览器打开。

<p align="center">
  <a href="https://ofasys-vgen-shanghai.oss-cn-shanghai.aliyuncs.com/qwen-svg/blog/b164b2e-20261208T191826Z/assets/PixelImage-CodeImage.gif?OSSAccessKeyId=LTAI5t8TikiJXmb33ncSnHJz&amp;Expires=1828347212&amp;Signature=Mvk0Ukky7l4HOvgRwAcU7b%2B5HxE%3D"><img src="https://ofasys-vgen-shanghai.oss-cn-shanghai.aliyuncs.com/qwen-svg/github/previews/fa222ed-20261209T103039Z/PixelImage-CodeImage.webp?OSSAccessKeyId=LTAI5t8TikiJXmb33ncSnHJz&amp;Expires=1828347212&amp;Signature=QFMSC8SRVSF6enDmUPPZ9Jrrv7Q%3D" alt="参考照片、逐层绘制的矢量图与同步高亮的 SVG 代码，展示紫花和茶杯如何由代码构成。"></a>
</p>

### CodeVideo · 以变换赋动，以时间编排

CodeVideo 在图像结构上加入运动与时间：以 `<animateTransform>` 或 CSS `@keyframes` 控制平移、旋转与缩放，将静态物体组织为动态场景。物体如何运动、何时运动，都由代码中的参数与关键帧描述。
蝴蝶案例将扇翅、身体姿态，以及它在花丛间的飘移分别交给不同的关键帧规则控制。
点击查看[渲染好的视频（MP4）](https://ofasys-vgen-shanghai.oss-cn-shanghai.aliyuncs.com/qwen-svg/master/2b21ec2-20261209T183415Z/assets/03butterfly.mp4?OSSAccessKeyId=LTAI5t8TikiJXmb33ncSnHJz&Expires=1828377255&Signature=o%2FeM3t00emeu9j6%2BOZbBrISf4dY%3D) ，或者点击查看[视频源码（SVG）](https://ofasys-vgen-shanghai.oss-cn-shanghai.aliyuncs.com/qwen-svg/master/2b21ec2-20261209T183415Z/assets/03butterfly.svg?OSSAccessKeyId=LTAI5t8TikiJXmb33ncSnHJz&Expires=1828377255&Signature=qHHVNVwdIcbkHFNaRsVI1IWa1Eg%3D) ，下载到本地使用浏览器打开。

<p align="center">
  <a href="https://ofasys-vgen-shanghai.oss-cn-shanghai.aliyuncs.com/qwen-svg/master/2b21ec2-20261209T183415Z/assets/Qwen-SVG-p14-keyframe-corridor-EN.webp?OSSAccessKeyId=LTAI5t8TikiJXmb33ncSnHJz&amp;Expires=1828377255&amp;Signature=sSFwaDzYk1ylAQvQYDn1mVNFGLw%3D"><img src="https://ofasys-vgen-shanghai.oss-cn-shanghai.aliyuncs.com/qwen-svg/master/2b21ec2-20261209T183415Z/github-previews/Qwen-SVG-p14-keyframe-corridor-EN.webp?OSSAccessKeyId=LTAI5t8TikiJXmb33ncSnHJz&amp;Expires=1828377255&amp;Signature=HLAKtLmd8X7o0bgw6SVbF3vuqyM%3D" alt="蝴蝶的关键帧、运动轨迹与对应 CSS 代码，展示动作和位移的代码控制。"></a>
</p>


## 语言｜以码书文

CodeLanguage 将文字内容与字形表达统一写入代码，既支持可编辑的多语种排版，也支持以矢量路径呈现艺术书法。我们区分了两种文字生成：
- **以 `<text>` 排版**：保留文字内容，以字体、坐标与间距控制版式。英文诗 *Hope is the thing with feathers* 按行组织为文本元素，文字与布局均可直接编辑。
- **以 `<path>` 写字**：描述字形轮廓与书写轨迹。《春晓》按字组织 `<g>` 分组，以 `ink` 路径定义轮廓、`median` 路径描述笔顺，呈现竖排书法。
点击查看书写轨迹[渲染好的图像（PNG）](https://ofasys-vgen-shanghai.oss-cn-shanghai.aliyuncs.com/qwen-svg/blog/f135dd4-20261208T200926Z/assets/04spring.png?OSSAccessKeyId=LTAI5t8TikiJXmb33ncSnHJz&Expires=1828347212&Signature=QDCf1NKG8%2B4OgnApryYaaLZ96vA%3D) ，或者点击查看[图像源码（SVG）](https://ofasys-vgen-shanghai.oss-cn-shanghai.aliyuncs.com/qwen-svg/github/main/2ab3fa0-20261209T101332Z/assets/04spring.svg?OSSAccessKeyId=LTAI5t8TikiJXmb33ncSnHJz&Expires=1828347212&Signature=Jnh8PRdVgvsXs7fO8hCxT8HpgF8%3D) ，下载到本地使用浏览器打开。

<p align="center">
  <a href="https://ofasys-vgen-shanghai.oss-cn-shanghai.aliyuncs.com/qwen-svg/blog/b164b2e-20261208T191826Z/assets/hope-and-spring-dawn.gif?OSSAccessKeyId=LTAI5t8TikiJXmb33ncSnHJz&amp;Expires=1828347212&amp;Signature=5a3VwtKbjckVo55Ub7qpvQLCva8%3D"><img src="https://ofasys-vgen-shanghai.oss-cn-shanghai.aliyuncs.com/qwen-svg/github/previews/fa222ed-20261209T103039Z/hope-and-spring-dawn.webp?OSSAccessKeyId=LTAI5t8TikiJXmb33ncSnHJz&amp;Expires=1828347212&amp;Signature=Jr1fDwD%2FAJjcE7ZwIHPidiwmqQE%3D" alt="英文诗行与中文书法分别由文本标签和字形路径呈现，旁边展示对应的 SVG 代码。"></a>
</p>




## 音频｜以码传声

CodeAudio 将声音写为可解码的频率成分与能量参数：以 `<cosine>` 存储分窗后的量化余弦系数，以 `<band>` 描述低幅噪声的背景能量包络，配合增益参数，统一表征语音、音效与音乐。
JavaScript 解码器读取这些参数，合成各窗口的波形，再将相邻窗口重叠相加，得到可播放的声音。图中的 WaveAudio 即解码得到的波形；该样例由 107 行代码重建出 73,168 个采样点。

[![JavaScript 解码器读取音频代码，逐步合成频率成分并重建语音波形。](https://ofasys-vgen-shanghai.oss-cn-shanghai.aliyuncs.com/qwen-svg/github/previews/fa222ed-20261209T103039Z/codeaudio-reconstruction.webp?OSSAccessKeyId=LTAI5t8TikiJXmb33ncSnHJz&Expires=1828347212&Signature=expF6PO2BFoiNpcrsfX4Ayi%2FRmQ%3D)](https://ofasys-vgen-shanghai.oss-cn-shanghai.aliyuncs.com/qwen-svg/blog/b164b2e-20261208T191826Z/assets/codeaudio-reconstruction.gif?OSSAccessKeyId=LTAI5t8TikiJXmb33ncSnHJz&Expires=1828347212&Signature=AOkzpNIRJx0TIrrGed9SoKQ0NzE%3D)

> 在欢快跳跃的卡通配乐伴奏下，一个带有浓重鼻音的童声俏皮地念道：“统一代码表征，码出万形万声，提前祝大家二零二七新年快乐”。欢快的伴奏乐曲利落地收尾回落。

[点击下载解码后的MP3](https://ofasys-vgen-shanghai.oss-cn-shanghai.aliyuncs.com/qwen-svg/tmp/shinchan-20261210T080258Z/%E8%9C%A1%E7%AC%94%E5%B0%8F%E6%96%B0.mp3?OSSAccessKeyId=LTAI5t9A9sgMbfwc31wizxYZ&Expires=1828425779&Signature=Jtdjvecn7KtlwJEdgrn%2B3JcicWY%3D)，或者[点击下载原始SVG](https://ofasys-vgen-shanghai.oss-cn-shanghai.aliyuncs.com/qwen-svg/tmp/shinchan-20261210T080258Z/%E8%9C%A1%E7%AC%94%E5%B0%8F%E6%96%B0.svg?OSSAccessKeyId=LTAI5t9A9sgMbfwc31wizxYZ&Expires=1828425778&Signature=HG9Ke4drNmB0MXMUgFrHx368WFI%3D)。





### 从曲线到波形

[![左侧调整控制点改变贝塞尔曲线，右侧调整余弦系数改变合成波形。](https://ofasys-vgen-shanghai.oss-cn-shanghai.aliyuncs.com/qwen-svg/github/previews/fa222ed-20261209T103039Z/bezier-and-cosine.webp?OSSAccessKeyId=LTAI5t8TikiJXmb33ncSnHJz&Expires=1828347212&Signature=8Gd8ODvPNPbCPRMn1Xj3%2BXBDIiA%3D)](https://ofasys-vgen-shanghai.oss-cn-shanghai.aliyuncs.com/qwen-svg/blog/b164b2e-20261208T191826Z/assets/bezier-and-cosine.gif?OSSAccessKeyId=LTAI5t8TikiJXmb33ncSnHJz&Expires=1828347212&Signature=ksaJYttTZx%2FvShhoJt3fzBiVIF8%3D)

CodeImage 通过控制点的加权组合绘制曲线，CodeAudio 通过加窗余弦分量的加权组合重建声音。前者调整空间中的形状，后者调整时间中的振荡，两者都以显式参数组织内容。

### 分窗与编码

[![音频被划分为相互重叠的短窗，每个窗口对应一组余弦系数代码。](https://ofasys-vgen-shanghai.oss-cn-shanghai.aliyuncs.com/qwen-svg/github/previews/fa222ed-20261209T103039Z/codeaudio-windowing.webp?OSSAccessKeyId=LTAI5t8TikiJXmb33ncSnHJz&Expires=1828347212&Signature=rbauwp7ZmIWItywqA8a7vMNci4E%3D)](https://ofasys-vgen-shanghai.oss-cn-shanghai.aliyuncs.com/qwen-svg/blog/7e374b8-20261208T180556Z/assets/audio-windows.jpg?OSSAccessKeyId=LTAI5t8TikiJXmb33ncSnHJz&Expires=1828347212&Signature=QrPw4Oj1LjwxzcnmQFg90Ew%2BLiU%3D)

CodeAudio 将波形划分为相互重叠的短窗，采用基于修正离散余弦变换（MDCT）的 C-DCT 编码余弦系数。图示普通话样例采用 16 kHz 采样率，窗口长 64 毫秒、步长 32 毫秒；每个 `<cosine>` 元素记录一窗中选取的频率序号及其量化系数。

### 系数与增益

[![加窗余弦分量按带符号系数叠加，形成窗口内的音频波形。](https://ofasys-vgen-shanghai.oss-cn-shanghai.aliyuncs.com/qwen-svg/github/previews/fa222ed-20261209T103039Z/codeaudio-cosines.webp?OSSAccessKeyId=LTAI5t8TikiJXmb33ncSnHJz&Expires=1828347212&Signature=CFyjQTczYBWLjpDeOO51X0nMqIg%3D)](https://ofasys-vgen-shanghai.oss-cn-shanghai.aliyuncs.com/qwen-svg/blog/b164b2e-20261208T191826Z/assets/codeaudio-cosines.gif?OSSAccessKeyId=LTAI5t8TikiJXmb33ncSnHJz&Expires=1828347212&Signature=X91BxnXcGSp%2B6RNIOlzmSjZxtlM%3D)

`bins` 存储频率序号与带符号系数，`gainOffsetDb` 控制窗口相对所在块的增益偏移。例如，下面这行来自单簧管圆舞曲，记录第 9.536 秒处窗口的增益偏移，以及频率序号 50 对应的量化系数：

```xml
<cosine at="9.536s" gainOffsetDb="-20" bins="50:-9"/>
```

## 总结

Qwen-SVG 的意义不止于尝试以纯代码统一生成视觉、语言与音频，更在于探索一种面向通用智能的新范式：**将多模态世界从隐式的连续信号，转化为可读、可编辑、可组合、可执行的结构化代码。**
在这一框架下，模型不再只是生成像素与波形，而是在构建能够被理解、修改和运行的世界描述。我们希望通过发布 Qwen-SVG，推动多模态生成从 **“感知层面的逼真”** 迈向 **“语义层面的统一”**，从 **“黑盒采样”** 迈向 **“可控创造”**，并进一步连接推理、工具使用与环境交互。

受限于 SVG 的表达边界，Qwen-SVG 尚不足以刻画真实世界的全部复杂性，它只是一次初步探索。但代码远不止 SVG：它可以成为连接感知、推理与行动的统一媒介。我们期待以此为起点，走向更宏大的目标——**智能的未来，不只是生成世界的表象，更是理解、书写并运行世界的结构。**

## 引用

```bibtex
@misc{QwenSVG,
      title  = {{Qwen-SVG}: Unified Vision-Language-Audio Generation via Pure Code Representation},
      author = {Zhang, Zekai and Zhang, Yanran and Yin, Shengming and Yan, Kun and Xu, Xiao and Liu, Dayiheng and Zheng, Bo and Wu, Chenfei},
      year={2026},
      eprint={2612.15631},
      archivePrefix={arXiv},
      primaryClass={cs.AI},
      url={https://arxiv.org/abs/2612.15631}, 
}
```
