# Wisp 主壳 · 设计基准审计

- 结果：**通过**（180 组 / 0 项未达标）
- 标准：DPP-1.0 v1.2.1
- 设计基准：`design\prototype\Wisp 主壳交互稿.html`，sha256 `efd6605a31a177bcd5e4465b5d49dba3118ac4ec05b5ed6ad7bb5db5b06853b2`
- 合同：`design\design-contract.json`（v1.0.0，冻结 2026-12-02）
- 测量：headless chromium，deviceScaleFactor=1，滚动条隐藏；容差 2px / 圆角 0.5px
- 交互：15/15 通过（?selftest=1，1440×900）

## 1440-light · 1440×900 · light

| 元素 | 实测 w×h | 合同 w×h | 结论 |
| --- | --- | --- | --- |
| app | 1440×900 | 1440×900 | PASS |
| rail | 72×900 | 72×900 | PASS |
| main | 1088×900 | 1088×900 | PASS |
| list | 320×900 | 320×900 | PASS |
| paneHead | 319×56 | 319×56 | PASS |
| search | 287×34 | 287×34 | PASS |
| row | 303×56.4 | 303×56.4 | PASS |
| avatar | 36×36 | 36×36 | PASS |
| chat | 768×900 | 768×900 | PASS |
| chatHead | 768×56 | 768×56 | PASS |
| chatAvatar | 28×28 | 28×28 | PASS |
| msgs | 768×745.1 | 768×745.1 | PASS |
| bubbleIn | 166×41 | 166×41 | PASS |
| bubbleOut | 136×39 | 136×39 | PASS |
| fileStack | 220×166 | 220×166 | PASS |
| transfer | 520×42.1 | 520×42.1 | PASS |
| composer | 768×98.9 | 768×98.9 | PASS |
| composerBox | 720×56 | 720×56 | PASS |
| input | 618×34 | 618×34 | PASS |
| sendBtn | 36×36 | 36×36 | PASS |
| inspector | 280×900 | 280×900 | PASS |
| tabbar | 0×0 | 0×0 | PASS |
| pageHead | 0×0 | 0×0 | PASS |
| wrap | 0×0 | 0×0 | PASS |
| settingsBody | 0×0 | 0×0 | PASS |
| cat | 0×0 | 0×0 | PASS |
| srow | 0×0 | 0×0 | PASS |
| chip | 0×0 | 0×0 | PASS |
| btnPrimary | 0×0 | 0×0 | PASS |
| ghostRow | 0×0 | 0×0 | PASS |

## 1440-dark · 1440×900 · dark

| 元素 | 实测 w×h | 合同 w×h | 结论 |
| --- | --- | --- | --- |
| app | 1440×900 | 1440×900 | PASS |
| rail | 72×900 | 72×900 | PASS |
| main | 1088×900 | 1088×900 | PASS |
| list | 320×900 | 320×900 | PASS |
| paneHead | 319×56 | 319×56 | PASS |
| search | 287×34 | 287×34 | PASS |
| row | 303×56.4 | 303×56.4 | PASS |
| avatar | 36×36 | 36×36 | PASS |
| chat | 768×900 | 768×900 | PASS |
| chatHead | 768×56 | 768×56 | PASS |
| chatAvatar | 28×28 | 28×28 | PASS |
| msgs | 768×745.1 | 768×745.1 | PASS |
| bubbleIn | 166×41 | 166×41 | PASS |
| bubbleOut | 136×39 | 136×39 | PASS |
| fileStack | 220×166 | 220×166 | PASS |
| transfer | 520×42.1 | 520×42.1 | PASS |
| composer | 768×98.9 | 768×98.9 | PASS |
| composerBox | 720×56 | 720×56 | PASS |
| input | 618×34 | 618×34 | PASS |
| sendBtn | 36×36 | 36×36 | PASS |
| inspector | 280×900 | 280×900 | PASS |
| tabbar | 0×0 | 0×0 | PASS |
| pageHead | 0×0 | 0×0 | PASS |
| wrap | 0×0 | 0×0 | PASS |
| settingsBody | 0×0 | 0×0 | PASS |
| cat | 0×0 | 0×0 | PASS |
| srow | 0×0 | 0×0 | PASS |
| chip | 0×0 | 0×0 | PASS |
| btnPrimary | 0×0 | 0×0 | PASS |
| ghostRow | 0×0 | 0×0 | PASS |

## 1100-light · 1100×900 · light

| 元素 | 实测 w×h | 合同 w×h | 结论 |
| --- | --- | --- | --- |
| app | 1100×900 | 1100×900 | PASS |
| rail | 72×900 | 72×900 | PASS |
| main | 1028×900 | 1028×900 | PASS |
| list | 320×900 | 320×900 | PASS |
| paneHead | 319×56 | 319×56 | PASS |
| search | 287×34 | 287×34 | PASS |
| row | 303×56.4 | 303×56.4 | PASS |
| avatar | 36×36 | 36×36 | PASS |
| chat | 708×900 | 708×900 | PASS |
| chatHead | 708×56 | 708×56 | PASS |
| chatAvatar | 28×28 | 28×28 | PASS |
| msgs | 708×745.1 | 708×745.1 | PASS |
| bubbleIn | 166×41 | 166×41 | PASS |
| bubbleOut | 136×39 | 136×39 | PASS |
| fileStack | 220×166 | 220×166 | PASS |
| transfer | 520×42.1 | 520×42.1 | PASS |
| composer | 708×98.9 | 708×98.9 | PASS |
| composerBox | 660×56 | 660×56 | PASS |
| input | 558×34 | 558×34 | PASS |
| sendBtn | 36×36 | 36×36 | PASS |
| inspector | 320×900 | 320×900 | PASS |
| tabbar | 0×0 | 0×0 | PASS |
| pageHead | 0×0 | 0×0 | PASS |
| wrap | 0×0 | 0×0 | PASS |
| settingsBody | 0×0 | 0×0 | PASS |
| cat | 0×0 | 0×0 | PASS |
| srow | 0×0 | 0×0 | PASS |
| chip | 0×0 | 0×0 | PASS |
| btnPrimary | 0×0 | 0×0 | PASS |
| ghostRow | 0×0 | 0×0 | PASS |

## 900-light · 900×900 · light

| 元素 | 实测 w×h | 合同 w×h | 结论 |
| --- | --- | --- | --- |
| app | 900×900 | 900×900 | PASS |
| rail | 72×900 | 72×900 | PASS |
| main | 828×900 | 828×900 | PASS |
| list | 320×900 | 320×900 | PASS |
| paneHead | 319×56 | 319×56 | PASS |
| search | 287×34 | 287×34 | PASS |
| row | 303×56.4 | 303×56.4 | PASS |
| avatar | 36×36 | 36×36 | PASS |
| chat | 508×900 | 508×900 | PASS |
| chatHead | 508×56 | 508×56 | PASS |
| chatAvatar | 28×28 | 28×28 | PASS |
| msgs | 508×745.1 | 508×745.1 | PASS |
| bubbleIn | 166×41 | 166×41 | PASS |
| bubbleOut | 136×39 | 136×39 | PASS |
| fileStack | 220×166 | 220×166 | PASS |
| transfer | 436×42.1 | 436×42.1 | PASS |
| composer | 508×98.9 | 508×98.9 | PASS |
| composerBox | 460×56 | 460×56 | PASS |
| input | 358×34 | 358×34 | PASS |
| sendBtn | 36×36 | 36×36 | PASS |
| inspector | 320×900 | 320×900 | PASS |
| tabbar | 0×0 | 0×0 | PASS |
| pageHead | 0×0 | 0×0 | PASS |
| wrap | 0×0 | 0×0 | PASS |
| settingsBody | 0×0 | 0×0 | PASS |
| cat | 0×0 | 0×0 | PASS |
| srow | 0×0 | 0×0 | PASS |
| chip | 0×0 | 0×0 | PASS |
| btnPrimary | 0×0 | 0×0 | PASS |
| ghostRow | 0×0 | 0×0 | PASS |

## 420-list · 420×900 · light

| 元素 | 实测 w×h | 合同 w×h | 结论 |
| --- | --- | --- | --- |
| app | 420×900 | 420×900 | PASS |
| rail | 0×0 | 0×0 | PASS |
| main | 420×844 | 420×844 | PASS |
| list | 420×844 | 420×844 | PASS |
| paneHead | 420×56 | 420×56 | PASS |
| search | 388×34 | 388×34 | PASS |
| row | 404×56.4 | 404×56.4 | PASS |
| avatar | 36×36 | 36×36 | PASS |
| chat | 0×0 | 0×0 | PASS |
| chatHead | 0×0 | 0×0 | PASS |
| chatAvatar | 0×0 | 0×0 | PASS |
| msgs | 0×0 | 0×0 | PASS |
| bubbleIn | 0×0 | 0×0 | PASS |
| bubbleOut | 0×0 | 0×0 | PASS |
| fileStack | 0×0 | 0×0 | PASS |
| transfer | 0×0 | 0×0 | PASS |
| composer | 0×0 | 0×0 | PASS |
| composerBox | 0×0 | 0×0 | PASS |
| input | 0×0 | 0×0 | PASS |
| sendBtn | 0×0 | 0×0 | PASS |
| inspector | 340×900 | 340×900 | PASS |
| tabbar | 420×56 | 420×56 | PASS |
| pageHead | 0×0 | 0×0 | PASS |
| wrap | 0×0 | 0×0 | PASS |
| settingsBody | 0×0 | 0×0 | PASS |
| cat | 0×0 | 0×0 | PASS |
| srow | 0×0 | 0×0 | PASS |
| chip | 0×0 | 0×0 | PASS |
| btnPrimary | 0×0 | 0×0 | PASS |
| ghostRow | 0×0 | 0×0 | PASS |

## 420-chat · 420×900 · light

| 元素 | 实测 w×h | 合同 w×h | 结论 |
| --- | --- | --- | --- |
| app | 420×900 | 420×900 | PASS |
| rail | 0×0 | 0×0 | PASS |
| main | 420×844 | 420×844 | PASS |
| list | 0×0 | 0×0 | PASS |
| paneHead | 0×0 | 0×0 | PASS |
| search | 0×0 | 0×0 | PASS |
| row | 0×0 | 0×0 | PASS |
| avatar | 0×0 | 0×0 | PASS |
| chat | 420×844 | 420×844 | PASS |
| chatHead | 420×56 | 420×56 | PASS |
| chatAvatar | 28×28 | 28×28 | PASS |
| msgs | 420×711 | 420×711 | PASS |
| bubbleIn | 142.8×62 | 142.8×62 | PASS |
| bubbleOut | 117×60 | 117×60 | PASS |
| fileStack | 220×166 | 220×166 | PASS |
| transfer | 396×42.1 | 396×42.1 | PASS |
| composer | 420×77 | 420×77 | PASS |
| composerBox | 394.8×56 | 394.8×56 | PASS |
| input | 292.8×34 | 292.8×34 | PASS |
| sendBtn | 36×36 | 36×36 | PASS |
| inspector | 340×900 | 340×900 | PASS |
| tabbar | 420×56 | 420×56 | PASS |
| pageHead | 0×0 | 0×0 | PASS |
| wrap | 0×0 | 0×0 | PASS |
| settingsBody | 0×0 | 0×0 | PASS |
| cat | 0×0 | 0×0 | PASS |
| srow | 0×0 | 0×0 | PASS |
| chip | 0×0 | 0×0 | PASS |
| btnPrimary | 0×0 | 0×0 | PASS |
| ghostRow | 0×0 | 0×0 | PASS |

## 未达标项

无。

> 本报告只验证「定稿 HTML ↔ 合同」。Flutter 产物接入后，同一脚本按 `parity.config.json` 在应用侧再跑一遍，才算应用对齐。
