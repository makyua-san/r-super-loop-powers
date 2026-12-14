# Approval Submission — eval-first / Milestone 4: mock-bon(CP2)— 2 回目(CP2 REJECT 後のタスク修正)

## 今回の提出の位置づけ
- 1 回目の提出は B-6 PASS(`gate-decision.md`)。CP2 の受け入れで CP2#1〜#3 は ACCEPT、**CP2#4 が REJECT**(見本を直したあとの確かめ直しを、運用でなく機械で止める。`acceptance.md`・hearing-log ラウンド 14)。B-9 のゲートFable が戻り先を「4-mock-bon の中のタスク修正」と決めた(`reject-routing.md`)。解消の条件は (1) 指紋が変わったら今の指紋に結び付いた新しい確認記録が無い限り実装の入口で止まり、古いラウンドの使い回しも止まる (2) CP2#3 の決まり・全テスト・SKILL.md 容量を保つ (3) 機械が保証するのは記録の整合までという限界を手順書と再依頼に書き、運用で見る懸念に載せる。
- 今回の追加は m4-impl-4 の 1 回の委譲(下の変更の要約 6・7)。

## 元ゴールと対象
- Goal Frame: ゴールループが、作業の最初に「何をもって合格か」と「AI が自分で確かめる手段」を決めて用意し、その基準に向かって人間を待たずに回ること。人間には機械で確かめられない点と最初の合意との差だけを確認してもらう。
- 対象: Milestone 4: mock-bon(**Checkpoint CP2**。範囲は M4 のみ。CP1 の後の最初のマイルストーン)
- ループ強度: MVP

## 変更の要約(最大5項目)
1. 見本の必須化: `references/evaluation.md` 9(ヒアリング中に早い見本・A-4 の終わりが最終期限・対象は画面 / CLI 出力 / レポート / AI の出力例・対象外は理由・合意済みの形を変えるときは確かめ直す)。hearing.md・workflow-a.md の A-4 / A-6 に参照を 1 行ずつ。
2. 見本の指紋照合: `mock.artifacts` を `{path, sha256}` に固定し、`eval-plan.ps1 -Stage implementation` で実ファイルと照合(違えば INCOMPLETE)。`confirmedRef` は hearing-log の `## ラウンド <n>` の実在まで確かめる。合意の写し(`acceptance-check.ps1 -Snapshot`)が新しい見本の型を読めず黙って飛ばす取りこぼしを m4-impl-2 で修正(見本が無ければ失敗)。
3. `bin/best-of-n.ps1`(Init / Collect / Compare / Select): 2 案以上・(モデル, 指示) の条件差・既存 ID の上書き拒否・同幅の比較ページ(手元で見るだけ)・選択は hearing-log のラウンドの参照が必須・不採用案を残す・選択後の成果物変更を検出。evaluation.md 10 に「点数をつけにくい選択に限る・常用しない」。
4. CP2 の実演と選択の反映: 同じ事実(CP1 の題材 count-lines)で 案 A = Haiku・表中心 / 案 B = Sonnet・確認行動中心 を作り、利用者が A を選んだ(hearing-log ラウンド 12。`-Select A` が STATUS: OK)。`templates/human-review-report.md` を表中心に作り替え(冒頭に「お願い」の 1 行と「目的・変えたこと・人間に求めること」の 1 表)、Codex 版へ sync-templates で複写。
5. テスト: `tests/best-of-n.tests.ps1`(新設 42 本の検査)、`tests/eval-plan.tests.ps1` の `mock-*` 14 本、`tests/acceptance-check.tests.ps1` の見本の写し 4 本、`tests/skill-layout.tests.ps1` の `tpl-report-table-centered`。

6. (CP2#4 REJECT の解消・m4-impl-4)`eval-common.ps1` の見本の検査に、`confirmedRef` の指すラウンドの本文に今の各 `sha256` の 64 桁が無ければ INCOMPLETE(理由 `mock-confirmation-stale`)を追加。実装の入口 `impl-check.ps1 -Prepare` も REFUSED になる。evaluation.md 9(記録・機械が確かめること・限界の 1 文・合意済みの形を変えるとき)と 16 行目、`templates/eval-plan.md`・`templates/hearing-log.md`(確かめたラウンドに見本のパスと SHA256 を書く)を更新。
7. (CP2#1 ACCEPT の反映・m4-impl-4)`templates/human-review-report.md` に「0. 背景」の表・お願いの行の「この文書だけで答えられる」と目安時間・ID ごとの「なぜ聞くか / 質問 / 答えると」の欄。テスト: eval-plan に `mock-confirmation-*` 6 本、impl-check に `prepare-refuses-mock-confirmation-stale`・`prepare-mock-confirmation-fresh-ok`、skill-layout に `tpl-report-background-section`・`tpl-report-per-id-reasons`。Codex 版へは sync-templates で複写。

## Checkpoint配置
CP2 = M4(範囲 M4)。goal-plan.md の配置どおり。

## 判断記録
`milestones/4-mock-bon/decisions.md`。ゲートに関わる主な点:
- Agent 仮説 HOW: A13(記録の実在はラウンド見出しで判定)・A14((モデル, 指示) の組が全案で異なれば条件差あり)・A15(見本の相対パスの探し順)・確認依頼の型で節 3 以降の番号を変えない(事後報告が「3 の表」を参照)。
- 低確信: 合意後に見本が変わったとき「ハッシュだけの更新では確認済みに戻さない」は機械では完全に強制できず、運用(evaluation.md 9)とゲートに残した。A3 は利用者の明示の「足りた」が無く、理由を挙げて選べたことから検証済みとした。

## 承認基準との対応表

| Goal Frameの承認基準 | 対応する成果・証拠 | 状態 |
|---|---|---|
| 1. 自動テストがすべて合格 | Opus が `tests/` 全 18 本を再実行し、すべて ALL PASS(終了コード 0)。実装役の報告も同じ | 満たす(M4 時点) |
| 6. 見本 | evaluation.md 9・workflow-a A-4 / A-6・hearing.md。機械検査 `eval-plan.tests.ps1` の `mock-na-needs-reason`・`mock-required-unconfirmed`・`mock-confirmedRef-without-round`・`mock-confirmedRef-other-round`・`mock-confirmedRef-prose-only`・`mock-artifact-changed`・`mock-artifact-missing`・`mock-required-needs-artifact`・`mock-not-applicable-ok-at-implementation` ほか、`acceptance-check.tests.ps1` の `snapshot-copies-mock`・`snapshot-missing-mock-fails`・`mock-changed-after-agreement`。**追加(CP2#4)**: `mock-confirmation-stale-sha-rewritten-only`(指紋だけ書き換え古いラウンドを使い回すと止まる)・`mock-confirmation-fingerprint-in-other-round`(別のラウンドにだけ指紋があると止まる)・`mock-confirmation-new-round-points-ok`(新しいラウンドに新しい指紋なら通る)・`prepare-refuses-mock-confirmation-stale`(実装の入口で REFUSED) | 満たす(見本の変更後にも必須を及ぼす) |
| 7. Best of N | `best-of-n.ps1` と `best-of-n.tests.ps1`(`init-needs-two`・`init-rejects-same-conditions`・`collect-fingerprints`・`compare-html-lists-differences`・`select-refuses-missing-round`・`select-keeps-losers` ほか)。CP2 の実演: 2 案(Haiku・表中心 / Sonnet・確認行動中心)の生成約 15 秒、比較ページ `hearing/bon-cp2-report/compare.html` を利用者が見て A を選択(ラウンド 12) | 満たす(型・実演)/ CP2 で利用者が確認 |
| 3. 確認依頼が分かれている | M3 で充足。M4 で型を利用者の選んだ表中心に作り替え、4 区分(AI の確認・人間に見てほしい点・見せない確認項目・事後報告)は維持。`tpl-report-table-centered` 合格。**追加(CP2#1)**: 背景の表と ID ごとの理由の欄、`tpl-report-background-section`・`tpl-report-per-id-reasons` 合格 | 満たす |
| 9. SKILL.md 容量 | M4 で SKILL.md は変更なし。skill-layout 合格 | 満たす |
| 2・4・5 | M1〜M3 で充足(テストは今回も全合格) | 満たす |
| 8 | M5 | 未(範囲外) |

## テスト・検証証拠の要約
- 機械判定(2 回目): **m4-impl-4 → `impl-check.ps1` STATUS: OK**(受け入れ条件 6 件すべて MET、報告と git の変更 11 ファイルが一致、未報告の変更なし)。
- 機械判定(1 回目): m4-impl → `impl-check.ps1` **STATUS: OK**(9 ファイル)/ m4-impl-2(合意の写しの取りこぼし修正)→ **STATUS: OK**(2 ファイル)/ m4-impl-3(CP2 の選択の反映)→ **STATUS: OK**(受け入れ条件 7 件すべて MET、報告と git の変更 3 ファイルが一致、未報告の変更なし)。
- **Opus の再実行(2 回目。実装役以外、2026-12-13 m4-impl-4 の後)**: `tests/` 全 18 本を 1 本ずつ実行し、すべて ALL PASS(終了コード 0)。`sync-templates -Mode Verify` OK(13 templates)。SKILL.md 24755 バイト(変更なし、skill-layout の容量検査合格)。
- Opus の再実行(実装役以外、2026-12-12): **`tests/` 全 18 本を 1 本ずつ実行し、すべて ALL PASS・終了コード 0**(acceptance-check・best-of-n・codex-run・codex-status・context-meter・design-doc・eval-flow・eval-plan・eval-run・human-message-check・impl-check・loop-log・parallel・resume-inject・resume-packet・roles-sync・scout・skill-layout)。`sync-templates -Mode Verify` は skill-layout の `templates-in-sync` で合格。
- CP2 の実演: `hearing/bon-cp2-report/manifest.json`(各案のモデル・指示・用途・未検証の点・開始 / 終了時刻・成果物の指紋・`selected: A`・`selectedRef: hearing-log ラウンド 12`)、案の本文 `A/report.md`・`B/report.md`、比較ページ `compare.html`。
- 見せない確認項目: このゴール自身は評価計画を持たない(契約なし)ので holdout の実行は無い。

## 操作記録
- なし(実装役の外で Opus が行った操作は、ゴールの記録の中での `best-of-n.ps1 -Select`(manifest の更新)と記録ファイルの追記だけ。コミット・マージ・外部への送信・削除は行っていない。比較ページは公開していない)

## 評価計画
対象外(このゴールの state.md に `eval-contract` は無い。`always-human`)

## 残存未知リスト

| 未知 | 重要度 | 許容可否の自己評価と理由 |
|---|---|---|
| A3 の「違いは選ぶのに足りたか」に明示の回答が無い | 低 | 理由を挙げて選べたので足りたと読んだ。**CP2 の受け入れで利用者に一言確かめる** |
| モデルと指示の両方を変えたので、どちらの軸が効いたか切り分けられない | 低 | 用途は「人間が選ぶ」ことで、軸の効果の測定ではない。比較ページに実際の差を出している |
| A14 Init で各案のモデルと指示の記入を必須にした手間が過大でないか | 低 | 実演では 2 案で問題なし。運用で見る |
| A15 見本の相対パスの探し順(両方に無い・両方にある場合) | 低 | 運用で見る |
| (解消)合意後の見本の更新を「ハッシュだけ」で確認済みに戻す経路 | — | m4-impl-4 で機械で止めるようにした(`mock-confirmation-stale`) |
| A16 hearing-log は AI が書くので、機械が保証するのは記録の整合まで。人間が本当に見たかは保証しない | 中 | B-9 で許容と判定。手順書(evaluation.md 9)に明記し、goal-frame の運用で見る懸念に載せた(受け入れのたびに、確かめ直しのラウンドに利用者の回答の原文があるかを見る)。CP2#4 の再確認の文面で利用者に示す |
| A17 ラウンドの本文の範囲と、指紋とパスの対応を照合しないこと | 低 | 運用で見る |
| 既存の見本の確認記録(指紋なし)は入口で止まるようになる | 低 | 契約(`eval-contract: 1`)を持ち見本が `required` のゴールだけ。現在そのようなゴールは無い(このゴールは契約なし)。止まったら指紋入りのラウンドで確かめ直す |
| 案の費用(usage)が取れない | 低 | 推定しない方針(アセス 4)。生成時間は記録(約 15 秒) |
| A11 提出の型に「操作記録」節が無い(M3 から継続) | 中 | M5 の仕上げで決める |

## 仮定台帳サマリ
- A3・A13: 検証済み(CP2 のラウンド 12 と `-Select` の結果)。
- A14・A15: M4 で追加(未検証。運用で見る)。A16(CP2#4 から)・A17(m4-impl-4)を追加(未検証。A16 の限界は運用で見る懸念へ)。
- A1・A7・A11・A12: 未検証のまま(A1 は CP3、A7・A11 は M5)。

## 既知リスク・未解決事項・意図的対象外
- 意図的対象外: 成績表・待ち文の統一・提出の型の「操作記録」節・README と版上げ(M5)。
- 依頼文の誤り: m4-impl-3 の依頼文に存在しない `sync-templates.ps1 -Mode Sync` と書き、実装役が実在の `-Mode Copy` に読み替えた(結果は同じ。Verify 合格)。m4-impl-4 の依頼文でも同じ誤りを繰り返した(前の依頼文を写したため。実装役が同様に読み替え)。

## Opusの推奨判定
- 推奨: PASS
- 根拠(2 回目): CP2#4 の REJECT に対し、B-9 の解消の条件 3 点を、機械の検査とテスト(指紋だけの書き換え・別ラウンドの使い回し・入口での REFUSED)・手順書の限界の明記・運用で見る懸念への追加で満たした。CP2#3 の決まり(対象・期限・対象外の理由)は変えていない。m4-impl-4 は impl-check OK、Opus の再実行結果は下の「Opus の再実行(2 回目)」。
- 根拠(1 回目): 承認基準 6・7 を手順・機械検査・実演の 3 つで満たし、利用者の選択を記録と型の両方に反映した。3 回の委譲はすべて impl-check OK、Opus の再実行も全 18 本合格。残る未知は記録済みで、否定リストに触れる操作は行っていない。
