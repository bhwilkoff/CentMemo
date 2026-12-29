/// Keeps what a person just pressed from being replaced by an answer the server gave before it
/// heard about the press. A load takes `asked` first, and shows its answer only while `stands`.
struct NewestChoice {
    private var made = 0
    private var saving = 0

    var asked: Int { made }
    /// False once a choice was made after the load began, and while one is still being saved:
    /// a load that began during the save can bring back the old choice.
    func stands(_ asked: Int) -> Bool { saving == 0 && made == asked }

    mutating func begin() { made += 1; saving += 1 }
    mutating func end() { made += 1; saving -= 1 }
}
