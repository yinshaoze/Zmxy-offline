# 造梦西游3 离线版（源码）

把 4399 的 Flash 游戏搬下浏览器本地跑。基于 [constfold/Speculum-4399](https://github.com/constfold/Speculum-4399)
（AGPL-3.0，`external/` 下的 4399 事件类除外），补了 4399 平台 API、资源代理和《造梦西游3》的适配。

## 目录

```
main.py              初始化（下载 / 拆壳 / 注入 / 编译）与启动入口
run.py               只跑版入口（不含 init，不依赖 Playwright）
speculum/            嗅探 SWF 地址、调用 swfutil、启动器
backends/            本地 HTTP 服务：资源代理 + 伪平台接口
  private/local.py   未注册请求的兜底（透传 / 空 JSON）
core/                ActionScript：平台模拟器 + 三个拦截类
external/            从 4399 平台 SWF 反编译出来的事件类
swfutil/             Kotlin 写的 SWF 拆壳 / 注入工具（prebuilt/ 里是编好的 jar）
文档/                一键搭建脚本
```

## 用法

```powershell
.\文档\setup-speculum.ps1                     # 首次：装依赖 + 建 venv + 初始化游戏
python main.py run                            # 玩
python main.py init <4399 游戏页地址>          # 换游戏 / 重新下载
python main.py clean [--cache]                # 删生成物（--cache 连资源缓存一起删）
```

## 新环境

需要 **Python 3.10+**（实测 3.14）、JDK（跑 mxmlc 和 swfutil.jar， 25 可用）。

```powershell
py -3 -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt   # playwright / requests / rich / python-dotenv
.\.venv\Scripts\python.exe -m playwright install chromium       # init 嗅探 SWF 才需要
```

## 构建链

* **AS 编译**：Flex SDK 4.16.1 + playerglobal 32，`mxmlc` 走 PATH 里的 `java`（JDK 8+，实测 25 可用）。
* **SWF 拆壳/注入**：`swfutil/prebuilt/swfutil.jar`（已含 FFDec + Kotlin 运行时），
  只有改 `swfutil/src/**/Main.kt` 时才需要 Maven + JDK17 重建：`.\文档\setup-speculum.ps1 -RebuildJar`。
* **打包**：`.\build_run.ps1` 打包 `dist/zmhj3.exe`（PyInstaller 单文件）。

## 平台适配要点

| 位置 | 作用 |
|---|---|
| `core/speculum/interceptor/*.as` | 改写游戏 ABC 常量池，把 `URLLoader`/`Loader`/`ExternalInterface` 指向拦截类 |
| `core/speculum/loader/SpeculumLoader.as` | 伪造 4399 平台对象：登录、存档、点券（固定 50000）、VIP、联盟（半山联盟，贡献 1000） |
| `backends/handler.py` | 资源代理（带缓存）、伪存档、伪实名、本地服务器时间 |
| `backends/private/local.py` | 未知请求兜底：绝对地址透传真实 4399，相对地址回 `{}` |

## 许可

AGPL-3.0（见 LICENSE），`external/` 下的 4399 事件类除外；来源与第三方组件说明见 [NOTICE.md](NOTICE.md)。
仓库不含游戏本体与 Flash Player，仅供个人学习交流。
