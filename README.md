# FoldFence

**时间序列切分与泄漏检查工具** · MoonBit 库、命令行和离线交互页

> A MoonBit library for auditable walk-forward splits on irregular panel data. It checks label readiness, reveals interval overlaps and keeps simultaneous decisions together.

设想要在第 10 天预测站点 A 的状态。第 8 天的样本已经入库，但标签到第 12 天才回传。若只按预测日期筛选训练数据，模型就会提前看到第 12 天的答案。

FoldFence 将观测起点、预测时刻、标签可用时刻分别记录。每折输出可用训练集、测试集、被排除的记录及原因，以及尚未进入本折的未来样本。如果两个区间有交集，报告给出一条可以核对的测试记录 ID。工具只需要元数据，无需上传特征、模型或标签值。

## 三分钟复现

需要 [MoonBit 工具链](https://www.moonbitlang.com/download/) 和 Node.js 22 或更新版本。项目没有第三方 npm 依赖。开发验证使用 moonc 1.0.0-rc2+ca74ebe6d、moon 0.1.20261207 和 Node 24.21.0。

```sh
npm test
node cli.mjs examples/stations.json
node scripts/bench.mjs
```

`npm test` 会先跑两种目标的 MoonBit 测试，再生成 JS 模块与单文件演示，最后做独立交叉验证。只构建可运行 `npm run build`。双击生成的 `dist/FoldFence.html` 即可离线试用，不依赖 Web 服务器，修改策略后可下载完整报告。输入框可换成自己的 JSON。

### 用样例做一次复核

打开 [三站点合成样例](examples/stations.json)。第一折为 [10,14)，额外间隔为 1，只检查同站点的区间重叠。预测时刻早于 10 的 6 条记录中，2 条入选。

| ID | 判定 | 可以核对的事实 |
| --- | --- | --- |
| A01、B02 | 保留 | 标签按时到达，且不与同站测试样本相交 |
| A03 | 重叠 | 记录到第 9 天结束，A10 的观察期从第 7 天开始 |
| C04 | 间隔不足 | 标签第 10 天可用，本折要求最晚第 9 天可用 |
| B06、A08 | 标签未到且重叠 | 标签分别到第 13、12 天才可用，见 B10、A10 |

将重叠检查调为“关闭”，A03 回到训练集。再把间隔改为 0，C04 也会回来。只允许使用已经揭晓的标签这条规则一直生效。第二折恢复默认设置后，有 7 条训练记录、2 条测试记录。

## 输入格式

每个时间和时长字段都用十进制**字符串**表示有符号 64 位整数。所有字段的时间单位必须一致。这样在经过浏览器和 Node 时也能精确保留纳秒级整数。输入不接受重复 JSON 键和额外字段。

| 字段 | 约定 |
| --- | --- |
| `samples[]` | `id` 唯一、`group` 非空。二者均为不作归一化的字符串。时间满足 `start <= at < ready` |
| `windows[]` | 每项含 `cut`、`until`。按 cut 严格递增，测试预测时刻位于 [cut,until)。允许不同折的窗口重叠 |
| `policy.gap` | 非负。训练行须满足 `ready + gap <= cut`，内部用带边界检查的减法避免溢出 |
| `policy.lookback` | 为 0 时使用全部历史，正数时要求 `at >= cut - lookback` |
| `policy.purge` | `none` 只使用时间规则及可选隔离。另两种模式按组内 `group` 或全局 `global` 禁止 [start,ready) 与测试信息区间相交 |
| `policy.isolate` | 为 true 时排除与任一测试记录同组的候选训练行，适合评价新站点泛化 |

若要自动分折，将样例中的 `windows` 字段整体替换成下面这一项。

```json
"balance": {"first":"10", "until":"18", "parts":2}
```

`parts` 是 JSON 正整数。自动模式把给定区间内的不同预测时刻打包，最小化最大的单折测试样本数。相同预测时刻的行永不拆开。它不保证每折持续时间相等，也不保证过滤后每折训练数据都足够。回测需要固定时间跨度时请指定 `windows`。

## 输出和集成

每折的 `train`、`test_ids`、`future`、`excluded` 互斥，完整覆盖输入并分别保持原始行序。`excluded` 中保留所有适用原因。标签尚未可用记为 `unavailable`，已可用却未满足间隔记为 `gap`。其他原因有 `expired`、`group`、`overlap`。后两者给出 `group_with`、`overlap_with`，缺失的证据字段会省略。

- MoonBit 调用 `split(plan)` 或 `balanced_windows(samples, balance)`。公开类型和签名见 [接口清单](pkg.generated.mbti)，完整调用见 [测试](fold_wbtest.mbt)。
- Node 调用 `node cli.mjs 文件名`，传入 `-` 可读标准输入。正常退出码为 0，读取或校验失败为 2，任何一折训练或测试集为空时仍输出报告并返回 3。
- 浏览器演示限制为 2,000 行、40 折。大数据请用命令行。浏览器只读本地输入，不发送网络请求。

## 复核方法与边界

[算法说明与实验记录](METHOD.md) 给出了正确性理由、基线差异、反例和性能数据。FoldFence 无法从元数据确认标签时间的真实性，亦不会检查特征生成过程、全量标准化或跨组复制。某些业务允许多个预测共享历史观测，建议根据实际目标选择是否开启重叠检查。

## 开发与许可

2026 年 12 月新建。使用 OpenAI Codex 辅助方案设计、MoonBit 实现、测试和文档。示例均为合成数据。项目原创部分采用 [MIT](LICENSE)。生成的 JS 使用 MoonBit 标准库，相关许可证及通知见 [third_party](third_party)，本地演示也嵌入这些声明。
