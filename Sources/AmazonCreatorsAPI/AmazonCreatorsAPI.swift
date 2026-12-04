/// Amazon Creators API のクライアントについての定数。
///
/// モデルとクライアント（`Client`, `Components`, `Operations`）は、ビルド時に
/// swift-openapi-generator が同じディレクトリの `openapi.yaml` から生成する。
/// 開いた列挙だけは `Generated/Enums.swift` に置き、生成器の `typeOverrides` で差し込む。
///
/// この型をモジュールと同じ名前にしないこと。生成器の設定は `AmazonCreatorsAPI.Availability`
/// のようにモジュール名で型を指すので、同名の型があると解決できなくなる。
public enum CreatorsAPIInfo {
    /// User-Agent などに埋め込む SDK のバージョン。
    public static let sdkVersion = "0.1.0"

    /// キーチェーンのサービス名や `os.Logger` のサブシステム名に使う識別子。
    public static let identifier = "jp.co.mediagene.productkit"
}
