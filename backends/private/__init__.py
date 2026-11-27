from os.path import dirname, basename, isfile, join
import glob
import logging

modules = glob.glob(join(dirname(__file__), "*.py"))
__all__ = [
    basename(f)[:-3] for f in modules if isfile(f) and not f.endswith("__init__.py")
]

# 打包成 exe（PyInstaller）后 __file__ 指向解包目录，glob 找不到插件模块，
# 这里显式导入一遍兜底，保证 @handle 注册仍然生效。
try:
    from . import local  # noqa: F401
except Exception as e:  # pragma: no cover
    logging.warning(f"load backends.private.local failed: {e}")
