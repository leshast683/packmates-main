import Testing

@Suite("Scaffold")
struct ScaffoldTests {
    @Test("sanity check")
    func sanity() {
        #expect(1 + 1 == 2)
    }
}
