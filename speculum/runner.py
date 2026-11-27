"""启动器：起本地代理服务 + 拉起 Flash Player。

`main.py run` 和 `run.py` 共用这里，避免两份重复逻辑。
"""

import json
import logging
import os
import subprocess as sp
from pathlib import Path
from threading import Thread

from backends.handler import SpeculumHandler
from backends.server import SpeculumServer

DEFAULT_PORT = 8888


def out_dir() -> Path:
    """当前游戏目录（含 game.json / Main.swf），不存在就建。"""
    out = Path.cwd() / "out"
    out.mkdir(parents=True, exist_ok=True)
    return out


def find_flash_player(out: Path) -> Path:
    """优先取 .env 的 FLASH_PLAYER_PATH，否则用 out/game.exe。"""
    configured = os.environ.get("FLASH_PLAYER_PATH")
    return Path(configured) if configured else out / "game.exe"


def run_game(no_cache: bool = False, inject_nested: bool = False) -> int:
    out = out_dir()
    game_config = out / "game.json"
    if not game_config.exists():
        logging.error("游戏未初始化：缺少 out/game.json，先跑 `python main.py init <url>`")
        return 1

    flash_player = find_flash_player(out)
    if not flash_player.exists():
        logging.error(f"找不到 Flash Player：{flash_player}（可用 .env 的 FLASH_PLAYER_PATH 指定）")
        return 1

    config = json.loads(game_config.read_text(encoding="utf-8"))
    baseurl = config["baseurl"]
    port = int(os.environ.get("BACKEND_PORT", DEFAULT_PORT))
    logging.info(f"代理到 {baseurl}")

    with SpeculumServer(
        ("localhost", port),
        SpeculumHandler,
        base_url=baseurl,
        no_cache=no_cache,
        inject_nested=inject_nested,
    ) as server:
        config["server"] = f"http://localhost:{server.server_port}/+"
        game_config.write_text(
            json.dumps(config, ensure_ascii=False, indent=4), encoding="utf-8"
        )
        logging.info(f"服务已启动 http://localhost:{server.server_port}")

        def play() -> None:
            try:
                sp.run([str(flash_player), str(out / "Main.swf")], check=False)
            finally:
                server.shutdown()

        Thread(target=play, daemon=True).start()
        server.serve_forever()
    return 0
