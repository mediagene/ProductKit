# ProductKit

商品情報 API のための Swift パッケージです。最初のモジュールとして、Amazon Creators API のクライアント `AmazonCreatorsAPI` を提供します。

`AmazonCreatorsAPI` のモデルとクライアントは、ビルド時に [apple/swift-openapi-generator](https://github.com/apple/swift-openapi-generator) のビルドプラグインが `Sources/AmazonCreatorsAPI/openapi.yaml` から生成します。ただし Amazon が列挙に値を足してもデコードが失敗しないよう、列挙だけは自前の「開いた列挙」（`Generated/Enums.swift`）を `typeOverrides` で差し込んでいます。

`openapi.yaml`、`openapi-generator-config.yaml`、`Generated/Enums.swift`、テスト用フィクスチャは、[mediagene/AmazonCreatorsAPIClient](https://github.com/mediagene/AmazonCreatorsAPIClient) の仕様ファイルから生成・同期しています。手で編集せず、あちらで `tools/codegen/generate.py --productkit <このリポジトリのパス>` を実行してください。`openapi.yaml` は元の仕様から応答側の `required` を外した派生版です。CI の `spec-sync` ジョブは、これらが最新の仕様と一致しているかを確かめます。

## 要件

- Swift 6.2 以降（Xcode 26 以降）。swift-openapi-generator 1.14 の要件です。
- macOS 13 以降
- Xcode で初めてビルドするときは、`OpenAPIGenerator` プラグインの実行を許可してください。
