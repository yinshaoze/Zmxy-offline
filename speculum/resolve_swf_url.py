"""用 Playwright 打开 4399 游戏页，嗅探真正的 SWF 地址。

4399 的播放器是 JS 动态塞进 DOM 的，静态抓 HTML 拿不到，
所以这里起一个 Chromium：桩掉 Flash 检测函数、屏蔽统计脚本，再读 `param[name=movie]`。
"""

import logging
from urllib.parse import urljoin, urlparse

from playwright.sync_api import sync_playwright

# 4399 用这两个函数判断"浏览器不支持 Flash"，桩掉后播放器会正常渲染
BYPASS_FLASH_DETECTION = """
(function() {
    'use strict';
    try {
        Object.defineProperty(window, "showBlockFlashIE", { value: () => { }, writable: false });
    } catch (e) { console.log(e) }
    try {
        Object.defineProperty(window, "showBlockFlash", { value: () => { }, writable: false });
    } catch (e) { console.log(e) }
})();
"""

RESOLVE_SWF_URL = """
(function(){
    'use strict';
    let flash = document.querySelector("#flashgame") || document.querySelector("#swf1");
    if (flash) {
        const movie = flash.querySelector("param[name=movie]");
        if (movie) return movie.value;
    }
})();
"""

RESOLVE_SWF_IFRAME_URL = """
(function() {
    'use strict';
    for (const subframe of document.querySelectorAll("iframe")) {
        if (subframe.src && subframe.src.indexOf("upload_swf") !== -1) return subframe.src;
    }
})();
"""

BLOCKED_HOSTS = ("antijs", "baidu.com", "cnzz")


def _handle_route(route):
    url = route.request.url
    if "antijs" in url:
        route.fulfill(status=404)
    elif any(host in url for host in BLOCKED_HOSTS[1:]):
        route.abort()
    else:
        route.continue_()


def _normalize(result: str, base: str) -> str:
    """把相对/协议相对地址拼成绝对 URL。"""
    result = urljoin(base, result)
    if result.startswith("//"):
        result = "https:" + result
    if not result.startswith(("http://", "https://")):
        result = "http:" + result
    if not result.endswith(".swf"):
        raise ValueError(f"不是 SWF 地址：{result}")
    return result


def resolve_swf_url(url: str) -> str:
    with sync_playwright() as p:
        browser = p.chromium.launch()
        try:
            page = browser.new_page()
            page.route("**/*", _handle_route)
            page.add_init_script(BYPASS_FLASH_DETECTION)
            logging.info(f"打开 {url}")
            page.goto(url, wait_until="domcontentloaded")

            result = page.evaluate(RESOLVE_SWF_URL)
            if result:
                return _normalize(result, url)

            logging.info("页面里没找到，尝试 upload_swf iframe")
            iframe = page.evaluate(RESOLVE_SWF_IFRAME_URL)
            if not iframe:
                raise ValueError("没找到 SWF 地址")
            if not iframe.endswith((".htm", ".html")):
                raise ValueError(f"不像游戏页：{iframe}")

            page.close()
            page = browser.new_page()
            page.goto(iframe, referer=url, wait_until="domcontentloaded")
            result = page.evaluate(RESOLVE_SWF_URL)
            if not result:
                raise ValueError("iframe 里也没找到 SWF 地址")
            return _normalize(result, iframe)
        finally:
            browser.close()
