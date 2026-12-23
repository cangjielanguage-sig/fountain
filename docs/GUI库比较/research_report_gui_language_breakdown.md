# CJGUI、仓翠、仓绘、CJMP 的 C / C++ / 仓颉代码占比

- 日期：2026-12-23
- 范围：CJGUI（aiulms/cjgui）、仓翠 CUI（SunriseSummer/CangjieGUI + CangjieArts/CUI 镜像）、仓绘 CangHui（GitCode CjKu/CangHui 0.9.2 镜像与 GitHub Celading/CangHui 0.18.0 上游）、CJMP（CJMP/Engine、CJMP/CJFrontend、CJMP/SystemLibs）。
- 口径说明：GUI 三家用源码行数（不含 Markdown、JSON、图片、二进制；包含测试、示例与模板；ObjC 单列）；CJMP 使用 GitCode 语言统计的源码字节占比（Engine 体量过大，未逐行统计）。两者数值会有几个百分点差异，用于判断量级而非精确审计。

## 一、按源码行数（CJGUI / 仓翠 / 仓绘 0.9.2 镜像）

| 项目 | 统计范围 | 仓颉 | C | C++ | Objective-C | 头文件 | C+C++ 占比 |
|---|---|---:|---:|---:|---:|---:|---:|
| CJGUI | `runtime/cjgui`，共 1,285,116 行 | 1,091,178（84.9%） | 55,727（4.3%） | 43,933（3.4%） | 72,632（5.7%） | 21,646（1.7%） | 7.8% |
| 仓翠 CUI | 全仓源码约 98,074 行 | 94,466（96.3%） | 0 | 3,451（3.5%） | 0 | 157（0.2%） | 3.5% |
| 仓绘 CangHui（GitCode 0.9.2） | 全仓源码 68,266 行 | 68,241（99.96%） | 0 | 0 | 0 | 25（0.04%） | 0% |

补充：
- CJGUI 的 `runtime/cjgui/src` 为 350,385 行、100% 仓颉；C/C++/ObjC 集中在 `platforms/` 与 `native/`。`platforms/` 含 559,782 行仓颉、54,929 行 C、43,933 行 C++、13,085 行头文件；`native/` 含 67,454 行 ObjC。上表未计 `labs/`（约 17.7 MB 的 OHOS 示例/实验副本）。
- 仓翠 CUI 的 3,451 行 C++ = Windows UIA 桥 `cui_uia.cpp` 1,426 行 + `.dev/bench` 探针 2,025 行；只看生产桥接，C++ 约 1.5%。无 C、无 ObjC。
- 仓绘 GitCode 镜像停在 0.9.2，`src` 与 `sdl` 基本全为仓颉，除 25 行 iOS 头文件外无 C/C++/ObjC。

## 二、仓绘最新上游（GitHub Celading/CangHui 0.18.0）

GitHub 语言字节统计（仅取仓颉、C、C++、ObjC 四类）：仓颉 97.1%、C 1.06%、C++ 0.70%、ObjC 1.13%。也就是最新版新增了平台层 C/ObjC/C++ 桥接，但 C+C++ 仅约 1.8%，整体仍以仓颉为主。

## 三、CJMP

- **Engine**（GitCode 语言统计，字节）：C++ 92.84%、C 2.27%、仓颉 0.27%；另有 ObjC++ 0.83%、ObjC 0.14%、Java 0.96%、Python 2.01% 等。只算 C/C++/仓颉/ObjC 系时：C++ 96.36%、C 2.36%、仓颉 0.28%，C+C++ 合计约 98.7%。
- **CJFrontend**（源码行数）：仓颉 135,196 行，占代码行 98.17%（其余为 Python/Shell），C/C++ 为 0。
- **SystemLibs**（字节）：仓颉 37.71%、C++ 19.81%、ObjC 19.80%、Java 14.83%、C 1.88%、Shell 4.38% 等。
- **整体判断**：CJMP 是 C++ 引擎主导的框架，仓颉代码主要集中在前端层；不能算仓颉占主体的项目。

## 四、结论

- **CJGUI**：仓颉约 85%，C/C++/ObjC 原生桥约 15%（C+C++ 约 7.8%）；核心 `src` 纯仓颉，平台层仍有可观的原生代码。
- **仓翠 CUI**：仓颉约 96%，C++ 约 3.5%（其中生产 UIA 桥仅 1,426 行），C/ObjC 为 0。
- **仓绘 CangHui**：旧镜像仓颉约 99.96%，最新上游仓颉约 97%，C/C++/ObjC 合计约 3%。
- **CJMP**：反过来，Engine 的 C++ 占 92.84%（C 2.27%，仓颉 0.27%）；仓颉主要在 CJFrontend（135k 行，98%），整体是 C++ 主导。

## 参考来源

1. https://github.com/aiulms/cjgui （CJGUI 仓库，main 快照 2026-12-23）
2. https://github.com/SunriseSummer/CangjieGUI （仓翠 CUI，main 快照 2026-10-19）
3. https://github.com/Celading/CangHui （仓绘上游 0.18.0，main 快照 2026-10-05）
4. https://gitcode.com/CjKu/CangHui （仓绘 GitCode 镜像 0.9.2）
5. https://gitcode.com/CJMP/Engine 、https://gitcode.com/CJMP/CJFrontend 、https://gitcode.com/CJMP/SystemLibs （CJMP 各仓与 GitCode languages 统计）
6. GitHub API `/repos/{owner}/{repo}/languages` 与 GitCode API `/api/v5/repos/{owner}/{repo}/languages`
