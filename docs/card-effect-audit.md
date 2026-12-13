# Fincard 卡牌效果文案审查

> **修订记录**：下文保留修订前的审查依据与行号。三项玩法建议均已采纳：制度红利只计改革，融资协调按实际获得政治点计数，工程接续按实际新增的限时增长加成判定。当前规则见 [经济规则](../economy.md#联动计数)。

按 `app/game_controller.gd:30–41` 的加载范围逐张静态核对。牌面指含费用、持续标记的短文，详情指展开后的规则文案。下表按 `data/cards/<ID>.json` 定位，外援另列。建议稿只描述当前实现；如实现本身存疑，另列裁决项。未做排版实测。

**覆盖结果**：DeepSeek Flash 六批只读初审全部返回，主代理复核共用模板、争议结算和跨牌组合。普通卡牌 87/87，外援 5/5，按 ID 和中文名对齐，重复 0，遗漏 0。

## 建议先处理

| 优先级 | 卡牌 | 为什么影响出牌 |
|---|---|---|
| 规则裁决 | 制度红利汇编、融资协调法、工程接续法 | 前者把一次性政策算作改革；后两者各漏掉一种符合字面条件的牌。见下方组合。 |
| 明确时点 | 联邦存款保险、快速拨付制度、议程储备制度、项目接续制度等 | 16 张牌有下回合才生效的状态，分布为 A 2、C 5、D 6、E 3。只给延迟的那条效果加「下回合起」，同牌即时收益仍立即结算。 |
| 明确计数 | 政策乘数效应、政令连动、工程回款、产业集群效应、政企联合投资 | 打出时一次计算，不会因后续出牌增加。前两张包含本牌，产业集群可利用前回合仍在生效的加成。见 B、D、E。 |
| 明确支出 | 国家总动员拨款、预算结转制度 | 前者只花整档预算；后者的 +0.25 是提高 25 个百分点。见 C、E。 |
| 明确叠加 | 专项核准、全国广播动员、集中验收 | 前两张叠加在同一张投资牌上；集中验收在触发前重复使用不会多打一次。见 B、D。 |

## 跨回合联动建议

上回合的「基础设施投资」尚余 3 回合，本回合又打出「小企业扶持」。此时「产业集群效应」计 2 项，本牌新增的潜在增长为 +0.3 + 2 × 0.3 = **+0.9**，持续 3 回合。旧加成随后到期也不改变已经算好的 +0.9。

- **预览**：写「预计 +0.9 · 3 回合」，展开可见基础 +0.3、基础设施投资 +0.3、小企业扶持 +0.3。这里列的是对本牌的贡献。
- **落牌**：上方效果栏浮出一张旧档案签「基础设施投资 · 余 3 回合」，桌上的小企业扶持同时亮起。两条光迹汇向新牌，只在落点显示一次 +0.9。多项旧加成可合并为「往期项目 ×2」，明细留在预览。
- **重打**：只有真正自动打出的牌才重新飞入桌面。永久制度触发用印章，已颁法案的历史计数用档案签。已到期的加成和超过计数上限的来源不点亮。

目前同一指标的往期来源会合并为一个图标，无法仅靠该图标还原每项贡献。建议让结算事件保留实际计入的来源、回合和剩余时长。依据：`core/modifier.gd:75–76`、`core/effect_resolver.gd:92–105,125–142`、`presentation/effect_feedback.gd:76–92`、`presentation/game_ui.gd:2416–2449`。

## 三组联动的修订依据

以下均为静态推导，假设没有其他减免或重放干扰。左列是修订前的结算，右列是当时的玩法建议。

| 组合与原结算 | 建议 |
|---|---|
| **紧急救济案 → 制度红利汇编**：此前只打过这一张一次性政策，仍能获得 +0.2 而非 +0.1。 | 按「已颁改革」只计改革牌。若保留现状，写「此前每打出过一种一次性牌」。 |
| **融资协调法生效后：先出一张投资牌 → 政令连动 → 程序动议**：政令连动作为第 2 张牌会给 1 政治点，却没占用「首张提供政治点的政策牌」名额。程序动议仍能从 2 预算减到 0。 | 建议按实际能否获得政治点判定，零费也占名额。若保留现状，改为「每回合首张无条件提供政治点的政策牌少花 2 预算，最低为 0」。 |
| **工程接续法生效后：国家总动员拨款 → 基础设施投资**：预算充足时，前者产生的增长仍持续 3 回合，后者从 4 回合延至 5 回合。 | 建议首张实际产生限时潜在增长加成的投资牌享受延期。若保留现状，在详情写明「不含按预算转化的增长」。 |

融资协调法：`core/status_rules.gd:49–66,101–104` 用 `Condition.from_dict()` 识别分支，只读取 `indicator`，不识别政令连动的 `metric`；`core/simulation.gd:808–822` 在增加计数前判定，实际结算则在计数后按 `core/effect_resolver.gd:69–81` 判断。工程接续法：`core/simulation.gd:803–807,917–940` 只识别直接的 `apply_modifier`；`core/effect_resolver.gd:320–343` 在预算转化时才创建加成。总动员拨款属于通用 `data/groups/fiscal_reforms.json`，并不要求走财政路线。制度红利汇编依据见 C。

## 共用文案

| 主题 | 现状与建议 | 依据 |
|---|---|---|
| 起效 | `【永久效果】`只说明持续多久。对 `start_next_turn: true` 的状态，牌面和详情都写「下回合起」。状态栏按当前回合显示起效进度。 | `app/game_controller.gd:58–71` 只提取状态名称和描述；`presentation/text_formatter.gd:329–338`；`core/effect_resolver.gd:166–175`；`core/modifier.gd:71–72`；`core/status_rules.gd:116–121` |
| 计数 | 「每打出……」像持续触发。只在出牌时算一次的效果改用「本回合已打出……」「打出时已有……」。明确自身是否计入；有基础值时，详情也写「额外上限」。 | `core/simulation.gd:809–842`；`core/effect_resolver.gd:84–142,155–166`；`presentation/text_formatter.gd:292–316,414–431` |
| 单位 | 失业率、通胀、利率的直接加减及潜在增长加减，在详情写「个百分点」。例如失业率从 5% 到 3.8%，是下降 1.2 个百分点。GDP 相对变化用 `%`，信心用点。短文可保留「潜在增长」，详情和状态统一用「潜在增长率」。 | `presentation/economy_calculation.gd:13–30`；`core/effect_resolver.gd:247–269`；`app/economy_builder.gd:73–79`；`data/config/labels.json:28` |
| 版面 | 奖励选择关闭了卡牌预览。影响选择的生效回合、适用对象和主要限制要在短文出现；连续圆点已表达的回合数不必重复。 | `presentation/game_ui.gd:2044–2053`；`presentation/card_face.gd:393–419` |
| 牌类 | 「投资与援助」是 `investment` 这一类牌的现有名称，不是投资牌和外援栏两种来源。建议统一简称「投资牌」，单独使用的道具叫「外援」。这是术语歧义，不是漏算了外援。 | `data/config/labels.json:5–9`；`core/simulation.gd:809–824,967–986` |
| 自动出牌 | 普通「第几张」包括自动出牌；只有「从手牌打出」才排除自动牌。免费副本可占用顺序名额，但不会退还本应减免的费用。 | `core/simulation.gd:765–796,809–824,856–888,903–904`；`core/status_rules.gd:69–113` |
| 限次 | 34 张改革和 4 张一次性政策的「限一次」建议改为「一次性」。详情写「打出后移除所有同名牌，仍可自动重打」。限制的是牌组中的再次使用，不能承诺整局只结算一次。 | `core/card_def.gd:31`；`presentation/card_face.gd:383–390`；`core/simulation.gd:221–230,843–845,878–883,903–904,958–964,1410–1411` |

## A · 阿卡迪亚（18）

| 卡牌 | 结论或建议稿 | ID |
|---|---|---|
| 联邦存款保险 | 「信心 +3。下回合起，每回合首次使用外援后，本回合下一张从手牌打出的牌免费再打一次。」永久的是获取重打机会的能力，机会本身回合末失效。状态「重放」也应写明「本回合」。 | `arcadia_recover_fdic` |
| 证券交易监管 | 「信心 +4。下回合起，每累计打出 3 张投资牌，抽 1 张牌。」进度跨回合保留，自动打出的投资牌也计入，使用外援不计。 | `arcadia_recover_sec` |
| 银行假日 | 信心低于 45 时 +10，否则 +4。两种情况均使 GDP 下降 1%。建议把 GDP 变化单列，明确两条分支都适用。 | `arcadia_recover_bank_holiday` |
| 农业调整法 | 通胀率立即提高 1.5 个百分点，潜在增长率永久提高 0.15 个百分点。 | `arcadia_recover_aaa` |
| 脱离金本位 | 利率永久降低 3 个百分点，最低为 0%；信心 −10。 | `arcadia_recover_gold` |
| 官方认购国债 | 利率降低 1 个百分点，持续 2 回合。 | `arcadia_recover_open_market` |
| 提高国债收益率 | 利率提高 1 个百分点，持续 2 回合。 | `arcadia_policy_bond_yield` |
| 临时保护关税 | 信心 +2。潜在增长率降低 0.1 个百分点，持续 2 回合。 | `arcadia_recover_tariff` |
| 互惠贸易协定 | 潜在增长率永久提高 0.2 个百分点。 | `arcadia_recover_trade` |
| 财政整顿 | 预算立即 +3。虽有 `reform` 字样，实际是可重复使用的政策牌，分类显示正确。 | `arcadia_reform_austerity` |
| 免费劳工教育 | 「自然失业率永久降低 0.5 个百分点。当前失业率立即降低 2 个百分点。」避免把两项合成一次降幅。 | `arcadia_reform_labor_education` |
| 劳工权利法 | 「就业恢复速度 +0.1」可在详情具体化为「信心 +4。此后每回合结算时，失业率高于自然失业率的部分额外回落 10%。」不是每回合固定降低 0.1 个百分点。 | `arcadia_reform_labor_rights` |
| 社会保障法 | 信心立即 +12，未见明显问题。 | `arcadia_reform_social_security` |
| 财富税 | 年度预算收入永久 +4，未见明显问题。 | `arcadia_reform_tax_wealth` |
| 民间资源保护队 | 失业率降低 1.5 个百分点。 | `arcadia_relief_ccc` |
| 直接救济金 | 信心 +5，未见明显问题。 | `arcadia_relief_dole` |
| 农业停耕补贴 | 通胀率提高 1.2 个百分点。 | `arcadia_relief_farm` |
| 以工代赈·公共工程 | 潜在增长率提高 0.6 个百分点，持续 3 回合。失业率立即降低 1 个百分点。 | `arcadia_relief_works` |

依据：`data/statuses/{investment_research,aid_card_repeat,replay}.json`；`core/simulation.gd:641,856–873,967–986,1441–1455`；`core/modifier.gd:97–99`；`app/economy_builder.gd:22–27,73–79`；`core/economy_model.gd:106–112`；`data/config/economy.json:7–11`。出牌前的起效提示由牌面模板添加，避免已生效的状态栏一直显示「下回合起」。

## B · 政策（14）

| 卡牌 | 结论或建议稿 | ID |
|---|---|---|
| 政策乘数效应 | 建议「潜在增长 +0.2，持续 3 回合。本回合已打出的政策牌含本牌，每张额外 +0.3，最多额外 +1.4。」作为首张政策时为 +0.5，最高 +1.6，后续出牌不会补涨。 | `policy_stimulus_multiplier` |
| 政令连动 | 「本回合每张牌」容易被理解为持续触发。改为「本牌是本回合第几张牌，就获得几点信心，最多 5 点。若不是首张，再抽 1 张牌，政治点 +1。」详情去掉「市场信心 +0」。 | `policy_combo_momentum` |
| 繁荣消费红利 | 详情省去「失业率 +0」「上限 −2」。改为「打出时信心每满 20 点，潜在增长 +0.2，持续 3 回合；失业率立即降低 0.4 个百分点。最多计 5 档。」 | `policy_confidence_dividend` |
| 逆周期猛药 | 「失业率 ≥ 12」改为「失业率 ≥ 12%」。这是指标阈值，不是降幅。 | `policy_countercyclical_surge` |
| 议程梳理 | 「弃 1 张，抽 2 张」改为「弃掉另 1 张手牌，抽 2 张」。仅剩本牌时，禁用原因可写「还需 1 张手牌」。 | `policy_agenda_sorting` |
| 专项核准 | 建议「本回合下一张投资牌每层少花 2 预算，最低为 0。所有层数一并消耗。」两层状态显示「每层 −2，合计 −4」。即使下一张为零费也会消耗。 | `policy_special_approval` |
| 紧急救济案 | 「政策 · 限一次」改为「政策 · 一次性」。被项目接续制度记录后，即使同名牌已移除，仍会自动再打一次。 | `policy_emergency_relief` |
| 流程复核 | 未见明显问题。 | `policy_process_review` |
| 程序动议 | 未见明显问题。 | `policy_procedural_motion` |
| 全国共识会议 | 未见明显问题。 | `policy_national_consensus` |
| 议会联络 | 未见明显问题。 | `policy_legislative_liaison` |
| 内阁紧急会议 | 未见明显问题。 | `policy_emergency_cabinet_meeting` |
| 联合协商 | 未见明显问题。 | `policy_coalition_negotiation` |
| 资产处置 | 未见明显问题。 | `policy_asset_disposal` |

依据：`presentation/text_formatter.gd:69–74,292–316,322–351,414–431`；`core/simulation.gd:753–775,809–855`；`core/effect_resolver.gd:60–80,125–142,181–197`；`core/status_rules.gd:93–96,138–139`；`data/statuses/next_investment_discount.json:4–7`。

## C · 改革（16）

| 卡牌 | 结论或建议稿 | ID |
|---|---|---|
| 制度红利汇编 | **需裁决。** 牌面写「每项已颁改革」，结算读取所有 `enacted:` 标记。若沿用现状：「信心 +6。潜在增长永久 +0.1。此前每打出过一种一次性牌，再加 0.1，最多额外 +0.4。」首次结算不含自身，后续出牌不补涨；若自动重打，此时已有本牌的标记。 | `reform_institutional_dividend` |
| 预算结转制度 | 「跨年预算结转比例 +0.25」改为「跨年预算结转比例永久提高 25 个百分点」。默认 50% → 75%。结转比例最高 100%，赤字仍全额结转。 | `reform_budget_reserve` |
| 紧急全权授权 | 下回合起，每回合第 2 张牌免预算和政治点费用。 | `reform_emergency_authority` |
| 议程储备制度 | 下回合起，每回合结束时最多保留 2 政治点，在下一回合重置后加回。打出本牌的回合末还不能存。 | `reform_agenda_reserve` |
| 轮值执行制 | 「同时打出过」改为「下回合起，每回合打出投资牌和政策牌各至少 1 张后，获得 1 政治点，每回合限一次。」顺序不限。 | `reform_rotation_execution` |
| 项目接续制度 | 下回合起，记录每回合从手牌打出的首张牌。记录后的下一回合开始时，免费自动打出该牌一次。例：第 3 回合打出本改革，第 4 回合记录，最早第 5 回合重打。 | `reform_project_continuity` |
| 中期评估机制 | 下回合起，每回合开始抽牌后，可弃 1 张手牌，再抽 2 张。 | `reform_midterm_review` |
| 行政授权法 | 建议「此后每回合第 1 张牌免政治点费用。」详情补「首张为零费牌时不顺延」。状态即时生效，但本回合的首张已打出。 | `reform_executive_mandate` |
| 跨部门协调机制 | 每回合第 3 张牌结算后抽 2 张。若本牌就是第 3 张，当次不触发。若本牌是第 1、2 张，本回合即可触发。 | `reform_policy_synergy` |
| 政策研究网络 | 「稀有权重」「传奇权重」缺适用对象。建议「永久提高卡牌和内阁奖励的抽取权重：稀有 +5，传奇 +1。」权重不是概率增量。 | `reform_research_network` |
| 专项发展基金 | 未见独立错误；适用首张投资牌，采用共用自动出牌说明。 | `reform_earmarked_funds` |
| 赤字财政改革 | 「每 5 点赤字使信心 −1」按比例而非整档计算，详情可写「每点赤字使回合末信心减少 0.2 点」。见 `app/economy_builder.gd:29–38`。 | `reform_deficit_spending` |
| 政策备忘录 | 未见明显问题。打出当回合末即可选择保留。 | `reform_policy_reserve` |
| 政策简报制度 | 建议用「每回合开始时多抽 1 张」，区别于每次抽牌。 | `reform_policy_briefing` |
| 常设协调委员会 | 未见明显问题。改变回合开始时的基础政治点。 | `reform_permanent_coordination` |
| 稳健扩张案 | 未见明显问题。年度收入增加，不是立即入账。 | `reform_fiscal_capacity` |

**制度红利汇编的裁决建议**：按牌名和「改革」关键词，建议只计此前打出过的改革牌；这会改变结算，需单独决定。当前 34 张改革之外，还有 4 张政策也会写入标记：`arcadia_recover_bank_holiday`、`arcadia_recover_gold`、`arcadia_recover_trade`、`policy_emergency_relief`。例如只打过「紧急救济案」时，按现有结算增长加成为 +0.2，按「只计改革」则为 +0.1。

依据：`core/card_def.gd:31`；`core/simulation.gd:221–235,628–630,801–815,839–845,864–883,1007–1015,1034–1042,1349–1351,1374–1394`；`core/effect_resolver.gd:100–106,125–142`；`data/config/rules.json:11`；`data/cards/reform_budget_reserve.json:6`。按牌类统计的 34 张改革分散在多个文件前缀中，本节的 16 张仅指 `reform_` 前缀。

## D · 建设与就业路线（18）

| 卡牌 | 结论或建议稿 | ID |
|---|---|---|
| 工程回款 | 「每张投资牌使预算 +2」容易误读为以后打出也回款。改为「本回合已打出的投资牌每张返还 2 预算，最多返还 4。」自动副本计入，外援不计。 | `route_construction_project_returns` |
| 项目回款制度 | 下回合起，每回合打出第 2 张投资牌后，预算 +2。自动打出也计入。 | `route_construction_repayment_law` |
| 国家复工法 | 下回合起，每回合第 2 张投资牌少花 2 预算，最低为 0。若第 2 张为免费副本，优惠不会顺延。 | `route_construction_restart_law` |
| 集中验收 | 本回合下一张从手牌打出的投资牌免费再打一次。触发前重复使用不叠加。 | `route_construction_joint_acceptance` |
| 工程接续法 | 下回合起，每回合首张直接提供限时潜在增长加成的投资牌，其加成延长 1 回合。不含按预算转化的增长。见开头的联动裁决。 | `route_construction_extension_law` |
| 地方配套工程 | 仅统一潜在增长单位。 | `route_construction_local_projects` |
| 全国基建动员 | 仅统一潜在增长、失业率单位。 | `route_construction_national_mobilization` |
| 重点工程复工 | 仅统一潜在增长、失业率单位。 | `route_construction_key_projects` |
| 设备统筹 | 仅统一潜在增长单位。 | `route_construction_equipment_coordination` |
| 全国广播动员 | 与专项核准同类。建议「信心 +10。本回合下一张投资牌每层少花 1 政治点，最低为 0。所有层数一并消耗。」 | `route_employment_national_broadcast` |
| 社会互助法 | 下回合起，每回合首次靠出牌直接提高信心时，失业率降低 0.5 个百分点。 | `route_employment_mutual_support_law` |
| 就业保障法 | 下回合起，每回合首次靠出牌直接降低失业率时，信心 +3。 | `route_employment_guarantee_law` |
| 消费振兴法 | 下回合起，每回合开始时，若信心 ≥ 50，本回合潜在增长 +0.4。原文已写回合开始，风险较低。 | `route_employment_consumption_law` |
| 全民就业计划 | 仅统一潜在增长、失业率单位。 | `route_employment_national_jobs` |
| 就业对接 | 仅统一失业率单位。 | `route_employment_job_matching` |
| 紧急生活补助 | 未见明显问题。 | `route_employment_emergency_allowance` |
| 消费信贷恢复 | 仅统一潜在增长单位。信心阈值为 60，与消费振兴的 50 是两条独立规则。 | `route_employment_consumer_credit` |
| 社区重建 | 仅统一失业率单位。 | `route_employment_community_rebuilding` |

依据：`core/effect_resolver.gd:181–197,271–289`；`core/simulation.gd:707–716,839–863,884–904,917–949`；`core/status_def.gd:22–23`；`data/statuses/{repeat_investment,investment_political_waiver,construction_extension,consumption_revival}.json`。就业与信心两项触发只检查牌本身实际造成的变化，不会因另一项状态的奖励互相循环。

## E · 财政路线与投资（15）

| 卡牌 | 结论或建议稿 | ID |
|---|---|---|
| 快速拨付制度 | 下回合起，每回合第 2 张政策牌少花 2 预算，最低为 0。 | `route_fiscal_rapid_disbursement_law` |
| 融资协调法 | 按现有卡池：下回合起，每回合首张无条件提供政治点的政策牌少花 2 预算，最低为 0。政令连动例外，见开头的联动裁决。 | `route_fiscal_financing_law` |
| 复苏统筹法 | 下回合起，每回合打出第 3 张牌后，预算 +2。 | `route_fiscal_coordination_law` |
| 政企联合投资 | 预算 +2。潜在增长 +0.7，持续 3 回合。本回合已打出的政策牌每张额外 +0.2，最多额外 +0.8。总加成最高 +1.5。 | `route_fiscal_public_private_investment` |
| 联合融资项目 | 仅统一潜在增长单位。 | `route_fiscal_joint_financing` |
| 特别复苏预算 | 未见明显问题。 | `route_fiscal_special_recovery_budget` |
| 紧急拨款 | 未见明显问题。 | `route_fiscal_emergency_allocation` |
| 跨部门总动员 | 未见明显问题。 | `route_fiscal_cross_department_mobilization` |
| 协调资金 | 未见明显问题。 | `route_fiscal_coordination_funding` |
| 国家总动员拨款 | 详情「投入全部可用预算」不准确。改为「自动投入预算，每 2 点一档，最多 5 档。每档立即获得 1.5 信心，潜在增长 +0.3，持续 3 回合。不足一档的预算保留。」9 预算消耗 8；不足 2 时仍可能花掉出牌所需的 2 政治点。 | `investment_fiscal_overdrive` |
| 产业集群效应 | 「每个在建项目」实际按限时加成条数计。改为「潜在增长 +0.3，持续 3 回合。打出前每有一项限时潜在增长加成，额外 +0.3，最多额外 +1.5。失业率 −1 个百分点。」既有加成含上回合留下的，不含本牌或永久加成。 | `investment_industrial_cluster` |
| 重点项目续建 | 「当前所有在建的潜在回合增长率限时加成持续 +1 回合」改为「现有的限时潜在增长加成各延长 1 回合。抽 1 张牌。」 | `investment_project_extension` |
| 产能更新 | 仅统一潜在增长单位。 | `investment_capacity_update` |
| 库存补充 | 仅统一潜在增长单位。 | `investment_inventory_restock` |
| 地方采购 | 未见明显问题。 | `investment_local_procurement` |

依据：`data/statuses/{rapid_disbursement,financing_coordination,recovery_coordination}.json`；`core/status_rules.gd:101–108`；`core/effect_resolver.gd:92–99,292–343`；`presentation/text_formatter.gd:381–394`。

## F · 基础、特殊和示例（6）

| 卡牌 | 结论或建议稿 | ID |
|---|---|---|
| 职业培训 | 详情「失业率 −1.2 个百分点」。 | `starter_training` |
| 稳定物价 | 详情「通胀率 −1.5 个百分点」。 | `example_card` |
| 小企业扶持 | 统一潜在增长单位。3 回合，含打出回合。 | `starter_small_business` |
| 基础设施投资 | 统一潜在增长单位。4 回合，含打出回合。 | `starter_infrastructure` |
| 行政效率改革 | 统一潜在增长单位。永久加成。 | `starter_efficiency` |
| 国家发展蓝图 | 统一潜在增长单位。默认运算为加法，省略 `op` 不算文案错误。 | `special_national_strategy` |

### 外援（另计 5 项）

| 外援 | 结论或建议稿 | ID |
|---|---|---|
| 炉边谈话 | 正常取得两份，仅余一个栏位时只得一份。建议奖励标题按实得数量显示「炉边谈话 ×1」或「炉边谈话 ×2」，效果写「每份信心 +7」。 | `arcadia_aid_fireside` |
| 外国资金援助 | 「预算 +8，政治点 +2」为即时入账。政治点通常在下回合重置，另有结转机制，不宜写成「必定清零」。 | `arcadia_aid_foreign_loan` |
| 动用黄金储备 | 未见明显问题。 | `arcadia_aid_gold` |
| 发展援助 | 未见明显问题。 | `example_aid` |
| 过渡财政救济 | 按接下来两次财年收入发放计，未见明显问题。 | `temporary_fiscal_support` |

依据：`core/simulation.gd:1007–1015,1246–1265`；`presentation/card_face.gd:430–438`。`tests/aid_tests.gd:81–85` 明确约定外援只展示名字和效果，未展示叙事不计为遗漏。
