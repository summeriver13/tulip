# tulip

CS2（原 CS:GO）皮肤市场量化研究仓。数据自持在 `data/`（不入域级数据湖），
指标与记账走统一引擎。名字取自 1637 年郁金香泡沫——收藏品投机史的原型。

- 契约：docs/specs/architecture.md
- 里程碑：docs/specs/TODO.md

## 环境

    uv sync
    uv run python -m pytest -q
    bash scripts/check_rules.sh

Python 3.12+；运行靠 uv，不直接用 pip。
