# 受け入れ — eval-first / Checkpoint 4-mock-bon(CP2)

- 判定: **REJECT**(CP2#4 が REJECT。CP2#1〜#3 は ACCEPT)
- 受け入れ方式: 人間(このゴールは `always-human`。評価の約束 `eval-contract` を持たないので機械検査の対象外)
- 対象範囲: 4-mock-bon
- 依頼: `human-report.md` の 2(CP2#1〜#4)
- 回答の原文: `hearing-log.md` ラウンド 14

| ID | 回答(原文) | 判定 | 扱い |
|---|---|---|---|
| CP2#1 | accept | ACCEPT | 確認依頼の型を「表中心 + 背景 + 各点の理由」にする(型へ反映が残作業) |
| CP2#2 | 足りるかどうかの判断は難しい、意図はあっているのでここではaccept。今後の運用で変更の可能性もあり | ACCEPT | RB-134 の読みは確定。2 案の違いが足りるか(A3)は運用で見る懸念へ |
| CP2#3 | accept | ACCEPT | 見本の決まり(計画を固める前・対象・省き方)を確定 |
| CP2#4 | 見本ファイルって何？ → (説明の後)4 reject | REJECT | 見本を直したあとの確かめ直しの記録を、運用で見るのでなく機械で止める仕組みを足す(A16)。戻り先は B-9 で決める |

- 新しく見つかった未知・要望: A16(確かめ直しの機械的な強制。hearing-log を AI が書くので、機械が保証できるのは記録の整合まで)。CP2#1 の型の反映。A3 を運用で見る懸念へ。

```json
{
  "decision": "REJECT",
  "mode": "human",
  "checkpoint": "4-mock-bon",
  "scope": ["4-mock-bon"],
  "agreementVersion": null,
  "evidence": [],
  "gate": "milestones/4-mock-bon/gate-decision.md",
  "at": "2026-12-13",
  "requestIds": ["CP2#1", "CP2#2", "CP2#3", "CP2#4"],
  "findings": ["human-review"],
  "answerRef": "hearing-log.md ラウンド 14"
}
```
