import MinglezyCore
import UIKit

/// Les paragraphes touchés par la sélection.
struct TouchedParagraphs {
    let selection: NSRange
    let block: NSRange
    let paragraphs: [NSRange]
}

extension BlockEditorEngine {
    // MARK: - Actions de la barre d'outils

    public func focus() {
        textView.becomeFirstResponder()
    }

    /// Passe les paragraphes sélectionnés en intertitre, puce ou case à cocher.
    /// Si tous ont déjà ce genre, ils redeviennent des paragraphes.
    public func toggle(_ kind: NoteBlock.Kind) {
        guard kind == .heading || kind == .bullet || kind == .checkbox else { return }
        let storage = textView.textStorage
        let touched = selectedParagraphs()
        let (clamped, block, paragraphs) = (touched.selection, touched.block, touched.paragraphs)
        guard !paragraphs.isEmpty else { return }

        let allAlready = paragraphs.allSatisfy { blockInfo(of: $0).kind == kind }
        let target: NoteBlock.Kind = allAlready ? .paragraph : kind
        let targetIsList = target == .bullet || target == .checkbox

        var shift = 0
        var newLocation = clamped.location
        var newEnd = NSMaxRange(clamped)
        for original in paragraphs {
            let start = original.location + shift
            let hadMarker = [.bullet, .checkbox].contains(blockInfo(of: NSRange(location: start, length: original.length)).kind)
            if hadMarker {
                storage.deleteCharacters(in: NSRange(location: start, length: 1))
                shift -= 1
            }
            let remaining = original.length - (hadMarker ? 1 : 0)
            if remaining > 0 {
                let value = target == .paragraph ? NoteBlock.Kind.paragraph.rawValue : target.rawValue
                storage.addAttribute(.blockKind, value: value, range: NSRange(location: start, length: remaining))
            }
            if targetIsList {
                storage.insert(markerString(kind: target, checked: false), at: start)
                shift += 1
            }
            let delta = (targetIsList ? 1 : 0) - (hadMarker ? 1 : 0)
            if clamped.location > original.location { newLocation += delta }
            if NSMaxRange(clamped) > original.location { newEnd += delta }
        }

        let length = storage.length
        newLocation = min(max(0, newLocation), length)
        newEnd = min(max(newLocation, newEnd), length)
        textView.selectedRange = NSRange(location: newLocation, length: newEnd - newLocation)
        finishStructuralEdit(around: newLocation)
        if block.length == 0 {
            // Paragraphe vide en fin de note : le genre passe par les attributs de saisie.
            textView.typingAttributes = BlockStyle.attributes(for: target)
        }
    }

    /// La sélection, l'ensemble des paragraphes qu'elle touche, et chacun de ces paragraphes
    /// (sans les images, qui n'ont pas de genre à changer).
    private func selectedParagraphs() -> TouchedParagraphs {
        let nsString = textView.textStorage.string as NSString
        let selection = textView.selectedRange
        let start = min(selection.location, nsString.length)
        let clamped = NSRange(location: start, length: min(selection.length, nsString.length - start))
        let block = nsString.paragraphRange(for: clamped)

        var paragraphs: [NSRange] = []
        var cursor = block.location
        repeat {
            let paragraph = nsString.paragraphRange(for: NSRange(location: cursor, length: 0))
            paragraphs.append(paragraph)
            cursor = NSMaxRange(paragraph)
        } while cursor < NSMaxRange(block)
        return TouchedParagraphs(
            selection: clamped,
            block: block,
            paragraphs: paragraphs.filter { blockInfo(of: $0).kind != .image }
        )
    }

    /// Insère une image dans son propre paragraphe, à la suite du paragraphe courant.
    public func insertImage(id: UUID, image: UIImage) {
        let storage = textView.textStorage
        let nsString = storage.string as NSString
        let location = min(textView.selectedRange.location, nsString.length)
        let paragraph = nsString.paragraphRange(for: NSRange(location: location, length: 0))
        let terminated = paragraph.length > 0 && nsString.character(at: NSMaxRange(paragraph) - 1) == 10
        let contentEnd = NSMaxRange(paragraph) - (terminated ? 1 : 0)
        let isEmpty = contentEnd == paragraph.location

        let attributes = BlockStyle.attributes(for: .image)
        let imageString = NSMutableAttributedString(attachment: ImageAttachment(id: id, image: image))
        imageString.addAttributes(attributes, range: NSRange(location: 0, length: imageString.length))
        let newline = NSAttributedString(string: "\n", attributes: attributes)

        let insertion = NSMutableAttributedString()
        let position: Int
        let caret: Int
        if isEmpty {
            position = paragraph.location
            insertion.append(imageString)
            if !terminated { insertion.append(newline) }
            caret = position + 2
        } else {
            position = contentEnd
            insertion.append(newline)
            insertion.append(imageString)
            if !terminated { insertion.append(newline) }
            caret = position + 3
        }
        storage.replaceCharacters(in: NSRange(location: position, length: 0), with: insertion)
        textView.selectedRange = NSRange(location: min(caret, storage.length), length: 0)
        finishStructuralEdit(around: position)
        textView.scrollRangeToVisible(textView.selectedRange)
    }

    // MARK: - Barre d'outils du clavier

    func makeToolbar() -> UIToolbar {
        let toolbar = UIToolbar(frame: CGRect(x: 0, y: 0, width: 320, height: 44))
        toolbar.autoresizingMask = .flexibleWidth

        func item(_ symbol: String, _ label: String, _ identifier: String, _ action: Selector) -> UIBarButtonItem {
            let button = UIBarButtonItem(image: UIImage(systemName: symbol), style: .plain, target: self, action: action)
            button.accessibilityLabel = label
            button.accessibilityIdentifier = identifier
            return button
        }

        toolbar.items = [
            item("textformat.size", String(localized: "Intertitre", bundle: .module), "toolbar.heading", #selector(headingTapped)),
            item("list.bullet", String(localized: "Liste à puces", bundle: .module), "toolbar.bullet", #selector(bulletTapped)),
            item("checklist", String(localized: "Liste à cocher", bundle: .module), "toolbar.checkbox", #selector(checkboxTapped)),
            item("photo", String(localized: "Ajouter une image", bundle: .module), "toolbar.image", #selector(imageTapped)),
            UIBarButtonItem(systemItem: .flexibleSpace),
            item(
                "keyboard.chevron.compact.down",
                String(localized: "Fermer le clavier", bundle: .module),
                "toolbar.dismiss",
                #selector(dismissTapped)
            ),
        ]
        return toolbar
    }

    @objc func headingTapped() { toggle(.heading) }
    @objc func bulletTapped() { toggle(.bullet) }
    @objc func checkboxTapped() { toggle(.checkbox) }
    @objc func imageTapped() { onRequestImage?() }
    @objc func dismissTapped() { textView.resignFirstResponder() }

    // MARK: - Cases à cocher

    @objc func handleTap(_ recognizer: UITapGestureRecognizer) {
        toggleCheckboxIfTapped(at: recognizer.location(in: textView))
    }

    private func toggleCheckboxIfTapped(at point: CGPoint) {
        let storage = textView.textStorage
        let nsString = storage.string as NSString
        guard nsString.length > 0, let position = textView.closestPosition(to: point) else { return }
        let offset = textView.offset(from: textView.beginningOfDocument, to: position)
        let paragraph = nsString.paragraphRange(for: NSRange(location: min(offset, nsString.length - 1), length: 0))
        guard let marker = storage.attribute(.attachment, at: paragraph.location, effectiveRange: nil) as? MarkerAttachment,
            marker.kind == .checkbox,
            let start = textView.position(from: textView.beginningOfDocument, offset: paragraph.location)
        else { return }

        let caret = textView.caretRect(for: start)
        let minimumX = textView.textContainerInset.left + textView.textContainer.lineFragmentPadding
        guard point.x <= minimumX + max(BlockStyle.markerWidth, 44), abs(point.y - caret.midY) <= max(caret.height, 22) else {
            return
        }
        toggleCheckbox(atParagraphStart: paragraph.location)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    /// Coche ou décoche la case qui commence à cette position.
    func toggleCheckbox(atParagraphStart location: Int) {
        let storage = textView.textStorage
        guard location < storage.length,
            let marker = storage.attribute(.attachment, at: location, effectiveRange: nil) as? MarkerAttachment,
            marker.kind == .checkbox
        else { return }
        withApplying {
            storage.replaceCharacters(
                in: NSRange(location: location, length: 1),
                with: markerString(kind: .checkbox, checked: !marker.isChecked, taskId: marker.taskId)
            )
        }
        finishStructuralEdit(around: location)
        // Une case liée à une tâche vivante la termine ou la rouvre. La tâche fait foi, la case n'en est que le reflet.
        if let taskId = marker.taskId, linkedTasks[taskId] != nil {
            onLinkedCheckboxToggle?(taskId, !marker.isChecked)
        }
    }
}
