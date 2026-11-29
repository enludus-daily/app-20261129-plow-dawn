# App Store 提出の準備

> 名前・説明・キーワードなどの正本は `docs/app-store.json`（`.github/workflows/asc.yml` の metadata が App Store Connect に API で入れる）。ここは審査の危険と、本人がすることの記録。

| 項目 | 内容 |
|---|---|
| Bundle ID | com.enludus.daily.022 |
| アプリ名 | ゆきかき夜明け：除雪の道順パズル / Plow by Dawn: Snow Routes |
| サポート URL | https://github.com/enludus-daily/app-20261129-plow-dawn/issues |
| プライバシーポリシー URL | https://github.com/enludus-daily/app-20261129-plow-dawn/blob/main/PRIVACY.md |
| 年齢区分の答え | すべて「なし」の想定（暴力・ギャンブル・Web 閲覧・生成 AI・ユーザー間の交流なし。救急車は十字の印だけで、けがの描写なし）→ 4+。本人が入力 |
| 輸出コンプライアンス | `ITSAppUsesNonExemptEncryption = NO`（標準の暗号だけ。ビルドの答えは asc が NO で入れる） |

## 審査の危険

- 4.3(b) の種類に当たらない理由：懐中電灯・効果音・単純なタイマーなどではなく、自前の決まり（積もり直す雪・燃料・救急車・朝の人の流れ）を持つパズルゲーム
- 既存のアプリとの意味のある違い：線を引く交通パズルに「時間がたつと元に戻る（雪が積もり直す）」と「出発の時刻を選ぶ」を足した。除雪の既存アプリは操作するアクションで、道順を考えるパズルではない
- 長く使える価値（4.2）：毎日変わる今夜の町（日付の種）、町 20（Pro 50）の星集め、連続日数、上手な道順なら必ず解ける保証（テストで確認）
- 他社の名前・商標・見た目を使っていないか：使っていない。名前・絵・町はすべてオリジナル（README の比べた表にだけ名前を出す）
- Apple Intelligence：使わない

## 収益の道筋（本人が選ぶ）

- 買い切りの Pro ¥480（StoreKit 2、`com.enludus.daily.022.pro`、ファミリー共有）。核（今夜の町・町 20）は無料
- 理由：価値は「町と遊び方の解放」で、続けて増える中身ではないため買い切り。勝算の表は README の「課金」

## App プライバシーの答え（下書き。申告は本人。公開 API がない）

- データの収集：**なし**（根拠：通信しない、解析・広告 SDK なし、保存は端末の UserDefaults だけ）
- トラッキング：なし
- Privacy manifest：`App/Resources/PrivacyInfo.xcprivacy`（UserDefaults: CA92.1）

## スクリーンショット

CI の artifact `screenshots`（iPhone Duo のシミュレータ）。足りない画面は本人と相談。

## 本人がすること

- [ ] App プライバシーを申告する（API がない）
- [ ] 年齢区分を答える
- [ ] TestFlight で動作を確かめる（内部テストのグループ `daily-internal` に自動で配信される）
- [ ] スクリーンショットを確かめる
- [ ] 審査に提出する
