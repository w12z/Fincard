# 字体体系

本项目采用复古报刊/档案室分层的开源可商用字体体系（均按项目全量语料及 GB2312 一级字库通过 [`tools/subset_fonts.py`](../../tools/subset_fonts.py) 子集化，无需联网，不依赖系统字体）：

| 层级 | 文件 | 用途 | 许可 |
| :--- | :--- | :--- | :--- |
| 展示大标题 & 印章 | `HuiwenMincho.ttf`（汇文明朝体·符号修正版） | 场景大标题、事件与结局标题、联动/签批印章 | 免费个人与商用（见 [HuiwenMincho-LICENSE.txt](HuiwenMincho-LICENSE.txt)） |
| 英文刊头 | `Cinzel.ttf`（Cinzel Bold 700） | `FINCARD` 刊头标识 | SIL OFL 1.1（见 [Cinzel-OFL.txt](Cinzel-OFL.txt)） |
| 卡牌标题 & 次级抬头 | `SourceHanSerifCN-SemiBold.otf`（思源宋体 SemiBold） | 牌面卡名、预览卡名、内阁人选姓名 | SIL OFL 1.1（见 [SourceHanSerif-OFL.txt](SourceHanSerif-OFL.txt)） |
| 剧情与档案正文 | `ZhuqueFangsong-Regular.ttf`（朱雀仿宋） | 国家概况、事件正文、结局尾声、卡牌叙事与状态故事 | SIL OFL 1.1（见 [ZhuqueFangsong-OFL.txt](ZhuqueFangsong-OFL.txt)） |
| 界面与规则正文 | `SourceHanSansCN-Regular.otf` / `SourceHanSansCN-Medium.otf`（思源黑体） | 界面标签、效果规则、按钮与选项标题 | SIL OFL 1.1（见 [SourceHanSans-OFL.txt](SourceHanSans-OFL.txt)） |
| 强调数值 | `RobotoMono.ttf` + `ImpactNumbers.tres` | 费用与效果中的数值粗体（中文数词回退至思源黑体 Medium） | SIL OFL 1.1（见 [RobotoMono-OFL.txt](RobotoMono-OFL.txt)） |

> 增补大量新文案后，如出现生僻字回退，可重新运行 `tools/subset_fonts.py <原始字体目录> assets/fonts` 更新子集。
