# Fincard 音效

19 个立体声 WAV 均由 `tools/generate_ui_sfx.py` 用 Python 标准库合成。采样率为 44.1 kHz，位深为 16 bit。相同参数可重复生成，无需下载录音或连接外部服务。

## 出牌与联动

| 声音 | 用途 |
| --- | --- |
| `card_play`、`card_land` | 手动出牌的纸张滑动、落到政令板的印章 |
| `card_deal`、`card_replay` | 成组抽牌或归档、自动重放 |
| `chain_tick` | 每张关联牌亮起时，沿 D 大调五声音阶推进 |
| `chain_lift` | 大型联动的最后一个来源亮起后，随光轨汇合 |
| `chain_hit`、`chain_burst` | 普通联动的落点、三处及以上来源或满额联动的重击 |
| `chain_launch`、`chain_payday`、`chain_clearing` | 船台齐发、发薪长街、跨港清算达到各自 GDP 奖励上限时，分别以港口汽笛、木质滚奏、票号金属声收尾 |
| `payout`、`effect_arrive` | 联动的正向 GDP 收益到账、常规效果抵达 |
| `ui_click`、`turn_settle` | 按钮、回合结算 |
| `reward_gain`、`event_alert`、`victory`、`defeat` | 奖励、事件和两种结局提示 |

标准速度下，出牌和动画以实际结算事件为准。快速出牌时，一批手动牌及其自动重放只播放其中优先级最高的联动重音。音效管理器保留六个通道，优先保留连招落点、事件和结局提示。静音与音量设置沿用 `user://audio.cfg`。

## 生成和试听

在项目根目录执行以下命令生成完整音效库并导入 Godot。只需部分资源时，可在第一条命令后加 `--only chain_tick.wav chain_hit.wav`。

```sh
python3 tools/generate_ui_sfx.py
godot --headless --path . --import
```

以下测试使用真实的出牌和联动回调，依次录制三种满额连招。可省略 `-- --record=...` 只跑断言。

```sh
godot --headless --path . --script tests/chain_audio_tests.gd -- --record=user://combos.wav
```
