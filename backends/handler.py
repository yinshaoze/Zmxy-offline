import json
import logging
import os
import time
from http.server import BaseHTTPRequestHandler
from pathlib import Path
from urllib.parse import parse_qs, unquote, urlparse

import requests

from backends.annotation import HANDLERS, handle
from backends.private import *  # noqa: F401,F403  插件模块靠 @handle 注册
from speculum.swfutil import SWFUtil

# 复用连接：每次 requests.get 都重新握手（TLS）会很拖慢首屏加载
SESSION = requests.Session()
SESSION.headers.update({"Referer": "http://www.4399.com"})


@handle("get", "", r"(?P<path>.+?\.swf)")
@handle("get", "*", r"(?P<path>.+?\.swf)")
def swf(self: BaseHTTPRequestHandler, query, path):
    cache_dir = (Path("out") / "cache").resolve()
    cache_path = cache_dir.joinpath(path.strip("/")).resolve()
    assert cache_path.is_relative_to(cache_dir), f"{cache_path} not in {cache_dir}"

    if self.no_cache or not cache_path.exists():
        # 绝对地址（CDN 等）直接用原 URL；相对地址拼 base_url
        if self.url.netloc:
            remote_url = self.url.geturl()
        else:
            remote_url = self.base_url + path
        logging.info(f"Downloading {path}")
        retry = 3
        while True:
            try:
                response = SESSION.get(remote_url, timeout=60)
                response.raise_for_status()
                break
            except Exception as e:
                logging.warning(f"Failed to fetch {path}: {e}")
                retry -= 1
                logging.info(f"Retry {retry} times")
                if retry == 0:
                    logging.error(f"Failed to fetch {path}")
                    self.respond(500, b"fetch failed", "text/plain")
                    return

        cache_path.parent.mkdir(parents=True, exist_ok=True)
        if self.inject_nested:
            logging.info(f"Processing {path} to {cache_path}")
            rawfile = cache_path.with_suffix(".raw" + cache_path.suffix)
            rawfile.write_bytes(response.content)

            merged_file = cache_path.with_suffix(".merged" + cache_path.suffix)
            util = SWFUtil(os.environ["FLEX_PATH"])
            util.merge(rawfile, Path("out") / "_Interceptor.swf", merged_file)
            util.inject(merged_file, cache_path)
        else:
            cache_path.write_bytes(response.content)
    else:
        logging.debug(f"Cache hit {path}")

    data = cache_path.read_bytes()
    self.send_response(200)
    self.send_header("Content-Type", "application/x-shockwave-flash")
    self.send_header("Content-Length", len(data))
    self.end_headers()
    self.wfile.write(data)


@handle("get", "cdn.comment.4399pk.com", r"/control/ctrl_mo_v5.swf")
def control_swf(self, query):
    self.respond(418, b"", "text/plain")


@handle("get", "stat.api.4399.com", r"/flash_ctrl_version.xml")
def control_version_xml(self, query):
    self.respond(418, b"", "text/plain")


@handle("get", "stat.api.4399.com", r"/archive_statistics/log.js")
def archive_statistics_log_js(self, query):
    self.respond(200, b"", "text/javascript")


@handle("get", "save.api.4399.com", r"/index\.php")
def save_index(self, query):
    logging.info(f"GET /save/index, {query=}")
    if query.get("c") == ["realname"] and query.get("ac") == ["status"]:
        body = json.dumps(
            {"success": 1, "cert": 1, "reconfirm": 0, "status": 1}
        ).encode()
        self.respond(200, body, "application/json; charset=utf-8")
    else:
        self.respond(404, b"", "application/json; charset=utf-8")


@handle("get", "save.api.4399.com", r"/$")
def save_time(self, query):
    """游戏读取服务器时间：本地直接给格式化时间，离线也能过。"""
    logging.info(f"GET /save time, {query=}")
    body = json.dumps({"time": time.strftime("%Y-%m-%d %H:%M:%S")}).encode()
    self.respond(200, body, "application/json; charset=utf-8")


@handle("get", "api.speculum.fake", r"/save/get/(?P<index>\d+)")
def save_get(self, query, index):
    logging.info(f"GET /save/get, {index=}")
    game_save = Path("out") / "game_save.json"
    if game_save.exists():
        save = json.loads(game_save.read_text(encoding="utf-8"))["saves"][int(index)]
    else:
        save = None

    self.respond(
        200, json.dumps({"data": save}).encode(), "application/json; charset=utf-8"
    )


@handle("post", "api.speculum.fake", r"/save/save")
def save_save(self, data):
    logging.info("POST /save/save")
    game_save = Path("out") / "game_save.json"
    if game_save.exists():
        saves = json.loads(game_save.read_text(encoding="utf-8"))
    else:
        saves = {"saves": [None] * 7}

    saves["saves"][data["index"]] = data
    game_save.write_text(json.dumps(saves), encoding="utf-8")
    self.respond(200, b'{"success": 1}', "application/json; charset=utf-8")


@handle("get", "api.speculum.fake", r"/save/list")
def save_list(self, query):
    logging.info("GET /save/list")
    game_save = Path("out") / "game_save.json"
    if game_save.exists():
        saves = json.loads(game_save.read_text(encoding="utf-8"))["saves"]
    else:
        saves = [None] * 7

    self.respond(200, json.dumps(saves).encode(), "application/json; charset=utf-8")


class SpeculumHandler(BaseHTTPRequestHandler):
    # HTTP/1.1 + 正确的 Content-Length 才能让 Flash 复用连接，否则每个资源都新建 TCP
    protocol_version = "HTTP/1.1"

    def handle_one_request(self):
        # Flash 关闭窗口时会直接 RST，别让它把线程 traceback 刷满控制台
        try:
            super().handle_one_request()
        except (ConnectionResetError, ConnectionAbortedError):
            self.close_connection = True

    def log_message(self, fmt, *args):
        # 默认实现会往 stderr 打一行；这里保持，但不再额外加时间戳噪音
        return super().log_message(fmt, *args)

    def __init__(self, base_url, no_cache, inject_nested, *args, **kwargs):
        self.base_url = base_url
        self.no_cache = no_cache
        self.inject_nested = inject_nested
        super().__init__(*args, **kwargs)

    def normalize_url(self):
        """
        Normalize the URL to handle different URL formats

        Examples:
        - `/http://example.com` -> `http://example.com`
        - `/https://example.com` -> `https://example.com`
        - `//example.com` -> `http://example.com`
        - `/abc.swf` -> `/abc.swf`
        """
        path = unquote(self.path.removeprefix("/+"))

        self.url = urlparse(path)
        logging.debug(f"Normalized {self.path} to {repr(self.url)}")

    def respond(self, code, body=b"", content_type=None):
        self.send_response(code)
        if content_type:
            self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        if body:
            self.wfile.write(body)

    def handlers_for(self, method):
        # 已注册的 host 优先，其次 "*" 通配（兜底代理）
        return HANDLERS[method].get(self.url.netloc, []) + HANDLERS[method].get("*", [])

    def do_GET(self):
        self.normalize_url()
        query = parse_qs(self.url.query)
        handlers = self.handlers_for("get")
        for handler in handlers:
            match = handler["pattern"].match(self.url.path)
            if match:
                try:
                    handler["handler"](self, query, **match.groupdict())
                except Exception as e:
                    logging.error(f"Failed to handle GET {self.url}, {query=}")
                    logging.exception(e)
                    self.respond(500, b"internal error", "text/plain")
                break
        else:
            logging.error(f"Unhandled GET {self.url}, {query=}")
            self.respond(404, b"not found", "text/plain")

    def do_POST(self):
        self.normalize_url()
        query = parse_qs(self.url.query)
        data = self.rfile.read(int(self.headers.get("Content-Length", 0) or 0))
        if self.headers.get("Content-Type") == "application/json":
            data = json.loads(data)
        elif self.headers.get("Content-Type") == "application/x-www-form-urlencoded":
            data = parse_qs(data.decode())

        handlers = self.handlers_for("post")
        for handler in handlers:
            match = handler["pattern"].match(self.url.path)
            if match:
                try:
                    handler["handler"](self, data, **match.groupdict())
                except Exception as e:
                    logging.error(
                        f"Failed to handle POST {self.url}, {self.headers=}, {data=}, {query=}"
                    )
                    logging.exception(e)
                    self.respond(500, b"internal error", "text/plain")
                break
        else:
            logging.error(f"Unhandled POST {self.url}, {data=}, {query=}")
            self.respond(404, b"not found", "text/plain")
