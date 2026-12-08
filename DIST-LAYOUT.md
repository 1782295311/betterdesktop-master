# 分发仓结构（DIST-LAYOUT）

本仓不是源码仓，是两件东西：**按需取件树**（`更新器 --fetch` 的下载源）+ **编译产物镜像**（按 v4 源码路径摆放，方便对照）。

结构同步的口径只有一条：**仓里每个路径都必须是 v4 仓里存在、或运行期真会落盘的路径**；对不上的就不许留。

## 三条规则

1. **根目录 = 安装根**。`manifest.json` 里每条的 `path` 同时是"下载 URL 相对路径"和"安装根落点"（`UpdateSource.DownloadSubset` 直接 `ResolveWithin(targetDir, path)`）。所以可选模块的 exe 必须**平铺在根**、用 `required-files.json` 里 `stage=modules` 的原名——挪进子目录会让它装错地方。
2. **`engines/<id>/` = 可选资产树**。今天只有 `engines/ocr/`（`onnxruntime.dll` + PP-OCRv6 模型 + 字表）。这是 v4 `build/scripts/manifests/deps.json` 的唯一 treeBase，`桌面组件` 的后台静默补齐也打这里，不许改名。
3. **其余目录按 v4 源码路径镜像**。`主程序/`、`插件功能/` 下的层级照抄 v4，别自造中间层。

## 顶层对照

| 本仓路径 | v4 对应 | 说明 |
|---|---|---|
| `截图工具.exe` `文字识别引擎.exe` `翻译引擎.exe` `BetterDesktop.Disk.Engine.exe` `BetterDesktop.Clipboard.Engine.exe` `BetterDesktop.Index.Engine.exe` | 模块面 exe（`stage=modules`） | 平铺在根，取自 `dist/modules/<build>` 的 01/04/05 |
| `engines/ocr/` | `engines/ocr` | 资产树，7 文件 58,588,649 B，按 blob（LF）计 |
| `主程序/内核/core/` | `主程序/内核/core` | `betterdesktop-core.exe` + `components.json` + `Cargo.lock` |
| `主程序/宿主/installer/` | `主程序/宿主/installer` | `BetterDesktop.iss` |
| `插件功能/灵动岛/engine/` | `插件功能/灵动岛/engine` | `Cargo.lock` |
| `插件功能/索引引擎/engine-index/` | `插件功能/索引引擎/engine-index` | `Cargo.lock` |
| `插件功能/格式转换/convert-engine/` `convert-lite/` | `插件功能/格式转换/…` | 产物 + `Cargo.lock` |
| `插件功能/热键/hotkey-spec/` | `插件功能/热键/hotkey-spec` | `Cargo.lock` |
| `protocols/` `docs/` `.agents/` `scripts/` | 同名目录 | 镜像区，不参与取件 |
| `manifest.json` `required-files.json` `version.json` `cordis.yml` `install-*.ps1` `BetterDesktop.ico` | 安装根同名文件 | 与当前模块载荷逐字节一致 |
| `i18n/` | 安装根的 `cs/ de/ es/ …` | 本仓自定的归拢（v4 不打散）；不参与取件 |
| `schemes/` `tools/` | v4 无同名目录 | **在制**（2026-11-14 场景/单元、2026-11-25 unity-editor-rs），别动 |
| ~~`_legacy/packages/`~~ | v4 无 `packages/` | v1.4.0 的 .NET 产物（177 文件 206 MB）。2026-12-08 已 `git rm`，需要时从历史取 |
| `verify-fetch-tree.ps1` | — | 本仓自检，见下 |

## 2026-12-07 这次同步

- 5 个 v1.4.0 旧名 exe（`betterdesktop-capture.exe` / `-ocr-engine` / `-translate-engine` / `BetterDesktop.Clipboard.Engine.exe` / `.Index.Engine.exe`）换成 v4 的 6 个模块面产物：名字、字节、时间戳全部取自 `dist/modules/BetterDesktop-2026.12.07.1601-modules`。旧内容仍在 git 历史里。
- `manifest.json` 由 12 条改 13 条（6 exe + 7 资产），`size/sha256` 按**将要提交的 blob** 重算——字表是 74,960 / 27,916 B（LF），不是 Windows 工作区的 93,672 / 35,094 B。
- `required-files.json` / `version.json` / `cordis.yml` / `install-betterdesktop.ps1` / `uninstall-betterdesktop.ps1` 从载荷刷新（此前是 2026-10-09 的副本）。
- 删 `capabilities.json`、`desktop.yml`：v4 已无任何 C#/Rust 代码读它们（`verify-capabilities.ps1` 也已删除），留着只会误导取件源。
- 镜像目录改名到 v4 路径：`core/`→`主程序/内核/core/`，`engine/`→`插件功能/灵动岛/engine/`，`engine-index/`→`插件功能/索引引擎/engine-index/`，`native/convert-*`→`插件功能/格式转换/`，`shared/hotkey-spec`→`插件功能/热键/hotkey-spec`，`installer/`→`主程序/宿主/installer/`。`packages/` 收进 `_legacy/`（次日 2026-12-08 直接删除）。

## 校验

```powershell
pwsh -NoProfile -File .\verify-fetch-tree.ps1
```

六条规则，任一不满足即非零退出：

- **R1** `files` 非空且 `fileCount` 自洽（空集合会让后面全真空通过）。
- **R2** 每条 `path` 在树里真的存在。
- **R3** `size` / `sha256` 对得上磁盘。
- **R4** 文本类（`*.txt` 等）清单大小必须是 blob（LF）字节，不是工作区字节——`core.autocrlf=true` 下两者差的正是 CRLF 数量。2026-12-07 曾把这个差当成"上游截断"。
- **R5** 根上的每个文件都必须被 `required-files.json` 的 `stage=modules` 认领，否则就是"发出去没人装"。
- **R6** `engines/ocr` 树与清单条目双向相等，防树里有、清单漏提。

已做过一次负面自测：把字表大小改回 93,672，R3/R4 同时报红。

## 仍未同步（等拍板，不是漏做）

- `_legacy/packages/` 已删除（2026-12-08，177 文件 206 MB）：内容是 v3 的包级产物，v4 已无 `packages/`。删的是检出体积，取件不受影响；文件仍在 `ea32845` 与更早的提交里可找回。
- `scripts/`：是 v4 `build/scripts` 的旧副本（66 vs 96 个脚本），改名成 `build/scripts` 会让 `docs/` 里 100+ 处历史引用断链，所以先不动。
- `schemes/`、`tools/` 属在制目录，结构与 v4 无关，等它们在 v4 落地后再对齐。
- 本机 `github.com:443` 连不通（Connection was reset），这批改动**只能先落本地**，push 得换网络或用带 token 的通道。
