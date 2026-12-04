# ProductKit

商品情報 API のための Swift パッケージです。最初のモジュールとして、Amazon Creators API のクライアント `AmazonCreatorsAPI` を提供します。

`AmazonCreatorsAPI` のモデル（`Sources/AmazonCreatorsAPI/Generated`）とテスト用フィクスチャは、[mediagene/AmazonCreatorsAPIClient](https://github.com/mediagene/AmazonCreatorsAPIClient) の仕様ファイルから生成・同期しています。手で編集せず、あちらで `tools/codegen/generate.py --productkit <このリポジトリのパス>` を実行してください。CI の `spec-sync` ジョブは、生成コードが最新の仕様と一致しているかを確かめます。

## 要件

- Swift 6.0 以降
- macOS 13 以降
