# 受け入れ — eval-first / Checkpoint 4-mock-bon(CP2)

- 判定: **ACCEPT**(CP2#1〜#3 は 1 回目で ACCEPT、CP2#4 は 1 回目 REJECT → 修正後の再確認で ACCEPT)
- 受け入れ方式: 人間(このゴールは `always-human`。評価の約束 `eval-contract` を持たないので機械検査の対象外)
- 対象範囲: 4-mock-bon
- 依頼: 1 回目 `human-report-1.md` の 2(CP2#1〜#4)/ 再確認 `human-report.md` の 2(CP2#4)
- 回答の原文: `hearing-log.md` ラウンド 14(1 回目)・ラウンド 15(再確認)
- 1 回目の記録: `acceptance-1.md`(REJECT)。戻り先は `reject-routing.md`(タスク修正)、修正後の判定は `gate-decision-2.md`(PASS)

| ID | 回答(原文) | 判定 | 扱い |
|---|---|---|---|
| CP2#1 | accept | ACCEPT | 確認依頼の型を「表中心 + 背景 + 各点の理由」にした(m4-impl-4 で型へ反映済み) |
| CP2#2 | 足りるかどうかの判断は難しい、意図はあっているのでここではaccept。今後の運用で変更の可能性もあり | ACCEPT | RB-134 の読みは確定。2 案の違いが足りるか(A3)は運用で見る懸念へ |
| CP2#3 | accept | ACCEPT | 見本の決まり(計画を固める前・対象・省き方)を確定 |
| CP2#4 | 1 回目: 見本ファイルって何？ → 4 reject / 再確認: accept | ACCEPT | 見本の指紋を確認記録に書き、実装の入口で照合する仕組みを確定。人間が本当に見たかは運用で見る懸念(A16 の限界) |

- 新しく見つかった未知・要望: なし(再確認で新しい指摘は無し)

```json
{
  "decision": "ACCEPT",
  "mode": "human",
  "checkpoint": "4-mock-bon",
  "scope": ["4-mock-bon"],
  "agreementVersion": null,
  "evidence": [],
  "gate": "milestones/4-mock-bon/gate-decision.md",
  "at": "2026-12-14",
  "requestIds": ["CP2#1", "CP2#2", "CP2#3", "CP2#4"],
  "findings": ["human-review"],
  "answerRef": "hearing-log.md ラウンド 14, ラウンド 15"
}
```
