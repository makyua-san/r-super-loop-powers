# 設計書 — r-super-loop-powers

<!-- 読み手: 利用者。次の要求を出す前に「もうできているか / どの機能の拡張か / 前に試して足りなかった件か」を確かめるために読む。 -->
<!-- 書き手: Codex の設計書役。A-0 と Checkpoint の振り返り後に更新し、Opus がそのまま保存する。 -->
<!-- 到達度の語彙: できている / 一部 / 取り組んだが足りない / 進行中 / 未着手。推測は (推測) と書く。出典はゴール名とファイル(例: long-term-memory/milestones/5-…/retro.md、assumptions.md H5)。 -->

## 更新履歴

<!-- 行は design-doc.ps1 が足す。Codex は行を書かない。 -->
| 日時 | ゴール | 節目 | 見たコミット | 書き手 |
|---|---|---|---|---|
| 2026-12-09 21:12 | eval-first | A-0 | 4eb63a6 | codex |
| 2026-12-12 12:48 | eval-first | CP:3-acceptance | 29824d3 | codex |

## このプロジェクトは何か

Superpowers の上に、担当・成果物・承認ゲート・人間が評価するタイミングを重ねる開発用プラグイン。
要件適合性と未知の低減を目的に、複数の AI が実装と判定を分担し、記録から中断・再開する。
Claude Code 版と Codex CLI 版がある。出典: `README.md`。

## 0. 構成

### 0.1 全体概要(どこで何が動いているか)

| 場所・プロセス | 動くものと接続先 |
|---|---|
| 利用者の開発端末 | Claude Code、Codex CLI、Windows PowerShell 5.1、Git を使う。Claude 版は Superpowers プラグインと組み合わせる。 |
| Claude Code のメインセッション | 通常は Opus が進行と文書作成を担当する。ヒアリング中は利用者が Fable に切り替え、Goal Frame 確定後に Opus に戻す。 |
| Claude のサブエージェント | 代理 Fable が利用者目線で回答し、別のゲート Fable が承認基準との適合を判定する。Sonnet の実装役が承認済みの方針に従ってコードを変更する。 |
| PowerShell の委譲・評価ヘルパー | Codex の委譲結果を検査する。評価契約のあるゴールでは評価計画を検査し、指定コマンドの実行・採点・停止判定、合意版との照合、受け入れ記録の検査も行う。 |
| 対象プロジェクトの作業ツリー | `docs/r-super-loop-powers/<goal>/` に状態、仮定、判断、提出、判定、受け入れ、振り返りを保存する。評価契約のあるゴールでは評価計画・合意版・評価実行結果も置く。共通の設計書は `docs/r-super-loop-powers/design.md`。 |
| Claude Code のフック | 起動・`/clear` 時の再開情報注入、Agent 呼び出し後の文脈計測、応答終了時の日本語・明瞭さの検査を行う。 |
| 並行する作業ツリー | 同じ Checkpoint 内の最大2マイルストーンを別セッションで進める。Git 共通ディレクトリの台帳で状態と合流担当を管理し、元の作業ツリーへ合流する。 |
| Codex CLI 単独の構成 | driver が進行し、proxy・judge・builder・reviewer を `codex exec` で起動する。ネスト実行の成立は未確認。今回の評価工程は単独版への移植対象外で、テンプレートの同期は維持されている。 |

出典: `README.md`「使い方」「役とモデル(Claude版)」「Codex版」、`hooks/hooks.json:3`、`tests/parallel.tests.ps1:83`、同`:92`、同`:302`、eval-first・`milestones/1-eval-plan/submission.md`・`milestones/2-eval-run/submission.md`・`milestones/3-acceptance/submission.md`、`goal-frame.md`「制約」。

この設計書では、契約で閲覧を禁じられた `skills/` 配下の実装本体は読んでいない。その部分は README・仕様・検証記録・テスト定義を出典とする。今回テストは実行しておらず、テストの定義と過去の実測結果を区別して記載する。

### 0.2 主要な機能の流れ(使うコンポーネントの順)

| 機能 | 流れ |
|---|---|
| ゴール開始 | 利用者の依頼 → Goal Seed 保存 → 設計書作成・更新 → 照合スカウト → ヒアリング用の材料 |
| ヒアリング・方向の確定 | 利用者 → メインの Fable → hearing-log・仮定台帳 → Goal Frame → 利用者が強度と方向を確定 |
| 仕様・計画 | Goal Frame → Opus と Superpowers → 代理 Fable の回答・技術 PM の回答と実装アセス → spec・plan・goal-plan・評価計画 |
| 計画の承認 | goal-frame・提出文書・評価計画 → 独立したゲート Fable → Goal Gate 判定 → 利用者の Goal Plan 承認 → 評価契約のあるゴールは合意版を固定 |
| 実装・機械検査 | 評価契約のあるゴールは計画・環境・見本の検査 → 実装アセス・委譲文 → Sonnet 実装役 → JSON 報告と Git の状態 → impl-check → 成否と未解決事項 |
| 技術レビュー・要件適合の判定 | 実装・検証証拠 → 高信頼では Codex 技術レビュー → Opus の提出文書 → ゲート Fable → Implementation Gate 判定 |
| 判断不能時の処理 | 未知・制約への接触 → エスカレーション文書 → Fable → 自律続行の判断、または利用者への質問 |
| Checkpoint の受け入れ | 成果・判断・評価結果・ゲート判定 → 確認依頼を確かめ済みと人間が見る点に分離 → 条件付き省略の判定、または人間の受け入れ → 受け入れ記録・省略時の事後報告を検査 → 確定・振り返り・設計書更新 |
| 調査 | 問い → scout → Codex が資料を読む → 結論・根拠・未確認の報告 → 保存・索引・呼び出し記録 |
| 設計書の維持 | A-0 または Checkpoint 後 → design-doc → surveyor → 型の検査 → 設計書保存・履歴追加・遷移条件の確認 |
| グラレコ | 判断・成果・振り返り → Codex の画像生成 → 実画像の存在確認 → Opus がゴール記録へ回収 |
| 境界リセット・再開 | 状態更新・再開の印 → 利用者の `/clear` → SessionStart フック → 評価状態も含む再開パケット → 現在地を復唱して続行 |
| 文脈・応答の検査 | Agent 呼び出し／応答終了 → context-meter／human-message-check → 通知または1回の書き直し → hook-log |
| マイルストーンの並行 | 両担当の候補と利用者の了承 → parallel による作業ツリー準備・評価計画の検査 → 子ごとの実装・PASS → 合流担当選出 → ベースへ合流・再開 |
| Codex CLI 単独運用 | 利用者 → driver → proxy・judge・builder・reviewer の子プロセス → 共通のゴール成果物 |
| 評価計画・自動評価 | Goal Frame → eval-plan.md の5要素 → eval-plan による検査 → 環境の準備・疎通確認 → Opus が eval-run を起動 → 採点・実行記録 → 続行または停止して判断へ |
| 見せない確認項目 | 評価計画の holdout → 実装役への委譲文から省く → eval-run の IncludeHoldout → 通常の点数と分けた結果 → 受け入れ判定 |

新しい評価工程の出典: eval-first・`milestones/1-eval-plan/submission.md`・`milestones/2-eval-run/submission.md`・`milestones/3-acceptance/submission.md`。契約なしの既存ゴールは従来の入口・受け入れを保つ。

**詳しい資料**

- `README.md`: 導入、現行の役割、開始・再開、フック、両版の E2E チェックリスト。
- `docs/superpowers/specs/2026-08-09-r-super-loop-powers-design.md`: 基本の責任分担、成果物、フェーズ、ゲートの設計。
- `docs/superpowers/specs/2026-08-18-r-super-loop-powers-v0.3-design.md`: MVP の HOW 委任、Checkpoint、仮説判断と評価パッケージ。
- `docs/superpowers/specs/2026-10-03-r-super-loop-powers-v0.7-design.md`: Sonnet 実装役、Codex の読み取り専用化、impl-check。
- `docs/superpowers/specs/2026-10-03-r-super-loop-powers-v0.8-design.md`: ロール憲章の配布と人間向け応答チェック。
- `docs/superpowers/specs/2026-10-10-r-super-loop-powers-v0.9-design.md`: 境界リセット、再開パケット、文脈メーター、記帳の集約。
- `docs/superpowers/specs/2026-10-11-r-super-loop-powers-v0.10-design.md`: スカウトの呼び出し、報告、保存、失敗時の扱い。
- `docs/superpowers/specs/2026-11-06-fable-direct-hearing-design.md`: Fable 直接ヒアリング、受け入れ条件と運用懸念の分離。
- `docs/superpowers/specs/2026-11-08-project-design-doc-design.md`: 設計書の作成・更新・代筆・更新を必須にする仕組み。
- `docs/superpowers/specs/2026-11-16-parallel-milestone-sessions-design.md`: 並行マイルストーンと技術レビュー後の改訂。
- `docs/superpowers/notes/2026-08-31-codex-smoke.md`: Codex 版の導入、構造化判定、隔離、ネスト実行の検証結果。
- `docs/superpowers/notes/2026-10-03-v0.7-smoke.md`: モデル疎通と読み取り専用での画像生成の実測。
- `docs/superpowers/notes/2026-10-03-v0.8-smoke.md`: Haiku 判定役と応答チェックの実測。
- `docs/superpowers/notes/2026-10-10-v0.9-smoke.md`: 再開注入、文脈計測、グラレコの実測と未確認事項。
- `docs/superpowers/notes/2026-10-11-v0.10-smoke.md`: スカウトの根拠の正確さ、Web 制御、閲覧制限、警告の誤検出。
- `docs/superpowers/notes/2026-11-09-v0.12-smoke.md`: 設計書の初回作成の実測と、更新経路などの未確認事項。
- `docs/superpowers/notes/2026-11-17-v0.13-review-notes.md`: 並行処理の実装時の判断、仕様との差、未確認事項、残した指摘。
- `docs/superpowers/notes/2026-10-10-context-survey.md`: 文脈消費の調査。前回文書の参照は検索で該当した箇所のみ。
- `docs/superpowers/specs/2026-12-09-eval-first-design.md`: 評価計画、採点・停止、条件付き省略、後続の見本・Best of N・成績表の設計。
- `docs/r-super-loop-powers/eval-first/goal-seed.md`・`goal-frame.md`・`goal-plan.md`・`state.md`・`assumptions.md`・`hearing-log.md`: 依頼、合意、工程、現在地、仮定と受け入れ時の回答。
- `docs/r-super-loop-powers/eval-first/milestones/1-eval-plan/submission.md`・`2-eval-run/submission.md`・`3-acceptance/submission.md`: CP1 までの実装範囲と検証記録。
- `docs/r-super-loop-powers/eval-first/milestones/3-acceptance/acceptance.md`・`retro.md`・`cp1-demo/demo-log.md`: 人間の ACCEPT、振り返り、一時ディレクトリでの通し実演。

## 1. 機能の地図(到達度)

<!-- 1 行 1 機能。到達度は できている / 一部 / 取り組んだが足りない / 進行中 / 未着手。「一部」「取り組んだが足りない」は末尾に → 2 章。 -->

「できている」は、以下の出典が示す既存機能の範囲を指す。README の未チェックの E2E 項目を、実施済みの受け入れ記録としては扱わない。`bin/` と `references/` は、特記しない限り `skills/r-super-loop-powers/` 配下の場所を表す。

| 機能 | 何をする | どこにある(拡張の入口) | つながり | 到達度 |
|---|---|---|---|---|
| ゴールの状態・記録管理 | フェーズ、担当、待ち、次のゲートを保存し、呼び出しと状態変更を events に記録する | `bin/loop-log.ps1`。出典: `tests/loop-log.tests.ps1`、eval-first・`milestones/1-eval-plan/submission.md` | 全工程・再開・評価・成績表の記録 | できている |
| Fable 直接ヒアリング | 利用者と直接話し、目的・範囲・強度を確かめる | `references/hearing.md`、`references/workflow-a.md`。出典: 直接ヒアリング仕様 §4、§5、eval-first・`hearing-log.md` | 設計書照合・Goal Frame・代理回答 | 一部 → 2 章 |
| 代理ブレスト・仕様計画 | 利用者目線の問いと技術の問いを分担し、仕様・計画・実装アセスを作る | `references/workflow-a.md`、`bin/codex-run.ps1 -Role techpm`。出典: `README.md`「役とモデル」、`tests/codex-run.tests.ps1:37` | ヒアリング・Goal Gate・実装 | できている |
| 独立した承認ゲート | 作成担当とは別の Fable が提出文書を承認基準と照合し、評価契約では機械欄も残す | `references/workflow-a.md`・`workflow-b.md`。出典: v0.3仕様 D25、eval-first・`milestones/3-acceptance/submission.md` | 計画承認・実装判定・条件付き省略 | できている |
| 実装の委譲 | Sonnet が承認済みのアセスに従って変更と検証を行う | `agents/builder.md:1`、同`:65` | 技術 PM・impl-check | できている |
| 実装報告の機械検査 | 報告、実際の変更、HEAD、検証・条件を照合し、評価契約では準備時に計画を検査する | `bin/impl-check.ps1`。出典: `tests/impl-check.tests.ps1`、eval-first・`milestones/1-eval-plan/submission.md` | 実装・提出文書・check.json | できている |
| 高信頼の技術レビュー | Codex が技術面をレビューし、要件適合は Fable に渡す | `bin/codex-run.ps1 -Role reviewer`。出典: v0.7仕様 D41、`tests/codex-run.tests.ps1:45` | 実装・Implementation Gate | できている |
| エスカレーション | 判断不能な件を自律続行か利用者への質問に振り分ける | `templates/escalation.md`、ワークフロー。出典: v0.3仕様 §5、§6.5、`README.md` | 仮定台帳・代理回答・差し戻し | できている |
| Checkpoint の受け入れ・振り返り | 確かめ済みと人間が見る点を分け、受け入れ・条件付き省略・事後報告・振り返りを記録する | `templates/human-review-report.md`、`templates/follow-up.md`、`bin/acceptance-check.ps1`。出典: eval-first・`milestones/3-acceptance/acceptance.md`・`retro.md`・`submission.md` | ゲート・判断記録・合意版・設計書更新 | 一部 → 2 章 |
| 仮定・判断の台帳 | 仮説、低確信の判断、発見した未知を記録する | `assumptions.md`、`milestones/*/decisions.md`。出典: v0.3仕様 §6、eval-first・`assumptions.md` | ヒアリング・実装・評価パッケージ | できている |
| 読み取り専用の調査 | 問いを Codex に渡し、根拠付き報告と索引を保存する | `bin/scout.ps1`。出典: v0.10スモーク §2・§3 | 照合・計画・原因調査 | できている |
| ハーネス自身のスキル実装の調査 | このリポジトリの `skills/` 内部について Codex が調べる | Codex の実行契約。出典: v0.10スモーク §2、`eval-first/hearing-log.md:17` | スカウト・技術 PM・設計書役 | 取り組んだが足りない → 2 章 |
| プロジェクト設計書の維持 | 現状の地図を初回作成し、節目で更新する | `bin/design-doc.ps1`、`tests/design-doc.tests.ps1:131` | 開始前の照合・Learning・遷移制御 | 一部 → 2 章 |
| グラレコ生成と回収 | Codex が画像を作り、画像の存在を確認して回収する | `bin/codex-run.ps1 -Role grareco`・`codex-status.ps1`。出典: v0.9スモーク §3、`tests/codex-status.tests.ps1:41` | 判断記録・振り返り | できている |
| 境界リセット・再開 | 正本から再開情報を組み、評価の停止・系列変更・必要な判断も表示する | `bin/resume-packet.ps1`、`hooks/resume-inject.ps1:52`。出典: `tests/resume-packet.tests.ps1`、eval-first・`milestones/2-eval-run/submission.md`・`milestones/3-acceptance/retro.md` | 状態管理・未完了の委譲・文脈計測・評価 | 一部 → 2 章 |
| 文脈サイズの計測 | トランスクリプトから文脈量を取り、しきい値以上で通知する | `hooks/context-meter.ps1:23`、同`:72` | 境界リセット・hook-log | できている |
| 人間向け応答チェック | 日本語比率と明瞭さを検査し、1回だけ書き直させる | `hooks/human-message-check.ps1:124`、`hooks/judge-prompt*.md`。出典: v0.8スモーク §2 | ヒアリング・承認依頼・受け入れ依頼 | できている |
| Codex の実行結果・警告 | 実行の完了や画像の有無、境界への接触などを報告する | `bin/codex-status.ps1`。出典: `tests/codex-status.tests.ps1:41`、v0.12スモーク §3 | 全 Codex 委譲・再試行 | 一部 → 2 章 |
| マイルストーンの並行実行 | 2本の作業ツリーを準備し、評価契約では計画を検査し、PASS 後に合流する | `bin/parallel.ps1`、`tests/parallel.tests.ps1`。出典: eval-first・`milestones/1-eval-plan/submission.md` | 計画・ゲート・再開・ログ統合 | 一部 → 2 章 |
| ロール・テンプレートの同期 | ロール定義を実装役へ、テンプレートを Codex 版へ複写・検証する | `scripts/sync-roles.ps1:23`、`scripts/sync-templates.ps1:30`。出典: eval-first・`milestones/3-acceptance/submission.md` の Verify 記録 | 実装役・両版の成果物 | できている |
| 文脈・作業内訳の分析 | ログからトークン、ツール別の入力量、記帳などの内訳を集計する | `scripts/ctx-breakdown.js:21`、`scripts/turn-kinds.js:9` | 文脈対策の観測 | できている |
| Codex CLI 単独のゴールループ | driver と子プロセスで同種の工程を回す | `skills-codex/r-super-loop-powers/`。出典: `README.md`「Codex版」、Codex移植スモーク | 共通成果物・構造化判定 | 一部 → 2 章 |
| 別ゴール同士の並行 | 異なるゴールを並行させ、同時実行数と独立性を扱う | 既存の並行機能とは別の要求。出典: 並行仕様 §1、`eval-first/hearing-log.md:17` | マイルストーン並行 | 未着手 |
| 評価の事前設計・自動評価環境 | 評価の5要素を計画し、実装入口で検査し、疎通・採点・停滞と試行上限での停止を行う | `bin/eval-plan.ps1`、`bin/eval-run.ps1`、`bin/eval-common.ps1`、`templates/eval-plan.md`。出典: eval-first・M1〜M3 の submission、CP1 acceptance | 既存の検証・ゲート・実装ループ・条件付き省略 | 一部 → 2 章 |
| モデル・スキルを変えた Best of N | 点数をつけにくいものを条件の異なる複数案から人間が選ぶ | eval-first・`goal-plan.md` の M4、`goal-frame.md` | 評価指標・候補比較・見本 | 未着手 |
| 評価関数・train/test 分離 | 通常の基準と見せない確認項目を分け、後者を別実行・別記録する | `bin/eval-run.ps1 -IncludeHoldout`、`references/evaluation.md`。出典: eval-first・`milestones/2-eval-run/submission.md`、CP1 acceptance #4 | 自動評価・レビュー・条件付き省略 | できている |
| 仕組み自体の成績表 | 作業記録から4つの物差しに対応する数字を集計する | eval-first・`goal-plan.md` の M5。events・check.json・eval-runs は記録済み | 状態記録・評価・人間待ち | 未着手 |

今回の `eval-first` は MVP の CP1(M1〜M3)が人間に受け入れられ、現在は `learning`。ゴール全体は終了しておらず、M4 の見本・Best of N と M5 の成績表・仕上げが残る。このゴール自身には評価契約がなく、新しい条件付き省略を自身の合格には使っていない。出典: eval-first・`state.md`、`goal-plan.md`、`milestones/3-acceptance/acceptance.md`。

CP1 の提出記録には、Opus が既存・新規テスト全17本を再実行しすべて合格、テンプレート13件とロールの同期検査も合格とある。通し実演の自動省略経路は一時ディレクトリの題材で、ゲート判定は台本が作ったテストデータ。実ゴールでの自動確定・マージ実績とは区別する。出典: eval-first・`milestones/3-acceptance/submission.md`。

## 2. 取り組んだが足りない(頼み直しでは解決しない件)

<!-- 主張ごとに出典(ゴール名 + ファイル)を書く。分からないことは (推測) と書く。出典を付ける。 -->

### Fable 直接ヒアリング

- **試したこと**: メインを Fable に切り替え、整理して返した後に1問だけ聞く方式へ変更した。今回の実ゴールでは、ヒアリングから Goal Frame・Goal Plan の承認、CP1 の受け入れまでの回答が記録された。
- **足りないこと**: 前回仕様が残した、モデル切り替え後の文脈保持・選択画面・記録だけで後段の代理 Fable が回答できるか・利用者の負担の減少について、個別の検証結果は今回の記録でも揃っていない。
- **止まっている理由**: 仕様ではヒアリングの質を自動テストだけで測れないとして、実ゴールでの確認と利用者による判断を残している。今回の受け入れで確認されたのは主に新しい確認依頼と評価工程である。
- **出典**: RB-99・`docs/superpowers/specs/2026-11-06-fable-direct-hearing-design.md:257`、`hooks/human-message-check.ps1:166`、`README.md`「E2Eテスト」。eval-first・`hearing-log.md` ラウンド1〜11、`milestones/3-acceptance/acceptance.md`。

### Checkpoint の受け入れ・振り返り

- **試したこと**: 今回はヒアリング・中間マイルストーン・CP1 の人間による ACCEPT・振り返りまでの記録ができた。確認依頼を「AI が確かめ済み」と「人間に見てほしい点」に分け、利用者は7項目を受け入れた。条件付き省略は、合意版の固定、4条件の照合、自動受け入れ記録、事後報告と確定入口の検査まで実装し、一時ディレクトリで AUTO／HUMAN の両経路を実演した。
- **足りないこと**: 提出テンプレートに「操作記録」節がまだなく、契約のあるゴールでも記録が欠けると HUMAN になる(A11)。Checkpoint 範囲の解釈が実ゴールの配置と合うかも未検証(A12)。自動省略から実ゴールを確定・マージする運用実績は、今回の実演記録には含まれない。
- **止まっている理由**: テンプレートの仕上げは M5 に残されている。範囲や操作の判断が不明なら HUMAN に回す実装で、今回のゴール自身は従来の人間受け入れを使う制約がある。自動省略の実演はテスト用の判定データによる。
- **出典**: eval-first・`milestones/3-acceptance/acceptance.md`・`retro.md`・`submission.md`、`assumptions.md` A11・A12、`goal-frame.md`「このゴール自身の進め方」、`goal-plan.md` M5。

### ハーネス自身のスキル実装の調査

- **試したこと**: スカウトに `codex-status.ps1` の警告条件と `loop-log.ps1` の欄名を調べさせた。
- **足りないこと**: 答えが `skills/` 配下にあるため、実行契約に従って調査を停止し、本題は未確認となった。一般の対象プロジェクトを読む調査とは異なり、ハーネス自身の主要実装を Codex が読めない。
- **止まっている理由**: スモーク記録では対象プロジェクト向けの閲覧制限を維持し、このリポジトリでの調査を `tests/`・`hooks/`・`scripts/`・`docs/` に限る扱いにした。同じ問いを再送しても、その契約は変わらない。
- **出典**: v0.10・`docs/superpowers/notes/2026-10-11-v0.10-smoke.md:31`、同`:43`。eval-first・`hearing-log.md:17` に RB-118 として未着手の記載。

### プロジェクト設計書の維持

- **試したこと**: 初回作成・更新・変更なし・代筆の経路、型の検査、履歴、記帳、未更新時の遷移拒否を用意した。別プロジェクトでの初回作成は9分で回収され、保存と記帳まで実測されている。今回のヒアリングでは設計書の機能行との対応が Goal Frame に記録された。
- **足りないこと**: A-0 の更新と変更なし判定、代筆経路の実運用は従来のスモーク記録で未確認。今回の Checkpoint 後の設計書更新は、この文書の作成時点では保存・機械検査の結果がまだ記録されていない。別作業ツリーの未合流ゴールを取り込めない例も残る。
- **止まっている理由**: 初回スモークでは更新工程を回しておらず、次の実ゴールで見る扱いだった。今回の保存と型の判定は文書作成後の工程。別作業ツリーの記録は、その checkout に存在しないことが理由として記録されている。
- **出典**: RB-106／v0.12・`docs/superpowers/notes/2026-11-09-v0.12-smoke.md:16`、同`:35`、同`:45`。eval-first・`goal-frame.md`「既存機能との関係」、`state.md`。テスト定義は `tests/design-doc.tests.ps1:131`、`tests/loop-log.tests.ps1`。

### 境界リセット・再開

- **試したこと**: 状態や制約を原文から組む再開パケットと、一回限りの注入を実装した。`startup` 経路で状態が応答に反映され、印の消費とログ記録が実測された。今回、評価の停止・再開許可・系列変更・人間が見る点を固定表示する検査が加わり、実ゴールの振り返りには境界リセット3回が記録された。
- **足りないこと**: 従来スモークが残した `/clear` 注入の詳細検証と、平均文脈・キャッシュ再作成の改善の比較測定は揃っていない。今回の振り返りでは、再委譲して完了した後も古いラベル `m3-impl` を未完了として表示し続ける問題が見つかった。
- **止まっている理由**: 消費改善は実ゴールで測る扱いだったが、今回の記録は最大文脈とリセット回数の観測まで。古い委譲ラベルの表示は後で直す候補として残された。
- **出典**: v0.9・`docs/superpowers/notes/2026-10-10-v0.9-smoke.md:5`、同`:19`、同`:63`。eval-first・`milestones/2-eval-run/submission.md`、`milestones/3-acceptance/retro.md`。テスト定義は `tests/resume-packet.tests.ps1:131` 以降。

### Codex の実行結果・警告

- **試したこと**: シェル起動失敗や禁止領域への接触を警告し、グラレコでは画像が実在しなければ成功にしない検査を用意した。
- **足りないこと**: 設計書作成の従来スモークでは、30コマンド中29成功でも「何も読めていない」とする警告が出た。禁止領域を除外する glob 自体を接触として検出する偽陽性も記録されている。今回の A-0 でも、コマンドはすべて成功しているのに読めていないという誤警告が出た。
- **止まっている理由**: 成功コマンド数との照合や除外 glob の誤検出は既知のまま残され、今回の Goal Frame でも範囲に入れず記録だけ残す扱いとなった。
- **出典**: v0.12・`docs/superpowers/notes/2026-11-09-v0.12-smoke.md:37`、v0.10・`docs/superpowers/notes/2026-10-11-v0.10-smoke.md:44`、`tests/codex-status.tests.ps1:41`、同`:67`。eval-first・`goal-frame.md`「参照した学習メモ」。

### マイルストーンの並行実行

- **試したこと**: 作業ツリーの準備、子の状態、PASS したコミットの固定、合流担当の排他選出、合流・中止・後片付けを実装した。v0.13 の記録ではテスト13本すべて合格、並行処理は80検査とされる。今回、評価契約のあるゴールで準備前に評価計画を検査する入口を加えた。
- **足りないこと**: 2つの実セッションを並べた通し確認は未実施。残した指摘には、移動されたファイルをベースの未追跡ファイル検査が見逃す件、大量パスによるコマンド長超過、部分合流後の中止記録の誤分類、判定ファイル先頭の凡例を PASS と読める件がある。
- **止まっている理由**: 従来の確認は一時リポジトリでの機械検査までで、上記の指摘は最終レビュー後に直さず残したもの。今回の計画にも並行候補はなく、実セッションでの通し確認を追加した記録は無い。
- **出典**: RB-119／v0.13・`docs/superpowers/notes/2026-11-17-v0.13-review-notes.md:5`、同`:26`、同`:33`。eval-first・`hearing-log.md:18`、`goal-plan.md`「並行候補」、`milestones/1-eval-plan/submission.md`。

### Codex CLI 単独のゴールループ

- **試したこと**: ローカルパスによる導入とスキル可視化、session id と resume、構造化判定、必要文書だけを置く隔離を検証した。今回の評価関連テンプレートも複写され、同期検査が行われた。
- **足りないこと**: 親 Codex から子の `codex exec` を起動する前提は、4回の試行を経ても判定不能。GitHub 形式の導入も未検証。Claude 版で後に加わった機能には、Codex 版への工程反映を範囲外としたものがあり、今回の評価工程も単独版への移植対象外。
- **止まっている理由**: ネスト実行は検証環境固有のサンドボックス・ランタイム初期化の失敗に阻まれ、実ターミナルでの確認待ちとなった。後続機能の反映は各改訂の対象外と明記されている。
- **出典**: Codex移植・`docs/superpowers/notes/2026-08-31-codex-smoke.md:6`、同`:18`、同`:23`、`README.md`「未検証事項: ネスト実行(S2)」。直接ヒアリング仕様`:51`、設計書仕様`:43`。eval-first・`goal-frame.md`「対象は Claude Code 版」、`milestones/3-acceptance/submission.md`。

### 評価の事前設計・自動評価環境

- **試したこと**: 評価計画の5要素を型と機械検査で必須にした。契約のあるゴールでは、計画の欠落で実装フェーズへの遷移を拒否し、準備入口では環境の ready・疎通証拠・見本確認も検査する。実行器が採点、同じ成果物を重複計上しない試行記録、停滞・試行上限での停止と再開許可を扱う。CP1 では小さな CLI 題材で通し実演し、人間が受け入れた。
- **足りないこと**: 新規ゴールで `eval-contract: 1` を最初から書き忘れると強制検査が働かない(A8)。`needsHuman` の環境が1つでも含まれるマイルストーンは全基準が自動実行されない(A10)。成果物の指紋は ignore 対象と作業ツリー外の変更を見ず、大きなリポジトリでの所要時間も未測定。対象ごとのブラウザ・サーバーなどの評価環境の成立は実運用での確認が残る。
- **止まっている理由**: A8・A10 は CP1 で利用者が機械の追加修正を行わず運用で見ると決めた。環境の道具は同梱せず、作業ごとに用意する設計。基準・閾値の途中変更は新しい系列として数え直し、受け入れ時点で合意版との差を検出する分担が了承されている。
- **出典**: eval-first・`milestones/1-eval-plan/submission.md`・`milestones/2-eval-run/submission.md`・`milestones/3-acceptance/submission.md`、`milestones/3-acceptance/acceptance.md` #3・#5・#7、`assumptions.md` A8〜A10、`goal-frame.md`「運用で見る懸念」、`docs/superpowers/specs/2026-12-09-eval-first-design.md`「非ゴール」。

## 3. 要望はあるが未着手

CP1 の受け入れで新規の要望は記録されていない。以下は後続マイルストーン、明示された対象外、事前資料の未着手要求である。出典: eval-first・`milestones/3-acceptance/acceptance.md`、`goal-plan.md`。

- モデルや作り方の指示を変えた複数案から人間が選ぶ Best of N。M4・CP2 に配置されている。(出典: eval-first・`goal-seed.md`、`goal-plan.md` M4・主要設計判断、`assumptions.md` A3)
- 画面や出力の形がある作業で、実装前の見本確認を毎回行う工程の必須化。評価計画の確認欄と入口検査はあるが、工程の整備は M4。(出典: eval-first・`milestones/1-eval-plan/submission.md` 承認基準6、`goal-plan.md` M4)
- 仕組み自体の成績表をコマンド1本で集計する機能。記録形式はできており、集計と人間待ちの書式統一は M5 に残る。(出典: eval-first・`goal-plan.md` M5、`assumptions.md` A1・A7、`milestones/3-acceptance/submission.md`)
- `/eval` という特定コマンドの導入は今回行わず、評価の考え方として取り入れる読みを採った。通常の基準と見せない確認項目の分離は CP1 で受け入れ済み。(出典: eval-first・`assumptions.md` A4、`milestones/3-acceptance/acceptance.md` #4)
- 決まった練習課題を流して仕組みの前後を比べる方式は採らず、作業記録から成績表を作る方式を選んだ。(出典: eval-first・`hearing-log.md` ラウンド5、`goal-frame.md`)
- 評価工程の Codex CLI 単独版への移植は今回の対象外。テンプレート同期は維持する。(出典: eval-first・`goal-frame.md`「制約」、`goal-plan.md`、`hearing-log.md` ラウンド10)
- 別ゴール同士の並行実行と、同時実行数・疎結合判定。同一ゴール内のマイルストーン並行とは別の要求として残る。(出典: 並行仕様・`docs/superpowers/specs/2026-11-16-parallel-milestone-sessions-design.md:22`、eval-first・`hearing-log.md:17`、RB-117)
- 出力スタイルの調整。(出典: eval-first・`hearing-log.md:17`、RB-124)
- AI Slop 対策。(出典: eval-first・`hearing-log.md:17`、RB-122)
- ハーネスの自律的進化。(出典: eval-first・`hearing-log.md:17`、RB-88)
- 「実運用ゴールで全然進まない件」への対応。事前資料には課題名までが記録され、具体的な対象と条件はまだ書かれていない。(出典: eval-first・`hearing-log.md:17`、RB-64)
- 「画像生成に失敗してる？」という調査要求。画像の存在確認は既存機能だが、この課題の調査結果は今回のゴール記録には無い。(出典: eval-first・`hearing-log.md:17`、RB-57。既存の存在確認: `tests/codex-status.tests.ps1:41`)
- ユーザーに見せる内容をコンパクトにする。(出典: eval-first・`hearing-log.md:17`、RB-56)
- grilling の取り入れ。事前資料には課題名だけが記録されている。(出典: eval-first・`hearing-log.md:17`、RB-25)
- 再委譲後に残る古い未完了ラベルの表示修正は、後で直す候補として記録された。(出典: eval-first・`milestones/3-acceptance/retro.md`「発見された未知」)

## 4. 運用で見る懸念(使いながら確かめる)

以下は既存の継続観測事項と、eval-first の Goal Frame・CP1 が運用で確認するとした項目。成績表に関する観測は、その集計機能が後続の M5 に残っている。

- AskUserQuestion による質問で Stop フックが発火し、応答チェックの対象になるかは未確認。(出典: `README.md`「プラグインのフック」、v0.8仕様 §2 D53)
- 応答チェックは判定役の起動失敗・時間切れ・解析失敗時には通過させる。また書き直しは最大1回で、判定役の呼び出しには実測7〜15秒の遅延がある。(出典: `hooks/human-message-check.ps1:98`、同`:125`、同`:185`、v0.8・`docs/superpowers/notes/2026-10-03-v0.8-smoke.md:14`、同`:20`)
- 再開パケットは制約を削らず保持するため、制約部分だけで注入目安を超える場合はファイルから読む経路になる。実際の再開で情報が保持されるかは、従来スモークで未確認だった `/clear` 経路と合わせて見る項目。(出典: v0.9仕様 §3、`hooks/resume-inject.ps1:102`、v0.9スモーク`:65`)
- 文脈対策による実ゴールの平均文脈や空白後のキャッシュ再作成の削減量は未計測。今回の CP1 では最大約24万トークン、境界リセット3回が記録された。(出典: v0.9・`docs/superpowers/notes/2026-10-10-v0.9-smoke.md:63`、eval-first・`milestones/3-acceptance/retro.md`)
- グラレコの effort を low にした実測では画像は生成されたが、累計入力量の削減は確認されていない。記録では2〜3回分を測る扱い。(出典: v0.9・`docs/superpowers/notes/2026-10-10-v0.9-smoke.md:33`)
- スカウトへの移管で Claude 側の消費が減るか、見つからない報告や境界警告の偽陽性がどれだけ起きるかは、実ゴールでの継続観測として残る。(出典: v0.10・`docs/superpowers/notes/2026-10-11-v0.10-smoke.md:50`)
- 別作業ツリーの未合流ゴールが設計書に載らない場合がある。初回作成の実例では、別作業ツリーにある長期記憶のゴールを取り込めなかった。(出典: v0.12・`docs/superpowers/notes/2026-11-09-v0.12-smoke.md:35`)
- 並行実行で新しい作業ツリーを開いたとき、Claude Code がプラグインとフックを読み込むかは未確認。(出典: RB-119／v0.13・`docs/superpowers/notes/2026-11-17-v0.13-review-notes.md:29`)
- コミットの署名や認証入力を必要とする対象プロジェクトで、並行処理のスクリプトによるコミットが成立するかは未確認。(出典: RB-119／v0.13・`docs/superpowers/notes/2026-11-17-v0.13-review-notes.md:30`)
- サブモジュール・LFS・sparse checkout・長いパスを含む対象での作業ツリー作成は未確認。(出典: RB-119／v0.13・`docs/superpowers/notes/2026-11-17-v0.13-review-notes.md:31`)
- 並行処理には、コミット失敗時に手動のステージ状態が外れることや、合流途中の失敗で一部処理が済んだ状態になることが残る。記録ではファイルの内容は変わらず、合流の再実行は安全とされる。(出典: RB-119／v0.13・`docs/superpowers/notes/2026-11-17-v0.13-review-notes.md:48`)
- 並行処理の後片付けで使う `git worktree prune` はリポジトリ全体に作用し、追加した `info/attributes` の行は後片付け後も残る。(出典: RB-119／v0.13・`docs/superpowers/notes/2026-11-17-v0.13-review-notes.md:50`)
- 最終確認の手間が減ったかは、次の実ゴールで「人間の確認で見つかった点」「人間を待った時間」を見る。(出典: eval-first・`goal-frame.md`「運用で見る懸念」)
- 最初の工程が増えて開始やループが遅くならないかは、次の実ゴールの所要時間と差し戻し回数で見る。CP1 の小さな題材では評価計画の作成が約1分半だった。(出典: eval-first・`goal-frame.md`「運用で見る懸念」、`milestones/3-acceptance/retro.md`)
- 条件付き省略で質が落ちないかは、省略後に立った issue の件数を成績表で見る。(出典: eval-first・`goal-frame.md`「運用で見る懸念」)
- 成績表の数字が4つの物差しを表すかは、数ゴール分がたまった時点で利用者が見る。数字の案は A1 として未検証。(出典: eval-first・`goal-frame.md`「運用で見る懸念」、`assumptions.md` A1)
- Best of N の費用と時間が見合うかは、使った都度、選ばれなかった案にかかった分を記録して見る。(出典: eval-first・`goal-frame.md`「運用で見る懸念」)
- 評価環境の準備が対象プロジェクトごとに実際に動くかは、実ゴールごとに見る。(出典: eval-first・`goal-frame.md`「運用で見る懸念」)
- 新規ゴールの `eval-contract: 1` の書き忘れは、次の新規ゴール以降、A-0 後の state.md で見る。1件でも出たら機械の検出を足す候補とされた。CP1 では機械の検出を追加せず運用に回すと了承された。(出典: eval-first・`goal-frame.md`「運用で見る懸念」、`assumptions.md` A8、`milestones/3-acceptance/acceptance.md` #3)
- `needsHuman` の環境を含むマイルストーンで全基準の自動評価が止まる扱いは、該当する実ゴールで自動実行されなかった基準数と人間の確認の手間を見る。使い勝手が悪ければ手直し候補とされた。(出典: eval-first・`goal-frame.md`「運用で見る懸念」、`assumptions.md` A10、`milestones/3-acceptance/acceptance.md` #5)
- 見せない確認項目は文脈分離であり、実装役が読めない保証は無い。この限界を示したうえで A4 の読みが CP1 で受け入れられた。(出典: eval-first・`assumptions.md` A4、`milestones/3-acceptance/acceptance.md` #4)
- 基準や閾値の途中変更は拒否せず、試行履歴を新系列として記録し、受け入れ時点で合意版との差を検出する分担が了承された。CP1 では試行上限の変更が `HASH_DIFF: stop` で HUMAN になった。(出典: eval-first・`assumptions.md` A9、`milestones/3-acceptance/acceptance.md` #7、`submission.md`)
- 取り消せない操作について、ゲートは提出文書で判定し、変更ファイル一覧は合意時点の HEAD からの Git 差分で機械的に作る分担が了承された。ゲートはコードを直接見ない。(出典: eval-first・`milestones/3-acceptance/acceptance.md` #6、`submission.md`「残存未知リスト」)
- Checkpoint 範囲を番号順と境界キーから解釈する方式は、実ゴールの配置と食い違わないかを見る。番号なし・重複番号などで範囲が曖昧なら HUMAN になる。(出典: eval-first・`assumptions.md` A12、`milestones/3-acceptance/submission.md`)
- 成果物の指紋は ignore 対象と作業ツリー外の変更を見ない。大きなリポジトリでの計算時間は未測定。(出典: eval-first・`milestones/2-eval-run/submission.md`、`milestones/3-acceptance/retro.md`)
- `acceptance-check` のテストは CP1 時点で317秒で、10分の上限内だが遅い環境では余裕が少ない。(出典: eval-first・`milestones/3-acceptance/submission.md`)
