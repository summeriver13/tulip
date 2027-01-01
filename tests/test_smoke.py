"""冒烟测试：包可导入，且版本与打包元数据一致。

版本断言同时验证 editable 安装生效（src 布局能被解释器找到）。
"""

from importlib.metadata import version

import tulip


def test_package_imports() -> None:
    assert tulip.__version__ == version("tulip")
