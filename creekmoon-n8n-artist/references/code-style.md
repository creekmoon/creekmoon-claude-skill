# 场景 B：Code 节点代码风格（TS / JS / Python）

Code 节点是 n8n 里最后的手段，不是第一选择；但一旦写了，就要写得优雅。本规则把 creekmoon-code-style 的通用约定直接内置到 n8n Code 节点，TS/JS 与 Python 共用；Java 专属规则不生搬硬套。

## B0. 使用门槛（写代码之前先过一遍）

- **先判断是否需要节点，再选择节点类型**：能在下游参数直接表达的不新增节点；需要独立阶段时，能用内置节点表达的不写 Code。字段增删改（Set / Edit Fields）、数组展开合并（Item Lists）、排序（Sort）、聚合（Aggregate）、日期处理（Date & Time）都有专用节点。
- **区分 TS 规范与 n8n 运行语言**：n8n Code 节点实际运行 JavaScript 或 Python；TS/JS 共用本文件的流程与命名约定，但不能把 `interface`、类型标注等 TS 专属语法直接粘进 JavaScript 节点。
- **行数只是检查信号，不是拆分理由**：超 ~80 行先删冗余、收束职责；只有两个可独立命名且输出契约清楚的数据阶段才拆 Code。不要仅为缩短代码或美化画布引入 Sub-workflow。
- **Code 节点不做 I/O 编排**：发 HTTP、写库走对应节点；Code 只做纯数据转换。把 HTTP 调用写进 Code 节点，错误处理、重试、凭据管理全部绕开 n8n 的节点级能力。

## B1. 两种运行模式的契约

**Run Once for All Items**（默认）：拿到全部 items，必须 return 一个数组。

```javascript
const items = $input.all();

/* 归一化邮箱并补齐称呼，过滤无邮箱条目 */
return items
  .filter(item => item.json.email)
  .map(item => ({
    json: {
      email: item.json.email.trim().toLowerCase(),
      name: item.json.name || 'unknown',
    },
  }));
```

**Run Once for Each Item**：逐条处理，JavaScript 返回单个 `{ json: ... }` 对象；跳过当前条目用 `return undefined`，不能返回数组（包括 `[]`）。

```javascript
const item = $input.item.json;

/* 缺少订单 ID 时跳过当前条目 */
if (!item.orderId) {
  return undefined;
}

return { json: { orderId: item.orderId, status: '已受理' } };
```

- All Items 无结果时，JS / Python 都返回 `[]`；Each Item 则是 JS `return undefined`、Python `return None`。
- n8n 2.x Python (Native) 的 All Items 模式用 `_items`，返回 `{'json': ...}` 的列表；Each Item 模式用 `_item`，返回单个 `{'json': ...}` dict，跳过用 `return None`。不要套用 JS 的 `$input`，也不要沿用旧 Pyodide 的 `_input`。

```python
# 归一化邮箱，过滤无邮箱条目
return [
    {'json': {'email': item['json']['email'].strip().lower()}}
    for item in _items
    if item['json'].get('email')
]
```

## B2. Happy Path First（对应 R5）

主流程平铺为主线，异常数据早过滤、早返回。

- 反面：主逻辑缩在 `if (item.json && item.json.xxx && ...)` 的三层嵌套里
- 正面：先 `.filter()` 掉异常项，或单条模式先校验并跳过（JS `return undefined` / Python `return None`），然后主流程一路平铺
- 测试捷径、兼容分支、降级兜底只做前置分流或局部小 `if`，常规业务不能包在 `if (!isTest)` / `if (!isGray)` 这类负条件里
- 同一目标只赋不同值时，用简单三元表达式或工具函数消掉 `if/else`；禁止多层嵌套三元，规则超过两层就改成规则表、查表或清晰的提前返回
- 纯 CPU 转换可用 TS/JS 的 `filter/map/reduce` 或 Python 推导式连贯表达；链路变长时保留 1-2 个具名中间变量，I/O 与副作用不得混入转换链（对应 R7）

## B3. 分区组织与注释（对应 R9 / R14）

代码稍长（> 15 行）时按 0-4 分区组织，空分区直接省略，默认值兜底与依赖校验可合并：

```
0. fast-fail 校验    —— 入参/上下文不合法就过滤、返回或抛错
1. 参数声明          —— 取后续真正使用的值，避免同义变量
2. 默认值兜底        —— 集中归一化可选值
3. 二次 fast-fail    —— 校验对象存在性、状态与跨字段约束
4. 执行业务          —— 纯转换与结果组装，不再散落后置防御
```

- TS/JS 阶段标题用 `/* xxx */`，Python 用 `# xxx`；块注释与首行代码之间不空行，同一分区内部操作连续排列
- 阶段注释说清本段职责；局部注释只写代码说不出的为什么、业务坑、外部约束。禁止复述代码、注释掉的死代码和无内容 TODO
- 独立具名函数用简洁中文说明业务意图：TS/JS 用 `/** ... */`，Python 用 docstring；一眼能看懂的短回调不强制添加文档注释（对应 R12 / R14）

## B4. Name == Behavior（对应 R3）

- 变量/函数名完整表达行为：`normalizeEmail`、`pickDispatchableOrders` / `normalize_email`、`pick_dispatchable_orders`，不是 `m`、`data`、`temp`、`result2`
- 名称不能隐藏业务上独立的副作用；名为 `buildXxx` / `resolveXxx` 的函数只构建或决策，不趁机执行后续动作。固定且必做的复合行为用 `And` / `and` 写进名字
- `tryXxx` / `try_xxx` 只用于调用方不在意成败的可忽略操作：内部完整兜底，不向外抛异常；TS/JS 返回 boolean 或 void（undefined），Python 返回 bool 或 None。主业务流程不能用 `try` 名义吞掉失败（对应 R8）
- 不抽取只有一个调用点、只是少几行的 helper。只有复用、降低嵌套，或给不直观规则一个准确名字时才抽；抽取后让读者来回跳转就内联回去（对应 R1 / R2）
- map/filter 回调可以保持简短内联，不机械抽成单调用点箭头函数；回调包含多行业务规则时再用具名函数：

```javascript
/* 组装下游可消费的通知载荷 */
const toNoticePayload = (item) => ({
  json: {
    title: `订单 ${item.json.orderId} 发货超时`,
    receiver: item.json.ownerId,
  },
});

return $input.all().filter(item => item.json.delayHours > 24).map(toNoticePayload);
```

## B5. 不过度防御（对应 R10 / R13）

n8n 节点级已有错误处理（error output、retryOnFail、continueOnFail），Code 内不重复堆防御：

- 简单可选值用可选链 + 默认值一次完成：`item.json?.name || 'unknown'`；不要在调用参数里连续叠加多层防御
- 不在分支谓词里混存在性检查改变路由——`if (item.json.type === 'urgent')` 就是业务判断，不要再 `&& item.json.title` 把合法的空标题数据漏到别的分支
- 真要 fail-fast（缺关键字段后续必崩），在入口一个 `if` 集中处理，之后主流程零防御
- 强依赖在入口校验，弱依赖直接透传给能统一承接的函数；不要在同一个参数表达式里堆空判断、取值、归一化和多层兜底

## B6. 秘密边界与可读性（对应 R11 精神）

- 密钥、Token 等认证秘密由 HTTP Request 等专用节点的 credential 字段承接；Code 节点按设计不能访问 credentials，也不要把秘密塞进 Set 或普通 items 透传。Code 只做纯转换，通常不应需要认证秘密
- 内网 URL、环境相关常量在专用配置节点或实例支持的环境配置中集中维护，不在代码里散落硬编码；跨语言规则不默认 `$env` 在 Python Native 可用
- 业务状态码、类型枚举、评分阈值集中为具名常量或规则表，并注释业务含义；但不要为了微小性能手写字节魔数、位运算或重新实现标准库能力

```javascript
/* 订单状态：3=已发货，5=已签收（与 ERP 状态字典一致） */
const SHIPPED = 3;
const SIGNED = 5;
```

## B7. 审查输出格式

审查 Code 节点时按 creekmoon-code-style 的三级输出，依据类型四选一：

- **Style Rule**：对应 B0-B6 中某条，写规则号
- **Correctness**：运行即错/结果必错的风险（如 All Items 该返回数组却返回对象，或 Each Item 返回数组）
- **Project Convention**：工作流内既有风格一致性
- **Preference**：纯审美，不强制

正面/反面对照例放在报告里——一段改前改后的代码比十句描述更有说服力。
