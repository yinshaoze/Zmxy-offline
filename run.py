import logging
import sys

from dotenv import load_dotenv
from rich.logging import RichHandler

from speculum.runner import run_game

if __name__ == "__main__":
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
    raise SystemExit(run_game())
