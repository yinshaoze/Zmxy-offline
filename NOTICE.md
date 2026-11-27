# NOTICE

## 来源与许可

本项目是 [constfold/Speculum-4399](https://github.com/constfold/Speculum-4399)（AGPL-3.0）的衍生作品，
针对《造梦西游3》做了平台层模拟、资源代理和入口重构。

* 除 `external/` 目录外，本项目代码按 **AGPL-3.0** 发布，全文见 `LICENSE`。
* `external/unit4399/events/*.as` 是从 4399 平台 SWF 反编译得到的事件类（上游项目同样把这部分排除在 AGPL 之外），
  仅用于离线运行时的兼容，版权归原权利人。
* `swfutil/src/**/Main.kt` 与 `prebuilt/swfutil.jar` 使用 [FFDec](https://github.com/jindrapetrik/jpexs-decompiler)
  的 `ffdec_lib`（GPL 系）构建；jar 内同时打包了 Kotlin 标准库（Apache-2.0）。

## 不包含的内容

本仓库**不包含**：

* 4399 的游戏本体（`Game.swf`）与资源缓存；
* Adobe Flash Player；
* 任何 4399 账号、存档或付费数据。

成品请见 Releases，仅供个人学习交流使用。
