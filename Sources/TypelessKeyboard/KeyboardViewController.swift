import SwiftUI
import UIKit

final class KeyboardViewController: UIInputViewController {
    private let viewModel = KeyboardViewModel()
    private var hostingController: UIHostingController<KeyboardView>?
    private var heightConstraint: NSLayoutConstraint?

    private struct UndoRecord {
        let insertedLength: Int
        let previousSelection: String?
    }

    private var lastUndoRecord: UndoRecord?
    private var lastSelectedSnapshot: String?

    override func viewDidLoad() {
        super.viewDidLoad()

        wireViewModelCallbacks()
        embedSwiftUIKeyboard()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        updateSelectionState()
        viewModel.onAppear(hasFullAccess: hasFullAccess)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        viewModel.onDisappear()
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        updateSelectionState()
    }

    // MARK: - Setup

    private func wireViewModelCallbacks() {
        viewModel.onProvideContext = { [weak self] mode in
            guard let self else {
                return PendingCommandContext(mode: mode, source: .keyboard)
            }
            let selected = self.textDocumentProxy.selectedText
            self.lastSelectedSnapshot = selected
            return PendingCommandContext(
                mode: mode,
                selectedText: selected,
                textBeforeCursor: self.textDocumentProxy.documentContextBeforeInput,
                textAfterCursor: self.textDocumentProxy.documentContextAfterInput,
                source: .keyboard
            )
        }

        viewModel.onInsertResult = { [weak self] result in
            self?.insertTranscription(result)
        }
    }

    private func embedSwiftUIKeyboard() {
        let keyboardView = KeyboardView(
            viewModel: viewModel,
            needsInputModeSwitchKey: needsInputModeSwitchKey,
            onNextKeyboard: { [weak self] in
                self?.advanceToNextInputMode()
            },
            onInsertSpace: { [weak self] in
                self?.textDocumentProxy.insertText(" ")
                self?.clearUndo()
            },
            onInsertNewline: { [weak self] in
                self?.textDocumentProxy.insertText("\n")
                self?.clearUndo()
            },
            onDeleteBackward: { [weak self] in
                self?.textDocumentProxy.deleteBackward()
                self?.clearUndo()
            },
            onUndoLastInsertion: { [weak self] in
                self?.performUndo()
            }
        )

        let hosting = UIHostingController(rootView: keyboardView)
        hosting.view.backgroundColor = .clear
        hosting.view.translatesAutoresizingMaskIntoConstraints = false

        addChild(hosting)
        view.addSubview(hosting.view)
        hosting.didMove(toParent: self)

        let height = view.heightAnchor.constraint(equalToConstant: 264)
        height.priority = .defaultHigh
        self.heightConstraint = height

        NSLayoutConstraint.activate([
            height,
            hosting.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hosting.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hosting.view.topAnchor.constraint(equalTo: view.topAnchor),
            hosting.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        self.hostingController = hosting
    }

    // MARK: - Text Insertion & Undo

    private func insertTranscription(_ result: TranscriptionResult) {
        let settings = SharedStore.shared.loadSettings()
        var textToInsert = result.text

        if settings.appendSpaceAfterInsert && !textToInsert.hasSuffix(" ") && !textToInsert.hasSuffix("\n") {
            textToInsert += " "
        }

        // iOS automatically replaces currently selected text when insertText is called.
        let previousSelection = result.replacedSelection ? lastSelectedSnapshot : nil
        textDocumentProxy.insertText(textToInsert)

        lastUndoRecord = UndoRecord(
            insertedLength: textToInsert.count,
            previousSelection: previousSelection
        )
        viewModel.canUndo = true
        lastSelectedSnapshot = nil
    }

    private func performUndo() {
        guard let record = lastUndoRecord else { return }
        for _ in 0..<record.insertedLength {
            textDocumentProxy.deleteBackward()
        }
        if let restored = record.previousSelection, !restored.isEmpty {
            textDocumentProxy.insertText(restored)
        }
        clearUndo()
    }

    private func clearUndo() {
        lastUndoRecord = nil
        viewModel.canUndo = false
    }

    private func updateSelectionState() {
        viewModel.updateSelectionPreview(textDocumentProxy.selectedText)
    }
}
