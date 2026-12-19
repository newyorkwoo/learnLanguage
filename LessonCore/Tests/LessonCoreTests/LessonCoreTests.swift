import AppKit
import XCTest
@testable import LessonCore

final class LessonCoreTests: XCTestCase {
    // MARK: 斷句

    func testEnglishSplitting() {
        let text = "Mr. Smith paid $3.50 for it. \"Stop!\" he said. J. K. Rowling lives here. So do I. Really?\nThe End"
        XCTAssertEqual(SentenceSplitter.split(text, language: .english).map(\.text), [
            "Mr. Smith paid $3.50 for it.", "\"Stop!\" he said.", "J. K. Rowling lives here.", "So do I.", "Really?", "The End",
        ])
    }

    func testChineseSplitting() {
        let sentences = SentenceSplitter.split("他說：「你好！」我笑了。真的嗎？\n結束", language: .chinese)
        XCTAssertEqual(sentences.map(\.text), ["他說：「你好！」", "我笑了。", "真的嗎？", "結束"])
        XCTAssertEqual(sentences.map(\.startsParagraph), [true, false, false, true])
    }

    func testJoining() {
        XCTAssertEqual(TextJoiner.join(["This is an exam-", "ple of it."], language: .english), "This is an example of it.")
        XCTAssertEqual(TextJoiner.join(["今天天氣", "很好。"], language: .chinese), "今天天氣很好。")
        XCTAssertEqual(TextJoiner.joinPages(["He went to", "the park."], language: .english), "He went to the park.")
        XCTAssertEqual(TextJoiner.joinPages(["He left.", "The end."], language: .english), "He left.\nThe end.")
    }

    // MARK: 版面

    func testTwoColumnReadingOrder() {
        func line(_ text: String, _ x: Double, _ y: Double, _ w: Double = 0.4) -> TextLine {
            TextLine(text, box: CGRect(x: x, y: y, width: w, height: 0.02))
        }
        let lines = [
            line("A Title", 0.1, 0.05, 0.8),
            line("one", 0.05, 0.20), line("four", 0.55, 0.20),
            line("two", 0.05, 0.23), line("five", 0.55, 0.23),
            line("three.", 0.05, 0.26), line("six.", 0.55, 0.26),
            line("footer across the page", 0.05, 0.40, 0.8), line("last", 0.05, 0.43, 0.8),
        ]
        XCTAssertEqual(
            PageLayout.readingOrder(lines).flatMap { $0 }.map(\.text),
            ["A Title", "one", "two", "three.", "four", "five", "six.", "footer across the page", "last"]
        )
    }

    // MARK: 對齊

    private let english = """
    A Day at the Night Market
    Last Saturday, Amy and her brother went to a night market in Tainan. It was crowded, but they had a great time. \
    "What do you want to eat?" asked Amy. Her brother pointed at a stand with a long line. \
    The owner had been selling beef soup there for 30 years. He gets up at three every morning. He buys the freshest meat he can find.
    They waited for twenty minutes, and the soup was worth it!
    """
    private let chinese = """
    夜市的一天
    上週六，Amy 和弟弟去了台南的一個夜市。那裡人很多。不過他們玩得很開心。\
    「你想吃什麼？」Amy 問。弟弟指著一個大排長龍的攤位。\
    老闆在那裡賣牛肉湯已經 30 年了。他每天凌晨三點起床，去買他能找到最新鮮的肉。
    他們等了二十分鐘，而那碗湯非常值得！
    """
    private let expected: [(String, String)] = [
        ("A Day", "夜市的一天"), ("Last Saturday", "上週六"), ("It was crowded", "那裡人很多。不過"), ("\"What do", "「你想吃"),
        ("Her brother", "弟弟指著"), ("The owner", "老闆在"), ("He gets up", "他每天凌晨"), ("They waited", "他們等了"),
    ]

    private func check(_ pairs: [SentencePair], line: UInt = #line) {
        XCTAssertEqual(pairs.count, expected.count, "\(pairs.map { ($0.english, $0.chinese) })", line: line)
        for (pair, want) in zip(pairs, expected) {
            XCTAssertTrue(pair.english.hasPrefix(want.0) && pair.chinese.hasPrefix(want.1), "\(pair)", line: line)
        }
    }

    func testAlignmentWithoutReference() {
        check(SentenceAligner.align(
            english: SentenceSplitter.split(english, language: .english),
            chinese: SentenceSplitter.split(chinese, language: .chinese)
        ))
    }

    private let reference = [
        "夜市的一天", "上週六，艾米和她的哥哥去了台南的夜市。", "雖然很擁擠，但他們玩得很開心。", "「你想吃什麼？」艾米問道。",
        "她的哥哥指著一個排著長隊的攤位。", "老闆在那裡賣牛肉湯已經 30 年了。", "他每天早上三點起床。", "他購買他能找到的最新鮮的肉。",
        "他們等了二十分鐘，湯很值得！",
    ]

    func testAlignmentWithReference() {
        let pairs = SentenceAligner.align(
            english: SentenceSplitter.split(english, language: .english),
            chinese: SentenceSplitter.split(chinese, language: .chinese),
            reference: reference
        )
        check(pairs)
        XCTAssertFalse(pairs.contains(where: \.needsReview))
    }

    func testMissingTranslationIsIsolatedAndFlagged() {
        // 課本漏譯「Her brother pointed...」
        let pairs = SentenceAligner.align(
            english: SentenceSplitter.split(english, language: .english),
            chinese: SentenceSplitter.split(chinese, language: .chinese).filter { !$0.text.hasPrefix("弟弟指著") },
            reference: reference
        )
        XCTAssertEqual(pairs.filter(\.needsReview).map(\.english), ["Her brother pointed at a stand with a long line."])
        XCTAssertEqual(pairs.first { $0.english.hasPrefix("The owner") }?.chinese, "老闆在那裡賣牛肉湯已經 30 年了。")
    }

    /// 第二篇文章：意譯較多、含合併句，且沒有數字或專有名詞可當線索。
    func testLooselyTranslatedArticle() {
        let en = """
        Most people think that bees are dangerous. In fact, they only sting when they feel threatened. Bees play an important role in nature. \
        Without them, many plants could not produce fruit. Sadly, the number of bees is falling quickly. What can we do to help?
        You can plant flowers in your garden. You can also stop using chemicals. Even small actions make a big difference.
        """
        let zh = """
        很多人覺得蜜蜂很危險。其實，牠們只有在受到威脅時才會螫人。蜜蜂在大自然中扮演重要的角色，少了牠們，許多植物就無法結果。\
        令人難過的是，蜜蜂的數量正在快速減少。我們可以幫什麼忙呢？
        你可以在花園裡種花，也可以停止使用化學藥劑。即使是小小的舉動，也能帶來很大的改變。
        """
        let mt = [
            "大多數人認為蜜蜂是危險的。", "事實上，它們只有在感到受到威脅時才會螫人。", "蜜蜂在自然界中扮演著重要的角色。",
            "沒有它們，許多植物就無法結出果實。", "可悲的是，蜜蜂的數量正在迅速下降。", "我們能做些什麼來幫忙？",
            "您可以在花園裡種花。", "您也可以停止使用化學品。", "即使是微小的行動也會產生很大的影響。",
        ]
        let want = [1, 1, 2, 1, 1, 2, 1]
        for reference in [nil, mt] {
            let pairs = SentenceAligner.align(
                english: SentenceSplitter.split(en, language: .english),
                chinese: SentenceSplitter.split(zh, language: .chinese),
                reference: reference
            )
            let shape = pairs.map { SentenceSplitter.split($0.english, language: .english).count }
            XCTAssertEqual(shape, want, "\(pairs.map { ($0.english, $0.chinese) })")
            XCTAssertFalse(pairs.contains { $0.chinese.isEmpty })
        }
    }

    func testEmptyInputs() {
        XCTAssertTrue(SentenceAligner.align(english: [], chinese: []).isEmpty)
        XCTAssertEqual(SentenceAligner.align(english: [Sentence("Hi.")], chinese: []).map(\.needsReview), [true])
    }

    // MARK: 手動修正

    func testMergeAndSplit() {
        var pairs = [SentencePair(english: "A.", chinese: "甲。"), SentencePair(english: "B.", chinese: "乙。")]
        let id = pairs[0].id
        pairs.mergeWithNext(id)
        XCTAssertEqual(pairs.map(\.english), ["A. B."])
        XCTAssertEqual(pairs.map(\.chinese), ["甲。乙。"])
        pairs.applyEdit(id, english: "A.\nB.", chinese: "甲。\n乙。")
        XCTAssertEqual(pairs.map(\.english), ["A.", "B."])
        XCTAssertEqual(pairs.map(\.chinese), ["甲。", "乙。"])
        XCTAssertEqual(pairs[0].id, id)
    }

    // MARK: AI 校對

    func testGuardAcceptsScanFixesOnly() {
        func check(_ a: String, _ b: String) -> String? { CorrectionGuard.accepted(original: a, proposed: b) }
        XCTAssertEqual(check("A night rnarket in Tainan.", "A night market in Tainan."), "A night market in Tainan.")
        XCTAssertEqual(check("\"Can I take a 1ook?\" she said.", "Can I take a look?\" she said."), "\"Can I take a look?\" she said.")
        XCTAssertEqual(check("It took 3O years.", "It took 30 years."), "It took 30 years.")
        XCTAssertNil(check("It took 30 years.", "It took 13 years."))
        XCTAssertNil(check("It is fine.", "It is fine."))
        XCTAssertNil(check("\"Go.\"", "Go"))
        XCTAssertNil(check("He was happy to see her.", "He felt delighted when she finally arrived."))
        XCTAssertNil(check("Hello there.", ""))
        XCTAssertNil(check("A house near the sea.", "A house by the sea."))
        XCTAssertNil(check("\"What?\" asked Amy.", "'What?' asked Amy."))
        XCTAssertNil(check("It is here.", "It was here now."))
        XCTAssertEqual(check("Arny lives near the sea.", "Amy lives by the sea."), "Amy lives near the sea.")
        XCTAssertEqual(check("We dont know ifhe came.", "We don't know if he came."), "We don't know if he came.")
        XCTAssertEqual(check("lt was hot.", "It was hot."), "It was hot.")
    }

    private struct FakeModel: ProofreadingModel {
        var good: Set<String>
        func correct(english: String, chinese: String) async -> String? { english.replacingOccurrences(of: "rn", with: "m") }
        func matches(english: String, chinese: String) async -> Bool? {
            english == "Unknown." ? nil : good.contains(english + "|" + chinese)
        }
    }

    func testProofreadMovesMisplacedSentenceAndKeepsOriginal() async throws {
        let model = FakeModel(good: ["A market.|市場。", "B. C.|乙。丙。", "E.|戊。"])
        let result = try await PairProofreader(model: model).proofread([
            SentencePair(english: "A rnarket.", chinese: "市場。乙。"),
            SentencePair(english: "B. C.", chinese: "丙。"),
            SentencePair(english: "Unknown.", chinese: "丁。"),
            SentencePair(english: "E.", chinese: "戊。", needsReview: true),
            SentencePair(english: "F.", chinese: "己錯。"),
        ])
        XCTAssertEqual(result.pairs.map(\.english), ["A market.", "B. C.", "Unknown.", "E.", "F."])
        XCTAssertEqual(result.pairs.map(\.chinese), ["市場。", "乙。丙。", "丁。", "戊。", "己錯。"])
        XCTAssertEqual(result.pairs.map(\.needsReview), [false, false, false, false, true])
        XCTAssertEqual(result.pairs[0].originalEnglish, "A rnarket.")
        XCTAssertEqual(result.uncheckedCount, 1)
        var pairs = result.pairs
        pairs.restoreOriginal(pairs[0].id)
        XCTAssertEqual(pairs[0].english, "A rnarket.")
        XCTAssertNil(pairs[0].originalEnglish)
    }

    func testObviousRoles() {
        for text in ["42", "Unit 3 Food Around the World", "LESSON 5", "第三課 世界美食", "www.example.com", "Copyright 2025 Sunny Co.",
                     "版權所有，翻印必究", "(A) Taipei (B) Tainan (C) Hualien", "Page 12",
                     "1. Where did Amy go?", "Ben ______ (look) for his key.", "Listen and read. Track 12"] {
            XCTAssertEqual(PageSorter.obviousRole(text), .clutter, text)
        }
        for text in ["stand (n.) 攤位", "crowded [ˋkraudɪd] adj. 擁擠的", "worth it phr. 值得", "3. pointed /ˈpɔɪntɪd/ 指著", "line n.隊伍"] {
            XCTAssertEqual(PageSorter.obviousRole(text), .vocabulary, text)
        }
        for text in ["A Day at the Night Market", "\"Beef soup!\" he said.", "Unit 3 was the hardest one.", "I have 2 dogs.", "A boy met Bob.",
                     "夜市的一天", "第一課讓他印象深刻。", "He is in room B.", "I go.", "In a small town", "Tom: Hi, Lisa."] {
            XCTAssertNil(PageSorter.obviousRole(text), text)
        }
    }

    func testNotesHeadingsAndBilingualLines() {
        for text in ["NOTE: Use \"be going to\" for plans.", "had been + V-ing 是過去完成進行式", "文法：Without + 名詞"] {
            XCTAssertEqual(PageSorter.obviousRole(text), .note, text)
        }
        for text in ["Vocabulary 單字", "語言註記", "Grammar Focus", "Reading Comprehension", "Exercise"] {
            XCTAssertEqual(PageSorter.obviousRole(text), .clutter, text)
        }
        XCTAssertEqual(PageSorter.splitBilingual("Save the Bees 拯救蜜蜂"), ["Save the Bees", "拯救蜜蜂"])
        XCTAssertEqual(PageSorter.splitBilingual("I am happy. 我很開心。"), ["I am happy.", "我很開心。"])
        XCTAssertEqual(PageSorter.splitBilingual("Tom Smith 去了台南。"), ["Tom Smith 去了台南。"])
        XCTAssertEqual(PageSorter.splitBilingual("Amy 和弟弟"), ["Amy 和弟弟"])
    }

    private struct FakeSorter: BlockClassifier, ProofreadingModel {
        func role(of block: String, page: [String]?) async -> BlockRole? {
            if block.hasPrefix("Doubtful") { return page == nil ? .passage : .clutter }
            if block.hasPrefix("Drop") { return .clutter }
            if block.hasPrefix("文法") { return .note }
            return block.hasPrefix("Unsure") ? nil : .passage
        }
        func correct(english: String, chinese: String) async -> String? { english.replacingOccurrences(of: "rn", with: "m") }
        func matches(english: String, chinese: String) async -> Bool? { false }
    }

    func testSorterSeparatesRoles() async {
        let page = "Unit 1\nA rnan came. He sat.\n一個男人來了，Amy 坐下。\nDrop this\nDoubtful one. But real.\nman (n.) 男人\n文法：過去式\nUnsure line\n7"
        let result = await PageSorter(model: FakeSorter()).sort(page)
        XCTAssertEqual(result.english, ["A man came. He sat.", "Doubtful one. But real.", "Unsure line"])
        XCTAssertEqual(result.chinese, ["一個男人來了，Amy 坐下。"])
        XCTAssertEqual(result.vocabulary, ["man (n.) 男人"])
        XCTAssertEqual(result.notes, ["文法：過去式"])
        XCTAssertEqual(result.removed, ["Unit 1", "Drop this", "7"])
        XCTAssertEqual(result.corrections, [.init(original: "A rnan came.", corrected: "A man came.")])
        let offline = await PageSorter(model: nil).sort(page)
        XCTAssertEqual(offline.chinese, ["一個男人來了，Amy 坐下。"])
        XCTAssertEqual(offline.vocabulary, ["man (n.) 男人"])
    }

    func testOldSavedPairsStillDecode() throws {
        let json = #"[{"id":"5E3C1B1A-0000-4000-8000-000000000000","english":"A.","chinese":"甲。","needsReview":false}]"#
        XCTAssertNil(try JSONDecoder().decode([SentencePair].self, from: Data(json.utf8))[0].originalEnglish)
    }

    // MARK: 影像 → 對照（真實執行 Vision）

    func testRecognizeAndAlignRenderedPages() async throws {
        let en = try await TextRecognizer.recognize(render(english, font: "Georgia"))
        let zh = try await TextRecognizer.recognize(render(chinese, font: "PingFang TC"))
        print("OCR-EN:\n\(en)\nOCR-ZH:\n\(zh)")
        let pairs = SentenceAligner.align(
            english: SentenceSplitter.split(en, language: .english),
            chinese: SentenceSplitter.split(zh, language: .chinese)
        )
        for pair in pairs { print("\(pair.english)\n  \(pair.chinese)") }
        XCTAssertEqual(pairs.count, expected.count)
        XCTAssertTrue(pairs.last!.english.hasPrefix("They waited") && pairs.last!.chinese.hasPrefix("他們等了"))
    }

    /// 把文字排版成一張課本頁面，標題較大、段落有間距。
    private func render(_ text: String, font: String) -> CGImage {
        let size = CGSize(width: 1200, height: 1500)
        let context = CGContext(
            data: nil, width: 1200, height: 1500, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.setFillColor(.white)
        context.fill(CGRect(origin: .zero, size: size))
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 12
        style.paragraphSpacing = 36
        let content = NSMutableAttributedString()
        for (i, paragraph) in text.components(separatedBy: "\n").enumerated() {
            content.append(NSAttributedString(string: paragraph + "\n", attributes: [
                .font: NSFont(name: font, size: i == 0 ? 54 : 34) ?? .systemFont(ofSize: 34),
                .paragraphStyle: style, .foregroundColor: NSColor.black,
            ]))
        }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        content.draw(with: CGRect(x: 100, y: 100, width: 1000, height: 1300), options: [.usesLineFragmentOrigin])
        return context.makeImage()!
    }
}
