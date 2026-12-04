# ProductKit

商品情報 API のための Swift パッケージです。最初のモジュールとして、Amazon Creators API のクライアント `AmazonCreatorsAPI` を提供します。

`AmazonCreatorsAPI` のモデルとクライアントは、ビルド時に [apple/swift-openapi-generator](https://github.com/apple/swift-openapi-generator) のビルドプラグインが `Sources/AmazonCreatorsAPI/openapi.yaml` から生成します。ただし Amazon が列挙に値を足してもデコードが失敗しないよう、列挙だけは自前の「開いた列挙」（`Generated/Enums.swift`）を `typeOverrides` で差し込んでいます。

`openapi.yaml`、`openapi-generator-config.yaml`、`Generated/Enums.swift`、テスト用フィクスチャは、[mediagene/AmazonCreatorsAPIClient](https://github.com/mediagene/AmazonCreatorsAPIClient) の仕様ファイルから生成・同期しています。手で編集せず、あちらで `tools/codegen/generate.py --productkit <このリポジトリのパス>` を実行してください。`openapi.yaml` は元の仕様から応答側の `required` を外した派生版です。CI の `spec-sync` ジョブは、これらが最新の仕様と一致しているかを確かめます。

## 要件

- Swift 6.1 以降（Xcode 16.3 以降）。Xcode 26 では依存の新しい版が、それより前の Xcode では Swift 6.1 で使える版が選ばれます。
- macOS 13 以降
- Xcode で初めてビルドするときは、`OpenAPIGenerator` プラグインの実行を許可してください。

## インストール

`Package.swift` の依存に足します。版はタグ（`0.1.0` など、先頭に `v` を付けない）で決まります。

```swift
.package(url: "https://github.com/mediagene/ProductKit", from: "0.1.0"),
```

ターゲットには `.product(name: "AmazonCreatorsAPI", package: "ProductKit")` を足してください。モデルは利用側のビルドでもプラグインが生成するので、初回のビルドでプラグインの許可を求められます（`swift build` では不要、Xcode では許可が要る）。

## 使い方

```swift
import AmazonCreatorsAPI

let client = CreatorsAPIClient(configuration: .init(
    marketplace: .japan,
    credentials: StaticCredentialProvider(.init(clientID: "...", clientSecret: "...", version: .v3_3)),
    tokenStore: KeychainTokenStore()
))

let response = try await client.getItems(.init(
    partnerTag: "xxx-22",
    itemIds: ["B0DLFMFBJW"],
    resources: [.itemInfoTitle, .offersV2ListingsPrice]
))
response.value.itemsResult?.items   // 商品
response.value.errors               // 一部の失敗（ItemNotAccessible など）は例外にならずここに入る
response.fetchedAt                  // SDK が付けた取得時刻
```

`CreatorsAPIClient` は次のことを引き受けます。

- トークンの取得とキャッシュ。同時に何本呼んでも取得は 1 回にまとめ、期限の 30 秒前に取り直します。`tokenStore` に `KeychainTokenStore` を渡すと、アプリを起動し直してもトークンを使い回せます。
- 401 を受けたら、トークンを 1 回だけ取り直して再送します。
- クライアント側のレート制限（既定 1 TPS、`requestsPerSecond` で変更、nil で無制限）。
- 429 と 500 の再試行（既定 3 回、指数バックオフ）。`retryAfterSeconds` があればそれに従い、`maxRetryDelay`（既定 30 秒）より長く待てと言われたら待たずに `CreatorsAPIError.throttled` を投げます。
- エラーの型付け（`CreatorsAPIError`）。トークン発行元の 429 は自動で再試行せず `tokenAcquisitionFailed` になります。

## リリース

1. `Sources/AmazonCreatorsAPI/AmazonCreatorsAPI.swift` の `CreatorsAPIInfo.sdkVersion` を上げて main にマージする。User-Agent に載る版なので、タグと必ず揃える。
2. そのコミットに、同じ版のタグ（`0.2.0` のように `v` なし）を打って push する。
3. `.github/workflows/release.yml` がタグと `sdkVersion` の一致を確かめ、GitHub Release を作る。一致しなければ失敗するので、タグを消して打ち直す。

SwiftPM はタグを書き換えると利用側のキャッシュと食い違うので、一度 push したタグは動かさず、直すときは次の版を打ってください。.NET 版（AmazonCreatorsAPIClient）と版番号を揃える必要はありません。
