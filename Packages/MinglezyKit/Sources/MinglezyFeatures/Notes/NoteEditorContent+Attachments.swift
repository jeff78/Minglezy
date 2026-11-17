import LinkPresentation
import MinglezyCore
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Ajouter des photos, des vidéos, des fichiers, des sons, des liens et des lieux à une note, et les rouvrir (décision D84).
extension NoteEditorContent {
    /// Le trombone : tout ce qu'on peut joindre à la note.
    var attachmentMenu: some View {
        Menu {
            Section {
                Button {
                    showPhotoPicker = true
                } label: {
                    Label {
                        Text("Photothèque", bundle: .module)
                    } icon: {
                        Image(systemName: "photo.on.rectangle")
                    }
                }
                .accessibilityIdentifier("note.attach.library")
                if CameraPicker.isAvailable {
                    Button {
                        showCamera = true
                    } label: {
                        Label {
                            Text("Prendre une photo ou une vidéo", bundle: .module)
                        } icon: {
                            Image(systemName: "camera")
                        }
                    }
                    .accessibilityIdentifier("note.attach.camera")
                }
                if DocumentScanner.isAvailable {
                    Button {
                        showsScanner = true
                    } label: {
                        Label {
                            Text("Scanner un document", bundle: .module)
                        } icon: {
                            Image(systemName: "doc.viewfinder")
                        }
                    }
                    .accessibilityIdentifier("note.attach.scan")
                }
                if CameraPicker.isAvailable {
                    Button {
                        scanText()
                    } label: {
                        Label {
                            Text("Scanner du texte", bundle: .module)
                        } icon: {
                            Image(systemName: "text.viewfinder")
                        }
                    }
                    .accessibilityIdentifier("note.attach.text")
                }
            }
            Section {
                Button {
                    importerTypes = [.item]
                    showsFileImporter = true
                } label: {
                    Label {
                        Text("Joindre un fichier", bundle: .module)
                    } icon: {
                        Image(systemName: "paperclip")
                    }
                }
                .accessibilityIdentifier("note.attach.file")
                Button {
                    importerTypes = [.pdf]
                    showsFileImporter = true
                } label: {
                    Label {
                        Text("Insérer un PDF", bundle: .module)
                    } icon: {
                        Image(systemName: "doc.richtext")
                    }
                }
                .accessibilityIdentifier("note.attach.pdf")
            }
            Section {
                Button {
                    drawingSession = DrawingSession(attachmentId: nil, data: nil)
                } label: {
                    Label {
                        Text("Dessiner", bundle: .module)
                    } icon: {
                        Image(systemName: "scribble.variable")
                    }
                }
                .accessibilityIdentifier("note.attach.drawing")
                Button {
                    showsRecorder = true
                } label: {
                    Label {
                        Text("Enregistrer un son", bundle: .module)
                    } icon: {
                        Image(systemName: "mic")
                    }
                }
                .accessibilityIdentifier("note.attach.audio")
                Button {
                    linkText = ""
                    showsLinkPrompt = true
                } label: {
                    Label {
                        Text("Ajouter un lien", bundle: .module)
                    } icon: {
                        Image(systemName: "link")
                    }
                }
                .accessibilityIdentifier("note.attach.link")
                Button {
                    showsPlacePicker = true
                } label: {
                    Label {
                        Text("Ajouter un lieu", bundle: .module)
                    } icon: {
                        Image(systemName: "mappin.and.ellipse")
                    }
                }
                .accessibilityIdentifier("note.attach.place")
                noteLinkButton
                graphButton
                calculationHelpButton
            }
        } label: {
            Image(systemName: "paperclip")
        }
        .accessibilityLabel(Text("Ajouter à la note", bundle: .module))
        .accessibilityIdentifier("note.menu.attach")
    }

    // MARK: - Ajouter

    /// Les photos et vidéos choisies dans la photothèque, dans l'ordre où elles ont été choisies.
    func addPhotos(_ items: [PhotosPickerItem]) async {
        defer { photoItems = [] }
        for item in items {
            if item.supportedContentTypes.contains(where: { $0.conforms(to: .movie) }) {
                guard let movie = try? await item.loadTransferable(type: MovieFile.self) else {
                    showsAttachmentError = true
                    continue
                }
                await insertFile(at: movie.url, name: Self.stamped(String(localized: "Vidéo du %@", bundle: .module)), move: true)
            } else if let data = try? await item.loadTransferable(type: Data.self) {
                await insertPhoto(data: data)
            } else {
                showsAttachmentError = true
            }
        }
    }

    func addCapture(_ capture: CameraCapture) async {
        switch capture {
        case .photo(let data):
            await insertPhoto(data: data)
        case .video(let url):
            await insertFile(at: url, name: Self.stamped(String(localized: "Vidéo du %@", bundle: .module)), move: true)
        }
    }

    func insertPhoto(data: Data) async {
        guard let id = await model.addImage(data),
            let stored = services.attachments.data(for: id),
            let image = UIImage(data: stored)
        else {
            showsAttachmentError = true
            return
        }
        model.controller.insertImage(id: id, image: image)
    }

    /// Les fichiers choisis dans l'app Fichiers, qui montre aussi ceux des autres apps (iCloud Drive et autres).
    func importFiles(_ result: Result<[URL], any Error>) async {
        guard case .success(let urls) = result else { return }
        for url in urls {
            // Un fichier choisi hors de l'app n'est lisible que le temps d'une autorisation du système.
            let isScoped = url.startAccessingSecurityScopedResource()
            defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
            await insertFile(at: url, name: url.lastPathComponent, move: false)
        }
    }

    /// Range un fichier dans la note et l'y montre selon sa nature : image, vidéo, son ou fichier.
    /// Renvoie l'identifiant de la pièce jointe ajoutée, `nil` si le fichier n'a pas pu être lu.
    @discardableResult
    func insertFile(at url: URL, name: String?, move: Bool) async -> UUID? {
        guard let imported = await model.addAttachment(fileAt: url, name: name, move: move) else {
            showsAttachmentError = true
            return nil
        }
        if imported.kind == .image {
            guard let data = services.attachments.data(for: imported.id), let image = UIImage(data: data) else { return nil }
            model.controller.insertImage(id: imported.id, image: image)
        } else {
            model.controller.insertAttachment(imported.block)
        }
        return imported.id
    }

    /// Ajoute le lien tapé. Son titre est demandé au site, quatre secondes au plus : sans réponse, l'adresse en tient lieu.
    func addLink() {
        guard let url = LinkAddress.url(from: linkText) else {
            showsInvalidLink = true
            return
        }
        Task {
            isAddingLink = true
            defer { isAddingLink = false }
            let title = await LinkTitle.fetch(for: url)
            let block = NoteBlock(kind: .link, text: title ?? LinkAddress.displayHost(of: url), url: url.absoluteString)
            model.controller.insertAttachment(block)
        }
    }

    /// Lit du texte avec l'appareil photo et l'insère au curseur. Le clavier doit être ouvert pour le recevoir.
    func scanText() {
        Task {
            // Le temps que le menu se referme et rende la main à la note.
            try? await Task.sleep(for: .milliseconds(350))
            model.controller.scanText()
        }
    }

    // MARK: - Dessins

    /// Enregistre le dessin que l'éditeur de dessin vient de produire. Un nouveau dessin entre dans la note à la suite du paragraphe
    /// où se trouve le curseur, un dessin repris garde sa place et son identifiant. Renvoie l'identifiant du dessin gardé.
    func saveDrawing(id: UUID?, data: Data) async -> UUID? {
        if let id {
            guard (try? await services.notes.updateDrawing(data, id: id, sealedWith: model.attachmentKey)) != nil else { return nil }
            return id
        }
        guard let newId = try? await services.notes.addDrawing(data, noteId: model.noteId, sealedWith: model.attachmentKey)
        else { return nil }
        let size = DrawingRenderer.size(of: data)
        model.controller.insertAttachment(NoteBlock(kind: .drawing, attachmentId: newId, width: size?.width, height: size?.height))
        return newId
    }

    /// À la fermeture de l'éditeur de dessin : la carte montre le dessin tel qu'il est maintenant, et la note remonte dans les listes.
    func drawingClosed(id: UUID) {
        // La carte prend la hauteur du dessin tel qu'il est maintenant (décision D89).
        let size = services.attachments.data(for: id).flatMap(DrawingRenderer.size(of:))
        model.controller.reloadDrawing(id: id, width: size?.width, height: size?.height)
        model.markDirty()
    }

    // MARK: - PDF annotés

    /// Ouvre un PDF avec le Markup du système, sur une copie de travail.
    func annotatePDF(_ block: NoteBlock) {
        guard let id = block.attachmentId, services.attachments.fileExists(id: id),
            let session = PDFAnnotationSession.make(attachmentId: id, name: block.text, store: services.attachments)
        else {
            showsAttachmentError = true
            return
        }
        pdfWasAnnotated = false
        lastPDFSession = session
        pdfSession = session
    }

    /// Le système vient d'enregistrer des annotations. Le fichier de la note a déjà été remplacé (sous le même identifiant) par
    /// l'aperçu, qui n'est pas sur le fil principal : il ne reste ici qu'à renvoyer la pièce jointe vers iCloud.
    func pdfAnnotated(replaced: Bool) {
        guard replaced, let id = lastPDFSession?.attachmentId else {
            showsAttachmentError = true
            return
        }
        pdfWasAnnotated = true
        Task { try? await services.notes.markAttachmentUpdated(id: id) }
    }

    /// À la fermeture : la copie de travail est effacée, la carte montre le PDF annoté et la note remonte dans les listes.
    func pdfClosed() {
        guard let session = lastPDFSession else { return }
        session.cleanUp()
        if pdfWasAnnotated {
            model.controller.reloadAttachment(id: session.attachmentId)
            model.markDirty()
        }
        pdfWasAnnotated = false
        lastPDFSession = nil
    }

    // MARK: - Ouvrir

    func openAttachment(_ block: NoteBlock) {
        switch block.kind {
        case .file where block.attachmentId.map({ services.attachments.fileExtension(for: $0) == "pdf" }) == true:
            // En lecture seule (partage, D114), un PDF se lit sans pouvoir être annoté : l'annotation resterait sur cet
            // iPhone et serait refusée par iCloud sans un mot (D147).
            if isReadOnly {
                guard let id = block.attachmentId, let url = services.attachments.readableURL(for: id) else { return }
                previewURL = url
            } else {
                annotatePDF(block)
            }
        case .image, .video, .file:
            // Le fichier d'une note verrouillée s'ouvre par sa copie déchiffrée (D129).
            guard let id = block.attachmentId, let url = services.attachments.readableURL(for: id) else { return }
            previewURL = url
        case .drawing:
            // Le dessin se voit sur sa carte. En lecture seule, il ne s'ouvre pas pour être modifié (D147).
            guard !isReadOnly, let id = block.attachmentId, let data = services.attachments.data(for: id) else { return }
            drawingSession = DrawingSession(attachmentId: id, data: data)
        case .link:
            if let url = block.linkURL { openURL(url) }
        case .place:
            if let url = block.mapsURL { openURL(url) }
        case .graph where isReadOnly:
            break
        case .graph:
            // Changer la fonction d'un graphique, comme en créer un, demande Plus (D129). Le voir reste libre.
            plusGate.perform(.graphs, entitlements: services.entitlements) {
                graphSession = GraphSession(blockId: block.attachmentId, text: block.text)
            }
        default:
            break
        }
    }

    /// « Vidéo du 6 nov. 2026 à 14:03 ».
    static func stamped(_ format: String) -> String {
        String(format: format, Date.now.formatted(date: .abbreviated, time: .shortened))
    }
}

/// Le titre d'une page web, demandé au site par le système.
enum LinkTitle {
    @concurrent
    static func fetch(for url: URL) async -> String? {
        let provider = LPMetadataProvider()
        provider.timeout = 4
        guard let metadata = try? await provider.startFetchingMetadata(for: url) else { return nil }
        let title = metadata.title?.trimmingCharacters(in: .whitespacesAndNewlines)
        return title?.isEmpty == false ? title : nil
    }
}

/// Une vidéo choisie dans la photothèque, copiée dans un fichier temporaire que l'app déplace ensuite.
struct MovieFile: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { movie in
            SentTransferredFile(movie.url)
        } importing: { received in
            let copy = FileManager.default.temporaryDirectory
                .appending(path: "\(UUID().uuidString).\(received.file.pathExtension)")
            try FileManager.default.copyItem(at: received.file, to: copy)
            return MovieFile(url: copy)
        }
    }
}
