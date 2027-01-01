# tulip 架构（定位、输入数据、产物、命令）

一句话：CS2 皮肤市场量化研究仓。数据自持在本仓 `data/`（不入域级数据湖，湖只覆盖沪深两市
A 股行情）；引擎在本仓，专有策略在私有仓 `tulip-alpha`。

## 定位

- 研究标的是 Steam 社区市场的 CS2 饰品（武器皮肤、刀、手套、印花、箱子等）。
- 与 A 股研究的关系：零。标的口径、交易日历、磨损/复权契约、手续费模型全不同源。
- 与 `tulip-alpha` 的分工：本仓放引擎、数据层、通用口径模块；策略与私有台账在 `tulip-alpha`
  （引擎以本地可编辑路径依赖本仓）。

## 契约（待补，先占位）

1. **永久实体 ID 才是主键**：饰品以 `market_hash_name` + 磨损/阶段等区分属性组成稳定 ID，
   改名不新建实体；只以显示名作键的表算缺陷。
2. **价格是分部观测，不是单一成交价**：Steam 市场只有买卖挂单与成交，需明确记录
   「最高收价 / 最低售价 / 成交量 / 采集时间」四个字段与采集口径。
3. **手续费与提现成本进净值**：Steam 卖出方 15% 手续费与提现费是双边真实成本，不得省略。
4. **流动性上限**：单一饰品的买卖盘深度远小于持仓规模，回测必须带容量约束。

## 输入数据

### 数据源：SteamDT 开放平台

- 文档：https://doc.steamdt.com/450452402e0 ；基址 `https://open.steamdt.com`；调用需要开放平台接口权限凭证，
  token 存 `.env`（已在 .gitignore），不入库。
- 已确认的路径（2027-01-01 从文档页解析）：

| 类 | 路径 | 说明 |
|---|---|---|
| 大盘 | `/open/cs2/broad/v1/kline` | 大盘指数 K 线，`type` 1=时k / 2=日k / 3=周k；`endTime` 为 Unix 秒，传入则向前回看 |
| 大盘 | `/open/cs2/broad/v1/index` | 大盘最新指数 |
| 饰品 | `/open/cs2/item/v1/kline` | 单饰品 K 线 |
| 饰品 | `/open/cs2/v1/base` | 饰品基础信息（按 marketHashName） |
| 价格 | `/open/cs2/v1/price/single`、`/price/batch` | 单查 / 批量查饰品价格（marketHashName） |
| 价格 | `/open/cs2/v1/price/avg` | 全平台近 7 天均价 |
| 磨损 | `/open/cs2/v1/wear`、`/v2/wear`、`/v1/inspect`、`/v2/inspect` | 按 ASMD 参数或检视链接查磨损度 / 生成检视图 |

- 口径待侦察（未验证，先别写进代码）：K 线是「大盘指数」还是「成交均价」，`endTime` 回看单次能取多长窗，
  限流与配额，`price` 系列是挂单价还是成均价。口径不清前只跑小样本探针。

- **数据类=自持**：数据落本仓 `data/`，不入湖；`QDATA_ROOT`/`qdata` 不适用于本仓（ADR-0023）。
- 每个数据集带 manifest → `data/manifests/<数据集>.json`（覆盖区间、行数、来源、生成版本、
  sha256），与 `market-data` 的清单契约一致。
- 数据源为第三方（SteamDT 开放平台）：字段或限流变化会让采集失败，manifest 记录抓取时间。
- `data/` 进本仓 `.gitignore`，根容器 `.gitignore` 同时忽略 `tulip/`。

## 产物

- 运行产物进 `outputs/`（可重建、gitignore）；冻结件进 `outputs/release/<版本>/`。
- 试验台账写入域级 `docs/trials-ledger.csv`（唯一写入方是域级 `scripts/log_trial.py`），
  项目只读、不直写。

## 命令

    uv sync
    uv run pytest -q
    bash scripts/check_rules.sh

