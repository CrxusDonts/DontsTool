import Foundation

@MainActor
public protocol LocalNoteOpening: AnyObject {
    func createNote()
    func createNote(with text: String)
    func createNote(withImageData data: Data, caption: String?)
    @discardableResult func quickCapture(_ text: String) throws -> LocalNoteRecord
    @discardableResult func quickCapture(imageData data: Data, caption: String?) throws -> LocalNoteRecord
    func openNote(_ id: UUID)
}

public extension LocalNoteOpening {
    func createNote(with text: String) { createNote() }
    func createNote(withImageData data: Data, caption: String?) { createNote() }
    @discardableResult func quickCapture(_ text: String) throws -> LocalNoteRecord {
        throw LocalNoteError.invalidContent
    }
    @discardableResult func quickCapture(imageData data: Data, caption: String?) throws -> LocalNoteRecord {
        throw LocalNoteError.invalidImage
    }
}
