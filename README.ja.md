# wt-crt-effect

*[English](README.md) | 日本語*

Windows Terminal をブラウン管（CRT）モニター風に魅せる HLSL ピクセルシェーダーです。

![demo](docs/demo.png)

> Windows Terminal はプロファイルごとに `experimental.pixelShaderPath` で `.hlsl`
> ピクセルシェーダーを読み込めます。本リポジトリはその仕組みを使ったレトロ表示用シェーダーです。

## 必要環境

- Windows Terminal **1.6 以降**（`experimental.pixelShaderPath` 対応版）
- ピクセルシェーダーが動作する GPU（最近の Windows PC なら通常問題なし）

## インストール

### 方法 A: 付属スクリプト（おすすめ）

PowerShell で次を実行すると、`settings.json` の既定プロファイルに自動で
`experimental.pixelShaderPath` を設定します（実行前に自動バックアップを作成）。

```powershell
# シェーダーを適用
./install.ps1

# 元に戻す
./install.ps1 -Uninstall
```

### 方法 B: 手動

1. Windows Terminal を開き、`Ctrl+,` で設定 → 左下の **「JSON ファイルを開く」**。
2. `profiles.defaults` に `experimental.pixelShaderPath` を追記すると、
   **すべてのプロファイル**（Windows PowerShell・コマンドプロンプト・PowerShell(pwsh)・WSL など）に
   一括で適用されます（パスは自分の環境に合わせる、`\` は `\\` とエスケープ）。

   ```jsonc
   {
       "profiles": {
           "defaults": {
               "experimental.pixelShaderPath": "C:\\path\\to\\wt-crt-effect\\shaders\\crt.hlsl"
           }
       }
   }
   ```

   特定のプロファイルだけに適用したい場合は、同じ行を `profiles.list` 内の
   そのプロファイルに書いてください（個別設定は `defaults` より優先されます）。

3. 保存すると即座に反映されます。

`settings-example.json` に最小構成のサンプルがあります。

## カスタマイズ

[`shaders/crt.hlsl`](shaders/crt.hlsl) 冒頭の調整パラメータを書き換えると効果を変えられます。
保存すると Windows Terminal が自動で再読み込みします。

| パラメータ | 説明 | 既定値 |
| --- | --- | --- |
| `FISHEYE_STRENGTH` | 魚眼の膨らみ。`0`=平ら、`0.5` 前後で強い球面 | `0.06` |
| `ZOOM` | 端の見切れを補正する縮小（`0.85`〜`1.0`）。大きいほどフチが狭い | `1.00` |
| `SCANLINE_STRENGTH` | 走査線の濃さ（大きいほどはっきり） | `0.80` |
| `SCANLINE_DENSITY` | 走査線の密度（小さいほど線が太く目立つ） | `1.0` |
| `SCANLINE_DRIFT` | 走査線の周波数を時間で揺らし、モアレのリングを動かす（breathing）。`0`=静止 | `0.02` |
| `SCANLINE_DRIFT_SPEED` | 揺らぎ（往復）の速さ。小さいほどゆっくり | `0.04` |
| `SATURATION` | 彩度。`1`=元のまま、`>1` で鮮やか | `1.65` |
| `MASK_STRENGTH` | RGB 縦縞マスクの強さ (0..1) | `0.28` |
| `BLUR_AMOUNT` | 文字のソフトフォーカス。`0`=くっきり、`1`=完全にぼかす | `0.50` |
| `BLUR_RADIUS` | ぼかしの半径（ピクセル） | `1.1` |
| `CHROMA_OFFSET` | 色収差（RGB ずれ） | `0.0018` |
| `VIGNETTE_POWER` | 周辺減光の強さ | `0.22` |
| `VIGNETTE_MIN` | 端の最低明るさ（大きいほど明るく＝読みやすい） | `0.70` |
| `FLICKER_AMOUNT` | 明るさのちらつき | `0.03` |
| `GRAIN_AMOUNT` | フィルムノイズ量 | `0.06` |
| `BLOOM_AMOUNT` | 蛍光体グロー（にじみ） | `0.45` |
| `BRIGHTNESS` | 全体の明るさ補正 | `1.32` |
| `SCREEN_GRAY` | 画面の黒レベル。`0`=背景が真っ黒、大きいほどグレー | `0.05` |

魚眼を弱めたいときは `FISHEYE_STRENGTH` を下げ（例: `0.15`）、平らにしたいときは `0` にします。

## 付録: おすすめの組み合わせ

作者は [oh-my-posh](https://ohmyposh.dev/) の **`pure`** テーマと組み合わせるのが好みです。
シンプルなプロンプトとブラウン管エフェクトの相性がよく、レトロな端末の雰囲気が引き立ちます。

PowerShell プロファイル（`$PROFILE`）に次を追記してください。

```powershell
oh-my-posh init pwsh --config 'pure' | Invoke-Expression
```

> oh-my-posh が未インストールの場合は `winget install JanDeDobbeleer.OhMyPosh` などで導入できます。
> 詳しくは [oh-my-posh 公式ドキュメント](https://ohmyposh.dev/docs/) を参照してください。

![demo2](docs/demo2.png)

## ライセンス

[MIT](LICENSE)
