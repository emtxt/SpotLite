@testable import SpotLiteCore
import Testing

struct DictionaryMarkupTests {
    @Test func preservesDictionaryStructureAndInlineStyles() throws {
        let markup = """
        <html><head><meta charset="UTF-8"></head><body>
        <d:entry id="sample_1">
          <span class="hg"><span class="hw">sample</span>&nbsp;<span class="prx">/ˈsæmpəl/</span></span>
          <span class="se1"><span class="pos">noun</span></span>
          <span class="se2"><span class="gp sn">1</span> An <b>individual</b> <em>example</em>.</span>
          <span class="exg"><span class="ex">a short sample</span> <span class="trans">ein kurzes Beispiel</span></span>
        </d:entry>
        </body></html>
        """

        let entry = try #require(DictionaryMarkup.parse(markup))
        let runs = try #require(entry.styledText)
        #expect(entry.referenceID == "sample_1")
        #expect(runs.map(\.text).joined() == "sample /ˈsæmpəl/\nnoun\n1 An individual example.\n  a short sample ein kurzes Beispiel")
        #expect(runs.contains { $0.text.contains("sample") && $0.style.contains(.headword) })
        #expect(runs.contains { $0.text.contains("ˈsæmpəl") && $0.style.contains(.pronunciation) })
        #expect(runs.contains { $0.text.contains("noun") && $0.style.contains(.partOfSpeech) })
        #expect(runs.contains { $0.text.contains("1") && $0.style.contains(.senseNumber) })
        #expect(runs.contains { $0.text.contains("individual") && $0.style.contains(.bold) })
        #expect(runs.contains { $0.text.contains("example") && $0.style.contains(.italic) })
        #expect(runs.contains { $0.text.contains("a short sample") && $0.style.contains(.example) })
        #expect(runs.contains { $0.text.contains("ein kurzes Beispiel") && $0.style.contains(.translation) })
    }

    @Test func onlyIncludesVisibleEntryText() throws {
        let markup = """
        <d:entry><h1>Sample</h1><p>A <a href="x-dictionary:r:word">word</a>.</p>
        <d:index>Index text</d:index><script>Script text</script><style>CSS text</style>
        <span aria-hidden="true">Hidden text</span></d:entry>
        """
        let runs = try #require(DictionaryMarkup.parse(markup)?.styledText)
        #expect(runs.map(\.text).joined() == "Sample\nA word.")
    }

    @Test(arguments: [
        "<html><body>No dictionary entry</body></html>",
        "<d:entry>Unstyled text</d:entry>",
        "<d:entry><b>Mismatched tags</d:entry>"
    ])
    func unusableMarkupLeavesThePlainTextFallback(markup: String) {
        #expect(DictionaryMarkup.parse(markup)?.styledText == nil)
    }

    @Test func dictionaryLinksTargetTheRecordOrFallBackToTheLookupTerm() {
        let term = "déjà vu: phrase"
        let source = "com.example.bilingual"
        #expect(SystemDictionary.entryURL(term: term, sourceID: source, referenceID: "entry:1")?.absoluteString
                == "x-dictionary:r:entry%3A1:com.example.bilingual")
        #expect(SystemDictionary.entryURL(term: term, sourceID: source)?.absoluteString
                == "x-dictionary:d:d%C3%A9j%C3%A0%20vu%3A%20phrase:com.example.bilingual")
        #expect(SystemDictionary.entryURL(term: term, referenceID: "unused")?.absoluteString
                == "x-dictionary:d:d%C3%A9j%C3%A0%20vu%3A%20phrase")
    }

    @Test func unstyledEntryStillRetainsItsReferenceID() {
        let entry = DictionaryMarkup.parse("<d:entry id=\"sample_2\">Unstyled text</d:entry>")
        #expect(entry?.referenceID == "sample_2")
        #expect(entry?.styledText == nil)
    }
}
