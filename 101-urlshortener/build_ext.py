import sysconfig
from pathlib import Path

from setuptools import Extension, setup

Path("compile_flags.txt").write_text(
    f"-std=c23\n-I{sysconfig.get_path('include')}\n"
)

setup(
    py_modules=[],
    ext_modules=[
        Extension(
            "_urlshortener",
            ["urlshortener.c"],
            extra_compile_args=["-std=c23"],
        )
    ],
    script_args=["build_ext", "--inplace"],
)
