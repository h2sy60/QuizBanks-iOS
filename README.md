# 题海拾光（QuizBanks-iOS）

Swift 6 / SwiftUI / iOS 26 的刷题 App，零第三方依赖、零在线：题库与图片全部内置。
Liquid Glass 只用于导航与控件层（Tab 栏、工具栏、玻璃按钮），内容卡片为实心白卡，
单一蓝色强调色（顺图标）。App 图标原图以 base64 存于 `assets/app-icon.jpg.b64`，
`scripts/make_icon.py` 在 CI 解码、中心裁切避开黑色四角后生成各尺寸图标。

## 内置题库

| 题库 | 题数 | 题型 | 图片 | 模拟考试 |
| --- | --- | --- | --- | --- |
| 固体废弃物资源化工程 | 409（10 章） | 选择 155 / 填空 54 / 判断 143 / 简答 57 | 4 | 20 选择×1.5 + 10 填空×2 + 15 判断×1 + 5 简答×7 = 100 分 / 90 分钟 |
| 环境化学 | 103（5 专题） | 选择 25 / 填空 21 / 判断 10 / 名词解释 28 / 简答论述 19 | 14 | 15 选择×2 + 15 填空空×1 + 10 判断×1 + 5 名词×3 + 4 简答×5 + 1 论述×10 = 100 分 / 90 分钟 |
| 中国近现代史纲要 | 211（4 历史时期） | 单选 107 / 多选 36 / 判断 68 | 0 | 80 题 100 分 / 60 分钟；另有 20 题小测 100 分 / 15 分钟；含 40 节点时间轴 |

数据由 `scripts/extract_banks.py` 从原 HTML 刷题系统抽取、规范化为
`QuizBanks/Resources/bank-*.json`（图片以 base64 data URI 形式随 JSON 打包，
仓库内只有文本文件）。`scripts/validate_data.py` 校验题数、题型分布、图片数、
答案有效性与组卷总分。

## 便捷切换题库

- 首页题库列表一键切换；刷题 / 考试 / 错题收藏 / 更多页顶部工具栏也有题库切换菜单，随时切换。
- 每个题库的进度、错题本、收藏、笔记、考试记录、未完成考试独立持久化，切换不丢。
- 支持从「文件」导入自定义题库 JSON（首页「导入自定义题库 JSON」），导入后出现在
  题库列表，可切换、可删除；同 `id` 再次导入会覆盖旧题库（进度保留）。

## 功能

- **刷题练习**：题型/章节筛选、只看未做、随机乱序、自动切题、背题模式、答题卡跳转、
  上一题/下一题、连对计数、收藏、笔记。
- **判分**（与 HTML 等价）：单选/多选/判断即时判分；填空多空匹配（归一化、括号别名、
  枚举项 70% 命中）；名词/简答/论述按采分点关键词智能评分（0.5 分取整），
  附参考答案、采分点命中清单与自评滑块微调；关键词遮盖背诵（点按揭晓）。
- **错题本与收藏**：答错/模糊自动收录、答对自动移除；错题/收藏/笔记一键专项重刷。
- **模拟考试**：按各题库组卷规则/分值/时长组卷（环境化学填空凑满 15 空、论述选长答案题），
  计时、暂停、未完成考试恢复、交卷判分、成绩单（分大题得分）、主观题滑块微调、
  考试历史记录。
- **题库速查**：关键词搜索 + 题型筛选 + 展开答案。
- **掌握度统计**：分题型、分章节已做/答对/正确率。
- **近代史时间轴**：40 个节点，可按历史时期筛选。
- **进度备份**：全部题库进度（含自定义题库）导出/导入 JSON；可单独重置当前题库。

## 导入题库 JSON 格式

```json
{
  "schemaVersion": 1,
  "id": "my-bank",
  "title": "我的题库",
  "subtitle": "示例",
  "topics": ["第一章"],
  "questions": [
    {"id": 1, "type": "single", "topic": "第一章", "question": "1+1=?",
     "options": [{"key": "A", "text": "1"}, {"key": "B", "text": "2"}],
     "answerKeys": ["B"]},
    {"id": 2, "type": "tf", "topic": "第一章",
     "question": "地球是圆的。", "answerBool": true},
    {"id": 3, "type": "fill", "topic": "第一章",
     "question": "中国的首都是______。", "fillAnswers": ["北京"]},
    {"id": 4, "type": "short", "topic": "第一章", "question": "简述光合作用。",
     "answerText": "植物利用光能合成有机物……",
     "keypoints": [{"label": "利用光能", "match": ["光能", "阳光"]}]}
  ]
}
```

- `id`：题库唯一标识，不能与内置题库（`solid-waste` / `env-chemistry` /
  `modern-history`）相同。
- `type`：`single` 单选 / `multi` 多选 / `tf` 判断 / `fill` 填空 /
  `term` 名词解释 / `short` 简答论述。
- single/multi 用 `options` + `answerKeys`；tf 用 `answerBool`；fill 用
  `fillAnswers`（每空一个）；term/short 用 `answerText` + `keypoints`
  （采分点 `label` 与关键词 `match`，智能评分用）。
- `topic` 为章节名；`topics` 可省略（自动汇总）。`explanation` 为解析，可省略。
- `images` 为「图片名 → `data:image/png;base64,...`」映射，题目用
  `questionImages` / `answerImages` / `explanationImages` 引用，可省略。
- `examPlans` 可省略，省略时自动生成随机组卷；格式与内置题库相同
  （`sections` 含 `type`/`count`/`pointsEach`，填空可用
  `fillBlankTarget` + `pointsPerBlank`，论述可用 `preferLongAnswer`）。
- 空字段（`options`、`keypoints`、图片引用等）均可省略。

## 构建

- 本地：Xcode 26 打开 `QuizBanks.xcodeproj`，先运行 `python3 scripts/make_icon.py`
  生成 App 图标，再构建 `QuizBanks` target（iOS 26，Swift 6 严格并发，
  bundle id `com.h2sy60.quizbanks`，显示名「题海拾光」，版本 1.1.0 build 2）。
- CI：`.github/workflows/ios-unsigned-ipa.yml` 在 macos-26 / Xcode 26 上校验数据、
  生成图标、构建未签名 IPA，校验 bundle id / 显示名 / 版本 / 题库 JSON 后上传
  artifact，并删除旧 workflow runs。
- 重新抽取数据：`python3 scripts/extract_banks.py --input-dir <HTML 所在目录>`，
  然后 `python3 scripts/validate_data.py`。
