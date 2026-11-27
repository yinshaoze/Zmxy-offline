"""兜底 handler：未显式注册的请求按“能糊就糊”的原则处理。

参考 yinshaoze/zmxy-lx 的做法：
* 相对的未知路径直接回 `{}`（200），别让 Flash 侧拿到连接重置；
* 绝对地址（CDN、活动页、统计）带 Referer 透传真实 4399，失败给占位；
* 昵称/文本审核接口直接回“无风险”，否则改名会卡审核。
"""

import logging

import requests

from backends.annotation import handle

GIF_1PX = bytes.fromhex(
    "47494638396101000100800000000000ffffff21f90401000000002c00000000010001000002"
    "024401003b"
)

IMAGE_EXT = (".gif", ".png", ".jpg", ".jpeg", ".bmp")


def _is_swf(self):
    return self.url.path.lower().endswith(".swf")


@handle("get", "*", r"^(?!.*\.swf$).*")
def passthrough_get(self, query):
    url = self.url.geturl()
    if not url.startswith(("http://", "https://")):
        # 相对地址没有 host，交给 relative_get
        return self.respond(200, b"{}", "application/json; charset=utf-8")

    try:
        resp = requests.get(
            url, headers={"Referer": "http://www.4399.com"}, timeout=15
        )
        body = resp.content
        ctype = resp.headers.get("Content-Type", "application/octet-stream")
        logging.info(f"PASSTHROUGH {resp.status_code} {url} ({len(body)} bytes)")
        return self.respond(200, body, ctype)
    except Exception as e:
        logging.warning(f"PASSTHROUGH FAILED {url}: {e}")

    if url.lower().split("?")[0].endswith(IMAGE_EXT):
        return self.respond(200, GIF_1PX, "image/gif")
    return self.respond(200, b"{}", "application/json; charset=utf-8")


@handle("get", "", r"^(?!.*\.swf$).+")
def relative_get(self, query):
    logging.info(f"Swallowing unhandled GET {self.url.geturl()}")
    return self.respond(200, b"{}", "application/json; charset=utf-8")


@handle("post", "game-audit.4399api.net", r"/v1\.0/.+/check/text\.json")
def audit_text(self, data):
    logging.info(f"Audit text check {self.url.geturl()}")
    return self.respond(
        200, b'{"result":{"riskType":0}}', "application/json; charset=utf-8"
    )


@handle("post", "*", r".*")
def passthrough_post(self, data):
    logging.info(f"PASSTHROUGH POST {self.url} {data!r:.200}")
    return self.respond(200, b'{"success":1}', "application/json; charset=utf-8")


@handle("post", "", r".+")
def relative_post(self, data):
    logging.info(f"Swallowing unhandled POST {self.url.geturl()}")
    return self.respond(200, b"{}", "application/json; charset=utf-8")
