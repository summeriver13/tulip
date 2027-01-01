#!/usr/bin/env bash
# tulip 规则巡检：把 docs/specs/architecture.md 里可机器判定的契约跑成闸门。
#
# 检查项（FAIL 阻断，WARN 只提示）
#   1) 必需文档存在且非空；
#   2) 数据、产物、环境目录被 .gitignore 忽略（数据自持，不入库）；
#   3) 仓内不跟踪大件数据（tests/ 下的夹具除外）；
#   4) 根目录不留临时文件；
#   5) ruff / ruff format / basedpyright / pytest 全绿。
#
# 用法：bash scripts/check_rules.sh

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FAIL=0
WARN=0
ROWS=()

fail() { FAIL=$((FAIL + 1)); ROWS+=("✗ $1"); }
warn() { WARN=$((WARN + 1)); ROWS+=("△ $1"); }

command -v uv >/dev/null 2>&1 || export PATH="/c/Users/summeriver/.local/bin:$PATH"
cd "$ROOT" || exit 1

# ---------- 1) 必需文档 ----------
for f in README.md docs/specs/architecture.md docs/specs/TODO.md; do
  [[ -s "$f" ]] || fail "缺文档或为空：$f"
done

# ---------- 2) 数据与产物不入库 ----------
for d in data outputs logs .venv; do
  [[ -e "$d" ]] || continue
  git check-ignore -q "$d" || fail "$d 未被 .gitignore 忽略"
done

# ---------- 3) 大件数据不跟踪 ----------
while IFS= read -r f; do
  [[ -n "$f" ]] || continue
  case "$f" in
    tests/*) continue ;;
    # 实验台账是几行文本，按架构文档第四节必须入库；它只是后缀撞上了「数据文件」这条规则
    docs/trials-ledger.csv) continue ;;
    *.parquet | *.csv | *.zip | *.gz | *.pdf) fail "大件数据不得入库：$f" ;;
  esac
done < <(git ls-files)

# ---------- 4) 临时文件 ----------
while IFS= read -r f; do
  [[ -n "$f" ]] && warn "根目录遗留临时文件：${f##*/}"
done < <(find . -maxdepth 1 -type f \( -name '.tmp_*' -o -name 'tmp_*' -o -name '*.log' \) 2>/dev/null)

# ---------- 5) 静态检查 ----------
step() {
  local name="$1"
  shift
  local out
  if out=$("$@" 2>&1); then
    echo "✓ $name"
  else
    fail "$name 失败：$(printf '%s' "$out" | tail -5 | tr '\n' ' ')"
  fi
}

step "ruff check" uv run ruff check .
step "ruff format --check" uv run ruff format --check .
# basedpyright 只卡 error：pandas/pyarrow 的类型存根会把正常写法报成 warning（本仓实测数百条），
# 与域级 scripts/check_rules.sh 的口径一致——不是 0 错误就判失败，warning 不阻断。
step "basedpyright" uv run basedpyright --level error
step "pytest" uv run python -m pytest -q

# ---------- 汇总 ----------
if [[ ${#ROWS[@]} -gt 0 ]]; then
  printf '%s\n' "${ROWS[@]}"
  echo
fi
echo "规则巡检：失败 $FAIL 项，告警 $WARN 项"
[[ $FAIL -eq 0 ]]
