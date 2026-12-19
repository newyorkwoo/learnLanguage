# 課文對照

iPhone／iPad 的英文閱讀 App。拍下課本頁面，自動分出原文、翻譯、單字與語言註記，並整理成一句英文、一句中文的上下對照。

需求：Xcode 26 以上、iOS／iPadOS 18 以上。

## 安裝到裝置

1. 用 Xcode 開啟 `LearnEnglish.xcodeproj`。
2. 在 target 的 Signing & Capabilities 選擇你的 Team，Bundle Identifier 是 `com.newyorkwoo.learnLanguage`，用其他 Apple 帳號安裝時請改成自己的。
3. 接上 iPhone 或 iPad，按 Run。

第一次產生對照時，系統可能會詢問是否下載英文與中文翻譯語言。下載後可離線使用；不下載也能用，但對齊較不準。

## 運作方式

| 步驟 | 使用技術 | 位置 |
| --- | --- | --- |
| 拍照 | VisionKit 文件掃描、相簿 | `LearnEnglish/Services`、`Views/LessonEditorView.swift` |
| 辨識文字 | Vision，支援繁簡中文 | `LessonCore/.../TextRecognizer.swift` |
| 還原分欄與段落 | 依文字位置判斷 | `LessonCore/.../PageLayout.swift` |
| 自動分類 | 固定規則加裝置端 AI | `LessonCore/.../PageSorter.swift`、`Views/LessonDraft.swift` |
| 斷句 | 標點規則 | `LessonCore/.../SentenceSplitter.swift` |
| 句子對齊 | 動態規劃，比對 Apple 翻譯與課本中文 | `LessonCore/.../SentenceAligner.swift` |
| AI 校對 | Apple Intelligence 裝置端模型（iOS 26 以上） | `LessonCore/.../PairProofreader.swift`、`Services/OnDeviceProofreader.swift` |
| 朗讀 | 系統語音，自動選用已下載的最佳品質 | `LearnEnglish/Services/VoiceCatalog.swift`、`SpeechPlayer.swift` |

Apple 翻譯只用來判斷哪句對哪句，畫面上的中文都來自課本。

拍照後會自動分類，並刪除頁碼、練習題等無關內容（可放回）。產生對照後，AI 校對會再次修正英文的辨識錯誤，並確認每組中英文相符。每處修改都保留辨識原文，可以還原。沒有 Apple Intelligence 的裝置仍可使用其他功能。

## 測試

```sh
cd LessonCore && swift test
```
