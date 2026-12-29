import Testing

/// A color or the Claude switch, pressed while its page is loading (NewestChoice.swift).
struct NewestChoiceTests {
    // MEASURES (function): a load that began before the press can't undo it
    // IF RED (1): fix NewestChoice before the build ships
    // SEEN RED: apple/Core/Store/NewestChoice.swift: `made += 1; saving += 1` -> `saving += 1`, and the same in end()
    @Test func aLoadFromBeforeThePressIsDropped() {
        var c = NewestChoice()
        let asked = c.asked
        c.begin(); c.end()
        #expect(!c.stands(asked))
    }

    // MEASURES (function): a load that began while the press was being saved can't undo it, answered
    // before the save or after it
    // IF RED (1): fix NewestChoice before the build ships
    // SEEN RED: apple/Core/Store/NewestChoice.swift: `saving == 0 && made == asked` -> `made == asked`
    @Test func aLoadFromDuringTheSaveIsDropped() {
        var c = NewestChoice()
        c.begin()
        let asked = c.asked
        #expect(!c.stands(asked))
        c.end()
        #expect(!c.stands(asked))
    }

    // MEASURES (function): once everything is saved, the server's answer shows again
    // IF RED (2): fix NewestChoice before the build ships
    // SEEN RED: apple/Core/Store/NewestChoice.swift: `saving -= 1` -> nothing
    @Test func aLaterLoadIsShown() {
        var c = NewestChoice()
        c.begin(); c.begin(); c.end(); c.end()
        #expect(c.stands(c.asked))
    }
}
