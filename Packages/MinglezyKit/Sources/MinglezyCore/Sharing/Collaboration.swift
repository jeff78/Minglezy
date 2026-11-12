import Foundation

/// La collaboration (partage d'une note ou d'un dossier, écrire à plusieurs, activité, mentions : D113 à D118, D149, D150) est
/// écrite mais **sortie de la V1** (D151). Cet interrupteur est fermé dans l'app publiée : plus de menu « Partager », de bandeau,
/// d'historique des versions, de second moteur de synchronisation ni d'invitation acceptée. Le code et ses tests restent.
///
/// Pour la remettre : passer `isEnabled` à `true` et rétablir `CKSharingSupported` (voir D151). Les tests d'interface la rouvrent
/// avec l'argument de lancement `-enable-collaboration`.
public enum Collaboration {
    nonisolated(unsafe) public static var isEnabled = false
}
