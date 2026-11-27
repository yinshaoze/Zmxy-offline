import json
import logging
import os
import shutil
import subprocess as sp
import sys
from argparse import ArgumentParser
from pathlib import Path, PurePosixPath
from urllib.parse import unquote, urlparse

import requests
from dotenv import load_dotenv
from rich.logging import RichHandler
from rich.progress import Progress

from speculum.resolve_swf_url import resolve_swf_url
from speculum.runner import run_game
from speculum.swfutil import SWFUtil

REFERER = "http://www.4399.com"
CHUNK = 64 * 1024


def out_dir() -> Path:
    out = Path.cwd() / "out"
    out.mkdir(parents=True, exist_ok=True)
    return out


def download_game_swf(url: str, dest: Path) -> str:
    """嗅探游戏页 → 下载包装壳 SWF，返回它的 URL。"""
    swf_url = resolve_swf_url(url)
    logging.info(f"解析到 {swf_url}")
    with requests.get(swf_url, headers={"Referer": REFERER}, stream=True, timeout=60) as resp:
        resp.raise_for_status()
        total = int(resp.headers.get("content-length", 0))
        with Progress() as progress, open(dest, "wb") as f:
            task = progress.add_task("下载", total=total)
            for chunk in resp.iter_content(chunk_size=CHUNK):
                f.write(chunk)
                progress.update(task, advance=len(chunk))
    return swf_url


def base_url_of(swf_url: str) -> str:
    """游戏资源站根目录 = SWF 所在目录。"""
    parsed = urlparse(swf_url)
    parent = PurePosixPath(unquote(parsed.path)).parent
    return parsed._replace(path=str(parent)).geturl() + "/"


def init(args) -> int:
    out = out_dir()
    util = SWFUtil(os.environ["FLEX_PATH"])

    if args.skip_download:
        game_swf = out / "_Game.bin"
        if not game_swf.exists():
            logging.error("找不到 out/_Game.bin（--skip-download 需要上次的中间产物）")
            return 1
        swf_url = None
    else:
        logging.info(f"初始化 {args.url}")
        game_swf = out / "_Game.swf"
        swf_url = download_game_swf(args.url, game_swf)

        logging.info("拆壳")
        extracted = out / "_Game.bin"
        if util.extract(game_swf, extracted):
            game_swf = extracted
        else:
            logging.warning("不是 4399 两帧包装壳，直接用原始 SWF 继续")

    info = util.get_info(game_swf)
    frame_rate = int(info["frame_rate"])
    width, height = info["width"], info["height"]
    logging.info(f"舞台 {width}x{height} @ {frame_rate}fps")

    logging.info("编译拦截器")
    interceptor = out / "_Interceptor.swf"
    util.build_interceptor(interceptor)

    logging.info("合并并注入")
    merged = out / "_Merged.swf"
    util.merge(game_swf, interceptor, merged)
    util.inject(merged, out / "Game.swf")

    logging.info("编译平台模拟器")
    util.build_loader(width, height, frame_rate, out / "Main.swf")

    if swf_url:
        config = {
            # 相对 SWF 自身目录，避免非 ASCII 绝对路径在 Flash 里编码出问题
            "gamefile": "Game.swf",
            "baseurl": base_url_of(swf_url),
            "saveName": "test",
            "savePath": "/",
        }
        (out / "game.json").write_text(
            json.dumps(config, ensure_ascii=False, indent=4), encoding="utf-8"
        )
        logging.info(f"已写入 out/game.json，资源站 {config['baseurl']}")

    logging.info("完成，可以 `python main.py run`")
    return 0


def clean(args) -> int:
    out = out_dir()
    patterns = ["_Game.swf", "_Game.bin", "_Merged.swf", "_Interceptor.swf", "Game.swf", "Main.swf", "game.json"]
    removed = 0
    for name in patterns:
        path = out / name
        if path.exists():
            path.unlink()
            removed += 1
    if args.cache and (out / "cache").exists():
        shutil.rmtree(out / "cache")
        removed += 1
    logging.info(f"已清理 {removed} 项" + ("（含缓存）" if args.cache else "（缓存保留，加 --cache 一起删）"))
    return 0


def build_parser() -> ArgumentParser:
    parser = ArgumentParser(prog="main.py", description="造梦西游3 离线版")
    sub = parser.add_subparsers(dest="command")

    p_init = sub.add_parser("init", help="用 4399 游戏页地址初始化")
    p_init.add_argument("url", help="4399 游戏页，如 https://www.4399.com/flash/zmhj.htm?g=3")
    p_init.add_argument("--skip-download", action="store_true", help="复用 out/_Game.bin，不重新下载")
    p_init.set_defaults(func=init)

    p_run = sub.add_parser("run", aliases=["r"], help="启动游戏")
    p_run.add_argument("--no-cache", action="store_true", help="忽略 out/cache")
    p_run.add_argument("--inject-nested", action="store_true", help="对嵌套 SWF 也注入（很慢）")
    p_run.set_defaults(func=lambda a: run_game(a.no_cache, a.inject_nested))

    p_clean = sub.add_parser("clean", help="删除生成物")
    p_clean.add_argument("--cache", action="store_true", help="连 out/cache 一起删")
    p_clean.set_defaults(func=clean)
    return parser


def main() -> int:
    # 重定向到文件时统一用 UTF-8，避免中文日志乱码
    if not sys.stdout.isatty():
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    logging.basicConfig(
        level="INFO",
        format="%(message)s",
        datefmt="[%X]",
        handlers=[RichHandler(rich_tracebacks=True)],
    )
    load_dotenv(".env", override=True)

    parser = build_parser()
    args = parser.parse_args()
    if not getattr(args, "func", None):
        parser.print_help()
        return 0
    return args.func(args) or 0


if __name__ == "__main__":
    raise SystemExit(main())
