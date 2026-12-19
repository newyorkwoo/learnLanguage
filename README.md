# 課文對照

iPhone／iPad 的英文閱讀 App。拍下英文課文與中文翻譯，自動整理成一句英文、一句中文的上下對照。

需求：Xcode 16 以上、iOS／iPadOS 18 以上。

## 安裝到裝置

1. 用 Xcode 開啟 `LearnEnglish.xcodeproj`。
2. 在 target 的 Signing & Capabilities 選擇你的 Team，Bundle Identifier 是 `com.newyorkwoo.learnLanguage`，用其他 Apple 帳號安裝時請改成自己的。
3. 接上 iPhone 或 iPad，按 Run。

第一次產生對照時，系統可能會詢問是否下載英文與中文翻譯語言。下載後可離線使用；不下載也能用，但對齊較不準。

## 運作方式

| 步驟 | 使用技術 | 位置 |
| --- | --- | --- |
| 拍照 | VisionKit 文件掃描、相簿 | `LearnEnglish/Services`、`Views/PageInputSection.swift` |
| 辨識文字 | Vision，支援繁簡中文 | `LessonCore/.../TextRecognizer.swift` |
| 還原分欄與段落 | 依文字位置判斷 | `LessonCore/.../PageLayout.swift` |
| 斷句 | 標點規則 | `LessonCore/.../SentenceSplitter.swift` |
| 句子對齊 | 動態規劃，比對 Apple 翻譯與課本中文 | `LessonCore/.../SentenceAligner.swift` |

Apple 翻譯只用來判斷哪句對哪句，畫面上的中文都來自課本。

## 測試

```sh
cd LessonCore && swift test
```
