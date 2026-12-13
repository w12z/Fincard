# Fincard 协作规则

- 默认主代理完成。仅当用户明确要求委派时，使用项目中的 `card-auditor` 做卡牌表述初审；不递归委派，不改用其他模型。
- 主代理先按 `app/game_controller.gd` 的加载目录枚举文件和 ID。按互斥前缀分批，每批约 10–20 张，附范围、数量、核对依据和交付格式。`data/aids` 通过 `CardFace.aid_card()` 显示的外援另列，不计入普通卡牌。
- 初审只读。主代理核对返回 ID 的并集、重复和遗漏，复核有争议的结算与共用模板，区分已确认、待确认及未检查。失败时报告阻塞及未覆盖范围，不代替子代理完成该批。
- 用户仅要求检查时交付问题清单和建议稿。改文案时优先修正共同的文字来源；涉及数值、触发顺序或其他玩法变更，需另有明确要求。

## 卡牌核对依据

- 规则：`data/cards`、`data/statuses` → `core/card_def.gd`、`core/effect_resolver.gd`、`core/simulation.gd`、`core/status_rules.gd`。经济单位和结算时点按实际调用处核实。
- 展示：`app/game_controller.gd::_populate_status_labels` 合并状态文字；`presentation/text_formatter.gd` 分别生成牌面短文和详情；`presentation/card_face.gd` 还会显示费用与持续标记。`description` 是叙事，不代替规则。
- 逐张核对触发时点、对象、次数、当前牌和自动出牌是否计数、跨回合来源、叠加与上限、持续时间、单位和例外。短文应能支撑出牌判断，详情应足以核算结果。不要把未实测的排版风险写成已发生的截断。
