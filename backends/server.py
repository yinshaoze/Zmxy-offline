from http.server import ThreadingHTTPServer
from socket import socket
from typing import Any
import sys


class SpeculumServer(ThreadingHTTPServer):
    # 关游戏时不必等所有连接线程退出
    daemon_threads = True

    def handle_error(self, request, client_address):
        # Flash 关窗口/切场景时会直接断连，这类异常不用刷 traceback
        exc = sys.exc_info()[1]
        if isinstance(exc, (ConnectionResetError, ConnectionAbortedError)):
            return
        super().handle_error(request, client_address)

    def __init__(
        self, server_address, RequestHandlerClass, base_url, no_cache, inject_nested
    ):
        self.base_url = base_url
        self.no_cache = no_cache
        self.inject_nested = inject_nested
        super().__init__(server_address, RequestHandlerClass)

    def finish_request(
        self, request: socket | tuple[bytes, socket], client_address: Any
    ) -> None:
        self.RequestHandlerClass(
            self.base_url,
            self.no_cache,
            self.inject_nested,
            request,
            client_address,
            self,
        )
