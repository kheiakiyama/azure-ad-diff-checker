# azure-ad-diff-checker

Microsoft Entra ID テナントのユーザー増減およびアカウント状態変化（追加・削除・有効化・無効化）を検知し、Microsoft Teams に通知する低コスト・疎結合・サーバーレスシステムです。

## 特徴

- **超低コスト（月額 100 円未満 / 目安 10〜20 円）**
  - Azure Functions **Flex Consumption**（`Always Ready = 0`・月間無料枠適用）
  - Azure Event Grid（Push 配信・月 10 万オペレーション無料）により、Logic Apps のポーリング課金を完全排除
  - Log Analytics 日次キャップ（0.1 GB/日）＋ Azure Cost Management 予算アラート（デフォルト 100 円/月）を標準組込
- **イベント駆動による疎結合**
  - 検知（Azure Functions / TypeScript）と通知（Azure Logic Apps / Teams コネクタ）を **Azure Event Grid** で完全分離
  - 将来的に Slack やメールなど別通知先を追加する場合も、Event Grid サブスクリプションを追加するだけ
- **柔軟な検知オプション（環境変数制御）**
  - Guest ユーザーの包含/除外、追加・削除・アカウント有効化/無効化の検知をそれぞれ環境変数で ON/OFF 可能
- **シークレットレス設計**
  - Managed Identity を全面採用し、クライアントシークレットの期限切れ運用を排除
- **Teams リッチ通知**
  - ユーザーのメタデータ（表示名、UPN、Member/Guest、部署、役職、有効状態、作成日時）を Adaptive Card で見やすく通知
  - 複数ユーザーへの `@メンション` に対応

## アーキテクチャ

```mermaid
flowchart LR
    Graph["Microsoft Graph API\n(/users)"]
    Timer["Timer Trigger\n毎日 09:00 JST"] --> Func["Azure Functions (TypeScript)\nFlex Consumption (Always Ready=0)\n[Managed Identity]"]
    Func <--> Blob["Azure Blob Storage\n(スナップショット JSON)"]
    Func -- "Event Grid\n(差分あり時のみ)" --> EG["Azure Event Grid\n(Custom Topic)"]
    EG -- "Push 配信" --> LA["Azure Logic Apps\n(Consumption)"]
    LA --> Teams["Microsoft Teams\n(複数メンション + Adaptive Card)"]
    Func -- "User.Read.All" --> Graph
```

## 検知オプション（Azure Functions 環境変数）

| 環境変数 | デフォルト | 説明 |
| :--- | :--- | :--- |
| `TIMER_SCHEDULE` | `0 0 0 * * *` | 実行スケジュール（UTC 基準。`0 0 0 * * *` = 毎日 09:00 JST） |
| `DETECT_INCLUDE_GUESTS` | `true` | Guest ユーザー（`userType == "Guest"`）を検知対象に含めるか |
| `DETECT_ADDED` | `true` | 新規作成ユーザーの検知 ON/OFF |
| `DETECT_REMOVED` | `true` | 削除ユーザーの検知 ON/OFF |
| `DETECT_ACCOUNT_STATUS_CHANGE` | `true` | 既存ユーザーの有効化／無効化（`accountEnabled` 変化）の検知 ON/OFF |
| `MAX_ITEMS_PER_CATEGORY` | `20` | 1 カテゴリあたり通知に含める最大件数（超過時はサマリー件数で通知） |

## クイックスタート（Terraform / Terrakube）

`terraform/` は再利用可能な Terraform モジュールとして設計されています。Terrakube（例：`home-lab` リポジトリ）やローカル Terraform から直接参照できます。完全な例は [`examples/terrakube/main.tf`](examples/terrakube/main.tf) を参照してください。

```hcl
module "entra_id_diff_checker" {
  source = "github.com/kheiakiyama/azure-ad-diff-checker//terraform?ref=v2.0.0"

  resource_group_name = "rg-entra-diff-checker"
  location            = "japaneast"

  # 検知設定
  timer_schedule               = "0 0 0 * * *"
  detect_include_guests        = true
  detect_added                 = true
  detect_removed               = true
  detect_account_status_change = true

  # Teams 通知設定
  teams_group_id          = "<team-id>"
  teams_channel_id        = "<channel-id>"
  teams_mention_user_upns = ["alice@example.com", "bob@example.com"]

  # 予算アラート
  monthly_budget_amount = 100
  budget_alert_emails   = ["admin@example.com"]
}
```

### 初回デプロイ後のワンタイム設定

1. **Microsoft Teams API Connection の OAuth 認可（必須・初回のみ）**
   - `terraform apply` 後、Azure Portal で作成された API Connection（`teams-<name_prefix>`）を開く
   - **API 接続の編集** → **承認（Authorize）** をクリックし、対象チャネルへの投稿権限を持つアカウントでサインインして保存する
2. **Azure Functions アプリケーションのデプロイ**
   - GitHub Releases の `entra-id-diff-checker-functions.zip`、またはローカルビルドした zip を Azure CLI でデプロイする（Node.js 24 ランタイム）：
     ```bash
     cd functions
     npm ci && npm run build
     npm prune --omit=dev
     zip -r ../entra-id-diff-checker-functions.zip dist host.json package.json node_modules
     az functionapp deployment source config-zip \
       -g <resource_group_name> \
       -n <function_app_name> \
       --src ../entra-id-diff-checker-functions.zip
     ```
3. **Graph API 権限（`grant_graph_permissions = false` の場合）**
   - 最小権限運用として Terraform 実行用 SP に Entra ID の特権ロールを持たせない場合は `grant_graph_permissions = false` とし、出力される `function_app_principal_id` へ管理者アカウントで 1 回だけ `User.Read.All`（`df021288-bdef-4463-88db-98f22de89214`）を付与する：
     ```bash
     PRINCIPAL_ID="<function_app_principal_id>"
     GRAPH_SP_ID=$(az ad sp show --id 00000003-0000-0000-c000-000000000000 --query id -o tsv)
     az rest --method POST \
       --uri "https://graph.microsoft.com/v1.0/servicePrincipals/${PRINCIPAL_ID}/appRoleAssignments" \
       --headers "Content-Type=application/json" \
       --body "{\"principalId\":\"${PRINCIPAL_ID}\",\"resourceId\":\"${GRAPH_SP_ID}\",\"appRoleId\":\"df021288-bdef-4463-88db-98f22de89214\"}"
     ```

> **初回実行の挙動について**：Blob Storage にスナップショットが存在しない初回実行時はベースラインを保存するのみで、Teams への通知は行われません。2 回目以降の実行から差分が通知されます。

## ローカル開発・テスト

```bash
cd functions
npm install
npm run typecheck
npm run build
npm test
```

## ライセンス

[Apache License 2.0](LICENSE)
