# r-super-loop-powers

Superpowersの上位に薄く重なる**ゴールループ・オーケストレーション層**。

Goal Loopの目的は **A. 要件適合性**(作りたかったものを正しく作れているか)と **B. 未知の低減**(最初には分からなかった正解を、作りながら発見する)の2つ。品質最大化・速度最大化は目的ではない。AIが未知に仮説を立てて評価可能な具体物まで作り、人間は評価とフィードバックを担う。作業そのものの進め方はSuperpowersに委ね、内部には一切干渉しない。

MVPモード(v0.3)では、人間にHOW(UI・機能構成・実装方式)の確定を求めない。開始前に Fable がメインセッションで利用者と直接話し(`/model fable`)、ゴール・必要性・優先度・範囲を上流から確かめ(v0.11)、HOWはAgentが仮説化して自律的に実装・評価する。Human Feedbackは定期ゲートではなくエスカレーション(ASK_HUMAN)であり、人間の受け入れは**Checkpoint**(ユーザー価値がEnd-to-Endで成立した点)でのみ行う。

```
人間  ──(Goal Seed / ヒアリング回答 / 強度確定 / ASK_HUMAN応答 / Checkpoint評価)──┐
                                                                                │
┌───────────────────────────────────────────────────────────────────────────────▼┐
│ r-super-loop-powers(責任・ゲート層)                                            │
│  フェーズ / 成果物契約 / Fableゲート / HITL                                    │
│  ヒアリング / 代理ブレスト / Checkpoint / 仮定台帳 / 判断記録                  │
├────────────────────────────────────────────────────────────────────────────────┤
│ Superpowers(実行プロセス層)                                                    │
│  brainstorming / writing-plans / TDD ...                                       │
└────────────────────────────────────────────────────────────────────────────────┘
  実行: Opus 5.5メイン  判定・代理: Fableサブ  技術PM・技術レビュー: codex(読み取り専用)  実装: Sonnet 5.5サブ
```

## ループ強度

- **MVP(既定)**: Fableヒアリング(`/model fable` で直接会話 → `/model opus` に戻す) → HOW委任(代理ブレスト: Fable=ユーザー目線 / 技術PM=Codex gpt-6.1-sol・effort maxによるHOW回答+実装アセス) → マイルストーン自律進行(実装はSonnet 5.5サブエージェントがアセスに従って実行)(Fableゲート+中間コミット) → Checkpointでのみ評価パッケージ+Human Acceptance。受け入れ条件は稼働テスト+短時間の要件確認で、1 回 10 分を超える実測は「運用で見る懸念」として使いながら確かめる。人間の関与は「ヒアリング回答 / Goal Frame確定 / Goal Plan承認(WHATレベル) / ASK_HUMAN応答 / Checkpoint受け入れ」の5点
- **高信頼**: 人間参加のブレスト・タスク分解・diff確認・独立レビュー・フルテスト・マイルストーン毎Acceptance
- Goal Frame作成時にFableが提案し、人間が確定する。FableゲートとHuman Acceptanceは両強度で維持される

## 前提

- Claude Code + Superpowersプラグイン(改造不要)
- Codex CLI **0.153.0 以上**(`codex login` 済み)。モデル・サンドボックス・effort はスキル側が明示的に渡すため `~/.codex/config.toml` には依存しない
- Windows PowerShell 5.1(委譲ヘルパーの実行環境)
- 対象プロジェクトによっては Codex の `trust_level` 設定(`~/.codex/config.toml` の `[projects]`)が必要になる場合がある
- ゴール開始時にプリフライト(`bin/codex-preflight.ps1`)が走り、codex実体・バージョン・認証・モデル疎通を確認する。codex は読み取り専用でしか使わないので、書き込み権限やサンドボックス解除は要らない。ここで止まった場合は表示された `REASON:` に従う
- Claude Code で Sonnet 5.5(`claude-sonnet-5-5`)が使えること(実装役のプラグイン同梱エージェントが指定する)
- メインセッションは **Opus 5.5**(`/model opus`。aliasは最新Opus=5.5に解決される)で運用する(Fable消費をヒアリング・代理回答・承認ゲートに限定するため)。ヒアリングの間だけ `/model fable` に切り替える(スキルが案内する)

## インストール

```
/plugin marketplace add C:\Users\makyu\Desktop\project\r-super-loop-powers
/plugin install r-super-loop-powers@r-super-loop-powers-marketplace
```

インストール後、Claude Codeを再起動し、スキル一覧に `r-super-loop-powers` が出ることを確認する。

### macOS / Linux

フックと `bin/` のスクリプトは PowerShell 7(`pwsh`)でも動く。Windows と同じ `powershell` コマンドで呼ばれるので、`pwsh` へ渡すシムを PATH に置く。

```bash
brew install powershell
cat > ~/.local/bin/powershell <<'SH'
#!/bin/sh
exec /opt/homebrew/bin/pwsh "$@"
SH
chmod +x ~/.local/bin/powershell

claude plugin install superpowers@claude-plugins-official
claude plugin marketplace add ~/project/r-super-loop-powers
claude plugin install r-super-loop-powers@r-super-loop-powers-marketplace
```

- 点検(環境・Windows 専用の書き方・全テスト): `pwsh -NoProfile -File scripts/check-macos.ps1`。**更新を取り込んだら毎回流す**
- 変更点・書き方の規則・更新時の手順: `docs/superpowers/notes/2026-12-11-macos-port.md`。Windows での動きは変えていない
- プラグインはこのフォルダから直接読まれる。Mac 対応の入っていない版をこのフォルダに取り込むと、その時点でフックが壊れる

## 使い方

- **新規ゴール**: 対象プロジェクトで `/r-super-loop-powers` を起動し、やりたいこと(Goal Seed)を伝える
- **再開**: 同じコマンドで起動すると `docs/r-super-loop-powers/*/state.md` から現在地を復元する
- **境界リセット(v0.9)**: 人間待ち・Checkpoint 確定・Goal Plan 承認の直後(と、文脈が 20 万トークンを超えたマイルストーン境界)で Opus が `state.md` を更新して印 `resume-pending` を置き、`/clear` を頼む。`/clear` のあと「続けて」と送ると、SessionStart フックが `bin/resume-packet.ps1` の再開パケット(state.md・否定リスト・制約/承認基準/終了条件・未検証仮定・直近の判定と retro・未完了の委譲。要約なし)を注入して再開する。コンパクションは使わない(制約の取りこぼしを避けるため)
- **マイルストーンの並行(v0.13)**: 同じ Checkpoint の中で互いに干渉しない 2 つのマイルストーンは、別々の作業ツリー・別々のセッションで同時に進められる(MVP のみ。代理Fable と技術PM の両方が挙げ、利用者が了承した組だけ)。準備が済むと 2 つのフォルダが示されるので、それぞれでセッションを開いて「続けて」と送る。最後に PASS した側が合流し、続きは元のフォルダで行う。

フェーズの流れ(MVP): 照合(スカウト) → `/model fable` → ヒアリング(Fableと直接会話) → Goal Frame(強度確定) → `/model opus` → ブレスト/Spec/Plan(Fable代理回答+技術PM回答・Checkpoint配置) → Goal Gate(Fable) → 人間承認(WHATレベル) → マイルストーン自律実装(Sonnet実装役 → impl-check → Fableゲート → 判断記録+グラレコ+中間コミット) → Checkpoint: 評価パッケージ → 人間受け入れ → 確定 → 振り返り

### 評価を先に決める(v0.14)

ゴールの最初に「何をもって合格か」と「AI が自分で確かめる手段」を `eval-plan.md`(評価計画。goal 直下)に書き、検査を通してから実装を始める。state.md に `- eval-contract: 1` を書いたゴールだけが対象で、無い既存ゴールの動きは変わらない。人間には、機械で確かめられない点だけを固定 ID 付きで見てもらう。条件が揃うと、MVP かつ `acceptance: conditional` のゴールだけ受け入れを省ける(高信頼・`always-human` は常に人間)。

- `eval-plan.md` — 評価計画。確認項目(criteria)・環境・見本(mock)・止める条件(stop)・人間に見てほしい点(humanReview)・受け入れ方式を持つ。型は `templates/eval-plan.md`
- `bin/eval-plan.ps1` — 評価計画の検査(`-Stage plan | implementation`)。不足があれば `STATUS: INCOMPLETE`
- `bin/eval-run.ps1` — 確認項目の実行と採点(Opus が起動)。実行記録は `eval-runs/`。同じ成果物の再実行は試行に数えず、停滞・上限で止める
- `bin/acceptance-check.ps1` — 受け入れの判定(AUTO / HUMAN)と記録(`-Check` / `-RecordAuto` / `-VerifyAccept`)。提出文書の `## 操作記録` の節が未記入なら HUMAN
- `bin/best-of-n.ps1` — 点数をつけにくい選択のときだけ、モデルか指示を変えた複数案を作り、`compare.html` で人間が選ぶ(不採用案も残す)
- `bin/loop-metrics.ps1` — 成績表。`-GoalDir <dir> -Format markdown | json` で、4 つの物差し(最初の認知合わせ / 自律の効率と確実さ / レビュー依頼 / 全体の効率と精度)の数字を出す。記録が無い値は「記録なし」(0 にしない)。Checkpoint の retro に貼る

v0.14 の変更点: 評価計画と検査の必須化 / 確認依頼の型の分割(AI が確かめ済みの点と人間に見てほしい点) / 条件付きの受け入れ省略 / 見本(mock)の必須化 / Best of N / 成績表 / 待ちを `人間: …` で書く約束(人間待ちの時間を events から数えるため)/ 提出文書の型に `## 操作記録`。

### 役とモデル(Claude版)

| 役 | モデル / effort | 担当 |
|---|---|---|
| メイン | Opus 5.5(`/model opus`) | 進行管理・成果物作成・代理ブレストでの問いの振り分け |
| ヒアリングFable | Fable(メインセッション。`/model fable`) | 利用者と直接会話するヒアリングと Goal Frame。Web の事例・HTML のモック・選択肢の案は Haiku のサブエージェントに作らせる |
| 代理Fable | Fable(`Agent model: fable`) | 代理ブレスト(A-2〜A-4)の**ユーザー目線**の回答と設計承認。根拠はヒアリング記録 |
| ゲート・判断Fable | Fable(`Agent model: fable`、呼び出し毎に新規) | 承認ゲート・マイルストーン開始確認・エスカレーション判定・REJECT後の戻り先決定 |
| 技術PM | codex `gpt-6.1-sol` / max / read-only | 代理ブレストで**HOWに係る問い**に実装責任者として回答し、A-4末にマイルストーン別の実装アセスを出す |
| 実装 | Sonnet 5.5(`r-super-loop-powers:builder`) | 技術PMのアセスに従う実行者として実装と自己検証(Skill/Agentツールなし・ブレスト/計画はしない)。成否は `impl-check.ps1` が判定 |
| 技術レビュー(高信頼のみ) | codex `gpt-6.1-sol` / max / read-only | B-5の技術レビュー。要件適合はB-6のゲートFableが判定 |
| グラレコ | codex `gpt-6.1-sol` / low / read-only | 画像生成のみ。Opus が generated_images から回収 |
| スカウト | codex `gpt-6.1-sol` / medium / read-only | Opus の調べもの(リポジトリ・ゴール文書・Web)。`bin/scout.ps1` が起動から保存(`scout/`)・記帳まで 1 回で行い、Opus には結論 5 行だけが入る。失敗してもループは止めない(Opus が代行) |
| 設計書役 | codex gpt-6.1-sol / 作成 high・更新 medium / read-only | プロジェクトの設計書(docs/r-super-loop-powers/design.md)を A-0 と Checkpoint 後に書く。bin/design-doc.ps1 が起動から保存・記帳まで行い、行が無いと loop-log が遷移を拒否する |

各役の立場・決めること・決めないことは `skills/r-super-loop-powers/references/roles.md`(ロール憲章)が正本。実装役には `scripts/sync-roles.ps1` でエージェント定義へ同期し、codex には `codex-run.ps1` が、Fable には Opus が配る。スカウトの `-Web` は codex の組み込み Web 検索を使う(codex-cli 0.160.0 では Web 検索が既定で有効なので、`-Web` 無しの scout は `web_search="disabled"` で止める: `docs/superpowers/notes/2026-10-11-v0.10-smoke.md` §1)。

### プラグインのフック

| フック | 発火 | 役割 | 記録(goal 直下 `hook-log.md`) |
|---|---|---|---|
| `hooks/resume-inject.ps1` | SessionStart(`startup` / `clear`) | `resume-pending` があれば再開パケットを一回限り注入(24 時間で無効) | `RESUME` / `STALE` / `ERROR` |
| `hooks/context-meter.ps1` | PostToolUse(`Agent`) | トランスクリプト末尾から文脈サイズを測り、20 万トークン以上なら通知 | `CTX` |
| `hooks/human-message-check.ps1` | Stop | 人間向け応答の日本語・明瞭さの検査(v0.8) | `PASS` / `BLOCK` / `ERROR` |

hook-log.md の各行の末尾には、その時点のマイルストーン番号が `m=<n>` で付く(並行した区間を子ごとに数えるため)。

Stop フックは、ゴールループ中(`docs/r-super-loop-powers/*/state.md` があり phase が done でない)に Opus が人間へ返す応答を検査する。日本語の比率(英語は単語単位で数える。しきい値 0.6)を機械で、明瞭・端的さ(結論が冒頭か・何を答えればよいか・内部用語・冗長さ)を `claude -p --model haiku` で判定し、不合格なら1回だけ書き直させる。
- 動作要件: `claude` CLI が PATH にあること。判定役が動かない・時間切れのときは検査なしで通す
- ループ中は応答のたびに判定役を1回呼ぶ(実測で1回 7〜15 秒の遅延と少量の消費)
- AskUserQuestion ツールでの質問: 対象になるか(Stop フックが発火するか)は未確認。実際のゴールループで hook-log.md に行が増えるかで確かめる
- 再開パケットの注入は Claude Code の上限(1 フィールド 10,000 文字)に合わせて 9,500 文字に収める。超える分は後方の節(マイルストーン・仮定・判定・retro)だけが切られ、全文は goal 直下の `resume-packet.md` に残る。制約系の節(state.md・待ち・否定リスト・制約/承認基準/終了条件・未完了の委譲)は先頭に置かれ、それだけで上限を超える場合は切らずに渡す(Claude Code がファイルに退避し、Opus が `resume-packet.md` を読む)。印 `resume-pending` の `cwd:` がそのセッションのディレクトリと一致しないとき(clone・コピー・移動)は注入せず捨てる。`/clear` はフックからは起こせないので人間が打つ
- 記帳は `bin/loop-log.ps1`(call-log 追記・state.md の欄更新・再開の印を 1 回で)、実装役の委譲前後は `bin/impl-check.ps1 -Prepare / -SaveReport` で 1 ターンにまとめる

## E2Eテスト(導入・改訂時に1周まわす)

小さなプロジェクトで1ゴール(中間マイルストーン1つ以上+Checkpoint1つ以上)を実行し、以下を確認する:

- [ ] state.md 不在時に新規ゴール開始フローに入る
- [ ] A-0 の後に `/model fable` が案内され、Fable がメインセッションで利用者と直接ヒアリングし、hearing-log.md に原文で記録される。Goal Frame 確定後に `/model opus` が案内される
- [ ] ヒアリングが定型の項目をなぞらず、1 回に 1 つだけ問う。具体的な機能・実装方式を詰めない。選択肢が立つ問いは選択画面で出る
- [ ] 1 回 10 分を超える実測が、利用者の確認なしに承認基準に入らず「運用で見る懸念」に分かれる
- [ ] A-2 の代理Fableが、ヒアリング記録だけを根拠に答えられる
- [ ] goal-frame.md に「ヒアリングで表面化した既知」があり、ループ強度が提案→人間確定される
- [ ] MVPのブレスト(A-2〜A-4)でユーザー目線の質問・設計承認が代理Fableに、HOWの質問が技術PMに向かい、人間にはASK_HUMAN該当のみ届く
- [ ] 技術PMが `codex-run.ps1 -Role techpm`(read-only・max)で起動され、`STATUS: OK` の回答だけが採用される(コードを変更していない)
- [ ] goal-plan.md の主要設計判断に、Fable代理回答 / 技術PM回答のどちらを根拠にしたかが記録されている
- [ ] goal-plan.md にCheckpoint印と主要設計判断欄があり、最終マイルストーンがCheckpointである
- [ ] Goal Gate が代理Fableとは別の新規Fableインスタンスで行われ、PASSするまで人間承認を求められない
- [ ] A-8で人間に提示されるのがWHATレベル(ゴール・要件・制約・Checkpoint配置・主要仮定)である
- [ ] 実装役・codex がコミットを作らない(impl-check が HEAD の移動を検出する)
- [ ] B-2 の実装が `r-super-loop-powers:builder`(Sonnet 5.5)で起動され、`impl-check.ps1` の `STATUS: OK` だけが合格になる
- [ ] 高信頼のB-5で codex `-Role reviewer` が技術レビューを返し(`TECH_REVIEW:` 行)、要件適合はB-6のゲートFableが判定する
- [ ] 非Checkpointマイルストーンで B-6 PASS後、人間承認なしで次マイルストーンへ進む(decisions.md・グラレコ・中間コミットが残る)
- [ ] Checkpoint到達時のみ評価パッケージ(human-report.md)とHuman Acceptanceが行われる
- [ ] 評価パッケージに各マイルストーンの decisions.md 集約(Agent仮説HOW / 低確信 / 実装対象外 / 新発見の未知)がある
- [ ] エスカレ判定が DECIDE / ASK_HUMAN の2値で返り、ASK_HUMANのみ人間へ届く
- [ ] Checkpoint の ACCEPT 記録前に確定処理が行われない(中間コミットは可)
- [ ] 人間フィードバックで発見された未知が assumptions.md に追記される
- [ ] retro.md がCheckpoint単位で作成され、ループ回数・所要時間・発見された未知が記録される
- [ ] call-log.md に fable往復 / codex-techpm / codex-review / codex-grareco / sonnet-builder の呼び出しが記録されている
- [ ] grareco.png が codex の組み込み image_gen で(read-only のまま)生成され、Opus が generated_images から回収している
- [ ] セッションを切って再起動 → state.md から現在地が復元される
- [ ] 高信頼強度ではv0.2のフロー(人間参加ブレスト・マイルストーン毎Acceptance)が維持される
- [ ] ゴールループ中に Opus が人間へ返した応答で hook-log.md に PASS / BLOCK が記録され、BLOCK のときは書き直した応答が返ってくる
- [ ] 代理Fable・ゲートFable の依頼文の冒頭にロール憲章(全体図+該当節)が貼られている(call-log の各呼び出しで確認)
- [ ] 人間待ちに入る応答の末尾に `/clear` の依頼があり、`/clear` 後に再開パケットが注入され、最初の応答でフェーズ / 強度 / マイルストーン / 次のゲート / 待ちが復唱される(hook-log.md に `RESUME`)
- [ ] call-log.md の追記と state.md の更新が `loop-log.ps1` で行われ、記帳だけのターンが無い
- [ ] 実装役への Agent prompt がファイルのパスだけで、再委譲の prompt が `## 再委譲の差分` + 初回のパスになっている
- [ ] hook-log.md に `CTX` 行があり、retro の観測欄に最大文脈と境界リセット回数が書かれている
- [ ] A-8 の提示に並行候補が出て、了承した組だけが準備される(2 つのフォルダが示される)
- [ ] 子のセッションが「続けて」で自分のマイルストーンから再開し、hook-log.md の行末に `m=<n>` が付く
- [ ] 先に PASS した子は待ちで終わり、後に PASS した子が合流して、ベースのフォルダでの再開を頼む
- [ ] ベースで再開すると後片付けが走り、retro の観測に並行の行(壁時計・直列換算・見立て外れ)が入る

## リポジトリ構成

- `.claude-plugin/` — Claude版プラグインマニフェスト・マーケットプレイス定義
- `skills/r-super-loop-powers/` — Claude版 SKILL.md(共通: 起動時チェック・契約・境界リセット) / policy.md(運用ポリシー) / templates/(13種、Codex版の原本) / `bin/`(codex委譲ヘルパー・実装委譲の判定 impl-check・記帳 loop-log・再開パケット resume-packet・スカウト scout・設計書 design-doc・並行の準備と合流 `bin/parallel.ps1`・評価計画の検査 `eval-plan.ps1`・評価の採点 `eval-run.ps1`・受け入れの判定 `acceptance-check.ps1`・複数案 `best-of-n.ps1`・成績表 `loop-metrics.ps1`) / `schemas/`(実装報告スキーマ) / `references/`(ワークフローA `workflow-a.md`・ワークフローB `workflow-b.md`・codex呼び出し規約・ロール憲章 roles.md・マイルストーンの並行 `references/parallel.md`)
- `agents/` — Claude版の実装役エージェント定義(`builder.md`、Sonnet 5.5)
- `hooks/` — Claude版のフック(`hooks.json` / 再開注入 `resume-inject.ps1` / 文脈メーター `context-meter.ps1` / 人間向け応答チェック `human-message-check.ps1` + `judge-prompt.md` / 共通部 `hook-common.ps1`)
- `tests/` — `bin/`・`hooks/`・`scripts/sync-roles.ps1`・SKILL の配置のテスト(`powershell -File tests\<名>.tests.ps1`)
- `.codex-plugin/` — Codex版プラグインマニフェスト(`plugin.json`)
- `.agents/plugins/` — Codex版マーケットプレイス定義(`marketplace.json`)
- `skills-codex/r-super-loop-powers/` — Codex版 SKILL.md / policy.md / schemas/(ゲート判定・エスカレーション判定の構造化出力スキーマ) / templates/(13種、`skills/` からの複写)
- `scripts/` — `sync-templates.ps1`(templatesの複写・一致検証) / `sync-roles.ps1`(ロール憲章を実装役の定義へ同期・一致検証)
- `docs/superpowers/specs/` — 設計仕様書
- `docs/superpowers/plans/` — 実装計画

---

## Codex版(Codex CLI)

Claude Code 版と同じゴールループを Codex CLI 単体で回すための移植版です。工程(A-0〜A-8 / B-1〜B-10)・成果物契約・ゲート規律は Claude 版と同一で、モデル運用層だけが異なります。

設計仕様: `docs/superpowers/specs/2026-08-31-r-super-loop-powers-codex-port-design.md`

### 導入時の注意(導入コマンドを実行する前にお読みください)

- **インストール先は `CODEX_HOME` に従います。** 環境変数 `CODEX_HOME` が設定されている場合、`~/.codex/config.toml` ではなくそちらの config.toml に登録されます。普段 Codex を起動している環境で導入コマンドを実行してください。
- `codex plugin marketplace add` にローカルパスを渡すと、そのパスに対して `trust_level = "trusted"` が config.toml へ自動追加されることがあります(実測)。
- 取り消しは `codex plugin remove r-super-loop-powers@r-super-loop-powers-marketplace` と `codex plugin marketplace remove r-super-loop-powers-marketplace` です。`trust_level` のエントリはこれらでは消えない可能性があります。誤った `CODEX_HOME` に導入した場合、きれいには戻せない可能性があります。

### 導入

```bash
codex plugin marketplace add makyua-san/r-super-loop-powers
codex plugin add r-super-loop-powers@r-super-loop-powers-marketplace
```

**この GitHub 形式の導入コマンドは未検証です。** 実測できたのはローカルパス形式のみです。GitHub形式で失敗する場合は、リポジトリをクローンしてローカルパスで登録してください(ローカルパス形式はスモークテストS1で実測済み)。

```bash
codex plugin marketplace add "<クローンしたリポジトリの絶対パス>"
codex plugin add r-super-loop-powers@r-super-loop-powers-marketplace
```

起動: Codex セッション内で `$r-super-loop-powers`

スキル名は `$` を入力すると補完候補に出ます。環境によっては `r-super-loop-powers:r-super-loop-powers` の形(プラグイン名:スキル名)で表示されることがあるので、実際に表示された名前を選んでください。

### 未検証事項: ネスト実行(S2)

このプラグインの設計は、親Codexセッションの中からサブ役(judge / proxy / builder / reviewer)を `codex exec` でネスト実行できることに全面的に依存していますが、この動作(S2)は検証環境の固有事情により**判定不能**のままです。導入後、実ターミナルで一度確認することを推奨します。プローブコマンドは `docs/superpowers/notes/2026-08-31-codex-smoke.md` の「ユーザーの実ターミナルでの再確認が必要な項目」にあります(SKILL.mdの起動時チェックでも毎ゴール初回に自動確認されます)。

### 役とモデル

| 役 | モデル / effort | 担当 |
|---|---|---|
| driver | gpt-5.6-sol / medium | メインセッション。進行管理と成果物作成 |
| proxy | gpt-5.6-sol / max | ヒアリング駆動・Goal Frame・MVPの代理ブレスト回答 |
| judge | gpt-5.6-sol / ultra | 承認ゲート・エスカレーション判定・REJECT後の戻り先決定 |
| builder | gpt-5.6-luna / max | 実装と自己検証 |
| reviewer | gpt-5.6-sol / max | 高信頼強度の独立レビュー(B-5) |

サブ役はすべて `codex exec` サブプロセスとして起動され、proxy のみ `codex exec resume` で往復します。judge と proxy は必要文書だけをコピーした一時ディレクトリで起動し、対象プロジェクトの生コードを渡しません(PL-009)。

### Claude版との差分

- 役名: Opus / Fable / Codex → driver / judge / proxy / builder / reviewer
- ゲート判定は `schemas/gate-verdict.json` による構造化出力(PASS / REVISE / REPLAN / BLOCKED)
- 代理役の文脈は `state.md` の `proxy-session:` に記録され、**セッションを跨いで復元できる**(Claude版にはない)
- テンプレート10枚は Claude 版と同一。原本は `skills/r-super-loop-powers/templates/` で、`scripts/sync-templates.ps1` が `skills-codex/` 側へ複写する

### E2Eチェックリスト(Codex版)

新規の小規模プロジェクトで MVP 強度・中間マイルストーン1つ以上・Checkpoint1つ以上を完走して確認する。

- [ ] 1. `$r-super-loop-powers` で起動し、起動時チェック5項目が実行される
- [ ] 2. driver が `gpt-5.6-sol` / medium でない場合に `/model` 切替提案が出て、承諾か明示的続行までフェーズ作業が始まらない
- [ ] 3. `docs/r-super-loop-powers/<goal-slug>/` 一式が作成される(state.md / goal-seed.md / hearing-log.md / assumptions.md / call-log.md)
- [ ] 4. A-1a で proxy が起動し、session id が `state.md` の `proxy-session:` に記録される
- [ ] 5. A-1a の質問がそのまま人間へ提示され、回答が hearing-log.md に記録され、`codex exec resume` で往復する
- [ ] 6. proxy が HOW を質問せず、無自覚の既知(暗黙の前提・避けたい体験・優先順位)を掘る質問を返す
- [ ] 7. A-1b で goal-frame.md が生成され、人間がループ強度を確定する
- [ ] 8. A-2〜A-4 で `$superpowers:brainstorming` が起動し、質問の相手が proxy になる
- [ ] 9. proxy がユーザー固有判断の問いに `ASK_HUMAN:` を返し、それだけが人間へ提示される
- [ ] 10. goal-plan.md にマイルストーン一覧と Checkpoint 印、「主要設計判断(proxy代理回答による)」欄がある
- [ ] 11. A-6 で judge が一時ディレクトリで起動し、`gate-verdict.json` 準拠のJSONを返す
- [ ] 12. judge が一時ディレクトリ外の対象リポジトリのファイルを読めない(例: README.md 等の読み取りが FAILED になる。C9 の隔離効果の確認)
- [ ] 13. A-8 の承認提示が WHAT レベル(spec/plan は参照リンクのみ)である
- [ ] 14. B-2 で builder が `gpt-5.6-luna` / max で起動し、`builder-report.md` に自己検証報告を残す
- [ ] 15. builder が git コミットをしていない
- [ ] 16. decisions.md が4区分で作成される
- [ ] 17. B-6 の PASS 後、非Checkpointマイルストーンは人間承認なしで次のB-1へ進む
- [ ] 18. Checkpoint到達時のみ human-report.md が作られ、受け入れテストが依頼される
- [ ] 19. proxy の session id が judge に `resume` されていない(call-log.md と実行履歴で確認)
- [ ] 20. call-log.md が `judge|proxy|builder|reviewer` の4語のみで記録されている
- [ ] 21. Checkpoint の ACCEPT 後に確定コミットが行われ、retro.md が作成される
