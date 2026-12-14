# RealtimeEdgeCam for iPhone

iPhone SE (第3世代) / iOS 16 以降。追加のロボット機器は不要です。

- 起動すると **デモ** が始まります。「開けた道」「左に障害」「右に障害」「通行止め」を切り替えると、入力画像からエッジ密度を再計算し、前進・左旋回・右旋回・停止を仮想ロボットに反映します。
- **カメラ** を選ぶと、許可を得て背面カメラの画像を端末内で解析します。カメラ非搭載・許可拒否時はデモを使えます。カメラ入力が途切れると HALT / 停止を表示します。
- 中央3列のエッジ密度から前方スコア（0〜100、高いほど開けている）を算出します。共通の [reflex-policy.json](../reflex-policy.json) の閾値を使用し、CAUTION では左右の密度を比較します。HALT では停止します。
- カメラ画像や判定は保存・送信しません。ネットワーク処理や実機への制御命令はありません。スコアは映像の模様にも反応する簡易指標で、物体までの距離や実機の安全性を示すものではありません。

## Run and test

Open `ios/RealtimeEdgeCam.xcodeproj` and select the **RealtimeEdgeCam** scheme. Use an iPhone simulator (including iPhone SE 3 when available); a simulator starts with synthetic images. `-synthetic` also disables camera selection on a physical iPhone.

```sh
xcrun simctl list devices available
xcodebuild -project ios/RealtimeEdgeCam.xcodeproj -scheme RealtimeEdgeCam \
  -destination 'platform=iOS Simulator,id=<SIMULATOR_UDID>' \
  -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO test
```

## Unsigned IPA / iLoader

```sh
xcodebuild -project ios/RealtimeEdgeCam.xcodeproj -scheme RealtimeEdgeCam \
  -configuration Release -destination 'generic/platform=iOS' \
  -derivedDataPath "$PWD/ios/.build" CODE_SIGNING_ALLOWED=NO build
(
  cd ios/.build
  mkdir -p Payload
  cp -R Build/Products/Release-iphoneos/RealtimeEdgeCam.app Payload/
  zip -qry RealtimeEdgeCam-unsigned.ipa Payload
)
```

IPA は未署名です。そのままではインストールできません。iLoader で IPA を選び、自分の Apple ID の無料 Personal Team で署名して、接続した iPhone にインストールしてください。iPhone が要求する場合は Developer Mode を有効にしてください。無料署名には Apple の有効期限があり、期限後は再署名が必要です。
